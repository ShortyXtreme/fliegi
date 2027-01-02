class_name GroundCrewBrain
extends Controller
## M3 (Strang G / Paket 7a): KI-Bodenpersonal. Nimmt Jobs vom JobBoard nach Priorität
## (Alarm > Spieler-Maschine > KI-Maschine > Wagen nachfüllen, bei Gleichstand der kürzere Weg),
## geht zum Servicepunkt und ruft dieselbe Funktion wie der Spieler: JobBoard.request_step().
## Hält PROP_ZONE Abstand zum laufenden Propeller (bricht die Arbeit ab und geht raus).
##
## Zwei Darstellungen über dieselben Job-Schritte:
## - Voll: steuert die Figur (seat.vehicle, z. B. CrewCharacter) über den CrewIntent.
## - Sim-LOD (abstract_mode): ist kein Spieler im Umkreis LOD_RANGE, laufen die Wege als
##   getaktete Zeiten (Abstand / Gehtempo); die Figur springt ans Ziel, ihre Physik ruht.
## Mit Fahrzeugen (dispatch.fuel_truck / ammo_cart) steigt das Personal ein und fährt sie selbst
## (voll: PilotIntent über compute_intent, Sim-LOD: getaktete Fahrzeit); ohne Fahrzeug läuft der Weg
## „Tankwagen holen“ als Zeit. Befehlsrad: command(cmd, target) bzw. GroundCrewBrain.issue().

## M3.5: Befehle 0–7 wie M3, dazu Fahrzeuge rufen/wegschicken und „Automatik“.
enum Command { FULL_SERVICE, FUEL_ONLY, AMMO_ONLY, QUICK_SERVICE, TRUCK_TO_ME, FOLLOW, REPAIR, PAUSE,
	CALL_TRUCK, CALL_CART, TRUCK_HOME, CART_HOME, AUTO, CALL_MECH, MECH_HOME, ALL_HOME, STANDBY, STATUS, WEATHER,
	TOW_OUT, TOW_IN }
const COMMAND_LABELS := ["Voll abfertigen", "Tanken", "Aufmunitionieren", "Schnellabfertigung",
	"Tankwagen zu mir", "Folgen", "Reparieren", "Zurück / Pause",
	"Tankwagen rufen", "Munitionswagen rufen", "Tankwagen wegschicken", "Munitionswagen wegschicken", "Automatik",
	"Mechaniker rufen", "Mechaniker wegschicken", "Alle wegschicken", "Bereitschaft", "Status?", "Wetter?",
	"Hinausschleppen", "In die Halle schleppen"]
## M3.5 Funk: Kanal je Befehl (Antwortzeilen und Aktivitätspunkt im Funkgerät).
const CHANNEL_OF := {
	Command.FUEL_ONLY: &"fuel", Command.CALL_TRUCK: &"fuel", Command.TRUCK_HOME: &"fuel", Command.TRUCK_TO_ME: &"fuel",
	Command.AMMO_ONLY: &"ammo", Command.CALL_CART: &"ammo", Command.CART_HOME: &"ammo",
	Command.REPAIR: &"repair", Command.CALL_MECH: &"repair", Command.MECH_HOME: &"repair",
}
## Einzelbefehle an genau ein Personal (Wagen/Mechaniker rufen bzw. wegschicken).
const SINGLE_COMMANDS := [Command.TRUCK_TO_ME, Command.FOLLOW, Command.CALL_TRUCK, Command.CALL_CART,
	Command.TRUCK_HOME, Command.CART_HOME, Command.CALL_MECH, Command.MECH_HOME]
## M3.5: Ebenen des Befehlsrads.
const VEHICLE_COMMANDS := [Command.CALL_TRUCK, Command.CALL_CART, Command.TRUCK_HOME, Command.CART_HOME]
const CREW_COMMANDS := [Command.FUEL_ONLY, Command.AMMO_ONLY, Command.REPAIR, Command.FULL_SERVICE,
	Command.QUICK_SERVICE, Command.FOLLOW, Command.PAUSE, Command.AUTO]
const JOB_COMMANDS := [Command.FULL_SERVICE, Command.FUEL_ONLY, Command.AMMO_ONLY, Command.REPAIR,
	Command.QUICK_SERVICE]
## Wagen gilt ab diesem Abstand zum Stellplatz als „unterwegs“ (m).
const HOME_R := 6.0
enum Priority { REFILL_VEHICLE, AI_AIRCRAFT, PLAYER_AIRCRAFT, ALARM }
const PROP_ZONE := 5.0
const LOD_RANGE := 2000.0
const ARRIVE_R := 1.0
const PROP_THROTTLE := 0.05
const SPRINT_FROM := 25.0
## M3.17 (F11): In Eile (Abfertigung, Auftrag, Wagen/Mechaniker gerufen, Alarm) rennt das Personal
## schon ab HURRY_FROM m Restweg (vorher erst ab SPRINT_FROM, auf dem Platz also nie); auf den
## letzten Metern und mit Last wird gegangen. Zurück zum Stellplatz: gehen.
const HURRY_FROM := 3.5
var _hurry_cmd := false
const SPRINT_SPEED := CrewCharacter.SPRINT_SPEED
const TRUCK_STOP := 8.0         # „Tankwagen zu mir“: Halteabstand
const TRUCK_PARK := 7.0         # Tankwagen zum Tanken: Abstand zum Tankdeckel (Schlauch 12 m)
const CART_PARK := 6.0
## M4.13: Alterung wartender Aufträge bei der Wahl (Punkte je Sekunde, Sekunde Weg = 1 Punkt; höchstens JOB_AGE_MAX_S).
const JOB_AGE_W := 1.5
const JOB_AGE_MAX_S := 300.0
const CART_MAX := 15.0          # Munitionswagen weiter weg: erst hinfahren
const DRIVE_ARRIVE := 2.5
const VIA_ARRIVE := 5.0
## M3.1: Halteabstand Tankwagen–Tanklager-Mitte (Gebäude hat Kollision; FILL_RANGE 10 m).
const DEPOT_FILL_DIST := 8.5
## Festlaufen (Figur schiebt gegen Wand/Fahrzeug): seitlich ausweichen.
const STUCK_SPEED := 0.3
const STUCK_TIME := 0.4
const STUCK_ARRIVE := 2.6
const SIDESTEP_TIME := 1.2
var _stuck_t := 0.0
var _side_t := 0.0
var _side_sign := 1.0
var _last_pos := Vector3.ZERO
const FOLLOW_DIST := 3.0
## M3.1 Wegsuche: Wegpunkt erreicht, Prüftakt, Abstand zu anderem Personal.
const NAV_REACH := 0.7
const NAV_END_R := 0.45
const NAV_CHECK := 0.5
const CROWD_R := 1.0
const SAFE_R := 0.35
var _nav_path := PackedVector3Array()
var _nav_goal := Vector3.INF
var _nav_check := 0.0
## Wagen steht vor einem Hindernis (s, Diagnose).
var blocked_t := 0.0
## M3.15 (Tester-Feedback 16-09-36 „fahrzeug steck“): Befreien. Steht der Wagen UNSTICK_WAIT s
## vor einem Hindernis, setzt er UNSTICK_REVERSE s zurück (gegengelenkt, Nase Richtung Ziel), falls
## hinter ihm frei ist. Kommt er STUCK_TELEPORT s dem Ziel nicht näher, wird er an die nächste
## freie Stelle beim Ziel gesetzt (letzter Ausweg, Meldung „festgefahren“).
const UNSTICK_WAIT := 3.0
const UNSTICK_REVERSE := 2.5
const STUCK_TELEPORT := 30.0
var _rev_t := 0.0
var _replanned := false
var _prog_goal := Vector3.INF
var _prog_best := INF
var _prog_t := 0.0
## Anzahl Befreiungen (Diagnose/Tests): [zurückgesetzt, umgesetzt]
var unstick_count := [0, 0]
## M3.16 (Durchsicht S6): Umsetzen nur auf eine freie Stelle (auch ohne Figuren), nicht solange
## eine Figur oder ein rollendes Flugzeug den Weg versperrt (dann wartet der Wagen zu Recht) und
## nicht vor den Augen des Spielers (Kamera sieht Wagen oder Ziel und ist näher als UNSTICK_SEEN_M).
const UNSTICK_SEEN_M := 60.0
## Rollt ein Flugzeug schneller als das (m/s), gilt es als bewegliches Hindernis.
const ROLLING_MPS := 1.0
var _mover_block := false
## Tests: Kamera für die Sichtprüfung (sonst die aktive Kamera des Viewports).
var view_probe: Callable = Callable()

enum State { IDLE, TRAVEL, WORK, CLEAR }

## Alle aktiven Brains (Propellerzone frei? Sim-LOD).
static var all: Array = []
## Liefert die Positionen der Spieler (Sim-LOD). Standard: aktive Kamera.
static var player_probe: Callable = Callable()

var work_mul := 0.8
var job_id := 0
var abstract_mode := false
## -1 = automatisch (LOD_RANGE), 0 = immer voll, 1 = immer Sim-LOD.
var force_mode := -1
var board: JobBoard = null
var dispatch: GroundCrewDispatch = null
var state := State.IDLE
## Position im Sim-LOD (bzw. zuletzt bekannte Position der Figur).
var sim_pos := Vector3.ZERO
var work_time := 0.0
var travel_time := 0.0
## Befehlsfilter (Paket 7b), Standard: alles.
var command_kind := Command.FULL_SERVICE
var command_target: Node = null
## M3.5: ausdrücklicher Auftrag (Befehlsrad) – nach Erledigung aufräumen und zurück zum Stellplatz.
var ordered := false
## Befehl nach Abschluss der Befehls-Wege (_leg_for == "cmd") und Meldung dazu.
var _then_kind := Command.FULL_SERVICE
var _then_text := ""
## M3.5: Funkkanal der aktuellen Aufgabe (&"fuel", &"ammo", &"repair", &"crew").
var channel: StringName = &"crew"
## M3.18 (Feedback G1): Mechaniker mit Auftrag, für den gerade kein Teil frei ist (z. B. Munition
## schon voll, Kollege tankt) – meldet das einmal und hilft an der Maschine (Radkeile, beim
## Abkoppeln dabei, räumt danach mit auf) statt am Stellplatz stehen zu bleiben.
var helping := false
var _help_goal = null              # Vector3 oder null
var _help_done := Vector3.INF      # M4.13: hier am Helferplatz angekommen (nicht jedes Bild neu planen)
## M3.18 (PO zu G3): Leerlauf ohne Auftrag/Job (s); ab IDLE_TIDY_S räumt das Personal auf
## (Wagen einer beendeten oder abgebrochenen Abfertigung zurück, selbst zum Crew-Platz).
const IDLE_TIDY_S := 4.0
const IDLE_HOME_R := 12.0
var _idle_t := 0.0
## Meldung beim Abschluss schon gegeben (z. B. „Munition ist schon voll – nichts zu tun“).
var _finish_said := false
## M4.7 (Feedback M4.4/M4.6 L9–L11, Tankwart endgültig): Tank-Auftrag mit Tankwagen-Schlauch, den dieses
## Personal ab dem Ankoppeln hält – bis abgekoppelt UND eingerollt. Solange ist es belegt (nie „frei“ für
## Funkaufträge), bleibt an der Maschine (beim Pumpen höchstens andere Arbeit an derselben Maschine),
## und neue Befehle für anderes werden vorgemerkt (_after_hose) und erst danach ausgeführt.
## Vorher galt der Mechaniker beim Pumpen als frei (job_id 0) und wurde vom nächsten Funkauftrag
## abgezogen; sein Anspruch am Auftrag blieb stehen, niemand koppelte ab (siehe feedback_m4_6_analyse §4).
var hose_job := 0
var _hose_truck: Node = null
var _hose_aircraft: Node = null
var _after_hose: Array = []
## Wartet am Schritt Abkoppeln, weil der Propeller der Maschine dreht (Meldung einmal je Wartezeit).
var prop_wait := false
var _prop_said := false
var _hose_wait_said := false

var _intent := CrewIntent.new()
var _legs: Array = []          # [{pos: Vector3, wait: float, teleport: bool}]
var _leg_left := -1.0
var _leg_for := ""             # "<job>:<step>", für den die Wege berechnet sind
var _carrying := false
var _work_mul_set := false
var _board_fixed := false
var _char: Node3D = null
var _drive_goal = null          # Vector3 oder null
## M3.17 (F6/F9): Einlauf-Richtung zum Halteplatz (Vector3, waagerecht) oder null. Gesetzt: der
## Wagen folgt der Linie durch das Ziel (Vorhaltepunkt ALIGN_AHEAD m voraus) und steht danach
## parallel zur Maschine, statt schräg auf den Punkt zu zielen.
var _drive_align = null
const ALIGN_AHEAD := 6.0
const CREEP_SPEED := 1.2
var _drive_intent := PilotIntent.new()


func _enter_tree() -> void:
	_board_fixed = _board_fixed or board != null
	if not all.has(self):
		all.append(self)


func _exit_tree() -> void:
	all.erase(self)


func _physics_process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	think(dt)
	FrameProbe.add("Bodenpersonal", Time.get_ticks_usec() - t0)


func rules() -> GroundRules:
	return _board().rules if _board() != null else GroundRules.for_realism()


## Die Figur (CrewCharacter), auch während sie in einem Fahrzeug sitzt.
func body() -> Node3D:
	if _char != null and is_instance_valid(_char):
		return _char
	if seat != null and seat.role == Seat.Role.CREW and seat.vehicle != null:
		_char = seat.vehicle
		return _char
	return null


## Fahrzeug, das gerade gefahren wird (oder null).
func in_vehicle() -> GroundVehicle:
	if seat != null and seat.role == Seat.Role.DRIVER:
		return seat.vehicle as GroundVehicle
	return null


func position_now() -> Vector3:
	var v := in_vehicle()
	if v != null:
		return v.global_position
	var b := body()
	return b.global_position if b != null and is_instance_valid(b) and not abstract_mode else sim_pos


## Einträge für das Befehlsrad: [{id, label}].
## M3.5: page 0 = Fahrzeuge, 1 = Mechaniker.
static func wheel_entries(page := 1) -> Array:
	var out := []
	for i in (VEHICLE_COMMANDS if page == 0 else CREW_COMMANDS):
		out.append({id = i, label = COMMAND_LABELS[i]})
	return out


## Anzeigename (Figur „Mechaniker A“ …).
func crew_name() -> String:
	var b := body()
	if b != null and is_instance_valid(b):
		return String(b.name)
	return String(name)


## Funk-/Meldungszeile über die Dispatch (Signal crew_report).
func _report(text: String) -> void:
	if dispatch != null and dispatch.has_method("report"):
		dispatch.report(text, self, channel)


## M3.18: neuer Befehl – bisherigen Gesamtablauf verlassen, Helfer-/Leerlauf-Zustand zurücksetzen.
func _new_command() -> void:
	if dispatch != null and dispatch.has_method("leave_group"):
		dispatch.leave_group(self)
	helping = false
	_help_goal = null
	_idle_t = 0.0
	_finish_said = false


func _vehicle_for(cmd: int) -> GroundVehicle:
	if dispatch == null:
		return null
	var v: GroundVehicle = dispatch.fuel_truck if cmd in [Command.CALL_TRUCK, Command.TRUCK_HOME] else dispatch.ammo_cart
	return v if v != null and is_instance_valid(v) else null


static func vehicle_label(v: Node) -> String:
	return "Tankwagen" if v is FuelTruck else "Munitionswagen"


## Statuszeile für das Mannschafts-Panel: {text, progress (-1 = ohne)}.
func status() -> Dictionary:
	var b := _board()
	if command_kind == Command.PAUSE:
		return {text = "Pause", progress = -1.0}
	if command_kind == Command.FOLLOW:
		return {text = "folgt dir", progress = -1.0}
	if command_kind == Command.STANDBY and _leg_for != "cmd":
		return {text = "wartet an der Maschine", progress = -1.0}
	if _leg_for == "hose":
		return {text = "rollt Schlauch ein", progress = -1.0}
	if prop_wait:
		return {text = "wartet: Propeller läuft", progress = -1.0}
	if _leg_for == "cmd" and not _legs.is_empty():
		var leg: Dictionary = _legs[0]
		if leg.has("drive"):
			var dest: Vector3 = leg.pos
			for l in _legs:
				if l.get("drive") == leg.drive and not l.get("via", false):
					dest = l.pos
					break
			var back: bool = _then_text.contains("Stellplatz") or (dispatch != null and dispatch.has_method("home_of") \
				and _flat_dist(dest, dispatch.home_of(leg.drive)) < HOME_R)
			return {text = "fährt %s %s" % [vehicle_label(leg.drive), "zurück" if back else "her"], progress = -1.0}
		if leg.has("stow"):
			return {text = "rollt Schlauch ein", progress = -1.0}
		return {text = "kommt zur Maschine" if _then_kind == Command.STANDBY else "geht zum Stellplatz", progress = -1.0}
	var j := b.get_job(job_id) if b != null else null
	if j == null and b != null:
		for oj: GroundJob in b.open_jobs():
			if oj.worker == _worker_node():
				j = oj
				break
	if j == null:
		if ordered and helping:
			return {text = "hilft an der Maschine", progress = -1.0}
		return {text = "wartet" if ordered else "bereit", progress = -1.0}
	var a := j.aircraft()
	if j is RefuelJob:
		if j.dest_source != null:
			return {text = "füllt Tankwagen", progress = -1.0}
		var st := j.current_step()
		var f: float = a.damage.fuel.fraction() if a != null else 0.0
		if st == &"bring":
			return {text = "bringt Schlauch", progress = f}
		if st == &"detach":
			return {text = "koppelt ab", progress = f}
		return {text = "tankt", progress = f}
	if j is RearmJob:
		var am: float = float(a.weapons.ammo()) / maxf(float(a.weapons.ammo_max()), 1.0) if a != null else 0.0
		if j.current_step() == &"hatch_close":
			return {text = "schließt Klappe", progress = am}
		return {text = "munitioniert auf", progress = am}
	if j is LoadOrdnanceJob:
		return {text = "nimmt Bombe ab" if j.unload else ("setzt Zünder" if j.current_step() == &"fuse" else "lädt Bomben"),
			progress = -1.0}
	if j is RepairJob:
		var hl := 1.0
		if a != null:
			hl = a.damage.hp[j.zone] / maxf(a.damage.hp_max[j.zone], 1.0)
		return {text = "repariert", progress = hl}
	return {text = "arbeitet", progress = j.progress}


## Befehl an das Personal (Befehlsrad). Job-Befehle gehen an alle in crew (leer = alle),
## „Tankwagen zu mir“ und „Folgen“ an die nächste Figur. Rückgabe: Anzahl angenommen.
static func issue(cmd: int, target: Node, crew: Array = []) -> int:
	var list: Array = crew if not crew.is_empty() else all.duplicate()
	list = list.filter(func(b): return is_instance_valid(b))
	if list.is_empty():
		return 0
	if cmd in SINGLE_COMMANDS:
		var ref := Vector3.ZERO
		var first: GroundCrewBrain = list[0]
		var v: Node3D = first._vehicle_for(cmd) if cmd in VEHICLE_COMMANDS else null
		if cmd == Command.TRUCK_TO_ME and first.dispatch != null and first.dispatch.fuel_truck != null:
			ref = first.dispatch.fuel_truck.global_position
		elif v != null:
			ref = v.global_position
		elif target is Node3D:
			ref = target.global_position
		# M3.5: Fahrzeug-Befehle bevorzugt an freies Personal (kein Auftrag, kein Job), dann der Nächste;
		# „Mechaniker wegschicken“ an den, der an der Maschine wartet.
		if cmd == Command.MECH_HOME:
			list.sort_custom(func(a, b):
				if (a.command_kind == Command.STANDBY) != (b.command_kind == Command.STANDBY):
					return a.command_kind == Command.STANDBY
				return a.position_now().distance_to(ref) < b.position_now().distance_to(ref))
			return 1 if list[0].command(cmd, target) else 0
		list.sort_custom(func(a, b):
			var fa: bool = a.job_id == 0 and not a.ordered and a._leg_for != "cmd" and not a.holds_hose()
			var fb: bool = b.job_id == 0 and not b.ordered and b._leg_for != "cmd" and not b.holds_hose()
			if fa != fb:
				return fa
			return a.position_now().distance_to(ref) < b.position_now().distance_to(ref))
		return 1 if list[0].command(cmd, target) else 0
	var n := 0
	for b in list:
		if b.command(cmd, target, list.size() == 1):
			n += 1
	return n


## Befehl aus dem Befehlsrad (nur Server). target = Zielmaschine (Job-Befehle), Ziel für
## „Tankwagen zu mir“/„Folgen“ (Node3D). FULL_SERVICE mit null = zurück zur Automatik.
func command(cmd: int, target: Node, exclusive := false) -> bool:
	if not Authority.is_server() or cmd < 0 or cmd >= COMMAND_LABELS.size():
		return false
	var b := _board()
	if b == null:
		return false
	if cmd in [Command.TRUCK_TO_ME, Command.FOLLOW] and not (target is Node3D):
		return false
	if cmd == Command.TRUCK_TO_ME and (dispatch == null or dispatch.fuel_truck == null):
		return false
	if _defer_for_hose(cmd, target, exclusive):
		return true
	channel = CHANNEL_OF.get(cmd, &"crew")
	if cmd in VEHICLE_COMMANDS:
		return _vehicle_command(cmd, target)
	if cmd in [Command.CALL_MECH, Command.MECH_HOME, Command.ALL_HOME]:
		return _walk_command(cmd, target)
	_new_command()
	_release_mine()
	_drop_focus()
	command_kind = cmd
	command_target = target
	ordered = false
	_then_kind = Command.FULL_SERVICE
	_then_text = ""
	match cmd:
		Command.AUTO:
			command_kind = Command.FULL_SERVICE
			command_target = null
			if target is Aircraft and dispatch != null and dispatch.has_method("set_self_service"):
				dispatch.set_self_service(target, false)
			_report("Automatik – arbeitet selbstständig")
		Command.PAUSE:
			_report("Pause, gehe zum Stellplatz")
		Command.FOLLOW:
			_report("folgt dir")
		Command.FULL_SERVICE, Command.FUEL_ONLY, Command.AMMO_ONLY, Command.REPAIR, Command.QUICK_SERVICE:
			if target is Aircraft and dispatch != null:
				# M3.5: Auftrag = Handbetrieb für diese Maschine (Automatik aus, bis „Automatik“)
				if dispatch.has_method("set_self_service"):
					dispatch.set_self_service(target, true)
				dispatch.plan_for(target, cmd)
				ordered = true
				if exclusive:
					# Auftrag nur für diesen Mechaniker: anderes KI-Personal gibt diese Jobs ab
					var bd := _board()
					for j: GroundJob in bd.open_jobs(target):
						if not _job_allowed(j):
							continue
						if j.worker != null and is_instance_valid(j.worker) and j.worker != _worker_node() \
								and bd.is_ai_worker(j.worker):
							bd.release(j.id, j.worker)
						if j.worker == null or not is_instance_valid(j.worker):
							j.for_worker = self
				_report("verstanden – %s" % COMMAND_LABELS[cmd])
				_nothing_to_do(target as Aircraft, cmd)
			elif cmd == Command.FULL_SERVICE:
				_report("Automatik – arbeitet selbstständig")
		Command.TRUCK_TO_ME:
			var t := dispatch.fuel_truck
			var goal: Vector3 = target.global_position
			var away := t.global_position - goal
			away.y = 0.0
			if away.length_squared() < 0.01:
				away = Vector3.RIGHT
			_legs = _route_drives([{drive = t, pos = goal + away.normalized() * TRUCK_STOP}])
			_leg_for = "cmd"
			_hurry_cmd = true
	return true


## M4.7 (L9): Hält dieses Personal einen Schlauch an einer Maschine, gilt ein Befehl für etwas anderes
## erst nach Abkoppeln und Einrollen (vorgemerkt, Funk „komme danach“). Gleiche Maschine, „Automatik“,
## „Tankwagen wegschicken“ (koppelt selbst ab) und Abfragen gehen sofort. Rückgabe: vorgemerkt.
func holds_hose() -> bool:
	return hose_job != 0


## Maschine, an der dieses Personal den Schlauch hält (null = keine).
func hose_aircraft() -> Node:
	return _hose_aircraft if hose_job != 0 and is_instance_valid(_hose_aircraft) else null


func _defer_for_hose(cmd: int, target: Node, exclusive: bool) -> bool:
	if hose_job == 0 or cmd in [Command.AUTO, Command.TRUCK_HOME, Command.STATUS, Command.WEATHER]:
		return false
	var ha := hose_aircraft()
	if ha == null:
		return false
	if cmd in JOB_COMMANDS and target == ha:
		return false
	_after_hose = [cmd, target, exclusive]
	channel = &"fuel"
	_report("koppele erst bei %s ab und rolle ein, dann %s" % [_name_of(ha),
		"komme ich" if cmd in JOB_COMMANDS or cmd in [Command.CALL_MECH, Command.CALL_TRUCK, Command.CALL_CART] else "mache ich das"])
	return true


static func _name_of(a: Node) -> String:
	return GroundHudData.aircraft_name(a) if a != null and is_instance_valid(a) else "der Maschine"


## M3.5: Fahrzeug rufen (zur Maschine target; danach bedient der Spieler selbst) bzw. zurück zum
## Stellplatz schicken (vorher Schlauch einrollen). Rückgabe: angenommen.
func _vehicle_command(cmd: int, target: Node) -> bool:
	var v := _vehicle_for(cmd)
	if v == null:
		return false
	var legs := []
	var call := cmd in [Command.CALL_TRUCK, Command.CALL_CART]
	var hose = v.get("hose")
	if call:
		var a := target as Aircraft
		if a == null:
			return false
		var cart := cmd == Command.CALL_CART
		var pt := a.service_point(ServiceMarkers.SVC_GUN_HATCH_L if cart else ServiceMarkers.SVC_FUEL_CAP)
		legs.append(_spot_leg(v, a, pt, cart))
		if dispatch.has_method("set_self_service"):
			dispatch.set_self_service(a, true)
		if dispatch.has_method("unmark_return"):
			dispatch.unmark_return(v)          # M3.18: gerufen = bleibt für den Spieler stehen
		_then_text = "%s steht bereit" % vehicle_label(v)
	else:
		var detach := false
		if hose is FuelHose and hose.is_coupled():
			# M3.18 (Feedback G2): statt abzulehnen erst zum Tankstutzen, abkoppeln (laufendes
			# Tanken endet), Schlauch einrollen, dann zurückfahren
			legs = _detach_legs(v)
			detach = true
		else:
			legs = tidy_legs([v], true)
		if legs.is_empty():
			_report("%s steht schon am Stellplatz" % vehicle_label(v))
			return true
		_then_text = "%s am Stellplatz" % vehicle_label(v)
		if detach:
			_new_command()
			_release_mine()
			_drop_focus()
			_clear_hose()                      # M4.7: die Wege koppeln selbst ab und rollen ein
			ordered = false
			command_kind = Command.FULL_SERVICE
			command_target = null
			_then_kind = Command.FULL_SERVICE
			_legs = _route_drives(legs)
			_leg_for = "cmd"
			_hurry_cmd = false
			_leg_left = -1.0
			_report("verstanden – koppele den Schlauch ab, dann fährt der Tankwagen zurück")
			return true
	_new_command()
	_release_mine()
	_drop_focus()
	ordered = false
	command_kind = Command.FULL_SERVICE
	command_target = null
	_then_kind = Command.FULL_SERVICE
	_legs = _route_drives(legs)
	_leg_for = "cmd"
	_hurry_cmd = call
	_leg_left = -1.0
	_report("verstanden – %s %s" % [vehicle_label(v), "kommt" if call else "fährt zurück"])
	return true


## M3.18 (G2): Wege „Schlauch abkoppeln, einrollen, Tankwagen zum Stellplatz, zu Fuß zurück“
## für den angekoppelten Tankwagen v.
func _detach_legs(v: GroundVehicle) -> Array:
	var hose = v.get("hose")
	var a: Aircraft = hose.coupled_to as Aircraft if hose is FuelHose else null
	var legs := []
	var r := rules()
	if a != null and is_instance_valid(a):
		var cap := a.service_point(ServiceMarkers.SVC_FUEL_CAP)
		legs.append({pos = cap, wait = 0.0, teleport = false})
		legs.append({pos = cap, wait = maxf(r.hose_detach_s, 0.5), teleport = false, detach = v})
	else:
		legs.append({pos = v.global_position, wait = 0.5, teleport = false, detach = v})
	if hose is FuelHose:
		legs.append({pos = hose.reel_position(), wait = 0.0, teleport = false, stow = v})
	var home: Vector3 = dispatch.home_of(v) if dispatch != null and dispatch.has_method("home_of") else v.global_position
	if _flat_dist(v.global_position, home) > HOME_R:
		legs.append({drive = v, pos = home})
	if dispatch != null:
		legs.append({pos = dispatch.crew_spawn, wait = 0.0, teleport = false})
	return legs


## Schlauch von v abkoppeln: laufender Tank-Job mit diesem Wagen endet (Abbruch gibt den Rest
## zurück, Deckel zu), sonst nur abkoppeln.
func _detach_now(v: Node) -> void:
	if v == null or not is_instance_valid(v):
		return
	var hose = v.get("hose")
	var b := _board()
	if b != null:
		for j: GroundJob in b.open_jobs():
			if j is RefuelJob and j.source_node == v:
				b.cancel(j.id)
	if hose is FuelHose and hose.is_coupled():
		hose.uncouple()


## Aufräumen: Schlauch einrollen (Tankwagen), Wagen zum Stellplatz fahren, zu Fuß zum Crew-Platz.
## Wagen, die noch gebraucht werden (Schlauch gekoppelt, fremder Fahrer), bleiben stehen.
func tidy_legs(vehicles: Array, walk_home: bool) -> Array:
	var legs := []
	for v in vehicles:
		if v == null or not is_instance_valid(v):
			continue
		var hose = v.get("hose")
		if hose is FuelHose and hose.is_coupled():
			continue
		if v.driver_seat.controller != null and v.driver_seat.controller != self:
			continue
		if _tidy_claimed(v):
			continue                       # M3.17: räumt schon ein anderer Mechaniker weg
		if hose is FuelHose and not hose.stowed:
			legs.append({pos = hose.reel_position(), wait = 0.0, teleport = false, stow = v})
		var home: Vector3 = dispatch.home_of(v) if dispatch != null and dispatch.has_method("home_of") else v.global_position
		if _flat_dist(v.global_position, home) > HOME_R:
			legs.append({drive = v, pos = home})
	if walk_home and dispatch != null and (not legs.is_empty() or _flat_dist(position_now(), dispatch.crew_spawn) > 3.0):
		legs.append({pos = dispatch.crew_spawn, wait = 0.0, teleport = false})
	return legs


## M3.17: Hat anderes Personal schon eine Fahrt mit v vor (Aufräumen)? Ist v dort erst ein
## späterer Wagen (nicht der, zu dem es gerade geht bzw. den es fährt), übernimmt dieses Personal
## ihn (dort gestrichen) – so räumen zwei Mechaniker zwei Wagen gleichzeitig weg, statt dass
## einer beide nacheinander fährt und der andere wartet.
func _tidy_claimed(v: GroundVehicle) -> bool:
	for br in all:
		if br == self or not is_instance_valid(br) or br._leg_for != "cmd" or br.dispatch != dispatch:
			continue
		var first = null
		var has := false
		for l in br._legs:
			var lv = l.get("drive", l.get("stow"))
			if lv != null and first == null:
				first = lv
			if lv == v:
				has = true
		if not has:
			continue
		if first == v or br.in_vehicle() == v:
			return true
		br._legs = br._legs.filter(func(l): return l.get("drive", l.get("stow")) != v)
	return false


## Auftrag erledigt: aufräumen und zurück (Wagen, die zu dem Auftrag gehören).
## M3.18 (G1/G2): Im Gesamtablauf (dispatch.group_of) meldet erst die Dispatch „… erledigt“, wenn
## alle Beteiligten samt Aufräumen fertig sind; hier nur „mein Teil fertig, räume auf“.
## aborted: Abbruch (Abflug, Abschuss, Neue Maschine) – trotzdem aufräumen.
func _finish_order(aborted := false) -> void:
	var vs := []
	if dispatch != null:
		if command_kind in [Command.FULL_SERVICE, Command.FUEL_ONLY, Command.QUICK_SERVICE] or aborted:
			vs.append(dispatch.fuel_truck)
		if command_kind in [Command.FULL_SERVICE, Command.AMMO_ONLY, Command.QUICK_SERVICE, Command.REPAIR] or aborted:
			vs.append(dispatch.ammo_cart)
	var what: String = COMMAND_LABELS[command_kind]
	var grp: Dictionary = dispatch.group_of(self) if dispatch != null and dispatch.has_method("group_of") else {}
	var in_group := not grp.is_empty()
	var many := in_group and (grp.brains as Array).size() > 1
	ordered = false
	helping = false
	_help_goal = null
	_drop_focus()
	_legs = _route_drives(tidy_legs(vs, true))
	_then_kind = Command.FULL_SERVICE
	command_kind = Command.FULL_SERVICE
	command_target = null
	_then_text = "" if in_group else "zurück am Stellplatz"   # im Ablauf meldet die Dispatch den Schluss
	var said := _finish_said
	_finish_said = false
	if _legs.is_empty():
		if not said and not in_group:
			_report("%s erledigt" % what)
		channel = &"crew"
		_then_text = ""
		_crew_done()
		return
	_leg_for = "cmd"
	_hurry_cmd = false
	_leg_left = -1.0
	if said:
		pass
	elif aborted:
		_report("Abbruch – räume auf und gehe zurück")
	elif many:
		_report("Mein Teil ist fertig, räume auf")
	elif in_group:
		_report("%s fertig, räume auf und fahre zurück" % what)
	else:
		_report("%s erledigt, räume auf und fahre zurück" % what)


## M3.18: Dispatch bricht die Abfertigung der Zielmaschine ab -> aufräumen und zurück.
func abort_order() -> void:
	if ordered:
		_finish_order(true)


func _crew_done() -> void:
	if dispatch != null and dispatch.has_method("crew_done"):
		dispatch.crew_done(self)


## M3.18 (G1): Auftrag ohne eigene Arbeit (z. B. „Aufmunitionieren“, Munition schon voll).
## Arbeitet jemand anders an der Maschine, hilft der Mechaniker dort (Befehl wird „Voll
## abfertigen“ für diese Maschine), sonst meldet er „nichts zu tun“ und räumt auf.
func _nothing_to_do(a: Aircraft, cmd: int) -> void:
	var b := _board()
	if a == null or b == null:
		return
	if b.open_jobs(a).any(func(j): return _job_allowed(j) and not j.reserved):
		return
	var full: String = {Command.FUEL_ONLY: "Tank ist schon voll", Command.AMMO_ONLY: "Munition ist schon voll",
		Command.REPAIR: "Keine Schäden zu reparieren"}.get(cmd, "Maschine ist schon versorgt")
	var others := b.open_jobs(a).filter(func(j): return not j.reserved)
	if not others.is_empty():
		command_kind = Command.FULL_SERVICE
		helping = true
		_report("%s – helfe %s" % [full, _help_part(others)])
		_help_goal = _help_spot(a)
		return
	_report("%s – nichts zu tun" % full)
	_finish_said = true


static func _help_part(jobs: Array) -> String:
	if jobs.any(func(j): return j is RefuelJob):
		return "beim Tanken"
	if jobs.any(func(j): return j is RearmJob):
		return "beim Aufmunitionieren"
	if jobs.any(func(j): return j is RepairJob):
		return "bei der Reparatur"
	return "mit"


## Helferplatz: am Hauptfahrwerk auf der Seite des Tankstutzens (Radkeile, beim Abkoppeln dabei),
## außerhalb der Propellerzone.
func _help_spot(a: Aircraft) -> Vector3:
	var cap := ServiceMarkers.aircraft_point(a, ServiceMarkers.SVC_FUEL_CAP)
	var sx := signf(cap.x) if absf(cap.x) > 0.1 else 1.0
	var p := a.global_transform * Vector3(sx * 1.8, 0.0, 1.4)
	p.y = WorldGround.height_at(p.x, p.z)
	return p


## Gesamtablauf: kein freier Teil, aber Kollegen arbeiten noch -> einmal melden, an die Maschine.
func _start_helping(a: Aircraft) -> void:
	helping = true
	var b := _board()
	var others: Array = b.open_jobs(a).filter(func(j): return not j.reserved) if b != null else []
	var why := "Alles verteilt"
	if a.weapons.ammo() >= a.weapons.ammo_max() and not others.any(func(j): return j is RearmJob):
		why = "Munition ist voll"
	elif a.damage.fuel.fraction() >= 0.985 and not others.any(func(j): return j is RefuelJob):
		why = "Tank ist voll"
	channel = &"crew"
	_report("%s – helfe %s" % [why, _help_part(others)])
	_help_goal = _help_spot(a)


## Hält dieses Personal einen offenen Job (z. B. Pumpe läuft, Anspruch bleibt)?
func _holds_job() -> bool:
	var b := _board()
	if b == null:
		return false
	var me := _worker_node()
	for j: GroundJob in b.open_jobs():
		if j.worker == me:
			return true
	return false


## M3.18 (PO zu G3): Leerlauf-Aufräumen. Wagen, die nach einer beendeten oder abgebrochenen
## Abfertigung noch draußen stehen, fährt freies Personal zurück; danach zu Fuß zum Crew-Platz.
func _idle_tidy(dt: float) -> bool:
	if dispatch == null or ordered or command_kind != Command.FULL_SERVICE or _holds_job():
		_idle_t = 0.0
		return false
	_idle_t += dt
	if _idle_t < IDLE_TIDY_S:
		return false
	_idle_t = 0.0
	var vs := []
	if dispatch.has_method("wants_return"):
		for v in [dispatch.fuel_truck, dispatch.ammo_cart]:
			if dispatch.wants_return(v):
				vs.append(v)
	var legs := tidy_legs(vs, true) if not vs.is_empty() else []
	var silent := legs.is_empty() or not legs.any(func(l): return l.has("drive") or l.has("stow"))
	if legs.is_empty() and _flat_dist(position_now(), dispatch.crew_spawn) > IDLE_HOME_R:
		legs = [{pos = dispatch.crew_spawn, wait = 0.0, teleport = false}]
	if legs.is_empty():
		return false
	_drop_focus()
	_legs = _route_drives(legs)
	_leg_for = "cmd"
	_hurry_cmd = false
	_leg_left = -1.0
	_then_kind = Command.FULL_SERVICE
	_then_text = ""
	if not silent:
		channel = &"crew"
		_report("räume auf, fahre %s zurück" % " und ".join(vs.map(func(v): return vehicle_label(v))))
	return true


## Hat der Auftrag noch offene Arbeit (Jobs an der Zielmaschine, die dieser Befehl erlaubt)?
func _order_open() -> bool:
	var b := _board()
	if b == null or command_target == null or not is_instance_valid(command_target):
		return false
	for j: GroundJob in b.open_jobs(command_target):
		if _job_allowed(j) and not j.reserved:
			return true
	return false


## M3.5: Mechaniker rufen (geht zur Maschine und wartet dort), wegschicken (zurück zum Stellplatz,
## danach Automatik) bzw. alle wegschicken (Wagen zurück, alle zum Stellplatz, Automatik für die
## Maschine aus).
func _walk_command(cmd: int, target: Node) -> bool:
	if dispatch == null:
		return false
	var legs := []
	_then_kind = Command.FULL_SERVICE
	match cmd:
		Command.CALL_MECH:
			var a := target as Aircraft
			if a == null:
				return false
			var p := a.global_transform * Vector3(1.6, 0.0, 1.2)
			p.y = WorldGround.height_at(p.x, p.z)
			legs.append({pos = p, wait = 0.0, teleport = false})
			_then_kind = Command.STANDBY
			_then_text = "an der Maschine, warte auf Auftrag"
			if dispatch.has_method("set_self_service"):
				dispatch.set_self_service(a, true)
		Command.MECH_HOME:
			legs.append({pos = dispatch.crew_spawn, wait = 0.0, teleport = false})
			_then_text = "zurück am Stellplatz"
		Command.ALL_HOME:
			legs = tidy_legs([dispatch.fuel_truck, dispatch.ammo_cart], true)
			_then_text = "alles zurück am Stellplatz"
			if target is Aircraft and dispatch.has_method("set_self_service"):
				dispatch.set_self_service(target, true)
	_new_command()
	_release_mine()
	_drop_focus()
	ordered = false
	command_kind = Command.FULL_SERVICE
	command_target = null
	_legs = _route_drives(legs)
	_leg_for = "cmd"
	_hurry_cmd = cmd == Command.CALL_MECH
	_leg_left = -1.0
	_report({Command.CALL_MECH: "verstanden, komme", Command.MECH_HOME: "verstanden, gehe zurück",
		Command.ALL_HOME: "verstanden, räume auf und gehe zurück"}[cmd])
	return true


## Kanal, auf dem dieses Personal gerade arbeitet (&"" = frei), für den Aktivitätspunkt.
func active_channel() -> StringName:
	if _leg_for == "cmd" and not _legs.is_empty():
		return channel
	var b := _board()
	var j := b.get_job(job_id) if b != null else null
	if j == null:
		return channel if ordered or command_kind == Command.STANDBY else &""
	if j is RefuelJob:
		return &"fuel" if j.dest_source == null else &""
	if j is RearmJob or j is LoadOrdnanceJob:
		return &"ammo"
	if j is RepairJob:
		return &"repair"
	return channel


func compute_intent(_dt: float) -> PilotIntent:
	var i := _drive_intent
	i.throttle = 0.0
	i.brakes = 0.0
	i.yaw = 0.0
	var v := in_vehicle()
	if v != null and _vnav_active():
		_vnav_intent(v, i, _dt if _dt > 0.0 else get_physics_process_delta_time())
		return i
	if v == null or _drive_goal == null:
		if v != null and v.seat_speed() > 0.1:
			i.brakes = 1.0
		return i
	var to: Vector3 = _drive_goal - v.global_position
	to.y = 0.0
	var d := to.length()
	var fwd := v.forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var aim := to
	if _drive_align is Vector3 and d > DRIVE_ARRIVE:
		# Linie durch das Ziel: Punkt auf der Linie ALIGN_AHEAD m vor dem Lotfußpunkt, nicht über das Ziel
		var ad: Vector3 = _drive_align
		var along := -to.dot(ad)                       # Lage des Wagens längs der Linie (Ziel = 0)
		var t_aim := minf(along + ALIGN_AHEAD, 0.0)
		aim = (_drive_goal + ad * t_aim) - v.global_position
		aim.y = 0.0
	var ang := atan2(aim.dot(right), aim.dot(fwd))
	i.yaw = clampf(ang * 2.0, -1.0, 1.0)
	if _unstick(v, d, ang, i, _dt):
		return i
	var want := clampf(d * 0.5, 0.0, GroundVehicle.MAX_SPEED * 0.8)
	if absf(ang) > 1.0:
		want = minf(want, 3.0)
	# Prüfung Boden: vor Kurven so langsam, dass der Kreis zum Ziel (Radius d / (2 sin |ang|))
	# mit der Querbeschleunigungs-Grenze des Wagens fahrbar ist (sonst kreist er ums Ziel).
	var sa := sin(absf(ang))
	if sa > 0.05:
		var r_need := d / (2.0 * sa)
		want = minf(want, maxf(sqrt(GroundVehicle.MAX_LAT_ACCEL * 0.8 * r_need), 2.0))
	if d < DRIVE_ARRIVE:
		want = 0.0
	# M3.1: vor Hindernissen (Flugzeug, Wagen, Gebäude, Figur) im Fahrweg bremsen
	if want > 0.0 and _drive_blocked(v, d):
		# M3.17 (F9): liegt der Streifen in Lenkrichtung (zum Zwischenpunkt) frei, langsam
		# herauslenken statt stehen zu bleiben
		var ad := aim.normalized() if aim.length_squared() > 1e-6 else fwd
		if absf(ang) > 0.15 and absf(ang) < 1.2 and _path_clear(v, ad, 3.0):
			want = minf(want, CREEP_SPEED)
		else:
			want = 0.0
			if v.speed > 0.05:
				i.brakes = 1.0
			return i
	if v.speed < want - 0.3:
		i.throttle = 0.8
	elif v.speed > want + 0.4 or (want == 0.0 and v.speed > 0.1):
		i.brakes = 0.8
	return i


## M3.15: Befreien (siehe UNSTICK_*). true = Intent gesetzt (rückwärts bzw. umgesetzt).
func _unstick(v: GroundVehicle, d: float, ang: float, i: PilotIntent, dt: float) -> bool:
	if dt <= 0.0:
		dt = get_physics_process_delta_time()
	var goal: Vector3 = _drive_goal
	if v.drive_locked():
		# M4.1 (H6): gesperrter Wagen (Schlauch angekoppelt) – warten, nicht zurücksetzen/umsetzen
		_prog_t = 0.0
		_rev_t = 0.0
		blocked_t = 0.0
		return false
	if _flat_dist(goal, _prog_goal) > 0.5:
		_prog_goal = goal
		_prog_best = d
		_prog_t = 0.0
		_rev_t = 0.0
		_replanned = false
	if d < _prog_best - 1.0 or d < DRIVE_ARRIVE:
		_prog_best = minf(d, _prog_best)
		_prog_t = 0.0
		_replanned = false
	elif not _mover_block:
		_prog_t += dt        # M3.16 S6: wartet er auf eine Figur/ein rollendes Flugzeug, zählt es nicht
	if _prog_t > STUCK_TELEPORT:
		var obs := GroundNav.obstacles([v, body()], false, true)
		# Kreis um den ganzen Wagen (Länge zählt, nicht nur die Breite)
		var clear := maxf(maxf(v.body_radius, 1.12), v.body_length * 0.5) + 0.4
		var p = GroundNav.free_near(obs, goal, clear, v.global_position)
		if p == null or _unstick_seen(v.global_position, p):
			_prog_t = STUCK_TELEPORT * 0.9    # keine freie Stelle bzw. gesehen: bald erneut prüfen
			return false
		_prog_t = 0.0
		_rev_t = 0.0
		var at: Vector3 = p
		v.place(Vector3(at.x, WorldGround.height_at(at.x, at.z), at.z), v.heading)
		unstick_count[1] += 1
		blocked_t = 0.0
		print("Bodenpersonal: %s festgefahren, umgesetzt" % vehicle_label(v))
		return true
	if _rev_t > 0.0:
		_rev_t -= dt
		var back := -v.forward()
		back.y = 0.0
		if _path_clear(v, back.normalized(), 2.0):
			i.throttle = 0.0
			i.brakes = 1.0                         # im Stand Bremse halten = rückwärts
			i.yaw = -signf(ang) if absf(ang) > 0.1 else 0.0
			return true
		_rev_t = 0.0
	if blocked_t > UNSTICK_WAIT * 0.5 and absf(v.speed) < 0.3 and not _replanned:
		# M3.17 (F9): erst neu planen (Hindernis ist evtl. erst nach der Planung dazugekommen,
		# z. B. der andere Wagen steht jetzt auf seinem Platz), dann ggf. zurücksetzen
		_replanned = true
		blocked_t = 0.0
		_reroute(v)
		return false
	if blocked_t > UNSTICK_WAIT and absf(v.speed) < 0.3:
		blocked_t = 0.0
		var back2 := -v.forward()
		back2.y = 0.0
		if _path_clear(v, back2.normalized(), 2.0):
			_rev_t = UNSTICK_REVERSE
			unstick_count[0] += 1
	return false


## M3.16 (S6): Sähe der Spieler das Umsetzen? (Kamera näher als UNSTICK_SEEN_M an Start oder Ziel
## und einer der beiden Punkte im Sichtkegel.)
func _unstick_seen(from: Vector3, to: Vector3) -> bool:
	var cam: Camera3D = view_probe.call() if view_probe.is_valid() else \
		(get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null)
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		return false
	var cp := cam.global_position
	for q in [from, to]:
		var pq: Vector3 = q + Vector3.UP
		if cp.distance_to(pq) < UNSTICK_SEEN_M and cam.is_position_in_frustum(pq):
			return true
	return false


## Ist der Streifen der Wagenbreite von der Front bzw. dem Heck aus len m in Richtung dir frei?
func _path_clear(v: GroundVehicle, dir: Vector3, length: float) -> bool:
	var right := Vector3(-dir.z, 0.0, dir.x)
	var hw := maxf(v.body_radius, 1.12) + 0.2
	var obs := GroundNav.obstacles([v, body()], false, true)
	var k := 0.0
	while k <= length:
		var c := v.global_position + dir * (v.body_length * 0.5 + k)
		for lat in [-hw, 0.0, hw]:
			if GroundNav.min_dist(obs, c.x + right.x * lat, c.z + right.z * lat) < 0.2:
				return false
		k += 0.5
	return true


## Liegt im Fahrweg (Breite des Wagens + Saum, Länge Bremsweg + 2,5 m; vor dem Ziel höchstens
## bis zur Endlage der Front) ein Hindernis?
func _drive_blocked(v: GroundVehicle, d_goal: float) -> bool:
	var via: bool = not _legs.is_empty() and _legs[0].get("via", false)
	var hl := v.body_length * 0.5
	var reach := maxf(v.speed, 0.0) ** 2 / (2.0 * GroundVehicle.BRAKE_DECEL * 0.7) + 2.5
	if not via:
		reach = minf(reach, d_goal - hl + 0.5)
	if reach <= 0.0:
		return false
	var fwd := v.forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var hw := maxf(v.body_radius, 1.12) + 0.3
	var obs := GroundNav.obstacles([v, body()], false, true)
	var k := 0.0
	while k <= reach:
		var c := v.global_position + fwd * (hl + k)
		for lat in [-hw, 0.0, hw]:
			if GroundNav.min_dist(obs, c.x + right.x * lat, c.z + right.z * lat) < 0.2:
				blocked_t += get_physics_process_delta_time()
				_mover_block = not _strip_blocked_static(v, fwd, right, hw, hl, reach)
				return true
		k += 0.7
	blocked_t = 0.0
	_mover_block = false
	return false


## M3.16 (S6): Wäre der Fahrweg auch ohne Figuren und rollende Flugzeuge versperrt?
func _strip_blocked_static(v: GroundVehicle, fwd: Vector3, right: Vector3, hw: float, hl: float, reach: float) -> bool:
	var ex: Array = [v, body()]
	for m in GroundNav.movers:
		if m is Aircraft and is_instance_valid(m) and (m as Aircraft).seat_speed() > ROLLING_MPS:
			ex.append(m)
	var obs := GroundNav.obstacles(ex, false, false)
	var k := 0.0
	while k <= reach:
		var c := v.global_position + fwd * (hl + k)
		for lat in [-hw, 0.0, hw]:
			if GroundNav.min_dist(obs, c.x + right.x * lat, c.z + right.z * lat) < 0.2:
				return true
		k += 0.7
	return false


func compute_crew_intent(_dt: float) -> CrewIntent:
	return _intent


# --- Denken -----------------------------------------------------------------------

func think(dt: float) -> void:
	if not Authority.is_server():
		return
	var b := _board()
	if b == null:
		return
	if not _work_mul_set:
		_work_mul_set = true
		if is_equal_approx(work_mul, 0.8):
			work_mul = b.rules.ai_work_mul
	_update_lod()
	var bd := body()
	if bd != null and is_instance_valid(bd) and not abstract_mode:
		sim_pos = bd.global_position
	_intent.move = Vector2.ZERO
	_intent.sprint = false
	if _leg_for == "cmd":
		if _legs.is_empty():
			_leg_for = ""
			command_kind = _then_kind
			command_target = null
			if _then_text != "":
				_report(_then_text)
				_then_text = ""
			_crew_done()
		else:
			_run_legs(dt)
			return
	if _leg_for == "hose":
		if _legs.is_empty():
			_leg_for = ""
			_end_hose()
		else:
			_run_legs(dt)
			return
	if in_vehicle() != null and (_legs.is_empty() or not _legs[0].has("drive")) and _legs_need_exit():
		_exit_vehicle()
		return
	if hose_job != 0 and _hose_job_obj() == null:
		# Auftrag zu (fertig oder abgebrochen): erst einrollen, dann frei
		if _start_stow():
			return
		_end_hose()
	match command_kind:
		Command.PAUSE:
			state = State.IDLE
			if dispatch != null:
				_go_to(dispatch.crew_spawn, dt)
			return
		Command.FOLLOW:
			_follow(dt)
			return
		Command.STANDBY:
			state = State.IDLE
			return
	if _avoid_props(dt):
		return
	if hose_job != 0 and _hose_think(dt):
		return
	var j := b.get_job(job_id)
	if j != null and j.blocked_reason != &"" and not _fixable(j):
		b.release(j.id, _worker_node())
		j = null
	if j != null and (j.reserved or (j.for_worker != null and is_instance_valid(j.for_worker) and j.for_worker != self)):
		if j.worker == _worker_node():
			b.release(j.id, _worker_node())
		j = null
	if j != null and j.hold_until > b.clock_s:
		j = null        # M4.3 (K7): Hänger – Auftrag wurde entzogen, neuen suchen
	if j == null or not j.is_open() or not _job_allowed(j):
		_drop_focus()
		j = _pick_job()
		if j == null and ordered and command_target is Aircraft and not _holds_job() and _side_allowed():
			# M4.13 (Bericht „nur einer läuft und arbeitet“): an der eigenen Maschine ist alles verteilt – statt daneben
			# zu stehen, Arbeit an einer anderen Maschine des Platzes (KI-Abfertigung) übernehmen
			j = _pick_side_job()
			if j != null:
				helping = false
				_help_goal = null
		if j == null:
			state = State.IDLE
			if ordered and not _order_open():
				_finish_order()
			elif ordered and command_target is Aircraft and not _holds_job():
				# M3.18 (G1): Teil schon fertig/voll, Kollege arbeitet noch -> helfen statt stehen
				if not helping:
					_start_helping(command_target)
				_help_move(command_target, dt)
			elif not ordered and _idle_tidy(dt):
				return
			elif not ordered:
				_idle_behave(dt)
			return
	_idle_t = 0.0
	_work_on(j, dt)


func _work_on(j: GroundJob, dt: float) -> void:
	var b := _board()
	var r := b.rules
	var s := j.current_step()
	if _is_truck_hose_job(j) and j.step_index >= j.steps.find(&"attach") and hose_job != j.id:
		hose_job = j.id                       # M4.7: ab Ankoppeln belegt bis eingerollt
		_hose_truck = j.source_node
		_hose_aircraft = j.target
	if j.autonomous(s, r):
		if j is RefuelJob and j.dest_source != null:
			if r.pump_watch and j.fill_reached():
				b.request_step(peer_id, j.id, j.steps[j.step_index + 1], dt)
			elif not r.pump_watch:
				_drop_focus(false)
			return
		if j is RefuelJob and r.pump_watch:
			if _go_to(j.aircraft().service_point(ServiceMarkers.SVC_FUEL_CAP), dt) and j.fill_reached():
				b.request_step(peer_id, j.id, j.steps[j.step_index + 1], dt)
			return
		_drop_focus(false)       # Pumpe läuft allein: nächsten Job nehmen, Anspruch bleibt
		# M4.7 (L9): mit Schlauch an der Maschine nur Arbeit an derselben Maschine, sonst dort warten
		var nxt := _pick_job(j.target if hose_job == j.id else null)
		if nxt != null and nxt != j:
			_work_on(nxt, dt)
			return
		if hose_job == j.id:
			job_id = j.id
			_watch_pump(j, dt)
		return
	var key := "%d:%s" % [j.id, s]
	if key != _leg_for:
		_leg_for = key
		_legs = _plan_legs(j, s)
		_leg_left = -1.0
	if not _legs.is_empty():
		_run_legs(dt)
		return
	state = State.WORK
	_face(j)
	var before := j.step_index
	if b.request_step(peer_id, j.id, s, dt):
		work_time += dt
	if j.step_index != before:
		if j is RearmJob:
			_carrying = j.current_step() in [&"hatch_open", &"belt"]
		if j.is_done():
			_carrying = false
			_drop_focus()


func _pick_job(only: Node = null) -> GroundJob:
	var b := _board()
	var best: GroundJob = null
	var best_score := -INF
	var here := position_now()
	for j: GroundJob in b.open_jobs(only):
		if (j.blocked_reason != &"" and not _fixable(j)) or not _job_allowed(j) or j.reserved:
			continue
		if j.for_worker != null and is_instance_valid(j.for_worker) and j.for_worker != self:
			continue
		var mine := j.worker == _worker_node()
		if j.worker != null and is_instance_valid(j.worker) and not mine:
			continue
		if j.autonomous(j.current_step(), b.rules) and not (j is RefuelJob and b.rules.pump_watch):
			continue
		if j.hold_until > b.clock_s:
			continue        # M4.3 (K7): nach einem Hänger kurz gesperrt
		var a := j.aircraft()
		var refill: bool = j is RefuelJob and j.dest_source != null
		if not refill and (a == null or prop_danger(a) or (dispatch != null and not dispatch.is_parked(a))):
			continue
		if refill and (dispatch == null or j.target != dispatch.fuel_truck):
			continue
		if not mine and not abstract_mode and _truck_taken(j):
			continue        # M4.1 (H6): ein Tankwagen bedient nur einen Tank-Auftrag zugleich (nur
			                # physisch simuliertes Personal; im Sim-LOD fährt kein echter Wagen)
		var d := here.distance_to(_rough_pos(j))
		if not mine and j.for_worker != self and _idle_other_closer(j, d):
			continue
		# Priorität zuerst, dann längste Kette (Pumpzeit zählt doppelt: läuft parallel), dann Weg.
		var score := j.priority * 1000.0 + _job_length(j, b.rules) - d / maxf(b.rules.walk_speed, 0.1) \
			+ (500.0 if mine else 0.0)
		# M4.13 (Dauerlauf): wartende Aufträge altern – sonst bleibt der letzte Munitionskasten einer fast fertigen
		# Maschine liegen, solange an näheren Maschinen immer neue Arbeit entsteht (nur volle Darstellung; das Sim-LOD
		# und damit der Partie-Hash bleiben unberührt).
		if not abstract_mode:
			if not j.has_meta(&"m413_seen"):
				j.set_meta(&"m413_seen", b.clock_s)
			score += minf(b.clock_s - float(j.get_meta(&"m413_seen")), JOB_AGE_MAX_S) * JOB_AGE_W
		if score > best_score:
			best_score = score
			best = j
	if best != null and b.claim(peer_id, best.id, _worker_node()):
		job_id = best.id
		_leg_for = ""
		return best
	return null


## M4.1 (Feedback M4.0 H6): Ist der Tankwagen dieses Tank-Jobs schon vergeben? Belegt, solange sein
## Schlauch an einer anderen Maschine hängt oder ein anderes Personal einen Job mit diesem Wagen
## bearbeitet (Tanken an einer Maschine oder Nachfüllen am Lager). Vorher nahmen zwei Mechaniker
## denselben Wagen für zwei Maschinen und rissen ihn sich gegenseitig weg (Kreisen, Stehenbleiben).
func _truck_taken(j: GroundJob) -> bool:
	if not (j is RefuelJob):
		return false
	var tr: Node = j.target if j.dest_source != null else j.source_node
	if not (tr is FuelTruck):
		return false
	var hose: FuelHose = (tr as FuelTruck).hose
	if hose != null and hose.is_coupled() and hose.coupled_to != j.aircraft():
		return true
	var me := _worker_node()
	for o: GroundJob in _board().open_jobs():
		if o == j or not (o is RefuelJob) or o.worker == null or not is_instance_valid(o.worker) or o.worker == me:
			continue
		if o.source_node == tr or o.target == tr:
			return true
	return false


## Steht ein anderes freies Personal deutlich näher (> 10 s Weg), überlässt man ihm den Job.
func _idle_other_closer(j: GroundJob, d: float) -> bool:
	var p := _rough_pos(j)
	for o in all:
		if o == self or not is_instance_valid(o) or o.job_id != 0 or o._board() != _board() \
				or o.command_kind == Command.PAUSE or not o._job_allowed(j):
			continue
		if (d - o.position_now().distance_to(p)) / SPRINT_SPEED > 10.0:
			return true
	return false


func _job_length(j: GroundJob, r: GroundRules) -> float:
	var t := 0.0
	for i in range(j.step_index, j.steps.size()):
		var st: StringName = j.steps[i]
		t += j.duration(st, r) * (2.0 if j.autonomous(st, r) else 1.0)
	return t


func _job_allowed(j: GroundJob) -> bool:
	match command_kind:
		Command.PAUSE: return false
		Command.FUEL_ONLY: return j is RefuelJob
		Command.AMMO_ONLY: return j is RearmJob
		Command.REPAIR: return j is RepairJob
		Command.FOLLOW, Command.TRUCK_TO_ME, Command.STANDBY: return false
	if command_target != null and is_instance_valid(command_target) and j.target != command_target:
		return _side_pick or (j.id == _side_job_id and _side_job_id != 0)
	return true


func _drop_focus(release_claim := true) -> void:
	_side_job_id = 0
	var b := _board()
	if release_claim and b != null and job_id != 0:
		var j := b.get_job(job_id)
		if j != null and j.is_open() and j.progress <= 0.0 and not j.autonomous(j.current_step(), b.rules) \
				and j.step_index == 0:
			b.release(job_id, _worker_node())
	job_id = 0
	_leg_for = ""
	_legs.clear()


## Arbeiter für den JobBoard: die Figur (Positionsprüfung) oder ohne Figur der Brain selbst.
func _worker_node() -> Node:
	var bd := body()
	return bd if bd != null and is_instance_valid(bd) else self


# --- Wege -------------------------------------------------------------------------

## Wege zum Schritt: Liste von Zielen; wait = feste Zeit (z. B. Tankwagen fahren).
func _plan_legs(j: GroundJob, s: StringName) -> Array:
	var raw := _plan_legs_raw(j, s)
	if dispatch != null and dispatch.has_method("mark_return"):
		for l in raw:
			if l.has("drive"):
				dispatch.mark_return(l.drive)   # M3.18: nach der Abfertigung zurück zum Stellplatz
	return _route_drives(raw)


## Paket 14: Fahrten über die Fahrspur des Platzes (dispatch.drive_route), damit Wagen nicht
## quer durch Hallen oder abgestellte Maschinen fahren. Zwischenpunkte: {drive, pos, via = true}.
## M3.17 (F9): dazu Anfahrt (leg.approach, hinter dem Heck queren, gerade auf den Platz),
## Ausfädeln vom Flugzeug weg und Wegsuche (GroundNav) mit Sicherheitsabstand um Flugzeuge,
## Wagen und Gebäude, wo eine Gerade nicht frei ist.
func _route_drives(legs: Array) -> Array:
	if VehicleNav.enabled:
		# M4.13: Fahrten plant der Fahrer selbst (VehiclePlanner) von der Lage beim Losfahren – nur die Zielrichtung
		for leg in legs:
			if leg.has("drive") and not leg.get("via", false) and not leg.has("goal_yaw"):
				leg["goal_yaw"] = _goal_yaw_for(leg)
		return legs
	var out := []
	var at := {}
	for leg in legs:
		if leg.has("drive") and not leg.get("via", false):
			var v: GroundVehicle = leg.drive
			var from: Vector3 = at.get(v, {pos = v.global_position, fwd = v.forward()}).pos
			var fwd: Vector3 = at.get(v, {pos = v.global_position, fwd = v.forward()}).fwd
			var pts := drive_vias(v, from, fwd, leg)
			for q in pts:
				out.append({drive = v, pos = q.pos, via = true, r = q.r})
			var last: Vector3 = pts[-1].pos if not pts.is_empty() else from
			var f: Vector3 = (leg.pos as Vector3) - last
			f.y = 0.0
			at[v] = {pos = leg.pos, fwd = f.normalized() if f.length_squared() > 0.01 else fwd}
		out.append(leg)
	return out


## Nach dem Einsteigen: Zwischenpunkte ab der aktuellen Wagenposition neu bestimmen (die Wege
## wurden evtl. geplant, als der Wagen noch woanders stand).
func _reroute(v: GroundVehicle) -> void:
	if VehicleNav.enabled and not _legs.is_empty() and _legs[0].get("drive") == v and not _legs[0].get("nav_fallback", false):
		return
	while not _legs.is_empty() and _legs[0].get("drive") == v and _legs[0].get("via", false):
		_legs.pop_front()
	if _legs.is_empty() or _legs[0].get("drive") != v:
		return
	var pts := drive_vias(v, v.global_position, v.forward(), _legs[0])
	pts.reverse()
	for q in pts:
		_legs.push_front({drive = v, pos = q.pos, via = true, r = q.r})


## M3.17 (F9): Abstand der Wagen-Wegsuche zu Hindernissen (zur halben Wagenbreite dazu) und
## Ankunftsradius ihrer Zwischenpunkte (enger als auf der Fahrspur, damit Ecken nicht
## abgeschnitten werden).
const DRIVE_CLEAR := 1.6
const NAV_VIA_R := 2.5
const LEAVE_NEAR := 12.0
const LEAVE_AHEAD := 6.0
const LEAVE_OUT := 7.0


## Zwischenpunkte [{pos, r}] einer Fahrt des Wagens v von from (Front fwd) zum Ziel des Fahrt-
## Wegs leg (ohne das Ziel selbst).
func drive_vias(v: GroundVehicle, from: Vector3, fwd: Vector3, leg: Dictionary) -> Array:
	var to: Vector3 = leg.pos
	var hw := maxf(v.body_radius, 1.12)
	var obs := GroundNav.obstacles(_drive_exclude(v), true)
	var chain: Array = []           # [{pos, r}]
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	# Ausfädeln: steht der Wagen dicht am Flugzeug, parallel geradeaus vorbei (dispatch.vehicle_exit);
	# sonst, wenn das Ziel hinter ihm liegt, erst schräg vorwärts vom Flugzeug weg (nicht zur
	# Maschine hin wenden)
	var ac := _nearest_aircraft(from)
	var first: Vector3 = (leg.get("approach", []) + [to])[0]
	var tf := first - from
	tf.y = 0.0
	if ac != null and GroundNav.min_dist(GroundNav.aircraft_boxes(ac), from.x, from.z) < LEAVE_NEAR:
		# parallel neben der Maschine: geradeaus vorbei und hinter Heck bzw. vor Nase queren
		var ex: Array = dispatch.vehicle_exit(ac, from, fwd) if dispatch != null and dispatch.has_method("vehicle_exit") else []
		if not ex.is_empty() and GroundNav.segment_free(obs, from, ex[0], hw + 0.4):
			for p in ex:
				chain.append({pos = p, r = NAV_VIA_R})
		elif tf.dot(fwd) < 0.0:
			var right := Vector3(-fwd.z, 0.0, fwd.x)
			var rel := from - ac.global_position
			var out_s := signf(rel.dot(right)) if absf(rel.dot(right)) > 0.1 else 1.0
			var lp := from + fwd * LEAVE_AHEAD + right * out_s * LEAVE_OUT
			lp.y = WorldGround.height_at(lp.x, lp.z)
			if GroundNav.segment_free(obs, from, lp, hw + 0.4) and GroundNav.clear_at(obs, lp.x, lp.z, hw + DRIVE_CLEAR):
				chain.append({pos = lp, r = NAV_VIA_R})
	var start: Vector3 = chain[-1].pos if not chain.is_empty() else from
	var approach: Array = leg.get("approach", [])
	var lane_to: Vector3 = approach[0] if not approach.is_empty() else to
	if dispatch != null and dispatch.has_method("drive_route"):
		for p in dispatch.drive_route(start, lane_to):
			chain.append({pos = p, r = VIA_ARRIVE})
	for p in approach:
		chain.append({pos = p, r = NAV_VIA_R})
	# Wegsuche, wo eine Gerade (Wagenbreite + Saum) nicht frei ist
	var res := []
	var prev := from
	for q in chain + [{pos = to, r = 0.0}]:
		if not GroundNav.segment_free(obs, prev, q.pos, hw + 0.6, hw):
			var path := GroundNav.find_path(obs, prev, q.pos, hw + DRIVE_CLEAR)
			for k in path.size() - 1:
				res.append({pos = path[k], r = NAV_VIA_R})
		if q.r > 0.0:
			res.append(q)
		prev = q.pos
	return res


## Hindernisse der Wagen-Wegsuche ohne den Wagen selbst und das Personal.
func _drive_exclude(v: GroundVehicle) -> Array:
	var ex: Array = [v]
	var bd := body()
	if bd != null:
		ex.append(bd)
	return ex


func _nearest_aircraft(p: Vector3) -> Aircraft:
	var best: Aircraft = null
	var bd := INF
	for m in GroundNav.movers:
		if m is Aircraft and is_instance_valid(m) and m.is_inside_tree() and not (m as Aircraft).damage.is_destroyed:
			var d := _flat_dist(p, (m as Aircraft).global_position)
			if d < bd:
				bd = d
				best = m
	return best


func _plan_legs_raw(j: GroundJob, s: StringName) -> Array:
	var r := _board().rules
	var a := j.aircraft()
	var legs := []
	if j is RefuelJob and j.dest_source != null and j.target is GroundVehicle:
		# Paket 14: Wagen nachfüllen – Wagen zum Lager fahren, dort an der Trommel arbeiten.
		var tv := j.target as GroundVehicle
		if s == &"bring" and not j.source_in_reach(r):
			legs.append({drive = tv, pos = _depot_fill_pos(tv, dispatch.depot if dispatch != null else j.source)})
		var at := tv.global_position + tv.global_transform.basis.x * 1.8
		if position_now().distance_to(at) > ARRIVE_R + 1.0 or not legs.is_empty():
			legs.append({pos = at, wait = 0.0, teleport = false})
		return legs
	if a == null:
		return legs
	if j is RefuelJob:
		var cap := a.service_point(ServiceMarkers.SVC_FUEL_CAP)
		if s == &"bring":
			var hose_from := cap + _away(a, cap) * r.hose_walk_m
			var truck := j.source_node as GroundVehicle
			if truck != null:
				if not j.source_in_reach(r):
					var need: float = j.liters_needed()
					var depot := dispatch.depot if dispatch != null else null
					if r.truck_fill_first and depot != null and truck.has_method("fill_from") \
							and truck.tank.available(j.grade) < need:
						var dp := _depot_fill_pos(truck, depot)
						legs.append({drive = truck, pos = dp})
						legs.append({fill = truck, src = depot, grade = j.grade, need = need})
					legs.append(_spot_leg(truck, a, cap, false))
				legs.append({pos = cap, wait = 0.0, teleport = false})
				return legs
			if not r.truck_at_spot and j.source_node == null:
				var tp := _truck_pos()
				legs.append({pos = tp, wait = 0.0, teleport = false})
				var drive := r.mount_s + tp.distance_to(hose_from) / maxf(r.truck_speed, 0.1)
				if r.truck_fill_first:
					drive += j.liters_needed() / maxf(r.truck_fill_lps, 0.1)
				legs.append({pos = hose_from, wait = drive, teleport = true})
			else:
				legs.append({pos = hose_from, wait = 0.0, teleport = false})
			legs.append({pos = cap, wait = 0.0, teleport = false})
		elif j.duration(s, r) > 0.0:
			legs.append({pos = cap, wait = 0.0, teleport = false})
	elif j is RearmJob:
		var pt := j.point(&"belt", r)
		var hatch := a.service_point(pt if pt != "" else ServiceMarkers.SVC_GUN_HATCH_L)
		if s == &"crate":
			var cart := dispatch.ammo_cart if dispatch != null else null
			if cart != null and is_instance_valid(cart) and j.store == cart.store:
				if _flat_dist(cart.global_position, hatch) > CART_MAX:
					var cs := _vehicle_spot(a, hatch, true)
					legs.append(_spot_leg(cart, a, hatch, true))
					legs.append({pos = _beside_cart(cs, a.global_transform.basis.x, hatch, cart), wait = 0.0, teleport = false})
				else:
					legs.append({pos = _beside_cart(cart.global_position, cart.global_transform.basis.x, hatch, cart),
						wait = 0.0, teleport = false})
			else:
				legs.append({pos = _cart_pos(a, hatch, r), wait = 0.0, teleport = false})
		elif j.point(s, r) != "":
			legs.append({pos = a.service_point(j.point(s, r)), wait = 0.0, teleport = false})
	elif j is LoadOrdnanceJob:
		# M4 Paket A4: Bombe am Wagen (bzw. Bunker-Seite) holen, an der Aufhängung arbeiten.
		var hpt := j.point(&"hoist", r)
		var at_hp := a.service_point(hpt if hpt != "" else ServiceMarkers.SVC_ENTRY)
		if s == &"fetch":
			var bcart := dispatch.ammo_cart if dispatch != null else null
			if bcart != null and is_instance_valid(bcart) and j.store == bcart.store:
				legs.append({pos = bcart.global_position + (at_hp - bcart.global_position).normalized() * 2.0,
					wait = 0.0, teleport = false})
			else:
				legs.append({pos = _cart_pos(a, at_hp, r), wait = 0.0, teleport = false})
		elif j.point(s, r) != "":
			legs.append({pos = a.service_point(j.point(s, r)), wait = 0.0, teleport = false})
	elif j is RepairJob:
		if r.repair_needs_toolbox and not j.has_toolbox():
			# Werkzeugkiste vom Munitionswagen holen (Haken: echte CarryItem-Aufnahme, Paket 7b/14).
			legs.append({pos = _cart_pos(a, _repair_pos(j, a), r), wait = 0.0, teleport = false, toolbox = true})
		legs.append({pos = _repair_pos(j, a), wait = 0.0, teleport = false})
	# Schon da? Dann keine Wege.
	if legs.size() == 1 and legs[0].wait <= 0.0 and position_now().distance_to(legs[0].pos) <= ARRIVE_R:
		legs.clear()
	return legs


## M4.13: Kasten-Abholpunkt seitlich am Munitionswagen (zur Klappe hin) – der Wagen steht hinter dem Leitwerk; ein
## Punkt zwischen Wagen und Maschine läge im Hindernis-Saum des Leitwerks (Wegsuche ohne Ergebnis, jedes Bild neu).
func _beside_cart(cp: Vector3, right: Vector3, hatch: Vector3, cart: Node3D) -> Vector3:
	right.y = 0.0
	right = right.normalized() if right.length() > 1e-4 else Vector3.RIGHT
	var sd := signf((hatch - cp).dot(right))
	if sd == 0.0:
		sd = 1.0
	var hw := 1.12
	if cart is GroundVehicle:
		hw = maxf((cart as GroundVehicle).body_radius, 1.12)
	return cp + right * sd * (hw + 1.8)


func _run_legs(dt: float) -> void:
	state = State.TRAVEL
	var leg: Dictionary = _legs[0]
	if leg.has("drive"):
		_run_drive(leg, dt)
		return
	if leg.has("fill"):
		_run_fill(leg, dt)
		return
	if in_vehicle() != null:
		_exit_vehicle()
		return
	if leg.wait > 0.0 or abstract_mode:
		if _leg_left < 0.0:
			var t: float = leg.wait
			if abstract_mode and not leg.teleport:
				t += _walk_time(_nav_len(position_now(), leg.pos))
			_leg_left = t
		_leg_left -= dt
		travel_time += dt
		if _leg_left <= 0.0:
			_place(leg.pos)
			_arrive()
		return
	travel_time += dt
	if _go_to(leg.pos, dt):
		_arrive()


## Ziel eines Wegs erreicht. Werkzeugkisten-Weg: danach hat der Job die Kiste.
func _arrive() -> void:
	var leg: Dictionary = _legs.pop_front()
	_leg_left = -1.0
	if leg.has("detach"):
		_detach_now(leg.detach)              # M3.18: erst abkoppeln, dann einrollen und wegfahren
	if leg.has("stow"):
		var h = leg.stow.get("hose") if is_instance_valid(leg.stow) else null
		if h is FuelHose and not h.is_coupled():
			h.stow()                       # M3.5: Schlauch eingerollt
	if leg.get("toolbox", false):
		var j := _board().get_job(job_id)
		if j is RepairJob:
			j.toolbox = true
			j.recheck(_board().rules)


## Blockade, die das Personal selbst beheben kann (Werkzeugkiste holen).
func _fixable(j: GroundJob) -> bool:
	return j.blocked_reason == &"toolbox_missing" and j is RepairJob


## Volle Darstellung: Figur steuern. Rückgabe: angekommen.
func _go_to(p: Vector3, _dt: float) -> bool:
	var here := position_now()
	var d := Vector3(p.x - here.x, 0.0, p.z - here.z)
	if d.length() <= ARRIVE_R * 0.8:
		return true
	if abstract_mode or body() == null:
		_place(p)
		return true
	# M3.1: Wegsuche (GroundNav) um Flugzeuge, Wagen, Gebäude und Propellerzonen
	var tgt = _nav_target(p, here)
	if tgt == null:
		_nav_goal = Vector3.INF
		_stuck_t = 0.0
		_side_t = 0.0
		return true          # Ziel liegt im Hindernis-Saum: an der letzten freien Stelle angekommen
	var dn := Vector3(tgt.x - here.x, 0.0, tgt.z - here.z)
	if dn.length_squared() < 1e-6:
		dn = d
	var dir := dn.normalized() + _prop_push(here) + _crowd_push(here) + _traffic_push(here)
	dir.y = 0.0
	if dir.length_squared() < 1e-6:
		dir = dn.normalized()
	dir = dir.normalized()
	# M4.13: natürlich gehen – Richtung nicht springen lassen (höchstens WALK_TURN rad/s), in scharfen Kurven und kurz
	# vor dem Ziel langsamer
	var turn := 0.0
	var obs_here := GroundNav.obstacles([], true)
	if _walk_dir != Vector3.ZERO and GroundNav.min_dist(obs_here, here.x, here.z) > 1.2:
		turn = _walk_dir.signed_angle_to(dir, Vector3.UP)
		var lim := WALK_TURN * get_physics_process_delta_time()
		if absf(turn) > lim:
			dir = _walk_dir.rotated(Vector3.UP, clampf(turn, -lim, lim))
	# Paket 14: festgelaufen -> eine Weile seitlich ausweichen (gleiche Seite, bis es klappt)
	var cb := body() as CharacterBody3D
	if cb != null:
		var dt := get_physics_process_delta_time()
		var moved := _flat_dist(cb.global_position, _last_pos)
		_last_pos = cb.global_position
		var moving := moved > STUCK_SPEED * dt
		_stuck_t = 0.0 if moving else _stuck_t + dt
		if _stuck_t > STUCK_TIME and d.length() <= STUCK_ARRIVE:
			_stuck_t = 0.0
			_side_t = 0.0
			return true          # Ziel liegt im Flugzeug/Fahrzeug: nah genug (JobBoard: work_range)
		if _stuck_t > STUCK_TIME:
			_stuck_t = 0.0
			_nav_goal = Vector3.INF          # neu planen
			if _side_t > 0.0:
				_side_sign = -_side_sign
			_side_t = SIDESTEP_TIME
		if _side_t > 0.0:
			_side_t -= dt
			dir = (dir * 0.3 + dir.cross(Vector3.UP) * _side_sign).normalized()
	# M3.1: nie in ein Hindernis hinein (Ausweichen, Gedränge, Seitschritt): Richtung drehen
	# oder stehen bleiben
	var safe := _safe_dir(here, dir, obs_here)
	if safe == Vector3.ZERO:
		_intent.move = Vector2.ZERO
		return false
	dir = safe
	_walk_dir = dir
	_intent.look_yaw = atan2(-dir.x, -dir.z)
	var mv := 1.0
	var dl := d.length()
	if dl < ARRIVE_SLOW:
		mv = clampf(dl / ARRIVE_SLOW, 0.55, 1.0)
	if absf(turn) > 1.2:
		mv = minf(mv, 0.6)
	_intent.move = Vector2(0.0, mv)
	_intent.sprint = not _carrying and (d.length() > SPRINT_FROM or (hurry() and d.length() > HURRY_FROM))
	return false


## M3.17 (F11): In Eile? Job oder Auftrag an einer Maschine, gerufen (Wagen/Mechaniker) oder Alarm.
## Aufräumen und Rückweg zum Stellplatz nicht.
func hurry() -> bool:
	if _leg_for == "cmd":
		return _hurry_cmd
	if command_kind in [Command.PAUSE, Command.FOLLOW, Command.STANDBY]:
		return false
	var b := _board()
	return _leg_for != "" or ordered or (b != null and b.alarm)


## Richtung (oder gedreht bis ±180°), die den Abstand zu Hindernissen nicht unter SAFE_R
## drückt; Vector3.ZERO = keine.
func _safe_dir(here: Vector3, dir: Vector3, obs_in: Array = []) -> Vector3:
	var obs := obs_in if not obs_in.is_empty() else GroundNav.obstacles([], true)
	var lim := minf(GroundNav.min_dist(obs, here.x, here.z), SAFE_R)
	for ang in [0.0, 0.5, -0.5, 1.0, -1.0, 1.57, -1.57, 2.2, -2.2, 3.14]:
		var dd := dir.rotated(Vector3.UP, ang * _side_sign)
		if GroundNav.min_dist(obs, here.x + dd.x * 0.25, here.z + dd.z * 0.25) >= lim - 0.01:
			return dd
	return Vector3.ZERO


## Nächster Wegpunkt zu p (Szene) oder null = am Ende eines verkürzten Wegs angekommen.
## Neu geplant wird bei neuem Ziel und alle NAV_CHECK s, wenn der nächste Abschnitt blockiert ist.
func _nav_target(p: Vector3, here: Vector3):
	var dt := get_physics_process_delta_time()
	_nav_check -= dt
	var obs: Array = []
	if _flat_dist(p, _nav_goal) > 0.3 or _nav_path.is_empty():
		obs = _nav_obstacles()
		_nav_path = GroundNav.find_path(obs, here, p, GroundNav.CREW_CLEAR)
		_nav_goal = p
		_nav_check = NAV_CHECK
	elif _nav_check <= 0.0:
		_nav_check = NAV_CHECK
		obs = _nav_obstacles()
		var last := _nav_path.size() == 1
		if not GroundNav.segment_free(obs, here, _nav_path[0], GroundNav.CREW_CLEAR * 0.5, 0.6 if last else 0.0):
			_nav_path = GroundNav.find_path(obs, here, p, GroundNav.CREW_CLEAR)
	while _nav_path.size() > 1 and _flat_dist(here, _nav_path[0]) < NAV_REACH:
		_nav_path.remove_at(0)
	var q := _nav_path[0]
	if _nav_path.size() == 1 and _flat_dist(q, p) > 0.3 and _flat_dist(here, q) <= NAV_END_R:
		return null
	return q


func _nav_obstacles() -> Array:
	return GroundNav.obstacles([], true)


func _nav_len(from: Vector3, to: Vector3) -> float:
	return GroundNav.path_length(GroundNav.obstacles([], true), from, to, GroundNav.CREW_CLEAR)


## Steht die Figur in einem Hindernis-Saum (z. B. im Fahrweg eines Wagens), zur nächsten freien
## Stelle gehen.
func _step_aside(_dt: float) -> void:
	if abstract_mode or body() == null:
		return
	var here := position_now()
	var obs := _nav_obstacles()
	if GroundNav.min_dist(obs, here.x, here.z) >= GroundNav.CREW_CLEAR - 0.05:
		return
	var q = GroundNav.free_near(obs, here, GroundNav.CREW_CLEAR + 0.2, here)
	if q == null:
		return
	var d := Vector3(q.x - here.x, 0.0, q.z - here.z)
	if d.length() < 0.05:
		return
	var dir := _safe_dir(here, d.normalized())
	if dir != Vector3.ZERO:
		_intent.look_yaw = atan2(-dir.x, -dir.z)
		_intent.move = Vector2(0.0, 1.0)


## Abstand zu anderem Personal (nicht ineinander laufen).
## M4.13: dazu vorausschauend – kommen sich zwei Personen entgegen (kleinster Abstand in den nächsten 2 s unter
## MEET_R), weicht jede nach rechts aus (wie auf dem Gehweg); auch vor Spielerfigur und Kameraden.
func _crowd_push(here: Vector3) -> Vector3:
	var push := Vector3.ZERO
	var me := body()
	var vm := Vector3.ZERO
	if me is CharacterBody3D:
		vm = (me as CharacterBody3D).velocity
	elif me != null and me.get("velocity") is Vector3:
		vm = me.get("velocity")
	vm.y = 0.0
	for w in GroundNav.walkers + all:
		var n3: Node3D = null
		var vo := Vector3.ZERO
		if w is GroundCrewBrain:
			var br := w as GroundCrewBrain
			if br == self or not is_instance_valid(br) or br.in_vehicle() != null or br.abstract_mode:
				continue
			if br.body() != null and GroundNav.walkers.has(br.body()):
				continue                       # Figur steht schon in walkers
			var d0 := Vector3(here.x, 0.0, here.z) - Vector3(br.position_now().x, 0.0, br.position_now().z)
			var l0 := d0.length()
			if l0 < CROWD_R and l0 > 0.01:
				push += d0 / l0 * (CROWD_R - l0) * 1.5
			continue
		if not is_instance_valid(w) or w == me or not (w is Node3D) or not (w as Node3D).is_inside_tree() or not (w as Node3D).visible:
			continue
		n3 = w as Node3D
		var v3 = n3.get("velocity")
		if v3 is Vector3:
			vo = v3
		vo.y = 0.0
		var rel := Vector3(here.x - n3.global_position.x, 0.0, here.z - n3.global_position.z)
		var l := rel.length()
		if l > 4.5 or l < 0.01:
			continue
		if l < CROWD_R:
			push += rel / l * (CROWD_R - l) * 1.5
		var vr := vm - vo
		var vv := vr.length_squared()
		if vv < 0.04 or vm.length_squared() < 0.04:
			continue
		var tca := -rel.dot(vr) / vv
		if tca <= 0.0 or tca > 2.0:
			continue
		var miss := (rel + vr * tca).length()
		if miss < MEET_R:
			var f := vm.normalized()
			var right := Vector3(-f.z, 0.0, f.x)
			push += right * (MEET_R - miss) * 1.3 * (1.0 - tca / 2.0)
	return push


## M4.13: Abstand zu fahrenden Wagen, dem Schlepper und geschleppten Maschinen – aus ihrem Fahrweg (GroundTraffic)
## heraus, quer zur Fahrtrichtung (Personen weichen aus, Fahrzeuge halten ohnehin).
func _traffic_push(here: Vector3) -> Vector3:
	var push := Vector3.ZERO
	var h := Vector2(here.x, here.z)
	for n in GroundTraffic._agents.keys():
		var e := GroundTraffic.info(n)
		if e.is_empty() or n == in_vehicle():
			continue
		var cor: Array = e.corridor
		var r: float = float(e.r) + TRAFFIC_CLEAR
		for c in cor:
			var cp := Vector2(float(c[0]), float(c[1]))
			var d := h.distance_to(cp)
			if d < r + 2.0 and d > 0.01:
				var f := VehiclePlanner.fwd(float(c[2]))
				var side := Vector2(-f.y, f.x)
				var sgn := signf((h - cp).dot(side))
				if sgn == 0.0:
					sgn = 1.0
				var w := clampf((r + 2.0 - d) / 2.0, 0.0, 1.0)
				push += Vector3(side.x, 0.0, side.y) * sgn * w * 1.6
	for hs in HangarService.all():
		for a in hs.jobs.keys():
			if not is_instance_valid(a) or (a as Node3D).global_position.distance_to(here) > 25.0:
				continue
			for ob: PackedFloat32Array in GroundTraffic.tow_boxes_of(a, 12.0):
				var d := GroundNav.dist_to(ob, here.x, here.z)
				if d < 1.5:
					var away := Vector3(here.x - ob[0], 0.0, here.z - ob[1])
					if away.length_squared() > 1e-4:
						push += away.normalized() * (1.5 - d)
	return push


## M4.13: Leerlauf (nichts zu tun): aus Fahrwegen treten, zu dem schauen, was auf dem Platz passiert (Maschine in
## Arbeit, fahrender Wagen, Kollege), ab und zu ein paar Schritte am Stellplatz (Vertreten) – nicht wie angewurzelt.
func _idle_behave(dt: float) -> void:
	if abstract_mode or body() == null or in_vehicle() != null:
		return
	var here := position_now()
	var tp := _traffic_push(here) + _prop_push(here)
	if tp.length() > 0.8:
		var dir := _safe_dir(here, tp.normalized())
		if dir != Vector3.ZERO:
			_intent.look_yaw = atan2(-dir.x, -dir.z)
			_intent.move = Vector2(0.0, 1.0)
			_idle_goal = Vector3.INF
			return
	_idle_look_t -= dt
	if _idle_look_t <= 0.0:
		_idle_look_t = 2.0
		_idle_look = _idle_focus(here)
	_idle_step_t -= dt
	if _idle_goal != Vector3.INF:
		if _go_to(_idle_goal, dt) or _idle_step_t < -6.0:
			_idle_goal = Vector3.INF
		return
	if _idle_step_t <= 0.0 and dispatch != null and _flat_dist(here, dispatch.crew_spawn) < IDLE_HOME_R:
		# deterministisch: Versatz aus Name und Board-Uhr
		var k := hash(crew_name()) + int(_board().clock_s * 10.0) if _board() != null else hash(crew_name())
		var ang := float(posmod(k, 360)) * PI / 180.0
		var rad := 0.5 + float(posmod(k / 7, 10)) * 0.08
		var g: Vector3 = dispatch.crew_spawn + Vector3(cos(ang), 0.0, sin(ang)) * rad
		g.y = WorldGround.height_at(g.x, g.z)
		_idle_step_t = IDLE_STEP_S + float(posmod(k / 13, 8))
		if GroundNav.clear_at(GroundNav.obstacles([], true), g.x, g.z, GroundNav.CREW_CLEAR):
			_idle_goal = g
			return
	if _idle_look != Vector3.INF:
		var d := _idle_look - here
		if Vector2(d.x, d.z).length() > 0.5:
			var want := atan2(-d.x, -d.z)
			_intent.look_yaw = rotate_toward(_intent.look_yaw, want, IDLE_TURN * dt)


## Wohin schaut einer, der nichts zu tun hat? Fahrender Wagen in der Nähe, sonst Maschine mit offener Arbeit, sonst
## der nächste Kollege (Plausch).
func _idle_focus(here: Vector3) -> Vector3:
	var best := Vector3.INF
	var bd := 45.0
	for n in GroundTraffic._agents.keys():
		if is_instance_valid(n) and not GroundTraffic.info(n).is_empty():
			var d := _flat_dist((n as Node3D).global_position, here)
			if d < bd:
				bd = d
				best = (n as Node3D).global_position
	if best != Vector3.INF:
		return best
	var b := _board()
	if b != null:
		bd = 60.0
		for j: GroundJob in b.open_jobs():
			var a := j.aircraft()
			if a != null:
				var d := _flat_dist(a.global_position, here)
				if d < bd:
					bd = d
					best = a.global_position
	if best != Vector3.INF:
		return best
	bd = 12.0
	for br in all:
		if br != self and is_instance_valid(br) and br.body() != null and br.in_vehicle() == null:
			var d := _flat_dist(br.position_now(), here)
			if d < bd:
				bd = d
				best = br.position_now()
	return best


func _place(p: Vector3) -> void:
	sim_pos = p
	if in_vehicle() != null:
		return
	var bd := body()
	if bd != null and is_instance_valid(bd):
		bd.global_position = p
		if bd is CharacterBody3D:
			bd.velocity = Vector3.ZERO


func _speed() -> float:
	var r := _board().rules
	return r.walk_speed * (r.crate_speed_mul if _carrying else 1.0)


## Gehzeit wie in der vollen Darstellung: über SPRINT_FROM m (in Eile HURRY_FROM m) Sprint,
## danach Gehen.
func _walk_time(d: float) -> float:
	var walk_last := HURRY_FROM if hurry() else SPRINT_FROM
	if _carrying or d <= walk_last:
		return d / _speed()
	return (d - walk_last) / SPRINT_SPEED + walk_last / _speed()


## M3.18 (G1): zum Helferplatz gehen (Sim-LOD: hinsetzen), dort zur Maschine schauen.
func _help_move(a: Aircraft, dt: float) -> void:
	if _help_goal == null:
		_help_goal = _help_spot(a)
	var arrived := false
	if abstract_mode:
		_place(_help_goal)
		arrived = true
	elif _help_done.is_finite() and _flat_dist(position_now(), _help_done) < 0.5:
		arrived = true                   # M4.13: schon da (Ziel im Saum: Wegsuche lieferte die letzte freie Stelle)
	else:
		state = State.TRAVEL
		arrived = _go_to(_help_goal, dt)
		_help_done = position_now() if arrived else Vector3.INF
	if arrived:
		state = State.IDLE
		var d := a.global_position - position_now()
		if Vector2(d.x, d.z).length() > 0.1:
			_intent.look_yaw = atan2(-d.x, -d.z)


func _face(j: GroundJob) -> void:
	var a := j.aircraft()
	if a == null:
		return
	var d := a.global_position - position_now()
	if Vector2(d.x, d.z).length() > 0.1:
		_intent.look_yaw = atan2(-d.x, -d.z)


func _truck_pos() -> Vector3:
	if dispatch != null:
		return dispatch.truck_pos
	return position_now()


func _cart_pos(a: Aircraft, hatch: Vector3, r: GroundRules) -> Vector3:
	if dispatch != null and dispatch.has_cart_pos:
		return dispatch.cart_pos
	return hatch + _away(a, hatch) * r.crate_walk_m


func _repair_pos(j: RepairJob, a: Aircraft) -> Vector3:
	var pt := j.point(&"repair", _board().rules)
	if pt != "":
		return a.service_point(pt)
	return a.global_transform * Vector3(1.2, 0.0, 4.0)       # Heck (+Z), seitlich


func _rough_pos(j: GroundJob) -> Vector3:
	var a := j.aircraft()
	if a == null:
		return position_now()
	if j is RefuelJob and j.current_step() == &"bring" and j.source_node != null and is_instance_valid(j.source_node) \
			and not j.source_in_reach(_board().rules):
		return j.source_node.global_position
	if j is RefuelJob and j.current_step() == &"bring" and not _board().rules.truck_at_spot and j.source_node == null:
		return _truck_pos()
	return a.global_position


## Waagerechte Richtung vom Flugzeug weg (seitlich des Servicepunkts).
## Paket 14: Halteplatz für Tankwagen (cart = false) bzw. Munitionswagen an der Seite zur
## Fahrspur (dispatch.vehicle_spot), sonst wie bisher vom Servicepunkt weg.
## M3.17 (F9): Fahrt zum Halteplatz an a mit Anfahrt (dispatch.vehicle_approach).
func _spot_leg(v: GroundVehicle, a: Aircraft, p: Vector3, cart: bool) -> Dictionary:
	var leg := {drive = v, pos = _vehicle_spot(a, p, cart)}
	if dispatch != null and dispatch.has_method("vehicle_approach"):
		leg.approach = dispatch.vehicle_approach(a, cart)
		if not leg.approach.is_empty():
			var ad: Vector3 = leg.pos - leg.approach[-1]
			ad.y = 0.0
			if ad.length_squared() > 1.0:
				leg.align = ad.normalized()
	return leg


func _vehicle_spot(a: Aircraft, p: Vector3, cart: bool) -> Vector3:
	if dispatch != null and dispatch.has_method("vehicle_spot"):
		var v = dispatch.vehicle_spot(a, cart)
		if v is Vector3:
			return v
	return p + _away(a, p) * (CART_PARK if cart else TRUCK_PARK)


func _away(a: Aircraft, p: Vector3) -> Vector3:
	var d := p - a.global_position
	d.y = 0.0
	if d.length_squared() < 0.01:
		d = a.global_transform.basis.x
		d.y = 0.0
	return d.normalized()


# --- Propellerzone ----------------------------------------------------------------

## Dreht der Propeller (Motor läuft und Pilot sitzt drin, Gas oder Fahrt)?
static func prop_danger(a: Aircraft) -> bool:
	if a == null or not is_instance_valid(a) or a.flight == null or a.flight.engine == null:
		return false
	if not a.flight.engine.running or a.damage.is_destroyed:
		return false
	return a.pilot_seat.is_human_occupied() or a.flight.engine.throttle_actual > PROP_THROTTLE \
		or a.seat_speed() > 0.5


## Ist die Propellerzone von a frei von Bodenpersonal? (Haken für AirfieldPhases / Start)
static func zone_clear(a: Aircraft) -> bool:
	var e := a.service_point(ServiceMarkers.SVC_ENGINE)
	for br in all:
		if is_instance_valid(br) and _flat_dist(br.position_now(), e) < PROP_ZONE:
			return false
	return true


static func _flat_dist(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()


## Steht die Figur in der Zone eines drehenden Propellers, geht sie raus; ihre Jobs an dieser
## Maschine gibt sie frei. Rückgabe: true = mit Ausweichen beschäftigt.
func _avoid_props(dt: float) -> bool:
	if in_vehicle() != null:
		return false
	var b := _board()
	var j := b.get_job(job_id)
	if j != null and prop_danger(j.aircraft()):
		_drop_focus()
		for oj: GroundJob in b.open_jobs(j.aircraft()):
			if oj.worker == _worker_node() and oj.id != hose_job:
				b.release(oj.id, _worker_node())     # M4.7: den Schlauch-Auftrag behält er (wartet)
	var here := position_now()
	for a in _danger_aircraft():
		var e: Vector3 = a.service_point(ServiceMarkers.SVC_ENGINE)
		if _flat_dist(here, e) < PROP_ZONE + 0.5:
			state = State.CLEAR
			var out := Vector3(here.x - e.x, 0.0, here.z - e.z)
			if out.length_squared() < 0.01:
				out = a.global_transform.basis.x
			var goal := e + out.normalized() * (PROP_ZONE + 1.5)
			goal.y = here.y
			if abstract_mode or body() == null:
				_place(goal)
			else:
				_go_to(goal, dt)
			return true
	return false


func _danger_aircraft() -> Array:
	var out := []
	var seen := {}
	var src: Array = []
	if dispatch != null:
		src = dispatch._watched()
	var b := _board()
	for j: GroundJob in b.jobs.values():
		src.append(j.target)
	for a in src:
		if a is Aircraft and not seen.has(a) and prop_danger(a):
			seen[a] = true
			out.append(a)
	return out


func _prop_push(here: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for a in _danger_aircraft():
		var e: Vector3 = a.service_point(ServiceMarkers.SVC_ENGINE)
		var d := Vector3(here.x - e.x, 0.0, here.z - e.z)
		var l := d.length()
		if l < PROP_ZONE + 3.0 and l > 0.01:
			push += d / l * (PROP_ZONE + 3.0 - l)
	return push


# --- Sim-LOD ----------------------------------------------------------------------

func _update_lod() -> void:
	var want: bool
	if force_mode >= 0:
		want = force_mode == 1
	else:
		want = true
		var here := position_now()
		for p in _player_positions():
			if here.distance_to(p) <= LOD_RANGE:
				want = false
				break
	if body() == null:
		want = true
	if want != abstract_mode:
		abstract_mode = want
		_leg_left = -1.0
		var bd := body()
		if bd != null and is_instance_valid(bd):
			bd.set_physics_process(not abstract_mode)


func _player_positions() -> Array:
	if player_probe.is_valid():
		return player_probe.call()
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	return [cam.global_position] if cam != null else []


func _board() -> JobBoard:
	if board != null and is_instance_valid(board):
		return board
	if _board_fixed:
		return null           # zugewiesener Board ist weg: nichts tun
	return JobBoard.current


# --- Fahrzeuge (Paket 7b) ------------------------------------------------------

func _run_drive(leg: Dictionary, dt: float) -> void:
	var v: GroundVehicle = leg.drive
	var r := _board().rules
	if v == null or not is_instance_valid(v):
		_legs.pop_front()
		return
	if in_vehicle() != v:
		if in_vehicle() != null:
			_exit_vehicle()
			return
		if v.driver_seat.controller != null and v.driver_seat.controller != self:
			_step_aside(dt)                            # jemand anderes fährt: warten (nicht im Fahrweg)
			return
		# M4.7 (Feedback 20-37-52): nie mit angekoppeltem oder ausgelegtem Schlauch losfahren – erst
		# einrollen; hängt er noch an einer Maschine, warten (dort koppelt der Halter ab)
		var vh = v.get("hose")
		if vh is FuelHose and not vh.stowed:
			if vh.is_coupled():
				if not _hose_wait_said:
					_hose_wait_said = true
					_report("Schlauch hängt noch an %s – warte aufs Abkoppeln" % _name_of(vh.coupled_to))
				_step_aside(dt)
				return
			_legs.push_front({pos = vh.reel_position(), wait = 0.0, teleport = false, stow = v})
			_leg_left = -1.0
			return
		_hose_wait_said = false
		var entry := v.driver_seat.entry_position()
		if not abstract_mode and body() != null and not _go_to(entry, dt):
			return
		if abstract_mode or body() == null:
			if _leg_left < 0.0:
				_leg_left = _walk_time(_nav_len(position_now(), entry))
			_leg_left -= dt
			travel_time += dt
			if _leg_left > 0.0:
				return
			_place(entry)
		_leg_left = -1.0
		if not _enter(v.driver_seat):
			_legs.pop_front()
		else:
			_reroute(v)
		return
	travel_time += dt
	if abstract_mode:
		if _leg_left < 0.0:
			_leg_left = r.mount_s + _flat_dist(v.global_position, leg.pos) / maxf(r.truck_speed, 0.1)
		_leg_left -= dt
		if _leg_left > 0.0:
			return
		var dir: Vector3 = leg.pos - v.global_position
		v.place(leg.pos, atan2(-dir.x, -dir.z) if Vector2(dir.x, dir.z).length() > 0.1 else v.heading)
		_leg_left = -1.0
		_drive_goal = null
		_legs.pop_front()
		_after_drive()
		return
	if VehicleNav.enabled and not leg.get("via", false) and not leg.get("nav_fallback", false):
		_vnav_drive(v, leg, dt)
		return
	_drive_goal = leg.pos
	_drive_align = leg.get("align")
	if leg.get("via", false):
		if _flat_dist(v.global_position, leg.pos) <= float(leg.get("r", VIA_ARRIVE)):
			_legs.pop_front()
		return
	if _flat_dist(v.global_position, leg.pos) <= DRIVE_ARRIVE and v.seat_speed() < 0.3:
		_drive_goal = null
		_legs.pop_front()
		_after_drive()


## Nach der Fahrt: aussteigen, wenn als Nächstes nicht weitergefahren/befüllt wird.
func _after_drive() -> void:
	if _legs_need_exit():
		_exit_vehicle()


func _legs_need_exit() -> bool:
	return _legs.is_empty() or not (_legs[0].has("drive") or _legs[0].has("fill"))


## Tankwagen am Lager befüllen (FuelTruck.fill_from, Mengen-Erhalt bei Strang H).
func _run_fill(leg: Dictionary, dt: float) -> void:
	var v = leg.fill
	travel_time += dt
	var got: float = v.fill_from(leg.src, leg.grade, dt)
	var have: float = v.tank.available(leg.grade)
	if have >= leg.need - 0.5 or v.tank.space() <= 0.5 or got <= 0.0:
		_legs.pop_front()
		_after_drive()


func _depot_fill_pos(truck: GroundVehicle, depot: FuelSource) -> Vector3:
	var p = depot.get("position")
	var dp: Vector3 = p if p is Vector3 else truck.global_position
	var d := truck.global_position - dp
	d.y = 0.0
	if d.length_squared() < 0.01:
		d = Vector3.RIGHT
	return dp + d.normalized() * DEPOT_FILL_DIST


func _enter(s: Seat) -> bool:
	var ch := body()
	if ch == null:
		return s.controller == null and s.possess(self)
	if SeatService.current != null:
		return SeatService.current.request_enter(peer_id, ch, s) == SeatService.Result.OK
	var cs: Seat = ch.get("crew_seat")
	if s.controller != null:
		return false
	cs.release()
	s.possess(self)
	if ch.has_method("on_entered_seat"):
		ch.call("on_entered_seat", s)
	else:
		ch.visible = false
	return true


func _exit_vehicle() -> bool:
	var v := in_vehicle()
	if v == null:
		return true
	_drive_goal = null
	if v.seat_speed() < Seat.MAX_SWITCH_SPEED:
		_vnav_reset(v)
	if v.seat_speed() >= Seat.MAX_SWITCH_SPEED:
		return false
	var ch := body()
	if ch != null and SeatService.current != null:
		var ok := SeatService.current.request_exit(peer_id, v.driver_seat) == SeatService.Result.OK
		if ok:
			sim_pos = ch.global_position
		return ok
	var pos := v.driver_seat.entry_position()
	v.driver_seat.release()
	if ch != null:
		(ch.get("crew_seat") as Seat).possess(self)
		if ch.has_method("on_exited_seat"):
			ch.call("on_exited_seat", v.driver_seat, pos)
		else:
			ch.visible = true
			ch.global_position = pos
	sim_pos = pos
	return true


## Folgen: in FOLLOW_DIST hinter dem Ziel bleiben.
func _follow(dt: float) -> void:
	var t := command_target as Node3D
	if t == null or not is_instance_valid(t):
		command_kind = Command.FULL_SERVICE
		command_target = null
		return
	state = State.TRAVEL
	if in_vehicle() != null:
		_exit_vehicle()
		return
	var tp := t.global_position
	if _flat_dist(position_now(), tp) > FOLLOW_DIST:
		var d := position_now() - tp
		d.y = 0.0
		_go_to(tp + d.normalized() * (FOLLOW_DIST - 0.5), dt)
	else:
		state = State.IDLE


# --- M4.7: Schlauch-Auftrag (Tankwart endgültig) ----------------------------------

static func _is_truck_hose_job(j: GroundJob) -> bool:
	return j is RefuelJob and j.dest_source == null and j.source_node != null \
		and is_instance_valid(j.source_node) and j.source_node.get("hose") is FuelHose


## Offener Schlauch-Auftrag dieses Personals (null = keiner bzw. schon fertig/abgebrochen).
func _hose_job_obj() -> RefuelJob:
	var b := _board()
	if b == null or hose_job == 0:
		return null
	var j = b.get_job(hose_job)
	return j as RefuelJob if j is RefuelJob and (j as RefuelJob).is_open() else null


## Schlauch-Auftrag treibt das Denken: Arbeit an derselben Maschine darf vorgehen, sonst zurück zum
## Auftrag (Anspruch neu nehmen); bei drehendem Propeller sicher warten und einmal funken.
## Rückgabe: true = in diesem Takt erledigt (Warten).
func _hose_think(dt: float) -> bool:
	var hj := _hose_job_obj()
	if hj == null:
		return false
	var b := _board()
	var a := hj.aircraft()
	var st := hj.current_step()
	var needs_me := not hj.autonomous(st, b.rules) or b.rules.pump_watch
	if needs_me and a != null and prop_danger(a) and not _cap_safe(a):
		if not prop_wait:
			prop_wait = true
			hj.wait_note = "wartet: Propeller läuft"
			if not _prop_said:
				_prop_said = true
				channel = &"fuel"
				_report("%s – Motor aus zum Abkoppeln, Propeller läuft" % (
					"Tank voll" if hj.fill_reached() else "Tanken unterbrochen"))
		if hj.worker == null or not is_instance_valid(hj.worker):
			b.claim(peer_id, hj.id, _worker_node())
		state = State.IDLE
		if a != null:
			_help_goal = _watch_spot(a)    # neben der Maschine, außerhalb der Propellerzone
			_help_move(a, dt)
		return true
	if prop_wait:
		prop_wait = false
		_prop_said = false
		hj.wait_note = ""
		_help_goal = null
	var cur := b.get_job(job_id)
	if cur != null and cur != hj and cur.is_open() and cur.target == hj.target and cur.worker == _worker_node():
		return false                     # andere Arbeit an derselben Maschine läuft weiter
	if hj.worker != _worker_node():
		if hj.worker != null and is_instance_valid(hj.worker):
			return false                 # (z. B. Spieler koppelt selbst ab)
		if not b.claim(peer_id, hj.id, _worker_node()):
			return false
	if job_id != hj.id:
		_drop_focus(false)
		job_id = hj.id
	hj.hold_until = 0.0
	_idle_t = 0.0
	_work_on(hj, dt)
	return true


## „Sicheres Abkoppeln“: Stutzen klar außerhalb der Propellerzone, Maschine steht, Motor im Leerlauf.
func _cap_safe(a: Aircraft) -> bool:
	var cap := a.service_point(ServiceMarkers.SVC_FUEL_CAP)
	var e := a.service_point(ServiceMarkers.SVC_ENGINE)
	return _flat_dist(cap, e) >= PROP_ZONE + 1.0 and a.seat_speed() < 0.3 \
		and a.flight.engine.throttle_actual <= PROP_THROTTLE


## Beim Pumpen an der Maschine bleiben (Helferplatz am Stutzen), Blick zur Maschine.
func _watch_pump(j: GroundJob, dt: float) -> void:
	var a := j.aircraft()
	if a == null:
		return
	_help_goal = _watch_spot(a)
	_help_move(a, dt)


## Wartestelle neben der Maschine auf der Stutzenseite, sicher außerhalb der Propellerzone (sonst hielte
## sie die KI-Maschine am Boden fest: GroundCrewBrain.zone_clear).
func _watch_spot(a: Aircraft) -> Vector3:
	var p := _help_spot(a)
	var e := a.service_point(ServiceMarkers.SVC_ENGINE)
	var d := Vector3(p.x - e.x, 0.0, p.z - e.z)
	if d.length() < PROP_ZONE + 1.5:
		if d.length_squared() < 0.01:
			d = a.global_transform.basis.z
		d.y = 0.0
		p = e + d.normalized() * (PROP_ZONE + 1.5)
		p.y = WorldGround.height_at(p.x, p.z)
	return p


## Auftrag fertig/abgebrochen: Schlauch einrollen (falls ausgelegt und nicht schon jemand dran).
## Der Wagen gehört danach zum Stellplatz (vorgemerkter Auftrag fährt ihn direkt weiter).
func _start_stow() -> bool:
	var tr = _hose_truck
	if tr == null or not is_instance_valid(tr):
		return false
	if dispatch != null and dispatch.has_method("mark_return"):
		dispatch.mark_return(tr)
	var h = tr.get("hose")
	if not (h is FuelHose) or h.stowed or h.is_coupled():
		return false
	if tr.driver_seat.controller != null and tr.driver_seat.controller != self:
		return false
	if _tidy_claimed(tr):
		return false
	_drop_focus(false)
	_legs = [{pos = h.reel_position(), wait = 0.0, teleport = false, stow = tr}]
	_leg_for = "hose"
	_leg_left = -1.0
	return true


## Schlauch-Auftrag beendet: frei; vorgemerkten Befehl jetzt ausführen.
func _end_hose() -> void:
	var after := _after_hose
	_clear_hose()
	if not after.is_empty() and Authority.is_server():
		var t = after[1]
		if t == null or is_instance_valid(t):
			if dispatch != null and dispatch.has_method("run_deferred"):
				dispatch.run_deferred(self, after[0], t, after[2])
			else:
				command(after[0], t, after[2])


func _clear_hose() -> void:
	var hj := _hose_job_obj()
	if hj != null:
		hj.wait_note = ""
	hose_job = 0
	_hose_truck = null
	_hose_aircraft = null
	_after_hose = []
	prop_wait = false
	_prop_said = false


## Eigene Ansprüche freigeben (Befehl, Pause); laufendes Pumpen bleibt beim Job.
func _release_mine() -> void:
	var b := _board()
	if b == null:
		return
	for j: GroundJob in b.open_jobs():
		if j.for_worker == self:
			j.for_worker = null
		if j.worker == _worker_node() and not j.autonomous(j.current_step(), b.rules):
			b.release(j.id, _worker_node())


# --- M4.13 Boden-KI: Fahren mit Wegsuche (VehiclePlanner), Fahrer (VehicleDriver) und Verkehr (GroundTraffic) ---

## M4.13 Personal: Drehen beim Gehen (rad/s), langsamer ab ARRIVE_SLOW m vor dem Ziel, Ausweichen entgegenkommender
## Personen (kleinster Abstand, m), Abstand zu Fahrwegen (m), Leerlauf (Schritte alle IDLE_STEP_S s, Blick drehen rad/s).
const WALK_TURN := 7.0
const ARRIVE_SLOW := 1.2
const MEET_R := 0.9
const TRAFFIC_CLEAR := 1.0
const IDLE_STEP_S := 9.0
const IDLE_TURN := 2.5
var _walk_dir := Vector3.ZERO
var _idle_goal := Vector3.INF
var _idle_look := Vector3.INF
var _idle_look_t := 0.0
var _idle_step_t := IDLE_STEP_S
var _side_job_id := 0
var _side_pick := false
## Zwischenarbeiten an anderen Maschinen (Tests/Diagnose).
var side_jobs := 0


## Darf das Personal mit Auftrag an einer Maschine dort, wo alles verteilt ist, anderswo helfen? Nicht mit Schlauch
## an der Maschine (Tankwart bleibt), nicht in Pause/Folgen, nicht bei Einzelbefehlen.
func _side_allowed() -> bool:
	return hose_job == 0 and command_kind in [Command.FULL_SERVICE, Command.QUICK_SERVICE, Command.FUEL_ONLY, Command.AMMO_ONLY, Command.REPAIR]


func _pick_side_job() -> GroundJob:
	_side_pick = true
	var j := _pick_job()
	_side_pick = false
	if j != null:
		if j.target == command_target:
			return j
		_side_job_id = j.id
		side_jobs += 1
		_report("Hier ist alles verteilt – helfe solange an %s" % _name_of(j.target))
	return j


## Nach so vielen Sekunden Warten vor einem stehenden Hindernis bzw. Wagen neu planen; Verklemmung: der Nachrangige
## plant nach VNAV_DEADLOCK_S mit dem anderen als Hindernis, findet er keinen Weg, setzt er auf seiner Spur zurück.
const VNAV_STATIC_S := 1.2
const VNAV_VEHICLE_S := 3.0
const VNAV_DEADLOCK_S := 0.8
const VNAV_PERSON_S := 8.0
const VNAV_AIRCRAFT_S := 20.0
const VNAV_MAX_REPLANS := 6
const VNAV_RETRY_S := 1.5
const VNAV_CRUMBS := 80
const VNAV_STUCK_S := 25.0
var _vstuck_t := 0.0
const VNAV_TOW_WAIT_S := 90.0
var _vtow_wait := 0.0
## Diagnose: wer gerade blockiert („“ = frei).
var vnav_block := ""
var _vplan: VehiclePlanner = null
var _vleg = null
var _vdrv: VehicleDriver = null
var _vfail := 0
var _vreplans := 0
var _vwait_t := 0.0
var _vretry_t := 0.0
var _vcrumbs := PackedFloat32Array()
var _vretreat_from: Node = null
var _vretreat_wait := 0.0
var _vgoal := Vector3.INF
var _vcirc_for: Node = null
var _vcirc_off := PackedFloat32Array()
var _vcirc_r := 1.3
var _vextra: Array = []
## Messwerte (Tests/Diagnose): Pläne, Neuplanungen, Rückfälle auf die alte Fahrweise, Zurücksetzen.
var vnav_stats := {plans = 0, replans = 0, fallbacks = 0, retreats = 0, last_reason = ""}


func _vnav_active() -> bool:
	return VehicleNav.enabled and _vleg != null and not _legs.is_empty() and _legs[0] == _vleg \
		and not (_vleg as Dictionary).get("nav_fallback", false)


## Zielrichtung einer Fahrt: Halteplatz an der Maschine (align = Richtung des Einlaufs, parallel zur Maschine), Stellplatz
## (Richtung wie aufgestellt), sonst egal (NAN).
func _goal_yaw_for(leg: Dictionary) -> float:
	var al = leg.get("align")
	if al is Vector3 and Vector2(al.x, al.z).length() > 0.1:
		return atan2(-al.x, -al.z)
	var v = leg.get("drive")
	if dispatch != null and dispatch.has_method("home_yaw_of") and v is GroundVehicle:
		var h: Vector3 = dispatch.home_of(v)
		if _flat_dist(h, leg.pos) < 0.5:
			return dispatch.home_yaw_of(v)
	return NAN


func _vnav_reset(v: Node = null) -> void:
	if _vplan != null:
		VehicleNav.cancel(_vplan)
	_vplan = null
	_vdrv = null
	_vleg = null
	_vwait_t = 0.0
	_vretreat_from = null
	_vextra = []
	if v != null:
		GroundTraffic.withdraw(v)


func _vnav_request(v: GroundVehicle, leg: Dictionary) -> void:
	var ex: Array = [v]
	if body() != null:
		ex.append(body())
	var p := VehicleNav.plan_for(v, leg.pos, float(leg.get("goal_yaw", NAN)), ex, vehicle_label(v))
	p.dyn.append_array(_vextra)
	if dispatch != null and dispatch.has_method("home_of") and _flat_dist(dispatch.home_of(v), leg.pos) < 0.5:
		# Stellplatz (Bucht im Splitterschutzwall): etwas schräg oder versetzt ist in Ordnung – wie ein Fahrer einparkt
		p.goal_tol = 1.5
		p.yaw_tol = deg_to_rad(25.0)
	# nach gescheiterten Versuchen: länger und gieriger suchen, Ziellage lockerer (erst schräg, dann Richtung egal)
	if _vfail >= 1:
		p.max_expand = 9000
		p.goal_tol = maxf(p.goal_tol, 2.0)
		p.yaw_tol = maxf(p.yaw_tol, deg_to_rad(40.0))
	if _vfail >= 2:
		p.goal_yaw = NAN
		p.goal_tol = 3.0
	_vplan = VehicleNav.submit(p)
	vnav_stats.plans += 1


## Fahrt-Weg leg mit dem Wagen v (Fahrer sitzt): planen, fahren, ankommen.
func _vnav_drive(v: GroundVehicle, leg: Dictionary, dt: float) -> void:
	_drive_goal = leg.pos
	_drive_align = null
	if _vleg != leg:
		_vnav_reset(v)
		_vleg = leg
		_vfail = 0
		_vreplans = 0
		_vtow_wait = 0.0
		_vcrumbs = PackedFloat32Array()
	if _vdrv == null:
		if _vretry_t > 0.0:
			_vretry_t -= dt
			return
		if _vplan == null:
			var gy := float(leg.get("goal_yaw", NAN))
			var here_ok := _flat_dist(v.global_position, leg.pos) <= DRIVE_ARRIVE and (is_nan(gy) or absf(wrapf(v.heading - gy, -PI, PI)) < 0.35)
			if here_ok and v.seat_speed() < 0.3:
				_vnav_arrive(v)
				return
			_vnav_request(v, leg)
		VehicleNav.pump()
		if not _vplan.done():
			return
		if OS.has_environment("VNAVDBG"):
			print("[%d] VNAV %s: %s Länge %.1f m, %d Knoten, %d Einheiten, Ziel verschoben %s, Start %s -> Ziel %s (Richtung %.0f°) %s" % [
				Engine.get_physics_frames(), vehicle_label(v), "ok" if _vplan.ok() else "FEHLER", _vplan.length, _vplan.expanded, _vplan.work, _vplan.goal_moved,
				v.global_position.snapped(Vector3.ONE * 0.1), (leg.pos as Vector3).snapped(Vector3.ONE * 0.1),
				rad_to_deg(float(leg.get("goal_yaw", NAN))), _vplan.fail_reason])
		if _vplan.ok():
			_vdrv = VehicleDriver.new(v, _vplan)
			_vgoal = _vplan.goal_p
			_vplan = null
			_vretreat_from = null
			_vextra = []
			return
		vnav_stats.last_reason = _vplan.fail_reason
		_vplan = null
		if _vextra.size() > 0:
			# mit dem Blockierer als Hindernis kein Weg: auf der eigenen Spur zurücksetzen (Platz machen); sonst später
			# ohne ihn neu versuchen (zählt nicht als Fehlschlag – der Weg ist nur gerade besetzt)
			_vextra = []
			if _vnav_retreat(v):
				return
			_vretreat_from = null
			_vretry_t = VNAV_RETRY_S
			return
		if not GroundTraffic.tow_boxes([]).is_empty() and _vtow_wait < VNAV_TOW_WAIT_S:
			# ein Schleppweg liegt quer: warten, bis er frei ist (zählt nicht als Fehlschlag)
			_vtow_wait += VNAV_RETRY_S * 2.0
			_vretry_t = VNAV_RETRY_S * 2.0
			return
		_vfail += 1
		if _vfail >= 3:
			_vnav_fallback(v, leg, "kein Weg (%s)" % vnav_stats.last_reason)
			return
		_vretry_t = VNAV_RETRY_S * 0.3
		return
	if _vdrv.finished:
		if absf(v.speed) > 0.08:
			return                      # erst stehen, dann aussteigen
		if _vretreat_from != null:
			# zurückgesetzt: warten, bis der andere vorbei ist (sein restlicher Weg nicht mehr hier), dann neu planen
			var o := _vretreat_from
			_vretreat_wait += dt
			var here := Vector2(v.global_position.x, v.global_position.z)
			if is_instance_valid(o) and _vretreat_wait < 45.0 and (o as Node3D).global_position.distance_to(v.global_position) < 40.0 \
					and GroundTraffic.on_route(o, here, v.body_length * 0.5 + 3.5):
				return
			_vretreat_from = null
			_vretreat_wait = 0.0
			_vdrv = null
			return
		if _flat_dist(v.global_position, leg.pos) <= DRIVE_ARRIVE + 0.6 or _flat_dist(v.global_position, _vgoal) <= DRIVE_ARRIVE:
			_vnav_arrive(v)            # am Ziel bzw. an der nächsten freien Stelle davor (Ziel war belegt)
		else:
			_vdrv = null            # Ende des Wegs, aber nicht am Ziel (verschobenes Ziel): neu planen
			_vnav_replan(v, "Ende, nicht am Ziel")
		return
	if _vdrv.need_replan:
		_vnav_replan(v, _vdrv.replan_reason)
		return
	# schon praktisch am Ziel (nah, ungefähr ausgerichtet, langsam): ankommen statt eine Schleife zu Ende zu fahren
	if _vretreat_from == null and _vdrv.remaining() > 3.0 and v.seat_speed() < 0.6:
		var gy2 := float(leg.get("goal_yaw", NAN))
		if _flat_dist(v.global_position, leg.pos) <= DRIVE_ARRIVE and (is_nan(gy2) or absf(wrapf(v.heading - gy2, -PI, PI)) < 0.6):
			if absf(v.speed) <= 0.08:
				_vnav_arrive(v)
			else:
				_vdrv.stop_at = 0.0


func _vnav_replan(v: GroundVehicle, why: String, count := true) -> void:
	if OS.has_environment("VNAVDBG"):
		print("VNAV %s neu planen: %s (bei %s, Rest %.1f m, quer %.1f m, v %.1f)" % [vehicle_label(v), why, v.global_position.snapped(Vector3.ONE * 0.1),
			_vdrv.remaining() if _vdrv != null else -1.0, _vdrv.cross if _vdrv != null else -1.0, v.speed])
	if count:
		_vreplans += 1
	vnav_stats.replans += 1
	vnav_stats.last_reason = why
	_vdrv = null
	if _vreplans > VNAV_MAX_REPLANS and _vleg != null:
		_vnav_fallback(v, _vleg, why)


func _vnav_arrive(v: GroundVehicle) -> void:
	if OS.has_environment("VNAVDBG"):
		print("[%d] VNAV %s angekommen bei %s Richtung %.0f° (Ziel %s)" % [Engine.get_physics_frames(), vehicle_label(v), v.global_position.snapped(Vector3.ONE * 0.01), rad_to_deg(v.heading), _vgoal.snapped(Vector3.ONE * 0.01)])
	_drive_goal = null
	_vnav_reset(v)
	_legs.pop_front()
	_after_drive()


## Rückfall: alte Fahrweise (Zwischenpunkte über die Fahrspur, Wegsuche um Hindernisse).
func _vnav_fallback(v: GroundVehicle, leg: Dictionary, why: String) -> void:
	vnav_stats.fallbacks += 1
	print("Bodenpersonal: %s – %s, fahre auf der Fahrspur" % [vehicle_label(v), why])
	leg["nav_fallback"] = true
	_vnav_reset(v)
	var pts := drive_vias(v, v.global_position, v.forward(), leg)
	pts.reverse()
	for q in pts:
		_legs.push_front({drive = v, pos = q.pos, via = true, r = q.r, nav_fallback = true})


## Platz machen: auf der eigenen Spur (Brotkrumen) rückwärts, bis der Grundriss aus dem Fahrweg des anderen heraus ist
## (höchstens 30 m). Rückgabe: Rückweg gestartet.
func _vnav_retreat(v: GroundVehicle) -> bool:
	var other := _vretreat_from
	if other == null or not is_instance_valid(other) or _vcrumbs.size() < 6:
		return false
	var p := VehiclePlanner.new()
	p.hw = maxf(v.body_radius, 1.12)
	p.hl = v.body_length * 0.5
	p._setup_circles()
	var pts := PackedVector3Array([v.global_position])
	var yaws := PackedFloat32Array([v.heading])
	var revs := PackedByteArray([1])
	var n := _vcrumbs.size() / 3
	var dist := 0.0
	var last := Vector2(v.global_position.x, v.global_position.z)
	for k in range(n - 1, -1, -1):
		var x := _vcrumbs[k * 3]
		var z := _vcrumbs[k * 3 + 1]
		var y := _vcrumbs[k * 3 + 2]
		dist += last.distance_to(Vector2(x, z))
		last = Vector2(x, z)
		pts.append(Vector3(x, WorldGround.height_at(x, z), z))
		yaws.append(y)
		revs.append(1)
		var clear := not GroundTraffic.on_route(other, Vector2(x, z), p.hl + 3.5)
		var od := Vector2((other as Node3D).global_position.x - x, (other as Node3D).global_position.z - z).length()
		if (clear and od > p.hl * 2.0 + 4.0) or dist > 45.0:
			break
	if pts.size() < 3:
		return false
	p.path_p = pts
	p.path_yaw = yaws
	p.path_rev = revs
	p.state = VehiclePlanner.State.DONE
	_vdrv = VehicleDriver.new(v, p)
	_vcrumbs = PackedFloat32Array()
	vnav_stats.retreats += 1
	print("Bodenpersonal: %s macht Platz für %s (setzt %.0f m zurück)" % [vehicle_label(v), other.name, dist])
	return true


## Fahr-Eingaben mit dem neuen Fahrer; dazu Verkehr (Vorfahrt, Warten, Verklemmung).
func _vnav_intent(v: GroundVehicle, i: PilotIntent, dt: float) -> void:
	VehicleNav.pump()
	if _vdrv == null:
		# plant (oder wartet auf erneuten Versuch): stehen bleiben
		if absf(v.speed) > 0.06:
			i.brakes = 0.8 if v.speed > 0.0 else 0.0
			i.throttle = 0.6 if v.speed < 0.0 else 0.0
		GroundTraffic.publish(v, GroundTraffic.Cls.VEHICLE, [], PackedFloat32Array(), 1.3, null)
		return
	# Brotkrumen der eigenen Spur (Zurücksetzen bei Verklemmung)
	var n := _vcrumbs.size()
	var gp := v.global_position
	if n < 3 or Vector2(gp.x - _vcrumbs[n - 3], gp.z - _vcrumbs[n - 2]).length() > 1.0:
		if not _vdrv.reversing():
			_vcrumbs.append_array(PackedFloat32Array([gp.x, gp.z, v.heading]))
			if _vcrumbs.size() > VNAV_CRUMBS * 3:
				_vcrumbs = _vcrumbs.slice(3)
	if _vcirc_for != v:
		var pl := VehiclePlanner.new()
		pl.hw = maxf(v.body_radius, 1.12)
		pl.hl = v.body_length * 0.5
		pl._setup_circles()
		_vcirc_for = v
		_vcirc_off = pl._circ_off
		_vcirc_r = pl._circ_r
	var look := v.speed * v.speed / (2.0 * VehicleDriver.A_DEC) + v.body_length * 0.5 + GroundTraffic.LOOK_EXTRA
	var cor := _vdrv.corridor(look)
	var ex: Array = []
	if body() != null:
		ex.append(body())
	var res := GroundTraffic.check(v, GroundTraffic.Cls.VEHICLE, cor, _vcirc_off, _vcirc_r, ex)
	_vdrv.stop_at = res.stop_at
	_vdrv.v_limit = res.v_limit
	var blocked: bool = res.stop_at < 2.5 and absf(v.speed) < 0.4
	vnav_block = "%s %s" % [res.kind, (res.blocker as Node).name if res.blocker != null and is_instance_valid(res.blocker) else "-"] if blocked else ""
	var waiting_for: Node = res.blocker if blocked else null
	GroundTraffic.publish(v, GroundTraffic.Cls.VEHICLE, cor, _vcirc_off, _vcirc_r, waiting_for, _vdrv.route())
	_mover_block = blocked and res.kind in [&"person", &"aircraft", &"tow"]
	if blocked and _vretreat_from == null:
		_vwait_t += dt
		var limit := VNAV_VEHICLE_S
		match res.kind:
			&"static":
				limit = VNAV_STATIC_S
			&"person":
				limit = VNAV_PERSON_S
			&"aircraft":
				limit = VNAV_AIRCRAFT_S
			&"tow":
				limit = VNAV_AIRCRAFT_S
				var tg := _tug_of(res.blocker)
				if tg != null and GroundTraffic.info(tg).get("waiting_for") == v:
					limit = VNAV_DEADLOCK_S       # der Schlepper wartet auf mich: aus dem Schleppweg fahren
			&"vehicle":
				var o: Node = res.blocker
				if o != null and GroundTraffic.mutual(v, o):
					limit = VNAV_DEADLOCK_S if not GroundTraffic.precedes(v, GroundTraffic.Cls.VEHICLE, o, GroundTraffic.cls_of(o)) else INF
				elif res.moving:
					limit = VNAV_VEHICLE_S * 2.0
		if _vwait_t > limit:
			_vwait_t = 0.0
			_vextra = []
			var tgb := _tug_of(res.blocker) if res.kind == &"tow" else null
			if tgb != null:
				_vretreat_from = tgb
				_vextra = _blocker_boxes(tgb)
			elif res.kind == &"vehicle" and res.blocker != null:
				# mit dem anderen (seinem Grundriss und dem Stück Fahrweg davor) als Hindernis neu planen
				_vretreat_from = res.blocker
				_vextra = _blocker_boxes(res.blocker)
			elif res.kind == &"person" and res.blocker != null:
				_vextra = [GroundNav._circle((res.blocker as Node3D).global_position, 0.7)]
			_vnav_replan(v, "wartet auf %s" % res.kind, false)
			if res.kind != &"vehicle" and tgb == null:
				_vretreat_from = null
			if absf(v.speed) > 0.06:
				i.brakes = 0.8 if v.speed > 0.0 else 0.0
				i.throttle = 0.6 if v.speed < 0.0 else 0.0
			return
	elif blocked and _vretreat_from != null:
		# M4.13 (Dauerlauf): beim Zurücksetzen selbst blockiert – nicht ewig warten, sondern neu planen
		_vwait_t += dt
		if _vwait_t > VNAV_VEHICLE_S:
			_vwait_t = 0.0
			_vretreat_from = null
			_vextra = []
			_vnav_replan(v, "Zurücksetzen blockiert (%s)" % res.kind, false)
			return
	elif not blocked:
		_vwait_t = 0.0
	# Wächter: egal warum – wer über VNAV_STUCK_S steht, plant neu (mit dem Blockierer als Hindernis)
	if blocked:
		_vstuck_t += dt
		if _vstuck_t > VNAV_STUCK_S:
			_vstuck_t = 0.0
			_vretreat_from = null
			_vextra = _blocker_boxes(res.blocker) if res.blocker != null and (res.blocker is GroundVehicle or res.blocker is TowTug) else []
			_vnav_replan(v, "steht zu lange (%s)" % res.kind)
			return
	else:
		_vstuck_t = 0.0
	_vdrv.update(i, dt)


## Schlepper, der die Maschine a schleppt (oder null).
func _tug_of(a) -> TowTug:
	if a == null or not is_instance_valid(a):
		return null
	for t in TowTug.all_tugs:
		if is_instance_valid(t) and (t as TowTug).towed == a:
			return t
	return null


## Grundriss und gemeldeter Fahrweg (erste Meter) eines blockierenden Fahrzeugs als Boxen.
func _blocker_boxes(o: Node) -> Array:
	var out := []
	var o3 := o as Node3D
	if o is GroundVehicle:
		out.append(GroundNav._box(o3.global_transform, Vector3.ZERO, Vector2(maxf((o as GroundVehicle).body_radius, 1.12) + 0.2, (o as GroundVehicle).body_length * 0.5 + 0.3)))
	elif o is TowTug:
		out.append(GroundNav._box(o3.global_transform, Vector3(0, 0, 0.05), Vector2(TowTug.SIZE.x * 0.5 + 0.2, TowTug.SIZE.z * 0.5 + 0.3)))
	if o is TowTug and (o as TowTug).towed != null:
		# schleppt: der ganze Schleppweg ist belegt
		out.append_array(GroundTraffic.tow_boxes_of((o as TowTug).towed, 60.0))
	var oi := GroundTraffic.info(o)
	for c in oi.get("corridor", []):
		if float(c[3]) > 10.0:
			break
		out.append(GroundNav._circle(Vector3(float(c[0]), 0, float(c[1])), float(oi.get("r", 1.3))))
	return out
