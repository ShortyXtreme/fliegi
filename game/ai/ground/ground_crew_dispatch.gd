class_name GroundCrewDispatch
extends Node
## M3 (Strang G / Paket 7a): Automatik des Bodenpersonals eines Platzes. Beobachtet die
## Maschinen der eigenen Nation; steht eine auf dem Platz (am Boden, < 1 m/s) und braucht
## Treibstoff, Munition oder Reparatur, legt sie die Abfertigung im JobBoard an – ohne Befehl.
## Priorität: Spieler-Maschine > KI-Maschine (Alarm über Turnaround.quick_service).
## Die GroundCrewBrain-Instanzen nehmen sich die Jobs selbst.

signal announced(text: String, aircraft: Node)
## M3.5: Funkmeldung des Personals („Mechaniker A: Tanken erledigt – räumt auf“).
signal crew_report(text: String, brain: Node, channel: StringName)

var board: JobBoard = null
var depot: FuelSource = null
var store: AmmoStore = null
var nation_id: int = Nations.BLUE
## Beobachtete Maschinen (leer = alle Aircraft unter watch_root).
var aircraft: Array = []
var watch_root: Node = null
## Maschinen, die als Spieler-Maschine gelten (zusätzlich zu menschlich besetztem Pilotensitz).
var player_aircraft: Array = []
## Lagepunkte für Wege (Szenenkoordinaten). Tankwagen steht ohne Fahrzeug am Lager.
var depot_pos := Vector3.ZERO
var truck_pos := Vector3.ZERO
var cart_pos := Vector3.ZERO
var has_cart_pos := false
var crew_spawn := Vector3.ZERO
## Umkreis des Platzes um center (0 = ohne Prüfung).
var center := Vector3.ZERO
var radius := 0.0
var fuel_target := 1.0
var crews: Array = []
## Fahrzeuge des Platzes (Strang H). Gesetzt: Tanken aus truck.tank, Munition aus cart.store.
var fuel_truck: FuelTruck = null
var ammo_cart: AmmoCart = null
var _known := {}
## M3.4: Maschinen ohne Automatik-Abfertigung (Tutorial: der Spieler bereitet selbst vor;
## Befehle über das Befehlsrad gelten weiter).
var auto_exclude: Array = []
## M3.15 (Tester-Feedback): Bodenpersonal kommt zur Spieler-Maschine nur auf Funk-Anforderung
## (Funkgerät, M3.5). Automatik für die eigene Maschine nur mit der Einstellung
## „Bodenpersonal: Automatik“ (player_auto) oder ausdrücklich je Platz (auto_player, Selbsttest).
## KI-Maschinen fertigt die Automatik immer ab.
static var player_auto := false
## M3.16 (Durchsicht S7): alle Dispatcher im Baum (Einstellung zur Laufzeit umschalten).
static var _live: Array = []
var auto_player := false
## Maschinen, für die per Funk/Befehlsrad „Automatik“ eingeschaltet wurde.
var _auto_on := {}

## M3.5: Stellplätze der Wagen (beim ersten Tick gemerkt bzw. gesetzt).
var _home := {}
## Letzte Meldungen (Text, für HUD/Tests), neueste zuletzt.
var reports: Array = []

## Nachtanken erst ab dieser Lücke (Leerlauf verbraucht etwas, kein Dauer-Nachfüllen).
const TOP_UP_MARGIN := 0.03


## Paket 14: Fahrspur westlich der Abstellplätze (Platz-Koordinaten x), null = ohne.
## M3.1: 12 m westlich der Abstellplätze (Wagen am Flugzeug halten bei x = -69,5 und
## blockieren die Spur nicht), Hallen-Tore bei x = -83 (M3.4: Piste 60 m, alles 10 m westlicher).
const LANE_X := -74.0
## Auf die Spur schräg vorwärts einfädeln bzw. vor dem Ziel schräg ausfädeln (m längs).
const LANE_IN := 8.0
const LANE_OUT := 10.0
var layout: AirfieldLayout = null


## Zwischenpunkte für eine Fahrt from -> to (Szenenkoordinaten): schräg auf die Fahrspur,
## längs, schräg zum Ziel. Kurze Fahrten (< 15 m längs) direkt.
func drive_route(from: Vector3, to: Vector3) -> Array:
	if layout == null:
		return []
	var a := layout.to_local(from)
	var b := layout.to_local(to)
	if absf(a.z - b.z) < 15.0:
		return []
	var dir := signf(b.z - a.z)
	var out := []
	var z_in := a.z + dir * LANE_IN
	var z_out := b.z - dir * LANE_OUT
	if absf(a.x - LANE_X) > 3.0 and (z_out - z_in) * dir > 0.0:
		out.append(layout.to_scene(Vector3(LANE_X, 0, z_in)))
	out.append(layout.to_scene(Vector3(LANE_X, 0, z_out if absf(b.x - LANE_X) > 3.0 else b.z)))
	for i in out.size():
		out[i].y = WorldGround.height_at(out[i].x, out[i].z)
	return out


## Halteplatz eines Wagens neben der Maschine a. null = ohne Layout.
## M3.17 (F6/F7): Tankwagen auf der Seite des Tankstutzens (Marker svc_fuel_cap), parallel zur
## Maschine (Trommel am Heck des Wagens Richtung Nase), Mitte TRUCK_AHEAD m vor dem Stutzen (negativ = dahinter, Trommel etwa auf Stutzenhöhe) (Schlauch läuft am Boden zum Stutzen, nicht
## durch Rumpf oder Propeller). Munitionswagen auf der Seite der Fahrspur, SPOT_CART_BACK m
## Richtung Heck; liegt der Stutzen auch auf der Spurseite, steht er mindestens SPOT_GAP m
## hinter dem Tankwagen (keine Überlappung, nicht ineinander verkeilt).
const SPOT_SIDE := 8.5
const SPOT_CART_BACK := 9.5
const TRUCK_AHEAD := -1.5
const SPOT_GAP := 3.0
const TRUCK_LEN := 6.4
const CART_LEN := 5.6
## Anfahrt Munitionswagen: Querung hinter dem Heck (m hinter dem Leitwerk); gerader Einlauf (m).
const APPROACH_TAIL := 8.0
const APPROACH_RUN := 12.0
func vehicle_spot(a: Node3D, cart: bool):
	var l = spot_local(a, cart)
	if l == null:
		return null
	var p: Vector3 = a.global_transform * Vector3(l.x, 0.0, l.y)
	p.y = WorldGround.height_at(p.x, p.z)
	return p


## M3.17: Halteplatz im Flugzeug-System (x seitlich, y = z längs, Heck +), null = ohne Layout.
func spot_local(a: Node3D, cart: bool):
	if layout == null or a == null:
		return null
	var lane_side := lane_side_of(a)
	var cap := ServiceMarkers.aircraft_point(a, ServiceMarkers.SVC_FUEL_CAP)
	var truck_side := signf(cap.x) if absf(cap.x) > 0.1 else lane_side
	var tz := cap.z - TRUCK_AHEAD
	if not cart:
		return Vector2(truck_side * SPOT_SIDE, tz)
	var cz := SPOT_CART_BACK
	if truck_side == lane_side:
		cz = maxf(cz, tz + TRUCK_LEN * 0.5 + CART_LEN * 0.5 + SPOT_GAP)
	return Vector2(lane_side * SPOT_SIDE, cz)


## Seite der Fahrspur im Flugzeug-System (+1 = rechts, +X).
func lane_side_of(a: Node3D) -> float:
	var lane := layout.to_scene(Vector3(LANE_X, 0, layout.to_local(a.global_position).z))
	var right := a.global_transform.basis.x
	var d := lane - a.global_position
	var s := signf(d.x * right.x + d.z * right.z)
	return s if s != 0.0 else 1.0


## M3.17 (F9): Zwischenpunkte vor dem Halteplatz (Szene). Getrennte Anfahrwege, damit sich die
## Wagen nicht in die Quere kommen: der Tankwagen kommt von vorn (quert APPROACH_NOSE m vor dem
## Propeller, dann gerade längs Richtung Heck auf den Platz), der Munitionswagen von hinten
## (gerade längs Richtung Nase). Beide fahren nie unter dem Flügel oder durch den Propellerkreis
## und stehen parallel zur Maschine; zum Wegfahren geht es ohne Wenden weiter (Tankwagen
## Richtung Heck) bzw. vom Flugzeug weg (Munitionswagen, siehe GroundCrewBrain.drive_vias).
const APPROACH_NOSE := 10.0
## Tankwagen: längerer gerader Einlauf (quert vor der Nase quer und muss sich erst ausrichten).
const TRUCK_RUN := 18.0
const EXIT_GAP := 4.0
func vehicle_approach(a: Node3D, cart: bool) -> Array:
	var l = spot_local(a, cart)
	if l == null:
		return []
	var d = a.get("data")
	var tail := 6.0
	var nose := -3.0
	if d != null:
		tail = d.fuselage_box_center.z + d.fuselage_box_size.z * 0.5
		nose = d.fuselage_box_center.z - d.fuselage_box_size.z * 0.5
	var lane_side := lane_side_of(a)
	var out := []
	if cart:
		var zc := maxf(l.y + APPROACH_RUN, tail + APPROACH_TAIL)
		if signf(l.x) != lane_side:
			out.append(Vector3(lane_side * SPOT_SIDE, 0.0, zc))
		out.append(Vector3(l.x, 0.0, zc))
	else:
		var zf := minf(l.y - TRUCK_RUN, nose - APPROACH_NOSE)
		if signf(l.x) != lane_side:
			out.append(Vector3(lane_side * SPOT_SIDE, 0.0, zf))
		out.append(Vector3(l.x, 0.0, zf))
	var res := []
	for q in out:
		var p: Vector3 = a.global_transform * q
		p.y = WorldGround.height_at(p.x, p.z)
		res.append(p)
	return res


## M3.17 (F9): Wegfahren von einem Platz neben der Maschine a (Wagen bei from, Front fwd, parallel
## zur Maschine): geradeaus weiter bis APPROACH_TAIL m hinter das Heck bzw. APPROACH_NOSE m vor die
## Nase, dort auf die Spurseite queren – kein Wenden neben Flügel oder Propeller. [] = nicht
## parallel bzw. ohne Layout.
func vehicle_exit(a: Node3D, from: Vector3, fwd: Vector3) -> Array:
	if layout == null or a == null:
		return []
	var inv := a.global_transform.affine_inverse()
	var lf := inv.basis * fwd
	lf.y = 0.0
	if lf.length_squared() < 1e-6 or absf(lf.normalized().z) < 0.8:
		return []
	var lp := inv * from
	var d = a.get("data")
	var tail := 6.0
	var nose := -3.0
	if d != null:
		tail = d.fuselage_box_center.z + d.fuselage_box_size.z * 0.5
		nose = d.fuselage_box_center.z - d.fuselage_box_size.z * 0.5
	# hinter dem Heck auch hinter dem Platz des Munitionswagens queren (nicht an ihm vorbeischrammen)
	var ez := maxf(tail + APPROACH_TAIL, SPOT_CART_BACK + CART_LEN * 0.5 + EXIT_GAP) if lf.z > 0.0 \
		else nose - APPROACH_NOSE
	if (ez - lp.z) * signf(lf.z) < 2.0:
		return []                        # schon jenseits des Flugzeugs
	var out := [Vector3(lp.x, 0.0, ez)]
	var lane_side := lane_side_of(a)
	if signf(lp.x) != lane_side:
		out.append(Vector3(lane_side * SPOT_SIDE, 0.0, ez))
	var res := []
	for q in out:
		var p: Vector3 = a.global_transform * q
		p.y = WorldGround.height_at(p.x, p.z)
		res.append(p)
	return res


## Platz aus AirfieldLayout übernehmen.
func setup_from_layout(l: AirfieldLayout) -> void:
	if l == null:
		return
	layout = l
	depot_pos = l.to_scene(l.fuel_depot)
	truck_pos = l.to_scene(l.vehicle_spawns[0]) if l.vehicle_spawns.size() > 0 else depot_pos
	crew_spawn = l.to_scene(l.crew_spawn)
	center = l.to_scene(l.parking_positions[0]) if l.parking_count() > 0 else depot_pos
	radius = 600.0
	nation_id = l.nation_id
	if depot is FuelDepot:
		depot.position = depot_pos
	if store is AmmoBunker:
		store.position = l.to_scene(l.ammo_bunker)


func _enter_tree() -> void:
	if not _live.has(self):
		_live.append(self)


func _exit_tree() -> void:
	_live.erase(self)


## M3.16 (Durchsicht S7): Einstellung „Bodenpersonal (eigene Maschine)“ sofort anwenden.
## Automatik: reservierte, unbearbeitete Jobs der Spieler-Maschinen gibt das Personal frei.
## Nur auf Funk: noch nicht begonnene, unbearbeitete Jobs werden wieder reserviert (laufende
## Arbeiten macht das Personal fertig). Selbstbedienung (auto_exclude) bleibt unberührt.
## Rückgabe: Anzahl geänderter Jobs.
static func set_player_auto(on: bool) -> int:
	var changed := player_auto != on
	player_auto = on
	if not changed:
		return 0
	var n := 0
	for d in _live.duplicate():
		if is_instance_valid(d):
			n += (d as GroundCrewDispatch).refresh_player_mode()
	return n


func refresh_player_mode() -> int:
	if board == null:
		board = JobBoard.current
	if board == null or not is_instance_valid(board):
		return 0
	var n := 0
	for a in _watched():
		if not is_player_aircraft(a) or auto_exclude.has(a):
			continue
		var ro := radio_only(a)
		for j: GroundJob in board.open_jobs(a):
			if j.for_worker != null:
				continue
			var free_job := j.worker == null or not is_instance_valid(j.worker)
			if not ro and j.reserved:
				j.reserved = false
				n += 1
			elif ro and not j.reserved and free_job and j.step_index == 0 and j.progress <= 0.0:
				j.reserved = true
				n += 1
	return n


func _physics_process(dt: float) -> void:
	tick(dt)


func tick(_dt: float) -> void:
	for v in [fuel_truck, ammo_cart]:
		if v != null and is_instance_valid(v) and v.is_inside_tree() and not _home.has(v):
			_home[v] = v.global_position
	if not Authority.is_server():
		return
	if board == null:
		board = JobBoard.current
	if board == null:
		return
	for a in _watched():
		_check(a)
	_check_refill()
	_radio_milestones()


## Paket 14: „Wagen nachfüllen“ – fast leerer Tankwagen wird am Lager wieder befüllt
## (RefuelJob mit dest_source = Tank des Wagens, Priorität REFILL_VEHICLE, Mengen-Erhalt).
const REFILL_BELOW := 0.35
func _check_refill() -> void:
	if fuel_truck == null or not is_instance_valid(fuel_truck) or depot == null:
		return
	var tank: FuelSource = fuel_truck.tank
	if tank.total() >= FuelTruck.TANK_CAPACITY * REFILL_BELOW:
		return
	for j in board.open_jobs():
		if j is RefuelJob and (j.dest_source == tank or j.source == tank):
			return
	var g: StringName = tank.grade() if tank.total() > 0.5 else FuelSystem.GRADE_AVIATION
	if depot.available(g) < 1.0:
		return
	var rj := RefuelJob.new()
	rj.target = fuel_truck
	rj.source = depot
	rj.dest_source = tank
	rj.grade = g
	rj.allow_fallback = false
	rj.target_fraction = 1.0
	rj.priority = GroundCrewBrain.Priority.REFILL_VEHICLE * 10
	board.add_job(rj)


func is_parked(a: Aircraft) -> bool:
	return a.seat_on_ground() and a.seat_speed() < 1.0 and not a.damage.is_destroyed \
		and (radius <= 0.0 or a.global_position.distance_to(center) <= radius)


func needs_service(a: Aircraft) -> bool:
	var f := a.damage.fuel
	if f.fraction() < fuel_target - TOP_UP_MARGIN:
		return true
	if a.weapons.ammo() < a.weapons.ammo_max():
		return true
	for z in DamageModel.Zone.COUNT:
		if a.damage.can_repair(z):
			return true
	return false


func priority_for(a: Aircraft) -> int:
	if is_player_aircraft(a):
		return GroundCrewBrain.Priority.PLAYER_AIRCRAFT * 10
	return GroundCrewBrain.Priority.AI_AIRCRAFT * 10


## Maschinen, die seit der letzten Abfertigung in der Luft waren (M3.2).
var _airborne := {}


func is_player_aircraft(a: Aircraft) -> bool:
	return player_aircraft.has(a) or a.pilot_seat.is_human_occupied()


func _check(a: Aircraft) -> void:
	if not a.seat_on_ground() and a.seat_speed() > 20.0:
		_airborne[a] = true      # M3.2: „gelandet“ nur nach echtem Flug melden
		auto_exclude.erase(a)    # M3.5: Handbetrieb gilt bis zum nächsten Start
	if not is_parked(a):
		if _known.has(a):
			_known.erase(a)
			if a.seat_speed() > 3.0:
				board.clear_finished(a)
		if a.seat_speed() > 3.0 or not a.seat_on_ground():
			for j in board.open_jobs(a):   # Paket 14: Maschine rollt/fliegt weg -> Abfertigung abbrechen
				board.cancel(j.id)
		return
	if not board.open_jobs(a).is_empty() or not needs_service(a):
		return
	if auto_exclude.has(a) or radio_only(a):
		# M3.5: Selbstbedienung – Jobs für den Spieler anlegen, die das KI-Personal nicht nimmt
		var own := board.plan_service(a, fuel_source(), ammo_store(), {"priority": priority_for(a),
				"fuel_target": fuel_target, "fuel_node": fuel_truck})
		for id in own:
			board.get_job(id).reserved = true
		_announce(a, own)
		return
	var ids := board.plan_service(a, fuel_source(), ammo_store(), {"priority": priority_for(a),
		"fuel_target": fuel_target, "fuel_node": fuel_truck})
	_announce(a, ids)


func _announce(a: Aircraft, ids: Array) -> void:
	if not ids.is_empty() and not _known.has(a):
		_known[a] = true
		var landed := _airborne.has(a)
		_airborne.erase(a)
		announced.emit(("%s gelandet" if landed else "%s wird abgefertigt") % _name_of(a), a)


## M3.15: Maschine a wird nur auf Funk-Anforderung abgefertigt (Spieler-Maschine ohne Automatik).
func radio_only(a: Aircraft) -> bool:
	return not (player_auto or auto_player or _auto_on.has(a)) and is_player_aircraft(a)


func fuel_source() -> FuelSource:
	return fuel_truck.tank if fuel_truck != null and is_instance_valid(fuel_truck) else depot


func ammo_store() -> AmmoStore:
	return ammo_cart.store if ammo_cart != null and is_instance_valid(ammo_cart) else store


## Paket 14: Ziel für „Tankwagen zu mir“/„Folgen“ (Spielerfigur).
var follow_target: Node3D = null


## Befehlsrad (GroundHud.issue_command -> dispatch.command): verteilt an das Personal des
## Platzes. Job-Befehle ohne Ziel gelten der Spieler-Maschine; „Voll abfertigen“ ohne Ziel
## schaltet zurück auf Automatik. Rückgabe: Anzahl Empfänger.
## M3.5: crew = einzelner Mechaniker (GroundCrewBrain) oder null = alle.
func command(cmd: int, target: Node, crew: Node = null) -> int:
	var C := GroundCrewBrain.Command
	var t: Node = target
	if cmd == C.TRUCK_TO_ME or cmd == C.FOLLOW:
		t = follow_target if follow_target != null and is_instance_valid(follow_target) else target
	elif t == null and cmd not in [C.FULL_SERVICE, C.PAUSE, C.TRUCK_HOME, C.CART_HOME] and not player_aircraft.is_empty():
		t = player_aircraft[0]
	if cmd == C.AUTO and t is Aircraft:
		set_self_service(t, false)
	var list: Array = crews
	if crew != null and crews.has(crew):
		list = [crew]
	elif cmd in GroundCrewBrain.JOB_COMMANDS and t is Aircraft:
		# M3.5 (Funk): automatisch an einen freien Mechaniker; „Kompletter Ablauf“ an alle freien
		var free := free_crews(t.global_position)
		list = free if cmd == C.FULL_SERVICE and free.size() > 1 else free.slice(0, 1)
	var n := GroundCrewBrain.issue(cmd, t, list)
	return n


## Personal nach Eignung: frei (kein Auftrag, kein Job, nicht in Pause/Folgen) zuerst, dann der Nächste.
## Ist keiner frei, nur der Nächste (er übernimmt den neuen Auftrag).
func free_crews(ref: Vector3) -> Array:
	var C := GroundCrewBrain.Command
	var list: Array = crews.filter(func(b): return is_instance_valid(b))
	var is_free := func(b) -> bool:
		return b.job_id == 0 and not b.ordered and b._leg_for != "cmd" and b.command_kind not in [C.PAUSE, C.FOLLOW]
	list.sort_custom(func(a, b):
		var fa: bool = is_free.call(a)
		var fb: bool = is_free.call(b)
		if fa != fb:
			return fa
		return a.position_now().distance_to(ref) < b.position_now().distance_to(ref))
	var out := list.filter(func(b): return is_free.call(b))
	return out if not out.is_empty() else list.slice(0, 1)


## Meldung des Personals (Funk), Signal crew_report.
func report(text: String, brain: Node, channel: StringName = &"crew") -> void:
	var who: String = brain.crew_name() if brain != null and brain.has_method("crew_name") else "Funk"
	reports.append("%s: %s" % [who, text])
	if reports.size() > 20:
		reports.pop_front()
	crew_report.emit(text, brain, channel)


# --- M3.5: Funkmeldungen in grober Sprache (keine Balken/Prozente) ------------------------

## Grobe Füllstands-Worte.
static func rough(f: float) -> String:
	if f <= 0.03:
		return "leer"
	if f < 0.2:
		return "fast leer"
	if f < 0.4:
		return "etwa ein Viertel"
	if f < 0.62:
		return "etwa halb"
	if f < 0.85:
		return "etwa drei Viertel"
	if f < 0.985:
		return "fast voll"
	return "voll"


static func _channel_of(j: GroundJob) -> StringName:
	if j is RefuelJob:
		return &"fuel"
	if j is RearmJob:
		return &"ammo"
	if j is RepairJob:
		return &"repair"
	return &"crew"


## Meldepunkte je Job, an dem KI-Personal arbeitet: Start, etwa halb, fertig, Problem.
var _milestones := {}
func _radio_milestones() -> void:
	if board == null:
		return
	for j: GroundJob in board.jobs.values():
		var a := j.aircraft()
		if a == null or not is_instance_valid(a) or a.nation_id != nation_id:
			continue
		var ai: bool = j.worker != null and is_instance_valid(j.worker) and board.is_ai_worker(j.worker)
		var m: Dictionary = _milestones.get(j.id, {})
		if ai:
			m.ai = true
		if not m.get("ai", false):
			continue
		var ch := _channel_of(j)
		var say := func(key: String, text: String):
			if not m.has(key):
				m[key] = true
				report(text, null, ch)
		if j.blocked_reason != &"" and j.is_open():
			say.call("block_%s" % j.blocked_reason, "Problem: %s." % GroundJob.block_text(j.blocked_reason))
		if j is RefuelJob and j.dest_source == null:
			var f: float = a.damage.fuel.fraction() / maxf(j.target_fraction, 0.01)
			if j.current_step() == &"pump" or j.step_index > j.steps.find(&"pump"):
				say.call("start", "Fange an zu tanken.")
			if f >= 0.5 and j.step_index >= j.steps.find(&"pump"):
				say.call("half", "Halb voll.")
			if j.is_done():
				say.call("done", "Tank voll, räume ab.")
		elif j is RearmJob:
			if j.step_index >= 1:
				say.call("start", "Lade %s Seite." % ("linke" if j.gun_index % 2 == 0 else "rechte"))
			if j.is_done():
				say.call("done", "%s Seite fertig." % ("Linke" if j.gun_index % 2 == 0 else "Rechte"))
		elif j is RepairJob:
			if j.progress > 0.0 or j.is_done():
				say.call("start", "Fange mit der Reparatur an, dauert ein paar Minuten.")
			if j.progress >= 0.5:
				say.call("half", "Halb fertig.")
			if j.is_done():
				say.call("done", "Reparatur fertig.")
		_milestones[j.id] = m


## „Status?“ eines Kanals für Maschine t: grobe Lage in Worten.
func status_text(cid: StringName, t: Node) -> String:
	var a := t as Aircraft
	if a == null or not is_instance_valid(a):
		return "Keine Maschine in Sicht."
	var open: Array = board.open_jobs(a) if board != null else []
	match cid:
		&"fuel":
			var busy := open.any(func(j): return j is RefuelJob and j.dest_source == null)
			var f := a.damage.fuel.fraction()
			return ("Tanke noch, %s." if busy else "Tank %s.") % rough(f)
		&"ammo":
			var r := float(a.weapons.ammo()) / maxf(float(a.weapons.ammo_max()), 1.0)
			var busy := open.any(func(j): return j is RearmJob)
			return ("Lade noch, Munition %s." if busy else "Munition %s.") % rough(r)
		&"repair":
			var rep := open.filter(func(j): return j is RepairJob)
			if rep.is_empty():
				var dmg := false
				for z in DamageModel.Zone.COUNT:
					dmg = dmg or a.damage.can_repair(z)
				return "Kleine Schäden, sollten wir machen." if dmg else "Maschine in Ordnung."
			return "Dauert noch ein paar Minuten." if rep.size() > 1 else "Bald fertig."
	if open.is_empty():
		return "Maschine fertig, nichts zu tun."
	return "Wir arbeiten noch: %d Aufgaben offen." % open.size()


## Stellplatz eines Wagens (Startposition).
func home_of(v: Node3D) -> Vector3:
	if not _home.has(v):
		_home[v] = v.global_position
	return _home[v]


func set_home(v: Node3D, p: Vector3) -> void:
	_home[v] = p


## Selbstbedienung (Automatik für a aus): Offene, unbearbeitete KI-Jobs werden für den Spieler
## reserviert; aus = Reservierung aufheben, Automatik übernimmt wieder.
func set_self_service(a: Node, on: bool) -> void:
	if a == null:
		return
	auto_exclude.erase(a)
	if on:
		auto_exclude.append(a)
		_auto_on.erase(a)
	else:
		_auto_on[a] = true
	if board == null:
		board = JobBoard.current
	if board == null:
		return
	for j in board.open_jobs(a):
		if on:
			# KI-Personal ohne Auftrag gibt die Jobs dieser Maschine ab (laufendes Pumpen läuft weiter)
			if j.worker != null and is_instance_valid(j.worker) and board.is_ai_worker(j.worker) \
					and j.for_worker == null:
				board.release(j.id, j.worker)
			if j.worker == null or not is_instance_valid(j.worker):
				j.reserved = j.for_worker == null
		else:
			j.reserved = false


func is_self_service(a: Node) -> bool:
	return auto_exclude.has(a)


## Befehl (Befehlsrad): Jobs für a nach Befehl anlegen. Rückgabe: neue Job-Ids.
func plan_for(a: Aircraft, cmd: int) -> Array:
	if board == null or a == null:
		return []
	var C := GroundCrewBrain.Command
	if cmd == C.QUICK_SERVICE:
		for j in board.open_jobs(a):
			j.reserved = false
		return Turnaround.quick_service(board, a, fuel_source(), ammo_store())
	var o := {"priority": GroundCrewBrain.Priority.PLAYER_AIRCRAFT * 10, "fuel_target": fuel_target,
		"fuel_node": fuel_truck, "fuel": cmd in [C.FULL_SERVICE, C.FUEL_ONLY],
		"ammo": cmd in [C.FULL_SERVICE, C.AMMO_ONLY], "repair": cmd in [C.FULL_SERVICE, C.REPAIR]}
	# M3.5: reservierte (Selbstbedienungs-)Jobs dieser Art gibt der Befehl an das Personal frei
	for j in board.open_jobs(a):
		if (j is RefuelJob and o.fuel) or (j is RearmJob and o.ammo) or (j is RepairJob and o.repair):
			j.reserved = false
	return board.plan_service(a, fuel_source(), ammo_store(), o)


## M3.15 (Tester-Feedback „frame propleme“): vorher je Aufruf watch_root.find_children über den
## ganzen Spielbaum (zu Fuß mit Tausenden Baum-Kollisionsknoten um die Kamera) – je Platz und je
## Mechaniker (Propellerzone) jeden Physik-Tick, gemessen ≈ 2–3 ms je Tick. Jetzt aus der Liste der
## angemeldeten Flugzeuge (GroundNav.movers, Aircraft meldet sich in _enter_tree an).
func _watched() -> Array:
	var out := []
	var src: Array = aircraft
	if src.is_empty() and watch_root != null:
		src = GroundNav.movers.filter(func(m): return m is Aircraft and is_instance_valid(m) \
			and m.is_inside_tree() and watch_root.is_ancestor_of(m))
	for a in src:
		if a is Aircraft and is_instance_valid(a) and a.nation_id == nation_id:
			out.append(a)
	return out


func _name_of(a: Aircraft) -> String:
	if a.pilot != null and a.pilot.get("display_name") != null:
		return str(a.pilot.get("display_name"))
	var n: String = Nations.NAMES[a.nation_id] if Nations.is_valid(a.nation_id) else "Maschine"
	return "%s %d" % [n, maxi(a.entity_id, 1)]
