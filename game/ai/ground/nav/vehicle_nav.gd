class_name VehicleNav
extends RefCounted
## M4.13 Boden-KI: Verteiler der Fahrzeug-Wegsuche (VehiclePlanner). Alle Aufträge stehen in einer Schlange (Reihenfolge
## des Eingangs); je Physik-Bild rechnet pump() höchstens BUDGET Arbeitseinheiten – verteilt, ohne Ruckler, und nach
## Einheiten (nicht nach Uhrzeit) bemessen, damit Ergebnis und Fertig-Zeitpunkt deterministisch bleiben. Wer auf einen
## Weg wartet, ruft pump() in seinem Physik-Schritt (der erste Aufruf je Bild rechnet). Dazu die beweglichen Hindernisse
## der Wegsuche (Maschinen am Boden, stehende Wagen, Schlepper, Schleppspuren) und die Kennwerte der Fahrzeuge.
## FrameProbe-Marke „Wegsuche“ (wie GroundNav), Messwerte stat_*.

static var enabled := true
## Arbeitseinheiten je Physik-Bild (≈ 2–4 ms auf dem 2-Kern-Prüfrechner; eine Einheit ≈ 1,5–4 µs).
static var budget := 1200
static var _queue: Array = []
static var _frame := -1
static var stat_plans := 0
static var stat_failed := 0
static var stat_work := 0
static var stat_max_frame_us := 0
static var stat_us := 0


static func submit(p: VehiclePlanner) -> VehiclePlanner:
	_queue.append(p)
	stat_plans += 1
	return p


static func cancel(p: VehiclePlanner) -> void:
	if p != null:
		_queue.erase(p)


static func pending() -> int:
	return _queue.size()


static func clear() -> void:
	_queue.clear()
	_frame = -1


## Einmal je Physik-Bild: Schlange mit dem Budget abarbeiten.
static func pump() -> void:
	var f := Engine.get_physics_frames()
	if f == _frame:
		return
	_frame = f
	if _queue.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var left := budget
	while left > 0 and not _queue.is_empty():
		var p: VehiclePlanner = _queue[0]
		var w0 := p.work
		p.step(left)
		left -= maxi(p.work - w0, 1)
		if p.done():
			_queue.pop_front()
			if not p.ok():
				stat_failed += 1
			break            # höchstens ein fertiger Weg je Bild (Glätten/Aufbau kosten extra)
	var us := Time.get_ticks_usec() - t0
	stat_work += budget - maxi(left, 0)
	stat_us += us
	stat_max_frame_us = maxi(stat_max_frame_us, us)
	FrameProbe.add("Wegsuche", us)


## Sofort fertig rechnen (Tests, Werkzeuge).
static func solve_now(p: VehiclePlanner) -> VehiclePlanner:
	_queue.erase(p)
	while not p.done():
		p.step(100000)
	return p


## Bewegliche Hindernisse für die Wegsuche eines Fahrzeugs (Boxen im GroundNav-Format): Maschinen am Boden (ohne
## geschleppte und rollende – die regelt der Verkehr), stehende Wagen, der Schlepper, Schleppspuren (GroundTraffic).
## exclude: Knoten ohne Hindernis (das Fahrzeug selbst, sein Fahrer).
## tow_own: Maschinen, deren Schleppweg nicht zählt (der Schlepper auf dem Weg zu ihr) – ihr Grundriss bleibt Hindernis.
static func dyn_obstacles(exclude: Array, tow_own: Array = [], tow_free_at := Vector3.INF, tow_free_r := 0.0) -> Array:
	var out := []
	for m in GroundNav.movers:
		if not is_instance_valid(m) or exclude.has(m) or not (m as Node).is_inside_tree() or not m.visible:
			continue
		if m is Aircraft:
			var a := m as Aircraft
			if a.damage.is_destroyed or (HangarService.is_towing(a) and not tow_own.has(a)):
				continue                # geschleppt: Schleppweg (tow_boxes) ab der jetzigen Lage
			var g := a.global_position
			if g.y - WorldGround.height_at(g.x, g.z) > GroundNav.AIR_ALT or GroundTraffic.is_rolling(a):
				continue                # rollt: Verkehr
			out.append_array(GroundNav.aircraft_boxes(a))
			out.append_array(footprint_boxes(a.global_position, HangarService._nose(a)))
		elif m is GroundVehicle:
			var v := m as GroundVehicle
			if absf(v.speed) > 0.5 and v.driver_seat.controller != null:
				continue                # fährt: Verkehr
			out.append(GroundNav._box(v.global_transform, Vector3.ZERO, Vector2(maxf(v.body_radius, 1.12), v.body_length * 0.5)))
	for t in TowTug.all_tugs:
		if is_instance_valid(t) and not exclude.has(t) and (t as Node3D).is_inside_tree() and not (t as TowTug).moving():
			out.append(GroundNav._box((t as Node3D).global_transform, Vector3(0, 0, 0.05), Vector2(TowTug.SIZE.x * 0.5, TowTug.SIZE.z * 0.5)))
	for ob: PackedFloat32Array in GroundTraffic.tow_boxes(exclude + tow_own):
		# M4.13 (Dauerlauf): steht der Wagen schon im reservierten Schleppweg, gilt die Reservierung um ihn herum nicht –
		# sonst findet er keinen Weg heraus (die fahrende Maschine selbst regelt der Verkehr)
		if tow_free_at != Vector3.INF and GroundNav.dist_to(ob, tow_free_at.x, tow_free_at.z) < tow_free_r:
			continue
		out.append(ob)
	return out


## Planer für den Wagen v von seiner Lage zu goal (goal_yaw = NAN: Richtung egal).
static func plan_for(v: GroundVehicle, goal: Vector3, goal_yaw: float, exclude: Array, label := "") -> VehiclePlanner:
	var p := VehiclePlanner.new()
	p.start_p = v.global_position
	p.start_yaw = v.heading
	p.goal_p = goal
	p.goal_yaw = goal_yaw
	p.hw = maxf(v.body_radius, 1.12)
	p.hl = v.body_length * 0.5
	p.radius = turn_radius(v)
	p.reverse = true
	p.dyn = dyn_obstacles(exclude, [], v.global_position, v.body_length * 0.5 + 5.0)
	p.dyn.append_array(hall_blocks())
	p.label = label
	return p


## Hallen als geschlossene Blöcke (Grundriss) – Tank- und Munitionswagen fahren nicht hinein (nur der Schlepper; das
## feste Abstandsfeld kennt nur die Wände, damit er durchs Tor kommt).
static func hall_blocks() -> Array:
	var out := []
	for e in GroundNav._statics:
		if e.get("kind", &"") == &"hall" and is_instance_valid(e.node) and (e.node as Node3D).is_inside_tree():
			out.append(GroundNav._box((e.node as Node3D).global_transform * e.xf, Vector3.ZERO, e.h))
	return out


## Wendekreis-Radius (m) für die Planung: etwas weiter als der engste des Fahrzeugs (Lenkung braucht Zeit).
static func turn_radius(v: GroundVehicle) -> float:
	return v.wheelbase / tan(GroundVehicle.MAX_STEER * 0.82)


## Grundriss einer Maschine wie HangarGeometry (Rechtecke im waagerechten Nasen-System) als Boxen – dieselben Maße wie
## die harte Prüfung des Schleppers und des Schiebens (ohne Neigung des Spornradfahrwerks).
static func footprint_boxes(pos: Vector3, nose: Vector3) -> Array:
	var f := Vector3(nose.x, 0, nose.z).normalized() if Vector3(nose.x, 0, nose.z).length() > 1e-4 else Vector3.FORWARD
	var xf := Transform3D(Basis.looking_at(f, Vector3.UP), Vector3(pos.x, 0, pos.z))
	var out := []
	for rc in HangarGeometry.RECTS:
		var c := Vector3((rc[0] + rc[1]) * 0.5, 0, (rc[2] + rc[3]) * 0.5)
		out.append(GroundNav._box(xf, c, Vector2((rc[1] - rc[0]) * 0.5, (rc[3] - rc[2]) * 0.5)))
	return out
