class_name MatchSetup
extends Node
## M4 (Integration, Paket I – docs/m4_vertrag.md §7, §10): legt alle M4-Dienste einer Partie in fester
## Reihenfolge unter Game an und verdrahtet die Hooks aus §10 (W, A, R). game.gd ruft:
##   1. create(game, terrain_data)       – Dienste (vor Szenario und Bodenbetrieb)
##   2. prepare_ops(ops, nation)         – Platz-Lager der Wirtschaft an den Bodenbetrieb (vor ops.setup)
##   3. attach_ops(ops)                  – Platzfahrzeuge als Bodenziele (VehicleTarget)
##   4. start()                          – Kontingent, Sorties, Funk 5–8, HUD, Planungstisch, Darstellung
##
## Reihenfolge der Dienste (Ids und SimClock-Phasen):
##   SimClock → GroundTargetRegistry → OrdnanceSystem → Economy.setup (Gebäude-Ids in Datei-
##   reihenfolge) → ConvoyService.setup (Kolonnen-Ids) → BuildService.setup (Bautrupps) →
##   MatchDirector.setup → GroundFires.setup (CONVOY 900) → IntelService.setup + seed_start (INTEL 0) →
##   RoleService + RequestBus (COMMANDS 0/1) → RadioReports.attach (REPORTS) → W-Handler (Economy,
##   ConvoyService, BuildService) → OrdnancePlanner (A-Handler) → RoleDesk.create (R-Handler, hüllt
##   W-Handler ein, COMMANDS 10) → je Nation NationAI (BRAINS 0) + SquadronPlanner (BRAINS 1).
##
## Nur der Server legt Zustand an; Darstellung (StructureVisuals, ConvoyVisual, RoadsVisual, Flak)
## hängt unter der Welt.

static var current: MatchSetup = null
## Selbsttest/Partie-Lauf: nächste Partie im Zeitraffer (Sorties ohne Flug, siehe SortieDispatcher).
static var zeitraffer := false
## Selbsttest: Partie-Einstellungen nach der Konfiguration überschreiben {seed, tempo, limit_min}.
static var config_override := {}

const BLUE := Nations.BLUE
const RED := Nations.RED
## Planungstisch: Lage in der ersten Halle von Platz Blau (Halle öffnet nach +X).
const TABLE_OFFSET := Vector3(-7.0, 0.0, 3.0)

var game: Node
var td: TerrainData

var clock: SimClock
var reg: GroundTargetRegistry
var ordnance: OrdnanceSystem
var eco: Economy
var convoys: ConvoyService
var build: BuildService
var director: MatchDirector
var fires: GroundFires
var intel: IntelService
var roles: RoleService
var requests: RequestBus
var radio: RadioReports
var desk: RoleDesk
var ordnance_planner: OrdnancePlanner
var dispatcher: SortieDispatcher
var ais: Array[NationAI] = []
var planners: Array[SquadronPlanner] = []

var structure_visuals: StructureVisuals
var convoy_visual: ConvoyVisual
var roads_visual: RoadsVisual
var flak: FlakBatteries
var table: PlanningTable
## Gefechtsstand (docs/arbeitsplaetze_konzept.md): Lagetisch + Arbeitsplätze in der ersten Halle beider Plätze.
var post: Gefechtsstand
var red_post: Gefechtsstand
var council: Council
var pins: ReconPins
var slips: Laufzettel
## M4.9: Bewaffnungs-Wunschliste (Tafel im Anbau, Blatt am Werkstattbüro).
var wishes: ArmsWishes
var hud: MatchHud
var adapter: RadioRoleAdapter
## KI-Mitspieler als Personen (docs/ki_mitspieler_plan.md, K0–K7): Namen, Orte, Vertretung, Sprechzettel.
var crewmates: CrewRoster
## Piloten-Karriere (docs/piloten_karriere_plan.md): Akten, Fähigkeiten, Bergung, Gefangenschaft, Ehrentafel.
var career: CareerService
## Lokaler Spieler (offline Peer 1).
var peer := 1
## Übergabezettel beim Einsteigen ins Cockpit (RoleService.Policy).
var handover_policy: int = RoleService.Policy.AS_BEFORE
## Zeitraffer ohne echte Flüge (Selbsttest): Sorties wirken abstrakt (SortieDispatcher).
var abstract_flights := false
## Kontingent: entity_id -> schon als Verlust gebucht (je Verlust einmal).
var _lost := {}
var _no_aircraft_msg_t := -1.0
const FEED_REPEAT_S := 90.0
const PLOT_FEED_S := 45.0
## M4.2: derselbe Verband (Plot-Id) höchstens alle PLOT_SAME_S im Meldungsfeld, außer er beginnt zu
## kreisen oder wird größer (vorher: jede Kursänderung eines kreisenden Verbands = neue Zeile, ≈ 6/min).
const PLOT_SAME_S := 120.0
var _plot_fed := {}
var _feed_seen := {}
var _last_plot_feed := -INF
## M4.2: was der Spieler (Blau) im Meldungsfeld sah: [Partie-s, Schlüssel, Priorität, Text]
## (Spielerlebnis-Messung world/match/player_events.gd).
var feed_log: Array = []
## Diagnose/Leistung: M4-Knoten, deren Bildkosten der Leistungstest misst.
var frame_nodes: Array[Node] = []
var _role_channels: Array[RadioChannel] = []


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null
	CrewPlayerController.input_blocked = false
	# Funk 5–8: Kanal -> Empfänger (an den Kanal gebunden) und Lambdas lösen, sonst bleiben die
	# RefCounted-Kanäle in einem Kreis hängen (Leck beim Beenden).
	for ch in _role_channels:
		ch.receiver = Callable()
		for c in ch.answered.get_connections():
			ch.answered.disconnect(c.callable)
		for c in ch.request_sent.get_connections():
			ch.request_sent.disconnect(c.callable)
	_role_channels.clear()
	adapter = null


## Dienste anlegen und verdrahten (Server). parent = Game.
static func create(parent: Node, terrain: TerrainData) -> MatchSetup:
	var m := MatchSetup.new()
	m.name = "Match"
	m.game = parent
	m.td = terrain
	m.abstract_flights = zeitraffer
	parent.add_child(m)
	m._services()
	return m


func _add(n: Node, nm: String) -> Node:
	n.name = nm
	game.add_child(n)
	return n


func _services() -> void:
	MatchRules.load_match_config()
	if config_override.has("seed"):
		MatchRules.match_seed = int(config_override.seed)
	if config_override.has("tempo"):
		MatchRules.tempo = int(config_override.tempo)
	if config_override.has("limit_min"):
		MatchRules.time_limit_min = float(config_override.limit_min)
	CareerRules.load_config()
	if config_override.has("haerte"):
		CareerRules.hardness = int(config_override.haerte)
	clock = _add(SimClock.new(), "SimClock")
	reg = _add(GroundTargetRegistry.new(), "GroundTargets")
	ordnance = _add(OrdnanceSystem.new(), "Ordnance")
	eco = _add(Economy.new(), "Economy")
	convoys = _add(ConvoyService.new(), "Convoys")
	build = _add(BuildService.new(), "Build")
	director = _add(MatchDirector.new(), "MatchDirector")
	fires = _add(GroundFires.new(), "GroundFires")
	intel = _add(IntelService.new(), "Intel")
	roles = _add(RoleService.new(), "Roles")
	requests = _add(RequestBus.new(), "Requests")
	radio = _add(RadioReports.new(), "RadioReports")
	ordnance_planner = _add(OrdnancePlanner.new(), "OrdnancePlanner")
	dispatcher = _add(SortieDispatcher.new(), "SortieDispatcher")
	eco.setup(td, clock)
	convoys.setup(eco, RoadNet.from_terrain(td), clock)
	convoys.set_forest_mask(td)
	build.setup(eco, convoys, clock)
	director.setup(eco, clock)
	fires.setup(clock)
	intel.setup(eco, clock)
	intel.seed_start(td)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, roles.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, requests.tick)
	radio.attach()
	# Handler: erst W, dann A, dann RoleDesk (hüllt W-Handler für Befehlspunkte/Rückgängig ein)
	eco.register_handlers(roles)
	convoys.register_handlers(roles)
	build.register_handlers(roles)
	ordnance_planner.register_handlers(roles)
	desk = RoleDesk.create(game, clock, roles)
	# Gefechtsstand: Lagebesprechung mit Abstimmung (hüllt große Befehle außen ein), Aufklärung steckt, Laufzettel
	var gs := Gefechtsstand.create_services(game, clock, roles, requests)
	council = gs.council
	pins = gs.pins
	slips = gs.slips
	wishes = gs.wishes
	# M4.9: Rückmeldung der Werkstatt an den Piloten (eigener Peer) im Meldungsfeld
	wishes.reported.connect(func(n: int, p: int, text: String):
		if n == BLUE and p == peer:
			_feed(text, &"arms_wish"))
	for n in Nations.COUNT:
		var ai := NationAI.create(n)
		ai.register(clock)
		ais.append(ai)
		var sp := SquadronPlanner.new().setup(n)
		sp.register(clock)
		planners.append(sp)
	dispatcher.register(clock)
	# KI-Mitspieler (Roster: BRAINS Id 2, nach NationAI und Staffelplaner). Personen entstehen in start() (Flotten).
	if CrewRoster.enabled:
		crewmates = _add(CrewRoster.new(), "CrewRoster")
		CrewTalk.level = load_talk_level()
	build.onsite_provider = _field_onsite
	if DisplayServer.get_name() != "headless":
		MapRelief.prepare(td)     # Kartenhintergrund im Hintergrund rechnen
	WeaponUpgrades.sync(eco)
	EconomyEvents.bus().match_ended.connect(_on_match_ended)
	EconomyEvents.bus().radio_report.connect(_on_radio_report)
	desk.alarm_ordered.connect(_on_alarm_ordered)
	# M4.2 (Spielerlebnis): Lagebesprechung und Ende der Schutzphase als Funkmeldung
	# Die erste Lagebesprechung ist eine echte Entscheidung (Schwerpunkt, Aufklärung) – Priorität 1, damit
	# die ruhige Schutzphase nicht 5 min ohne Ereignis bleibt (Messung §12.2); die übrigen Routine.
	desk.briefing_ready.connect(func(n):
		radio.post(n, 8, &"briefing", {}, 0 if _briefed.has(n) else 1)
		_briefed[n] = true)
	clock.register(SimClock.Phase.MATCH, Nations.NONE, 20, _match_step)
	print("Partie M4: Tempo %s, Zeitlimit %d min, Seed %d, Gebäude %d, Straßenknoten %d, Kolonnen %d" % [
		MatchRules.tempo_name(), int(MatchRules.time_limit_min), MatchRules.match_seed, structure_count(),
		(td.roads.get("nodes", PackedVector3Array()) as PackedVector3Array).size() if td != null else 0,
		convoys.convoys(BLUE).size() + convoys.convoys(RED).size()])


func structure_count() -> int:
	var n := 0
	for ne in eco.nations:
		n += ne.structures.size()
	return n


# --- Bodenbetrieb --------------------------------------------------------------------------------

## Vor AirfieldOps.setup: Tanklager/Bunker der Wirtschaft als Platz-Lager (gleiches Objekt).
func prepare_ops(ops: AirfieldOps, nation: int) -> void:
	var ne := eco.nation(nation)
	if ne == null:
		return
	var fs := ne.first_of(&"fuel_store")
	var ab := ne.first_of(&"ammo_bunker")
	var fobj := ne.store(fs.id) if fs != null else null
	var aobj := ne.store(ab.id) if ab != null else null
	if fobj is FuelDepot:
		ops.preset_depot = fobj
	if aobj is AmmoBunker:
		ops.preset_bunker = aobj


## Nach AirfieldOps.setup: Tank- und Munitionswagen als Bodenziele (Splitterschutz im Wall).
func attach_ops(ops: AirfieldOps) -> void:
	for v in [ops.truck, ops.cart]:
		if v != null and is_instance_valid(v):
			VehicleTarget.attach(v)


# --- Start ---------------------------------------------------------------------------------------

## Nach Szenario und Bodenbetrieb: Kontingent, Sorties, Funk, HUD, Planungstisch, Darstellung.
func start() -> void:
	var g := game
	var sm: SpawnManager = g.get("spawn_manager")
	var sc = g.get("scenario")
	var pl: Aircraft = g.get("player_aircraft")
	# Kontingent: jede Maschine in der Welt hält eine Maschine aus dem Hangar
	if pl != null:
		_claim(pl, peer)
		WeaponUpgrades.equip_best(pl, eco)
	if sc is MatchScenario:
		for n in [BLUE, RED]:
			var home: Vector3 = sc.field_center(sc.blue_field if n == BLUE else sc.red_field)
			for pair in sc.fleet(n):
				var a: Aircraft = pair[0]
				_claim(a, 0)
				WeaponUpgrades.equip_best(a, eco)
				dispatcher.add(n, a, pair[1], home)
	dispatcher.abstract_flights = abstract_flights
	if crewmates != null:
		var fl := {}
		for n in [BLUE, RED]:
			fl[n] = dispatcher.entries(n).map(func(e): return (e.aircraft as Aircraft).entity_id)
		crewmates.setup(clock, roles, ais, fl)
		crewmates.attach_dispatcher(dispatcher)
	if CareerRules.enabled:
		career = _add(CareerService.new(), "Karriere")
		career.player_aircraft = pl
		career.player_peer = peer
		career.setup(clock, crewmates, dispatcher)
		if pl != null:
			career.board(pl, career.make_human(peer, pl.nation_id, CareerService.load_pilot_name()))
		for n in [BLUE, RED]:
			for e in dispatcher.entries(n):
				career.on_respawned(e.aircraft)
	if sm != null:
		sm.spawn_gate = _spawn_gate
		sm.lost_hook = _on_lost
		sm.respawned.connect(_on_respawned)
		sm.respawn_blocked.connect(_on_respawn_blocked)
	_setup_world()
	_setup_radio()
	_setup_hud()
	_setup_table()
	frame_nodes = [clock, dispatcher, ordnance_planner, fires, structure_visuals, convoy_visual, flak]
	print("Partie M4 gestartet: Kontingent Blau %d, Rot %d" % [eco.nation(BLUE).aircraft.operational(),
		eco.nation(RED).aircraft.operational()])


func _claim(a: Aircraft, p: int) -> bool:
	var pool := eco.nation(a.nation_id).aircraft if eco.nation(a.nation_id) != null else null
	if pool == null:
		return false
	if pool.in_use.has(a.entity_id):
		return true
	_lost.erase(a.entity_id)
	return pool.claim(a.entity_id, p)


## Verlust (SpawnManager.lost_hook): Maschine aus dem Kontingent abbuchen.
func _on_lost(a: Node3D) -> void:
	var ac := a as Aircraft
	if ac == null or _lost.has(ac.entity_id):
		return
	var ne := eco.nation(ac.nation_id)
	if ne == null:
		return
	_lost[ac.entity_id] = true
	ne.aircraft.lose(ac.entity_id)
	if crewmates != null:
		var rec: PilotRecord = ac.pilot
		crewmates.on_lost(ac.nation_id, ac.entity_id, rec != null and rec.alive)
	if career != null:
		career.on_lost(ac)


## Neustart nur mit freier Maschine (PO 05.12. Antwort 3: Spieler löst sonst einen KI-Piloten ab).
func _spawn_gate(a: Node3D) -> bool:
	var ac := a as Aircraft
	if ac == null:
		return true
	var ne := eco.nation(ac.nation_id)
	if ne == null:
		return true
	if ac == game.get("player_aircraft"):
		# Piloten-Karriere: eigener Pilot vermisst/im Lazarett → warten (oder als Kamerad weiterfliegen, Anfrage)
		if career != null and not career.player_can_fly():
			return false
		var on_ground := PackedInt64Array()
		for e in dispatcher.entries(ac.nation_id):
			if e.sortie == null and SortieDispatcher.parked(e):
				on_ground.append((e.aircraft as Aircraft).entity_id)
		var d := PilotAssignment.decide(ac.nation_id, peer, on_ground)
		match d.action:
			PilotAssignment.NEW:
				return _claim(ac, peer)
			PilotAssignment.TAKE_OVER:
				if bool(d.get("on_ground", false)) and _take_over(ac, int(d.aircraft_id)):
					return true
		return false
	return _claim(ac, 0)


## Spieler übernimmt die Maschine eines abgestellten KI-Piloten: der KI-Körper verschwindet, der
## Spieler startet in seiner eigenen (gleichen) Maschine; das Kontingent wechselt den Halter.
func _take_over(player: Aircraft, ai_id: int) -> bool:
	var pool := eco.nation(player.nation_id).aircraft
	if not PilotAssignment.apply(player.nation_id, peer, {action = PilotAssignment.TAKE_OVER, aircraft_id = ai_id}):
		return false
	for e in dispatcher.entries(player.nation_id):
		var a: Aircraft = e.aircraft
		if a != null and is_instance_valid(a) and a.entity_id == ai_id:
			dispatcher.remove(a)
			var sm: SpawnManager = game.get("spawn_manager")
			if sm != null:
				sm.unregister(a)
			if e.brain != null and is_instance_valid(e.brain):
				e.brain.queue_free()
			a.queue_free()
			break
	pool.in_use.erase(ai_id)
	pool.in_use[player.entity_id] = peer
	_lost.erase(player.entity_id)
	_feed("Bodenpersonal: Maschine eines KI-Piloten übernommen.")
	return true


func _on_respawned(a: Node3D) -> void:
	if a is Aircraft:
		WeaponUpgrades.equip_best(a, eco)
		if career != null:
			career.on_respawned(a as Aircraft)
		var br = (a as Aircraft).pilot_seat.controller
		if br is AIPilotBrain:
			MatchScenario.hold(br)


func _on_respawn_blocked(a: Node3D) -> void:
	if a != game.get("player_aircraft"):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _no_aircraft_msg_t < 0.0 or now - _no_aircraft_msg_t > 60.0:
		_no_aircraft_msg_t = now
		_feed("Bodenpersonal: Keine Maschine frei – warte auf Nachschub oder plane am Tisch.")


# --- Welt ----------------------------------------------------------------------------------------

func _setup_world() -> void:
	var w: Node3D = game.get("world")
	var host: Node = w if w != null else game
	structure_visuals = StructureVisuals.new()
	structure_visuals.name = "StructureVisuals"
	host.add_child(structure_visuals)
	structure_visuals.setup(eco)
	convoy_visual = ConvoyVisual.new()
	host.add_child(convoy_visual)
	convoy_visual.setup(convoys)
	if td != null and not td.roads.is_empty():
		roads_visual = RoadsVisual.create(td.road_data())
		host.add_child(roads_visual)
	flak = FlakBatteries.new()
	flak.name = "FlakBatteries"
	host.add_child(flak)
	flak.setup(eco)


# --- Funk ----------------------------------------------------------------------------------------

func _setup_radio() -> void:
	var h = game.get("hud")
	var gh: GroundHud = h.ground_hud if h != null else null
	if gh == null:
		return
	var extra := RadioChannel.role_channels()
	_role_channels.assign(extra)
	gh.channels.append_array(extra)
	gh.radio.channels = gh.channels
	for ch in extra:
		ch.answered.connect(func(_t):
			if gh.on_ground_context():
				gh.radio.beep())
	adapter = RadioRoleAdapter.new()
	adapter.attach(gh.channels, BLUE, peer)


func _process(_dt: float) -> void:
	if adapter != null:
		adapter.refresh()


## Meldungen an Blau in den Funk-Feed (grob, ohne Zahlen; Routine-Plots nur im Kanal-Log).
func _on_radio_report(nation: int, id: int) -> void:
	if (nation != BLUE and nation >= 0) or radio == null:
		return
	var r := radio.get_report(id)
	if r == null or (r.key == &"plot" and r.priority < 1):
		return
	# Gleiche Meldung (Plot-Aktualisierung alle paar Sekunden) höchstens alle FEED_REPEAT_S Partie-s;
	# Plots ohne „kreist“ höchstens alle PLOT_FEED_S (der Plot-Tisch zeigt den Rest).
	var now := SimClock.now_s()
	var txt := RadioReports.text(r)
	if now - float(_feed_seen.get(txt, -INF)) < FEED_REPEAT_S:
		return
	if r.key == &"plot" and r.priority < 2 and now - _last_plot_feed < PLOT_FEED_S:
		return
	if r.key == &"plot" and r.args.has("plot_id"):
		var last: Array = _plot_fed.get(int(r.args.plot_id), [])
		var escalated := last.is_empty() or (bool(r.args.get("circling", false)) and not bool(last[1])) \
			or String(r.args.get("count", "")) != String(last[2])
		if not escalated and now - float(last[0]) < PLOT_SAME_S:
			return
		_plot_fed[int(r.args.plot_id)] = [now, bool(r.args.get("circling", false)), String(r.args.get("count", ""))]
	_feed_seen[txt] = now
	if r.key == &"plot":
		_last_plot_feed = now
	var who := {0: "Funk", 5: "Werkstatt", 6: "Nachschub", 7: "Platzleitung", 8: "Einsatzleiter"}
	_feed("%s: %s" % [who.get(r.channel, "Funk"), txt], r.key, r.priority)


func _feed(text: String, key: StringName = &"", priority := 0) -> void:
	feed_log.append([SimClock.now_s(), key, priority, text])
	if feed_log.size() > 400:
		feed_log.pop_front()
	var h = game.get("hud")
	if h != null and is_instance_valid(h) and h.combat != null:
		h.combat.kill_feed.add_text(null, text, game.get("player_aircraft"))
	print("Partie: " + text)


var _protection_reported := false
var _briefed := {}


## Platzleitung vor Ort (W3 Nr. 3): der Spieler hält die Rolle und ist zu Fuß oder im Wagen unterwegs.
func _field_onsite(n: int) -> Array:
	if n != BLUE or roles == null or roles.occupant(BLUE, RoleService.Role.FIELD) != peer:
		return []
	var s = game.get("session")
	if s == null or s.context == InputBindings.Context.FLIGHT or s.seat == null or not is_instance_valid(s.seat.vehicle):
		return []
	return [WorldOrigin.to_abs((s.seat.vehicle as Node3D).global_position)]


func _match_step(_step: int) -> void:
	if not _protection_reported and director != null and director.phase != MatchDirector.Phase.PROTECTION:
		_protection_reported = true
		if director.phase == MatchDirector.Phase.RUNNING:
			for n in Nations.COUNT:
				radio.post(n, 0, &"protection_over", {}, 1)


## Alarmstart der Platzleitung (Mensch oder KI) ersetzt den M3-Zufallsalarm (F9 bleibt Debug).
func _on_alarm_ordered(nation: int, _count: int) -> void:
	if nation == BLUE and game.has_method("trigger_alarm"):
		game.trigger_alarm()


func _on_match_ended(winner: int, reason: StringName) -> void:
	# Piloten-Karriere: Gefallene und Gefangene der eigenen Nation in die lokale Chronik (nur Ansehen)
	if career != null and not zeitraffer:
		var mine: Array = career.honor.filter(func(e): return int(e.nation) == BLUE)
		if not mine.is_empty():
			HonorRoll.append(mine, Time.get_date_string_from_system())
	print("Partie beendet: Sieger %s, Grund %s, Kriegskraft Blau %.0f / Rot %.0f" % [
		Nations.display_name(winner) if winner >= 0 else "keiner", reason,
		eco.nation(BLUE).war_power, eco.nation(RED).war_power])
	if clock != null:
		clock.paused = true   # Partie vorbei: Wirtschaft steht (Endstand bleibt sichtbar)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# --- HUD und Planungstisch -----------------------------------------------------------------------

func _setup_hud() -> void:
	var h = game.get("hud")
	if h == null:
		return
	hud = MatchHud.new()
	hud.name = "MatchHud"
	hud.setup = self
	h.add_child(hud)


## Gefechtsstand in der ersten Halle (Kind des Hallenmodells): Lagetisch in der Mitte, Arbeitsplätze ringsum,
## Steckbrett am Durchgang. Blau mit Bedienung, Rot als Kulisse (gleiche Aufstellung, ohne Papierkarte).
## Ohne Hallenmodell (Modelle fehlen): Lagetisch wie bisher an TABLE_OFFSET.
func _setup_table() -> void:
	var ops = game.get("blue_ops")
	var lay: AirfieldLayout = ops.layout if ops != null else null
	if lay == null:
		return
	var hall: Node3D = ops.get_node_or_null("hangar")
	if hall != null:
		post = Gefechtsstand.new()
		post.nation_id = BLUE
		hall.add_child(post)
		table = post.table
		# M4.7 (L5): Übergabezettel am Steckbrett (statt Auswahlliste am Lagetisch)
		post.peg_board.local_peer = peer
		post.peg_board.handover_changed.connect(func(p: int, pol: int):
			if p == peer:
				handover_policy = pol)
		post.arms_board.message.connect(func(t: String): _feed(t))
		_add_crew_figures(post, BLUE, true)
		if career != null:     # Piloten-Karriere: Ehrentafel an der Hallenwand über den Regalen (links der Tür)
			var hb := HonorBoard.new()
			hb.nation_id = BLUE
			post.add_child(hb)
			hb.position = Vector3(-5.4, 2.3, Workplaces.AREA_Z.x + Workplaces.WALL_T * 0.5 + 0.06)
		for w in post.workplaces.values():
			(w as Workplace).nation_ai = ais[BLUE] if BLUE < ais.size() else null
			(w as Workplace).opened.connect(_on_workplace_opened.bind((w as Workplace).place_id))
			(w as Workplace).closed.connect(_on_table_closed)
	else:
		table = PlanningTable.new()
		table.name = "PlanningTable"
		table.nation_id = BLUE
		var p := lay.to_scene(lay.hangar) + Vector3(TABLE_OFFSET.x, 0.0, TABLE_OFFSET.z)
		p.y = WorldGround.height_at(p.x, p.z)
		table.with_model = true      # Planungstisch 3D: Holztisch, Papierkarte, Lampe, Figuren (PlanningTable3D)
		game.add_child(table)
		table.global_position = p + Vector3(0, 1.0, 0)
	table.opened.connect(_on_table_opened)
	table.closed.connect(_on_table_closed)
	# M4.9: Meldungen des Schleppens (Platz Blau) ins Meldungsfeld
	if ops.hangars != null and ops.hangars.enabled:
		ops.hangars.message.connect(func(t: String, _a: Node3D): _feed(t, &"tow"))
	var af = game.get("airfields")
	if af is Dictionary:
		for k in af:
			var o = af[k]
			if o is AirfieldOps and o.layout != null and o.layout.nation_id == RED and o.get_node_or_null("hangar") != null:
				red_post = Gefechtsstand.new()
				red_post.nation_id = RED
				red_post.interactive = false
				o.get_node("hangar").add_child(red_post)
				_add_crew_figures(red_post, RED, false)
				break


## KI-Mitspieler: Figuren der Personen in den Anbau (Kulisse Rot: ohne Ansprechen).
func _add_crew_figures(gs: Gefechtsstand, nation: int, interactive: bool) -> void:
	if crewmates == null or gs == null:
		return
	var cf := CrewFigures.new()
	cf.nation_id = nation
	cf.interactive = interactive
	cf.local_peer = peer
	gs.add_child(cf)
	gs.crew_figures = cf
	if nation == BLUE:
		crewmates.human_pos_provider = func(p: int, n: int) -> Vector3:
			var ch = game.get("crew")
			if p != peer or n != BLUE or not (ch is Node3D) or not is_instance_valid(ch) or not (ch as Node3D).is_inside_tree():
				return Vector3.INF
			var lp := gs.to_local((ch as Node3D).global_position)
			return lp if Workplaces.in_area(lp) else Vector3.INF
		crewmates.said.connect(_on_crew_said)
		if OS.get_cmdline_user_args().has("--ki_sprache=an"):
			CrewVoice.enabled = true
		CrewVoice.ensure(self)   # KI-Sprache: nur bei „An“ (sonst nichts), Modell lädt im Hintergrund


## Sprechzeile einer Person: in der Nähe als Sprechzettel (CrewFigures); fliegt sie oder ist sie draußen, als
## Funkzeile mit Rauschen im Meldungsfeld (nur eigene Nation, nicht im EconomyEvents-Hash).
func _on_crew_said(nation: int, pid: int, text: String, concept: StringName) -> void:
	if nation != BLUE or crewmates == null:
		return
	var p := crewmates.get_person(nation, pid)
	if p == null or CrewSpots.in_annex(p.spot):
		return
	if CrewTalk.IMPORTANT.has(concept):
		var voice := CrewVoice.ensure(self)
		if voice != null:   # KI-Sprache an: Zeile umformulieren lassen (≤ CrewVoice.TIMEOUT_S, sonst Textbaustein)
			voice.rephrase(nation, pid, concept, text, _voice_ctx(p), _crew_radio.bind(p.display_name()))
		else:
			_crew_radio(text, p.display_name())


func _crew_radio(text: String, who: String) -> void:
	if not is_inside_tree():
		return
	_feed("Funk %s: %s" % [who, text], &"crew_radio")
	var sd := SoundDirector.instance
	if sd != null and is_instance_valid(sd):
		sd.play_2d("radio_static", "UI", -14.0)


## Anzeige-Kontext für die KI-Sprache (nur eigene Person, keine Feinddaten).
static func _voice_ctx(p: Persona) -> Dictionary:
	return {name = p.display_name(), posten = Persona.POST_NAMES[p.post], tut = CrewMind.describe(p.activity)}


func _on_workplace_opened(_p: int, _character: Node, place: StringName = &"") -> void:
	if crewmates != null and place != &"":
		crewmates.on_human_at_desk(BLUE, place, _p)
	CrewPlayerController.input_blocked = true
	var h = game.get("hud")
	if h is CanvasLayer:
		(h as CanvasLayer).visible = false
	var s = game.get("session")
	if s != null:
		s.context = InputBindings.Context.PLAN
		s.context_changed.emit(InputBindings.Context.PLAN)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_table_opened(_p: int, _character: Node) -> void:
	if table.map != null:
		table.map.nation_ai = ais[BLUE] if BLUE < ais.size() else null
		if post == null:
			_add_handover_selector(table.map)    # ohne Gefechtsstand (Hallenmodell fehlt): wie bisher am Tisch
	CrewPlayerController.input_blocked = true
	var h = game.get("hud")
	if table.map is TableView and h is CanvasLayer:
		(h as CanvasLayer).visible = false      # 3D-Tisch: Flug-/Boden-HUD aus, die Mappe zeigt alles Nötige
	var s = game.get("session")
	if s != null:
		s.context = InputBindings.Context.PLAN
		s.context_changed.emit(InputBindings.Context.PLAN)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_table_closed(_p: int) -> void:
	CrewPlayerController.input_blocked = false
	var h = game.get("hud")
	if h is CanvasLayer:
		(h as CanvasLayer).visible = true
	var s = game.get("session")
	if s != null and s.seat != null:
		s.apply_view(s.seat)


## Übergabezettel: Was soll die KI in meinen Rollen tun, während ich fliege? Mit Gefechtsstand hängt er am
## Steckbrett (PegBoardVisual, M4.7 L5); diese Auswahlliste nur noch ohne Hallenmodell.
func _add_handover_selector(map: StrategyMap) -> void:
	var ob := OptionButton.new()
	ob.name = "Handover"
	for t in ["Übergabe: wie bisher", "Übergabe: sparsam", "Übergabe: aggressiv"]:
		ob.add_item(t)
	ob.select(handover_policy)
	ob.position = Vector2(16, StrategyMap.TOP_BAR)
	ob.item_selected.connect(func(i: int): handover_policy = i)
	map.add_child(ob)


## Kontext der Session (game._on_context_changed): Cockpit = Übergabezettel, Boden = Bericht.
func on_context(ctx: int) -> void:
	if desk == null:
		return
	if ctx == InputBindings.Context.FLIGHT:
		if not desk.is_flying(peer):
			desk.begin_flight(peer, handover_policy)
			if _held_roles() != "":
				_feed("Übergabezettel: KI führt %s (%s)." % [_held_roles(), PegBoard.handover_text(handover_policy)])
	elif ctx == InputBindings.Context.CREW or ctx == InputBindings.Context.DRIVE:
		if desk.is_flying(peer):
			var lines := desk.end_flight(peer)
			if _held_roles() != "":
				for l in lines:
					_feed("Bericht: " + l)


func _held_roles() -> String:
	var out := PackedStringArray()
	for r in roles.human_roles():
		if roles.occupant(BLUE, r) == peer:
			out.append(RoleService.ROLE_NAMES[r])
	return ", ".join(out)


func to_array() -> Array:
	return [clock.to_array(), eco.to_array(), convoys.to_array(), build.to_array(), intel.to_array(),
		roles.to_array(), requests.to_array(), desk.to_array(), planners.map(func(p): return p.to_array()),
		council.to_array() if council != null else [], pins.to_array() if pins != null else [],
		slips.to_array() if slips != null else [], crewmates.to_array() if crewmates != null else [],
		career.to_array() if career != null else []]


## Lobby-Einstellung Gesprächigkeit der Kameraden (PO F6): [m4] gespraechig = gespraechig|normal|still bzw.
## --gespraechig=… (Kommandozeile gewinnt). Standard normal.
static func load_talk_level(path: String = MatchRules.CONFIG_PATH, args: PackedStringArray = OS.get_cmdline_user_args()) -> int:
	var v := ""
	var cf := ConfigFile.new()
	if cf.load(path) == OK and cf.has_section_key("m4", "gespraechig"):
		v = str(cf.get_value("m4", "gespraechig"))
	for a in args:
		if a.begins_with("--gespraechig="):
			v = a.substr(14)
	return CrewTalk.parse_level(v) if v != "" else CrewTalk.Level.NORMAL
