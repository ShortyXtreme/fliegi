class_name GroundTraffic
extends RefCounted
## M4.13 Boden-KI: Verkehrsregeln am Boden. Vorfahrt Flugzeug (rollend oder geschleppt) > Schlepper > Wagen, dazu
## Rücksicht auf Fußgänger (Wagen halten vor Personen im Fahrweg, Personen weichen aus). Jeder KI-Wagen meldet je Bild
## seinen Fahrweg (publish); check() prüft den eigenen Fahrweg (Kreiskette des Grundrisses) gegen
##  - Personen (Kreis PERSON_R, etwas vorausgeschätzt),
##  - fahrende Wagen und den Schlepper (jetzt und vorausgeschätzt, bzw. ihr gemeldeter Fahrweg),
##  - Maschinen: rollend (vorausgeschätzt) und geschleppt (verbleibender Schleppweg, tow_boxes),
##  - stehende Hindernisse, die erst nach der Planung in den Weg kamen (Meldung static_block: neu planen).
## Ergebnis: Haltepunkt (m Weg) und wer blockiert. Gleichrangige Wagen: wer näher an der Engstelle ist bzw. schon
## fährt, darf; sonst gilt der Name (fest, deterministisch). Warten zwei aufeinander (Verklemmung), weicht der
## Nachrangige aus (GroundCrewBrain: neu planen mit dem anderen als Hindernis bzw. zurücksetzen).

enum Cls { PERSON, VEHICLE, TUG, AIRCRAFT }

const PERSON_R := 0.35
const GAP := 0.6
const PERSON_GAP := 1.0
const PERSON_HARD := 0.4
const PERSON_SLOW := 1.2
const LOOK_EXTRA := 5.0
## Schleppweg: so weit voraus reserviert (m) und Abtastung (m).
const TOW_AHEAD := 60.0
const TOW_STEP := 3.0

## Gemeldete Fahrwege: Knoten -> {cls, corridor: [[x, z, yaw, s]], r, offs, waiting_for: Node, t}
static var _agents := {}
static var _frame := -1


static func clear() -> void:
	_agents.clear()
	_static_cache.clear()


## Fahrweg eines Fahrzeugs melden (jedes Bild).
## route: restlicher Weg (Punkte alle ≈ 2 m) – wer Platz macht, prüft daran, ob er aus dem Weg ist.
static func publish(n: Node, cls: int, corridor: Array, offs: PackedFloat32Array, r: float, waiting_for: Node,
		route := PackedVector2Array()) -> void:
	_agents[n] = {cls = cls, corridor = corridor, offs = offs, r = r, waiting_for = waiting_for, f = Engine.get_physics_frames(),
		route = route}


## Liegt p (Welt-XZ) näher als d am restlichen Weg von n?
static func on_route(n, p: Vector2, d: float) -> bool:
	var e := info(n)
	if e.is_empty():
		return false
	var rt: PackedVector2Array = e.get("route", PackedVector2Array())
	for q in rt:
		if q.distance_to(p) < d:
			return true
	for c in e.corridor:
		if Vector2(float(c[0]), float(c[1])).distance_to(p) < d:
			return true
	return false


static func withdraw(n) -> void:
	_agents.erase(n)
	_static_cache.erase(n)


static func info(n) -> Dictionary:
	if not is_instance_valid(n):
		_agents.erase(n)
		_static_cache.erase(n)
		return {}
	var e = _agents.get(n)
	if e == null or Engine.get_physics_frames() - int(e.f) > 2:
		return {}
	return e


## Wartet a auf b und b auf a?
static func mutual(a, b) -> bool:
	var ea := info(a)
	var eb := info(b)
	return not ea.is_empty() and not eb.is_empty() and ea.waiting_for == b and eb.waiting_for == a


## Hat a Vorrang vor b (gleiche Klasse: fester Name)?
static func precedes(a: Node, cls_a: int, b: Node, cls_b: int) -> bool:
	if cls_a != cls_b:
		return cls_a > cls_b
	return String(a.name) < String(b.name)


static func cls_of(n: Node) -> int:
	if n is Aircraft:
		return Cls.AIRCRAFT
	if n is TowTug:
		return Cls.TUG
	if n is GroundVehicle:
		return Cls.VEHICLE
	return Cls.PERSON


## Prüft den Fahrweg corridor ([[x, z, yaw, s]]) eines Fahrzeugs self (Kreise offs/r, Klasse cls). Rückgabe:
## {stop_at: float (INF = frei), blocker: Node, kind: &"person"|&"vehicle"|&"aircraft"|&"tow"|&"static", moving: bool}
static func check(self_n: Node3D, cls: int, corridor: Array, offs: PackedFloat32Array, r: float, exclude: Array) -> Dictionary:
	var res := {stop_at = INF, blocker = null, kind = &"", moving = false, v_limit = INF}
	if corridor.is_empty():
		return res
	var here := Vector2(self_n.global_position.x, self_n.global_position.z)
	var reach: float = corridor[-1][3] + r + 8.0
	# Kreise des Fahrwegs vorab
	var cs := []          # [Vector2, s]
	for c in corridor:
		var fx := -sin(float(c[2]))
		var fz := -cos(float(c[2]))
		for off in offs:
			cs.append([Vector2(float(c[0]) + fx * off, float(c[1]) + fz * off), float(c[3])])
	# Personen
	for w in GroundNav.walkers:
		if not is_instance_valid(w) or exclude.has(w) or not (w as Node3D).is_inside_tree() or not (w as Node3D).visible:
			continue
		var wp := Vector2((w as Node3D).global_position.x, (w as Node3D).global_position.z)
		if wp.distance_to(here) > reach:
			continue
		var wv := Vector2.ZERO
		var vel = w.get("velocity")
		if vel is Vector3:
			wv = Vector2(vel.x, vel.z)
		# M4.13 (Dauerlauf): an einer stehenden, arbeitenden Person darf der Wagen langsam dicht vorbei (Halt erst bei
		# PERSON_HARD), an einer gehenden hält er mit vollem Abstand
		var moving_p := wv.length() > 0.2
		for q in [wp, wp + wv * 0.8]:
			var s := _first_hit(cs, q, r + PERSON_R + (PERSON_GAP if moving_p else PERSON_HARD))
			if s < res.stop_at:
				res.stop_at = s
				res.blocker = w
				res.kind = &"person"
				res.moving = moving_p
			if not moving_p and _first_hit(cs, q, r + PERSON_R + PERSON_GAP) < 6.0:
				res.v_limit = minf(res.v_limit, PERSON_SLOW)
	# Fahrzeuge (Wagen, Schlepper)
	var others: Array = []
	for m in GroundNav.movers:
		if m is GroundVehicle and m != self_n and not exclude.has(m) and is_instance_valid(m) and (m as Node3D).is_inside_tree():
			others.append(m)
	for t in TowTug.all_tugs:
		if t != self_n and not exclude.has(t) and is_instance_valid(t) and (t as Node3D).is_inside_tree():
			others.append(t)
	for o: Node3D in others:
		var op := Vector2(o.global_position.x, o.global_position.z)
		if op.distance_to(here) > reach + 8.0:
			continue
		var oc := cls_of(o)
		var spd := 0.0
		var oh := 3.0
		var ow := 1.12
		if o is GroundVehicle:
			spd = (o as GroundVehicle).speed
			oh = (o as GroundVehicle).body_length * 0.5
			ow = maxf((o as GroundVehicle).body_radius, 1.12)
		elif o is TowTug:
			spd = (o as TowTug).speed
			oh = TowTug.SIZE.z * 0.5
			ow = TowTug.SIZE.x * 0.5
		var ob := GroundNav._box(o.global_transform, Vector3.ZERO, Vector2(ow, oh))
		var moving := absf(spd) > 0.3
		# stehend: wie in der Planung (kleiner Saum), fahrend: voller Abstand
		var s := _first_box_hit(cs, ob, r + (GAP if moving else 0.1))
		# gemeldeter Fahrweg des anderen (nur fahrende): dort, wo er gleich ist
		var oi := info(o)
		var s2 := INF
		if moving and not oi.is_empty():
			var ocor: Array = oi.corridor
			var ooffs: PackedFloat32Array = oi.offs
			for c in ocor:
				if float(c[3]) > 8.0:
					break
				var fx := -sin(float(c[2]))
				var fz := -cos(float(c[2]))
				for off in ooffs:
					var q := Vector2(float(c[0]) + fx * off, float(c[1]) + fz * off)
					var hs := _first_hit(cs, q, r + float(oi.r) + GAP * 0.5)
					if hs < s2:
						s2 = hs
		var mine_first := false
		if s2 < INF and s == INF:
			# Wege kreuzen sich, er ist noch nicht da: Vorrang nach Klasse, sonst fester Name
			mine_first = precedes(self_n, cls, o, oc)
		var hit := minf(s, s2 if not mine_first else INF)
		if hit < res.stop_at:
			res.stop_at = hit
			res.blocker = o
			res.kind = &"vehicle"
			res.moving = moving
	# Maschinen: rollend (vorausgeschätzt) und geschleppt (Schleppweg)
	for m in GroundNav.movers:
		if not (m is Aircraft) or not is_instance_valid(m) or exclude.has(m) or not (m as Node3D).is_inside_tree():
			continue
		var a := m as Aircraft
		if a.damage.is_destroyed:
			continue
		var ap := Vector2(a.global_position.x, a.global_position.z)
		if ap.distance_to(here) > reach + 40.0:
			continue
		var g := a.global_position
		if g.y - WorldGround.height_at(g.x, g.z) > GroundNav.AIR_ALT:
			continue
		var towed := HangarService.is_towing(a)
		var rolling := is_rolling(a)
		if not towed and not rolling:
			continue             # steht: Hindernis der Planung; neu im Weg -> unten (statisch)
		var boxes: Array = []
		if towed:
			boxes = tow_boxes_of(a, 30.0)
		else:
			var lv := a.linear_velocity
			boxes = GroundNav.aircraft_boxes(a)
			for k in [1.0, 2.5]:
				var xf := a.global_transform
				xf.origin += Vector3(lv.x, 0, lv.z) * k
				var d := a.data
				boxes.append(GroundNav._box(xf, d.wing_box_center, Vector2(d.wing_box_size.x, d.wing_box_size.z) * 0.5))
				boxes.append(GroundNav._box(xf, d.fuselage_box_center, Vector2(d.fuselage_box_size.x, d.fuselage_box_size.z) * 0.5))
		var n0 := offs.size()
		for ob: PackedFloat32Array in boxes:
			var dd := r + GAP
			if towed:
				# steht der Wagen schon im Schleppweg: nur, was noch näher kommt (er darf aus dem Weg fahren)
				var now := INF
				for k in mini(n0, cs.size()):
					var p0: Vector2 = cs[k][0]
					now = minf(now, GroundNav.dist_to(ob, p0.x, p0.y))
				dd = minf(dd, now - 0.1)
			var s := _first_box_hit(cs, ob, dd)
			if s < res.stop_at:
				res.stop_at = s
				res.blocker = a
				res.kind = &"tow" if towed else &"aircraft"
				res.moving = true
	# Stehende Hindernisse, die nicht in der Planung waren (neu abgestellte Maschine, stehen gebliebener Wagen) –
	# nur jedes STATIC_EVERY-te Bild neu (Leistung), dazwischen der letzte Befund (Weg-Meter ab damals)
	var f := Engine.get_physics_frames()
	var sc = _static_cache.get(self_n)
	var st_s := INF
	if sc == null or f - int(sc.f) >= STATIC_EVERY:
		var dyn := VehicleNav.dyn_obstacles(exclude + [self_n])
		var n0 := offs.size()
		for ob: PackedFloat32Array in dyn:
			if GroundNav.dist_to(ob, here.x, here.y) > reach + 12.0:
				continue
			# nur, was näher kommt als jetzt schon (steht der Wagen dicht am Leitwerk, darf er davon wegfahren)
			var now := INF
			for k in mini(n0, cs.size()):
				var p0: Vector2 = cs[k][0]
				now = minf(now, GroundNav.dist_to(ob, p0.x, p0.y))
			st_s = minf(st_s, _first_box_hit(cs, ob, minf(r + 0.15, now - 0.1)))
		_static_cache[self_n] = {f = f, s = st_s, at = here}
	else:
		st_s = float(sc.s) - (sc.at as Vector2).distance_to(here) if float(sc.s) < INF else INF
	if st_s < res.stop_at:
		res.stop_at = maxf(st_s, 0.0)
		res.blocker = null
		res.kind = &"static"
		res.moving = false
	return res


const STATIC_EVERY := 6
static var _static_cache := {}


## Erster Weg-Meter, an dem ein Kreis der Kette cs dem Punkt q näher als d kommt (Haltepunkt davor), sonst INF.
static func _first_hit(cs: Array, q: Vector2, d: float) -> float:
	for c in cs:
		if (c[0] as Vector2).distance_to(q) < d:
			return maxf(float(c[1]) - 1.0, 0.0)
	return INF


static func _first_box_hit(cs: Array, ob: PackedFloat32Array, d: float) -> float:
	for c in cs:
		var p: Vector2 = c[0]
		if GroundNav.dist_to(ob, p.x, p.y) < d:
			return maxf(float(c[1]) - 1.0, 0.0)
	return INF


## Verbleibender Schleppweg aller laufenden Schlepp-Aufträge als Boxen (Tragfläche, Rumpf, Schlepper davor) –
## Wagen planen nicht hinein und parken dort nicht. exclude: Maschinen/Schlepper ohne Reservierung.
static func tow_boxes(exclude: Array = []) -> Array:
	var out := []
	for hs in HangarService.all():
		for a in hs.jobs.keys():
			if is_instance_valid(a) and not exclude.has(a):
				out.append_array(tow_boxes_of(a, TOW_AHEAD))
	return out


## Schleppweg der Maschine a ab ihrer Lage (bis ahead m) als Boxen, [] ohne Auftrag.
static func tow_boxes_of(a: Node3D, ahead: float) -> Array:
	var out := []
	var hs := HangarService.for_aircraft(a)
	if hs == null or not hs.jobs.has(a):
		return out
	var j = hs.jobs[a]
	var s: float = j.s
	var end := minf(j.length, s + ahead)
	var d: AircraftData = (a as Aircraft).data
	while s <= end + 0.01:
		var pd := HangarService.pose_at(j, s)
		var nose: Vector3 = pd[1]
		var xf := Transform3D(Basis.looking_at(nose if nose.length() > 0.1 else Vector3.FORWARD, Vector3.UP), pd[0])
		out.append(GroundNav._box(xf, d.wing_box_center, Vector2(d.wing_box_size.x, d.wing_box_size.z) * 0.5 + Vector2(0.3, 0.3)))
		out.append(GroundNav._box(xf, d.fuselage_box_center, Vector2(d.fuselage_box_size.x, d.fuselage_box_size.z) * 0.5 + Vector2(0.2, 0.2)))
		if not j.into:
			out.append(GroundNav._box(xf, Vector3(0, 0, -HangarService.TUG_LEAD), Vector2(1.2, 2.0)))
		s += TOW_STEP
	return out


## Rollt die Maschine aus eigener Kraft (waagerecht > 0,8 m/s, Motor an oder Pilot am Steuer)? Eine abgestellte, die
## nach dem Aufsetzen noch federt oder fällt, ist kein Verkehr.
static func is_rolling(a: Aircraft) -> bool:
	var lv := a.linear_velocity
	if Vector2(lv.x, lv.z).length() <= 0.8:
		return false
	var eng := a.flight != null and a.flight.engine != null and a.flight.engine.running
	return eng or a.pilot_seat.controller != null
