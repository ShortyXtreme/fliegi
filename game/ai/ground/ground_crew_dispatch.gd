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

## M3.18 (Feedback G1/G2): Gesamtablauf je Maschine (Funk-/Befehlsrad-Auftrag), Maschine ->
## {cmd, label, brains: Array, aborted: bool}. Fertig erst, wenn alle beteiligten Mechaniker ihren
## Teil inklusive Aufräumen (Schlauch ab und eingerollt, Wagen am Stellplatz, Figur am Crew-Platz)
## abgeschlossen haben – dann genau eine Meldung „… erledigt – alles zurück am Stellplatz“.
var _groups := {}
## M3.18 (PO zu G3): Wagen, die KI-Personal für eine Abfertigung bewegt hat und die nach dem Ende
## (auch nach Abbruch: Abflug, Abschuss, Neue Maschine) wieder zum Stellplatz gehören.
var _needs_return := {}
## M3.18 (G3): Maschinen nach „Neue Maschine“, deren Abfertigung auf Funk wartet.
var _await_radio := {}
## M3.18 (G3, PO entscheidet noch): neue Maschine nach Respawn automatisch abfertigen (wie
## „Voll abfertigen“ per Funk). Default: aus – es gilt die Einstellung „Bodenpersonal“
## (Nur auf Funk: Meldung „Neue Maschine bereit – Bodenpersonal per Funk anfordern“).
const RESPAWN_AUTO_SERVICE_DEFAULT := false
static var respawn_auto_service := RESPAWN_AUTO_SERVICE_DEFAULT
const RESPAWN_TEXT := "Neue Maschine bereit – Bodenpersonal per Funk anfordern (Kanal 4)"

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
	# M4.13 (Dauerlauf): nicht mehr seitlich. Auf der Spurseite liegt seit M4.9 die Schleppspur der Hallen (11 m neben
	# den Plätzen) – ein Munitionswagen dort hielt jede vorbeigeschleppte Maschine auf; auf der anderen Seite stand er im
	# Rollweg der Nachbarmaschine (vom Platz schräg zur Rollbahn) – die KI-Maschine schob ihn beiseite. Jetzt auf der
	# Längsachse hinter dem Leitwerk: dort rollt und schleppt niemand, solange die Maschine auf dem Platz steht.
	var tail := 6.0
	var d = a.get("data")
	if d != null:
		tail = d.fuselage_box_center.z + d.fuselage_box_size.z * 0.5
	return Vector2(0.0, maxf(SPOT_CART_BACK, tail + CART_LEN * 0.5 + 2.5))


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
		if l.x != 0.0 and signf(l.x) != lane_side:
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
		if not is_player_aircraft(a) or auto_exclude.has(a) or service_active(a):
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
		if v != null and is_instance_valid(v) and not _home_yaw.has(v):
			_home_yaw[v] = v.heading
	if not Authority.is_server():
		return
	if board == null:
		board = JobBoard.current
	if board == null:
		return
	for a in _watched():
		_check(a)
	_check_refill()
	_watch_board()
	_radio_milestones()
	_check_groups()
	_check_returns()
	_check_truck_queue()


## Paket 14: „Wagen nachfüllen“ – fast leerer Tankwagen wird am Lager wieder befüllt
## (RefuelJob mit dest_source = Tank des Wagens, Priorität REFILL_VEHICLE, Mengen-Erhalt).
## M4.3 (K7): Meldung bei hängendem Auftrag (JobBoard.job_stalled) – einmal je Board anschließen.
var _watched_board: JobBoard = null


func _watch_board() -> void:
	if board == _watched_board or board == null:
		return
	_watched_board = board
	board.job_stalled.connect(_on_job_stalled)


func _on_job_stalled(j: GroundJob, _w: Node) -> void:
	var what := "Tanklager" if j is RefuelJob and j.dest_source != null else "Auftrag"
	report("%s hing fest – abgebrochen, versuche es neu." % what, null, _channel_of(j))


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
		# Paket 14: Maschine rollt/fliegt weg -> Abfertigung abbrechen. M3.18 (PO zu G3): auch
		# zerstört oder außerhalb des Platzes (Abschuss, Notausstieg) – sonst hängen die Aufträge
		# und niemand räumt auf.
		if a.seat_speed() > 3.0 or not a.seat_on_ground() or a.damage.is_destroyed \
				or (radius > 0.0 and a.global_position.distance_to(center) > radius):
			abort_service(a)
		return
	if not board.open_jobs(a).is_empty() or not needs_service(a):
		return
	if HangarService.in_hall(a) or HangarService.is_towing(a):
		return                   # M4.9: in der Halle/am Seil – Wagen und Personal kommen erst am Abstellplatz
	if auto_exclude.has(a) or radio_only(a):
		# M3.5: Selbstbedienung – Jobs für den Spieler anlegen, die das KI-Personal nicht nimmt.
		# M3.18 (G3): schon beim Anlegen als „wartet auf Funk“ markiert (reserved vor add_job,
		# Log: „Auftrag n neu: … (wartet auf Funk/Selbstbedienung)“).
		var own := board.plan_service(a, fuel_source(), ammo_store(), {"priority": priority_for(a),
				"fuel_target": fuel_target, "fuel_node": fuel_truck, "reserved": true})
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
	# M4.9: Schleppen (Halle ↔ Abstellplatz) über ServerRequests → HangarService
	if cmd == C.TOW_OUT or cmd == C.TOW_IN:
		if not (t is Aircraft):
			return 0
		var r := ServerRequests.tow(1, (t as Aircraft).entity_id, cmd == C.TOW_IN)
		return 1 if r == RoleService.Result.OK or r == ServerRequests.PENDING else 0
	if cmd in GroundCrewBrain.JOB_COMMANDS and t is Aircraft and (HangarService.in_hall(t) or HangarService.is_towing(t)):
		report("%s steht in der Halle – erst hinausschleppen (Kanal 4), dann kommen wir." % _name_of(t), null, &"crew")
		return 1
	# M4.1 (Feedback M4.0 H6): Tankwagen tankt gerade eine andere Maschine -> nicht wegreißen, sondern
	# Auftrag vormerken; der Tankwart meldet sich und kommt, sobald abgekoppelt und eingerollt.
	if cmd in TRUCK_QUEUE_COMMANDS and t != null:
		var busy := truck_busy_with(t)
		if busy != null:
			if not _truck_queue.any(func(q): return q.target == t):
				_truck_queue.append({cmd = cmd, target = t, crew = crew})
			var who := _name_of(busy) if busy is Aircraft else "einer anderen Maschine"
			report("Tanke gerade %s – komme danach." % who, null, &"fuel")
			return 1
	# M4.7 (L9): „Kompletter Ablauf“/„Schnellabfertigung“ bei belegtem Tankwagen: Munition, Reparatur
	# beginnen sofort (freies Personal), das Tanken folgt, sobald der Wagen frei ist – das wird gesagt.
	if cmd in [C.FULL_SERVICE, C.QUICK_SERVICE] and t is Aircraft:
		var busy2 := truck_busy_with(t)
		if busy2 != null and (t as Aircraft).damage.fuel.fraction() < fuel_target - TOP_UP_MARGIN:
			report("Tanke gerade %s – Tanken komme danach, der Rest fängt an." % (
				_name_of(busy2) if busy2 is Aircraft else "eine andere Maschine"), null, &"fuel")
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
	if n > 0 and cmd in GroundCrewBrain.JOB_COMMANDS and t is Aircraft:
		_await_radio.erase(t)
		var took := list.filter(func(b): return is_instance_valid(b) and b.ordered and b.command_target == t)
		for b in took:
			_join_group(t, b, cmd)
	elif n > 0 and cmd in [C.TRUCK_HOME, C.CART_HOME]:
		_needs_return.erase(fuel_truck if cmd == C.TRUCK_HOME else ammo_cart)
	return n


## M4.1 (H6): Befehle, die den Tankwagen zur Maschine holen (werden bei belegtem Wagen vorgemerkt).
const TRUCK_QUEUE_COMMANDS := [GroundCrewBrain.Command.FUEL_ONLY, GroundCrewBrain.Command.CALL_TRUCK,
	GroundCrewBrain.Command.TRUCK_TO_ME]
## Vorgemerkte Tankwagen-Befehle [{cmd, target, crew}] (Reihenfolge = Eingang).
var _truck_queue: Array = []
var _queue_stow_t := 0.0
const QUEUE_STOW_WAIT := 20.0


## Maschine (bzw. Knoten), an der der Tankwagen gerade arbeitet, wenn nicht t – sonst null.
## Belegt: Schlauch an einer anderen Maschine angekoppelt oder ein begonnener Tank-Job dieses Wagens
## an einer anderen Maschine (bringen/erden/ankoppeln/pumpen/abkoppeln) oder Schlauch noch draußen.
func truck_busy_with(t: Node) -> Node:
	var tr := fuel_truck
	if tr == null or not is_instance_valid(tr):
		return null
	var hose: FuelHose = tr.get("hose")
	if hose != null and hose.is_coupled() and hose.coupled_to != t:
		return hose.coupled_to
	# M4.7 (L9): belegt, bis der Halter des Schlauchs abgekoppelt UND eingerollt hat
	for b in crews:
		if is_instance_valid(b) and b.holds_hose() and b._hose_truck == tr:
			var ha: Node = b._hose_aircraft
			if ha != null and is_instance_valid(ha) and ha != t:
				return ha
	if board != null:
		for j in board.open_jobs():
			if j is RefuelJob and j.source_node == tr and j.dest_source == null:
				var a: Node = j.aircraft()
				if a != null and a != t and (j.step_index > 0 or j.progress > 0.0):
					return a
	return null


## Vorgemerkte Tankwagen-Befehle ausführen, sobald der Wagen frei ist (abgekoppelt, Job fertig).
func _check_truck_queue() -> void:
	while not _truck_queue.is_empty():
		var q: Dictionary = _truck_queue[0]
		if not is_instance_valid(q.target):
			_truck_queue.pop_front()
			continue
		if truck_busy_with(q.target) != null:
			return
		var hose: FuelHose = fuel_truck.get("hose") if fuel_truck != null else null
		if hose != null and not hose.stowed and _queue_stow_t < QUEUE_STOW_WAIT:
			_queue_stow_t += get_physics_process_delta_time() if is_inside_tree() else 1.0 / 60.0
			return        # Schlauch wird noch eingerollt (höchstens QUEUE_STOW_WAIT s warten)
		_queue_stow_t = 0.0
		_truck_queue.pop_front()
		report("Bin frei, komme jetzt.", null, &"fuel")
		# wer den Wagen gerade hat (Aufräumen nach dem Tanken), fährt gleich weiter – nicht erst zum
		# Stellplatz und ein anderer wieder heraus
		var crew = q.crew
		if crew == null:
			crew = _truck_holder()
		command(q.cmd, q.target, crew)


## Mechaniker, der den Tankwagen gerade fährt oder als Nächstes fahren will (Aufräumen), sonst null.
func _truck_holder():
	for b in crews:
		if not is_instance_valid(b):
			continue
		if b.in_vehicle() == fuel_truck:
			return b
		for leg in b._legs:
			if leg.get("drive") == fuel_truck:
				return b
	return null


## Vorgemerkter Tankwagen-Befehl für t?
func truck_queued(t: Node) -> bool:
	return _truck_queue.any(func(q): return q.target == t)


## Personal nach Eignung: frei (kein Auftrag, kein Job, nicht in Pause/Folgen) zuerst, dann der Nächste.
## Ist keiner frei, nur der Nächste (er übernimmt den neuen Auftrag).
func free_crews(ref: Vector3) -> Array:
	var C := GroundCrewBrain.Command
	var list: Array = crews.filter(func(b): return is_instance_valid(b))
	var is_free := func(b) -> bool:
		return b.job_id == 0 and not b.ordered and b._leg_for not in ["cmd", "hose"] and not b.holds_hose() \
			and b.command_kind not in [C.PAUSE, C.FOLLOW]
	list.sort_custom(func(a, b):
		var fa: bool = is_free.call(a)
		var fb: bool = is_free.call(b)
		if fa != fb:
			return fa
		return a.position_now().distance_to(ref) < b.position_now().distance_to(ref))
	var out := list.filter(func(b): return is_free.call(b))
	if out.is_empty():
		# M4.1 (H6): nie den Mechaniker abziehen, der gerade am angekoppelten Schlauch arbeitet –
		# sonst bleibt der Schlauch an der anderen Maschine hängen
		var spare := list.filter(func(b): return not _holds_coupled_hose(b))
		return spare.slice(0, 1) if not spare.is_empty() else list.slice(0, 1)
	return out


## Arbeitet br an einem Tank-Job, dessen Schlauch angekoppelt ist (ankoppeln … abkoppeln)?
func _holds_coupled_hose(br) -> bool:
	if br.holds_hose():
		return true                       # M4.7: vom Ankoppeln bis eingerollt
	if board == null or br.job_id == 0:
		return false
	var j := board.get_job(br.job_id)
	if not (j is RefuelJob) or j.dest_source != null:
		return false
	var tr = j.source_node
	var hose = tr.get("hose") if tr != null and is_instance_valid(tr) else null
	return hose is FuelHose and (hose as FuelHose).is_coupled()


## M4.7 (L9): vorgemerkter Befehl eines Mechanikers nach Abkoppeln und Einrollen ausführen (Tankwagen-
## Warteschlange und Gesamtablauf wie bei einem frischen Funkbefehl).
func run_deferred(br: GroundCrewBrain, cmd: int, t: Node, exclusive: bool) -> void:
	if cmd in TRUCK_QUEUE_COMMANDS and t != null and truck_busy_with(t) != null:
		command(cmd, t, br)
		return
	if not br.command(cmd, t, exclusive):
		return
	if cmd in GroundCrewBrain.JOB_COMMANDS and t is Aircraft and br.ordered and br.command_target == t:
		_await_radio.erase(t)
		_join_group(t, br, cmd)


# --- M3.18 (Feedback G1/G2/G3): Gesamtablauf, Abbruch, Aufräumen, Neue Maschine --------------

func _join_group(a: Aircraft, br: GroundCrewBrain, cmd: int) -> void:
	for other in _groups.keys():
		if other != a:
			(_groups[other].brains as Array).erase(br)
	if not _groups.has(a):
		_groups[a] = {cmd = cmd, label = GroundCrewBrain.COMMAND_LABELS[cmd], brains = [], aborted = false}
	var g: Dictionary = _groups[a]
	if not (g.brains as Array).has(br):
		g.brains.append(br)


## Mechaniker br verlässt seinen Gesamtablauf (neuer Befehl). Rückgabe: Maschine oder null.
func leave_group(br: GroundCrewBrain) -> Node:
	for a in _groups.keys():
		if (_groups[a].brains as Array).has(br):
			_groups[a].brains.erase(br)
			return a
	return null


## Gesamtablauf, an dem br beteiligt ist ({} = keiner).
func group_of(br: GroundCrewBrain) -> Dictionary:
	for a in _groups.keys():
		if (_groups[a].brains as Array).has(br):
			return _groups[a]
	return {}


## Läuft für a ein Gesamtablauf (Funk/Befehlsrad)?
func service_active(a: Node) -> bool:
	return _groups.has(a)


## Ist br in seinem Gesamtablauf noch beschäftigt (Auftrag oder Aufräum-Wege)?
static func _brain_busy(br: GroundCrewBrain, a: Node) -> bool:
	if not is_instance_valid(br):
		return false
	if br.ordered and br.command_target == a:
		return true
	return br._leg_for == "cmd"           # Aufräum-Wege laufen bzw. Schlussmeldung steht noch aus


## Wird vom Brain gerufen, sobald sein Auftrag samt Aufräumen fertig ist (ereignisgesteuert,
## damit die Schlussmeldung im selben Bild kommt). Auch im tick geprüft.
func crew_done(_br: GroundCrewBrain) -> void:
	_check_groups()


func _check_groups() -> void:
	for a in _groups.keys():
		var g: Dictionary = _groups[a]
		var valid := is_instance_valid(a)
		var brains: Array = (g.brains as Array).filter(func(b): return is_instance_valid(b))
		g.brains = brains
		if brains.any(func(b): return _brain_busy(b, a)):
			continue
		if valid and board != null and board.open_jobs(a).any(func(j): return not j.reserved and j.for_worker == null \
				and brain_of(j.worker) != null):
			continue                       # noch ein Teil in Arbeit (anderer Mechaniker)
		_groups.erase(a)
		if g.aborted:
			report("Abfertigung abgebrochen – alles zurück am Stellplatz", null, &"crew")
		else:
			report("%s erledigt – alles zurück am Stellplatz" % g.label, null, &"crew")


## Abfertigung von a abbrechen (Abflug, Abschuss, Neue Maschine): offene Jobs weg (Schlauch wird
## dabei abgekoppelt, Klappen zu), Mechaniker mit Auftrag räumen auf und gehen zurück.
func abort_service(a: Node) -> void:
	if board == null:
		return
	for j in board.open_jobs(a):
		board.cancel(j.id)
	if _groups.has(a):
		_groups[a].aborted = true
	for br in crews:
		if is_instance_valid(br) and br.command_target == a and br.ordered:
			br.abort_order()


## M3.18 (G3, PO-Klarstellung): neue Maschine (Respawn) – alte, nicht mehr gültige Aufträge
## löschen, Personal räumt auf und geht zurück. Danach gilt die Einstellung „Bodenpersonal“:
## Nur auf Funk -> Meldung, keine Aufträge, bis der Spieler per Funk anfordert; Automatik bzw.
## respawn_auto_service -> abfertigen. Rückgabe: Meldung an den Spieler ("" = keine).
func on_respawned(a: Node) -> String:
	if not (a is Aircraft) or (a as Aircraft).nation_id != nation_id:
		return ""
	abort_service(a)
	if board != null:
		board.clear_finished(a)
	_known.erase(a)
	_airborne.erase(a)
	auto_exclude.erase(a)
	if not is_player_aircraft(a):
		return ""
	if respawn_auto_service and radio_only(a):
		_pending_auto[a] = true            # sobald die Maschine steht: „Voll abfertigen“
		return ""
	if radio_only(a):
		_await_radio[a] = true
		report(RESPAWN_TEXT, null, &"crew")
		return RESPAWN_TEXT
	return ""


var _pending_auto := {}


## Wartet a nach „Neue Maschine“ auf eine Funk-Anforderung?
func awaiting_radio(a: Node) -> bool:
	return _await_radio.has(a)


## Wagen v steht auf Wunsch des Spielers (gerufen bzw. selbst gefahren): nicht wegräumen.
func unmark_return(v: Node) -> void:
	_needs_return.erase(v)


## KI-Personal hat Wagen v für eine Abfertigung bewegt (gehört danach zurück zum Stellplatz).
func mark_return(v: Node) -> void:
	if v != null and is_instance_valid(v):
		_needs_return[v] = true


## Braucht Wagen v nach dem Ende einer Abfertigung den Weg zurück (Aufräumen im Leerlauf)?
## Nicht, solange ein offener Job ihn nutzt, der Schlauch angekoppelt ist oder jemand fährt.
func wants_return(v: GroundVehicle) -> bool:
	if v == null or not is_instance_valid(v) or not _needs_return.has(v):
		return false
	if v.driver_seat.controller != null:
		return false
	var hose = v.get("hose")
	if hose is FuelHose and hose.is_coupled():
		return false
	if board != null:
		for j in board.open_jobs():
			if j is RefuelJob and (j.source_node == v or j.target == v):
				return false
			if j is RearmJob and v is AmmoCart and j.store == (v as AmmoCart).store:
				return false
	if _flat(v.global_position, home_of(v)) <= GroundCrewBrain.HOME_R:
		if hose is FuelHose and not hose.stowed:
			return true
		_needs_return.erase(v)
		return false
	return true


func _check_returns() -> void:
	for v in _needs_return.keys():
		if not is_instance_valid(v):
			_needs_return.erase(v)
		elif v.driver_seat.is_human_occupied():
			_needs_return.erase(v)         # der Spieler fährt selbst: sein Wagen
	for a in _pending_auto.keys():
		if not is_instance_valid(a):
			_pending_auto.erase(a)
		elif is_parked(a) and a.seat_speed() < 0.5:
			_pending_auto.erase(a)
			command(GroundCrewBrain.Command.FULL_SERVICE, a)


static func _flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()


## M4.7: Meldung über die Dispatch des Platzes bei pos (eigene Nation, im Umkreis), z. B. KI-Pilot am
## Abstellplatz („Motor springt nicht an“). Rückgabe: gesendet.
static func report_near(pos: Vector3, nation: int, text: String, channel: StringName = &"crew") -> bool:
	for d in _live:
		if not is_instance_valid(d) or d.nation_id != nation:
			continue
		if d.radius > 0.0 and _flat(pos, d.center) > d.radius:
			continue
		d.report(text, null, channel)
		return true
	return false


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
const WAIT_REMIND_S := 120.0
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
		var ch := _channel_of(j)
		# M4.3 (K7): fehlt der Vorrat, sagt das Personal es (statt stumm zu warten) – auch ohne Arbeiter,
		# danach alle WAIT_REMIND_S eine Erinnerung.
		if j.is_open() and GroundJob.WAIT_TEXT.has(j.blocked_reason) and board != null:
			var wk := "wait_%s" % j.blocked_reason
			if board.clock_s - float(m.get(wk, -INF)) >= WAIT_REMIND_S:
				m[wk] = board.clock_s
				report(GroundJob.wait_text(j.blocked_reason), null, ch)
			_milestones[j.id] = m
		if not m.get("ai", false):
			continue
		var say := func(key: String, text: String):
			if not m.has(key):
				m[key] = true
				report(text, null, ch)
		if j.blocked_reason != &"" and j.is_open() and not GroundJob.WAIT_TEXT.has(j.blocked_reason):
			say.call("block_%s" % j.blocked_reason, GroundJob.wait_text(j.blocked_reason))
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
	if v is GroundVehicle:
		_home_yaw[v] = (v as GroundVehicle).heading


## M4.13: Richtung des Wagens am Stellplatz (wie aufgestellt), NAN = unbekannt.
var _home_yaw := {}
func home_yaw_of(v: Node3D) -> float:
	return float(_home_yaw.get(v, NAN))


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
			# KI-Personal ohne Auftrag gibt die Jobs dieser Maschine ab (laufendes Pumpen läuft weiter).
			# M3.18 (Feedback G2): nur noch nicht begonnene Jobs und nicht die eines Mechanikers mit
			# Auftrag für diese Maschine – vorher verlor der Tank-Job mitten im Pumpen seinen
			# Bearbeiter, wurde „reserviert“ und niemand koppelte mehr ab.
			var started: bool = j.step_index > 0 or j.progress > 0.0
			if started or _ordered_worker(j, a):
				continue
			if j.worker != null and is_instance_valid(j.worker) and board.is_ai_worker(j.worker) \
					and j.for_worker == null:
				board.release(j.id, j.worker)
			if j.worker == null or not is_instance_valid(j.worker):
				j.reserved = j.for_worker == null
		else:
			j.reserved = false


## Arbeitet ein Mechaniker mit Auftrag für a (ordered, command_target == a) am Job j?
func _ordered_worker(j: GroundJob, a: Node) -> bool:
	var br := brain_of(j.worker)
	return br != null and br.ordered and br.command_target == a


## GroundCrewBrain hinter einem Job-Bearbeiter (Figur oder Brain), null = keiner/Spieler.
static func brain_of(worker: Node) -> GroundCrewBrain:
	if worker == null or not is_instance_valid(worker):
		return null
	if worker is GroundCrewBrain:
		return worker
	var seat = worker.get("crew_seat")
	if seat is Seat and seat.controller is GroundCrewBrain:
		return seat.controller
	return null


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
