class_name Game
extends Node3D
## Hauptszene M3: Gelände (TerrainWorld), Spieler am Abstellplatz von Platz Blau (Parkbremse,
## Startzustand nach MatchRules), Szenario „Luftkampf 1 gegen 3“ (world/combat_scenario.gd,
## Gegner starten am Boden von Platz Rot). Bodenbetrieb je Platz (AirfieldOps): Lager, Bunker,
## Wagen, 2 KI-Mechaniker. Der Mensch ist eine PlayerSession (Flug / zu Fuß / Fahren).
## Wer welchen Sitz bekommt, entscheidet der Server (offline: wir selbst, Peer 1).
## Umschalten auf die alte Testwelt: Startoption `-- --testwelt` (ohne Gegner-Szenario
## nur mit einem kreisenden KI-Flugzeug wie in M1).

const FIGHTER := "res://vehicles/aircraft/data/fighter_t1.tres"
const TERRAIN_SCENE := "res://world/terrain/terrain_world.tscn"

## Gelände statt TestWorld (Standard an).
static var use_terrain := true
## M3.2: Tutorial-Szene (ruhig: keine roten Angreifer, kein Alarm, Übungsziel). Auch per --tutorial.
static var tutorial_mode := false
## M4: Szenario &"partie" (Kriegswirtschaft gegen Rot, MatchSetup) oder &"luftkampf" (M3). Leer =
## Luftkampf (Tests laden main.tscn direkt); das Hauptmenü und der Direktstart setzen &"partie".
## Startoption `--szenario=partie|luftkampf` gewinnt.
static var scenario_kind: StringName = &""
## M4.7 (Feedback M4.4 L13, PO 23.12.): Partie beginnt zu Fuß im Gefechtsstand vor dem Steckbrett (die eigene Maschine
## steht versorgt vor der Halle). Der Testläufer schaltet das ab (Tests erwarten das Cockpit), Zeitraffer ebenso.
static var match_start_in_hall := true
const SCENARIO_MATCH := &"partie"
const SCENARIO_COMBAT := &"luftkampf"
## M4: Dienste der Partie (null im Luftkampf, Tutorial und in der Testwelt).
var m4: MatchSetup
var tutorial: Tutorial
## M3.3: Geräusche
var sound: SoundDirector
## M3.8: Wind-Stufe erzwingen ("aus"/"schwach"/"normal"/"stark"; leer = Einstellung). Der
## Testläufer setzt "aus", Screenshots setzen ihre Stufe. Startoption `--wind=stark`,
## `--wind_seed=123`.
static var wind_override := ""
var weather: WeatherDriver

var world: Node3D
var player_aircraft: Aircraft
## Erstes KI-Flugzeug (Kompatibilität M1-Tests); alle: ai_aircrafts.
var ai_aircraft: Aircraft
var ai_aircrafts: Array[Aircraft] = []
var player: PlayerController
## Erster KI-Pilot (AIPilotBrain; in der Testwelt AIController).
var ai: Controller
var cam: CameraRig
var hud: Hud
var projectiles: ProjectileSystem
var weapon_fx: WeaponFx
var spawn_manager: SpawnManager
var scenario: CombatScenario
var origin_shifter: OriginShifter
## M3 (Paket 0b): Sitzwechsel und Bodenjobs (nur Server). Die Spieler-Maschine bleibt bis
## Paket 14 voll startklar auf der Piste; PlayerSession verdrahtet erst Paket 14.
var seat_service: SeatService
var job_board: JobBoard
## M3 Paket 14
var session: PlayerSession
var crew: CrewCharacter
var crew_camera: CrewCamera
var player_service: PlayerService
var turnaround: Turnaround
## AirfieldOps je Platzindex (nur Gelände).
var airfields := {}
var blue_ops: AirfieldOps
## M3.5: 3D-Interaktionshilfen (Ring/Pfeil/Beschriftung an Tankstutzen, MG-Klappen, Wagen).
var guide: InteractionGuide
var alarm_interval := Vector2(720.0, 900.0)
var _alarm_next := -1.0
var _was_airborne := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Fenstertitel mit Version; config/name bleibt „Flugkern M2“, damit der Ordner
	# user:// (Einstellungen, Logs) zwischen M2 und M2.1 gleich bleibt.
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("Flugkern %s" % Hud.VERSION)
	CombatEvents.reset()
	GroundEvents.reset()
	# M4.11 S7: Id-Räume je Partie neu (zweite Partie derselben Sitzung = gleiche Ids/Hash wie die erste).
	EntityIds.reset()
	Aircraft._next_entity_id = 1
	GameAudio.setup()
	MatchRules.load_ground_config()
	ProjectileSystem.reset_targets()
	_setup_weather()
	var terrain := _wants_terrain()
	if terrain:
		world = (load(TERRAIN_SCENE) as PackedScene).instantiate()
	else:
		world = TestWorld.new()
	world.name = "World"
	add_child(world)
	projectiles = ProjectileSystem.new()
	projectiles.name = "Projectiles"
	add_child(projectiles)
	weapon_fx = WeaponFx.new()
	weapon_fx.name = "WeaponFx"
	add_child(weapon_fx)
	spawn_manager = SpawnManager.new()
	spawn_manager.name = "SpawnManager"
	add_child(spawn_manager)
	seat_service = SeatService.new()
	seat_service.name = "SeatService"
	add_child(seat_service)
	job_board = JobBoard.new()
	job_board.name = "JobBoard"
	add_child(job_board)
	if terrain and is_match():
		m4 = MatchSetup.create(self, (world as TerrainWorld).data)
	var data: AircraftData = load(FIGHTER)

	player_aircraft = Aircraft.create(data)
	player_aircraft.name = "PlayerAircraft"
	player_aircraft.nation_id = Nations.BLUE
	player_aircraft.set_meta("display_name", "Blau 1")
	add_child(player_aircraft)
	# M3.3: Geräusche (hängt sich an alle Flugzeuge, Wagen, Figuren und Ereignisse)
	sound = SoundDirector.new()
	sound.player = player_aircraft
	add_child(sound)

	player = PlayerController.new()
	player.name = "PlayerController"
	add_child(player)
	player.exit_on_ground = true
	session = PlayerSession.new()
	session.name = "PlayerSession"
	session.adopt_flight(player)
	session.seat_service = seat_service
	add_child(session)
	player_service = PlayerService.new()
	player_service.name = "PlayerService"
	player_service.board = job_board
	add_child(player_service)
	turnaround = Turnaround.new()
	turnaround.board = job_board
	turnaround.realism = MatchRules.ground_realism

	if terrain:
		scenario = MatchScenario.new() if m4 != null else CombatScenario.new()
		scenario.name = "Scenario"
		add_child(scenario)
		scenario.setup(self, world)
		if is_tutorial():
			scenario.enemy_count = 0
		scenario.spawn_enemies(data, spawn_manager)
		ai_aircrafts = scenario.enemies
		if not ai_aircrafts.is_empty():
			ai_aircraft = ai_aircrafts[0]
			ai = scenario.brains[0]
		_setup_airfields()
	else:
		_spawn_test_ai(data)
	player_service.attach(player_aircraft)
	for a in ai_aircrafts:
		player_service.attach(a)
	_spawn_crew()

	if Authority.is_server():
		var lay := _player_layout()
		if lay != null:
			spawn_manager.register_ground(player_aircraft, player, lay)
			spawn_manager.spawn_on_ground(player_aircraft, lay, MatchRules.StartKind.FIRST)
			player.reset_state(0.0)
		else:
			_place_player_on_ground()
			spawn_manager.register(player_aircraft, player, func(): _on_reset(false))
		# M3.5: eigener Absturz bis zum Aufschlag (Kamera folgt), dann Neustart wie bisher
		spawn_manager.set_wait_for_impact(player_aircraft, true)
		_board_player_seat()
		spawn_manager.respawned.connect(_on_respawned)
		spawn_manager.respawn_scheduled.connect(_on_respawn_scheduled)

	cam = CameraRig.new()
	cam.name = "CameraRig"
	cam.target = player_aircraft
	cam.player = player
	add_child(cam)
	weather.focus = cam

	hud = Hud.new()
	hud.aircraft = player_aircraft
	hud.player = player
	hud.camera_rig = cam
	add_child(hud)

	crew_camera = CrewCamera.new()
	crew_camera.name = "CrewCamera"
	add_child(crew_camera)
	session.camera_rig = cam
	session.crew_camera = crew_camera
	session.hud = hud
	_setup_ground_hud()
	session.context_changed.connect(_on_context_changed)
	session.apply_view(player_aircraft.pilot_seat)
	GroundCrewBrain.player_probe = _player_positions
	_alarm_next = _rng.randf_range(alarm_interval.x, alarm_interval.y)
	if m4 != null:
		m4.start()
		_alarm_next = -1.0   # M4: Alarm nur bei echten Angriffen (Platzleitung), F9 bleibt Debug

	# Floating Origin (Paket 13): Schalter, Standard aus (FLOATING_ORIGIN=1 schaltet ein)
	origin_shifter = OriginShifter.new()
	origin_shifter.name = "OriginShifter"
	origin_shifter.focus = player_aircraft   # (zu Fuß bleibt die Maschine in der Nähe)
	add_child(origin_shifter)
	if m4 != null and match_start_in_hall and not MatchSetup.zeitraffer:
		start_in_hall()      # M4.7 (L13): zu Fuß im Gefechtsstand beginnen

	player.camera_next_requested.connect(cam.next_mode)
	player.debug_toggle_requested.connect(hud.toggle_debug)
	player.debug_forces_requested.connect(hud.toggle_forces)
	player.help_toggle_requested.connect(hud.toggle_help)
	player.reset_requested.connect(_on_reset)
	player.gear_toggled.connect(hud.on_gear_toggled)
	GameSettings.apply_runtime(self)   # M3.2: Menü-Einstellungen (Flugmodus, Radar, Maus)
	if is_tutorial():
		_alarm_next = -1.0
		start_tutorial()
	_print_diagnostics()
	_print_ground_diagnostics()
	Feedback.attach_game(self)   # Feedback-Taste: Ringpuffer, Ereignisse dieser Partie
	ShaderWarmup.run(self, cam.camera, weapon_fx, player_aircraft)   # M3.17: Effekt-Shader vorab kompilieren (Ruckler)
	LoadCover.run(self, world)   # M3.18: Vegetation und Pipelines hinter dem Ladebildschirm aufbauen
	if Selbsttest.requested():
		var st := Selbsttest.new()
		st.name = "Selbsttest"
		st.game = self
		add_child(st)
	# M3.8: Windmeldung des Bodenpersonals kurz nach dem Start (grob, ohne Zahlen)
	if Weather.enabled() and DisplayServer.get_name() != "headless":
		get_tree().create_timer(4.0, false).timeout.connect(func():
			if hud != null and is_instance_valid(hud) and hud.combat != null:
				hud.combat.kill_feed.add_text(null, "Bodenpersonal: %s." % Weather.report(), player_aircraft))
	if m4 != null:
		print("Flugkern %s: Partie gegen Rot (%d KI-Maschinen Rot, %d Blau), KI-Stufe %s" % [Hud.VERSION,
				scenario.enemy_count, (scenario as MatchScenario).wing_count, scenario.difficulty_name()])
	elif scenario != null:
		print("Flugkern %s: Luftkampf 1 gegen %d, KI-Stufe %s" % [Hud.VERSION,
				scenario.enemy_count, scenario.difficulty_name()])


## M3.8: Wind der Partie (Stufe aus Einstellung/Startoption, Seed: --wind_seed, sonst in der Partie aus
## dem Partie-Seed, sonst zufällig).
## Tutorial höchstens schwach, Selbsttest ohne Wind.
func _setup_weather() -> void:
	var lvl := Weather.parse_level(String(GameSettings.get_value("wind")))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wind="):
			lvl = Weather.parse_level(a.substr(7))
	var seed_v := wind_seed(is_match() and _wants_terrain(), OS.get_cmdline_user_args())
	if wind_override != "":
		lvl = Weather.parse_level(wind_override)
	if lvl < 0:
		lvl = Weather.Level.NORMAL
	if is_tutorial():
		lvl = mini(lvl, Weather.Level.SCHWACH)
	if Selbsttest.requested():
		lvl = Weather.Level.AUS
	Weather.setup(lvl, seed_v)
	Weather.time = 0.0
	weather = WeatherDriver.new()
	weather.name = "Weather"
	add_child(weather)
	# M3.9: Wetteränderungen meldet das Bodenpersonal (grob, ohne Zahlen)
	weather.changed.connect(func(txt: String):
		print("Diagnose Wetter: " + txt)
		if hud != null and is_instance_valid(hud) and hud.combat != null:
			hud.combat.kill_feed.add_text(null, "Bodenpersonal: %s." % txt, player_aircraft))
	print("Diagnose " + Weather.describe())


## M4.11 (M5): Wind-Seed. --wind_seed hat Vorrang; in der Partie aus dem Partie-Seed (SimRng, vorher die
## Partie-Konfiguration laden – _setup_weather läuft vor MatchSetup), sonst zufällig.
static func wind_seed(match_mode: bool, args: PackedStringArray) -> int:
	for a in args:
		if a.begins_with("--wind_seed="):
			return int(a.substr(12))
	if not match_mode:
		return randi()
	MatchRules.load_match_config(MatchRules.CONFIG_PATH, args)
	if MatchSetup.config_override.has("seed"):
		MatchRules.match_seed = int(MatchSetup.config_override.seed)
	return SimRng.seed_for(&"wind", Nations.NONE)


func _wants_terrain() -> bool:
	return use_terrain and not "--testwelt" in OS.get_cmdline_user_args() \
			and ResourceLoader.exists(TERRAIN_SCENE)


func is_tutorial() -> bool:
	return tutorial_mode or "--tutorial" in OS.get_cmdline_user_args()


## M4: Partie (Kriegswirtschaft) statt Luftkampf? Nie im Tutorial.
func is_match() -> bool:
	if is_tutorial():
		return false
	var kind := scenario_kind
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--szenario="):
			kind = StringName(a.substr(11).to_lower())
	return kind == SCENARIO_MATCH


func start_tutorial() -> Tutorial:
	if tutorial != null and is_instance_valid(tutorial):
		return tutorial
	tutorial = Tutorial.new()
	tutorial.game = self
	add_child(tutorial)
	print("Tutorial gestartet")
	return tutorial


## M2.2: Diagnosezeile je Flugzeug (Hitbox-Zonen, Waffen, Herkunft der Marker), damit
## fehlende Trefferzonen/Waffen im Tester-Log sofort auffallen.
func _print_diagnostics() -> void:
	var all: Array[Aircraft] = [player_aircraft]
	all.append_array(ai_aircrafts)
	for a in all:
		var h: HitboxSet = a.damage.hitboxes if a.damage != null else null
		var src := h.markers.source if h != null and h.markers != null else "-"
		var registered := ProjectileSystem.targets().any(func(t): return t.node == a)
		print("Diagnose %s: Hitbox-Zonen %d (Radius %.1f m), Waffen %d, Marker-Quelle %s, Ziel angemeldet %s" % [
				a.name, h.zones.size() if h != null else 0, h.bounding_radius if h != null else 0.0,
				a.weapons.gun_count(), src, str(registered)])
	print("Diagnose " + GameAudio.diagnostics())


## M1-Verhalten (Testwelt): ein KI-Flugzeug kreist über dem Platz.
func _spawn_test_ai(data: AircraftData) -> void:
	ai_aircraft = Aircraft.create(data)
	ai_aircraft.name = "AIAircraft"
	ai_aircraft.nation_id = Nations.RED
	add_child(ai_aircraft)
	ai_aircrafts = [ai_aircraft]
	var b := Basis.looking_at(Vector3(-1, 0, 0), Vector3.UP)
	ai_aircraft.place(Transform3D(b, Vector3(900, 350, -1200)), 85.0, 0.8, false)
	var c := AIController.new()
	c.name = "AIController"
	c.cruise_altitude = 350.0
	c.circle_center = Vector3(0, 0, -1200)
	c.circle_radius = 900.0
	add_child(c)
	ai = c
	if Authority.is_server():
		ai_aircraft.pilot_seat.possess(c)
		spawn_manager.register(ai_aircraft, c, func():
			ai_aircraft.place(Transform3D(b, Vector3(900, 350, -1200)), 85.0, 0.8, false))


func _runway_spawn(i: int) -> Vector3:
	if world is TerrainWorld:
		return (world as TerrainWorld).runway_spawn(i, scenario.blue_field if scenario else 0)
	return (world as TestWorld).runway_spawn(i)


# --- M3 Paket 14: Bodenbetrieb ---------------------------------------------------

func _setup_airfields() -> void:
	if not (world is TerrainWorld):
		return
	var tw := world as TerrainWorld
	for i in tw.airfield_count():
		var lay := tw.airfield_layout(i)
		if lay == null or lay.parking_count() == 0:
			continue
		var ops := AirfieldOps.new()
		add_child(ops)
		if m4 != null and not _m4_bound.has(lay.nation_id):
			_m4_bound[lay.nation_id] = true
			m4.prepare_ops(ops, lay.nation_id)   # M4: Platz-Lager = Lager der Wirtschaft
		ops.setup(lay, job_board, self, [player_aircraft] if lay.nation_id == Nations.BLUE else [])
		if m4 != null:
			m4.attach_ops(ops)   # M4: Tank-/Munitionswagen als Bodenziele
		airfields[i] = ops
		if i == (scenario.blue_field if scenario != null else 0):
			blue_ops = ops
	if scenario != null:
		scenario.spawn_enemies_on_ground(spawn_manager, tw.airfield_layout(scenario.red_field))


var _m4_bound := {}


func _player_layout() -> AirfieldLayout:
	if world is TerrainWorld and scenario != null:
		return (world as TerrainWorld).airfield_layout(scenario.blue_field)
	return null


## Spielerfigur (Mechaniker-Modell), sitzt zu Beginn im Cockpit.
func _spawn_crew() -> void:
	crew = CrewCharacter.new()
	crew.name = "PlayerCrew"
	crew.nation_id = Nations.BLUE
	add_child(crew)
	if ResourceLoader.exists(AirfieldOps.CREW_MODEL):
		crew.apply_model((load(AirfieldOps.CREW_MODEL) as PackedScene).instantiate())
	crew.global_position = player_aircraft.global_position


## M4.7 (L13): Spielerfigur aus dem Cockpit in den Gefechtsstand (vor das Steckbrett, Blick auf das Brett) stellen.
## Wie SeatService.request_exit, aber ohne Rad-/Tempoprüfung (Spielstart, die Physik lief noch nicht).
## Rückgabe: zu Fuß in der Halle.
func start_in_hall() -> bool:
	if m4 == null or m4.post == null or crew == null or not Authority.is_server():
		return false
	var s := player_aircraft.pilot_seat
	var crew_seat: Seat = crew.crew_seat
	if s.controller == null or crew_seat == null:
		return false
	var spot: Transform3D = m4.post.start_spot()
	s.release()
	seat_service.riders.erase(s)
	crew_seat.possess(session.crew)
	crew.on_exited_seat(s, spot.origin)
	var f := -spot.basis.z
	var yaw := atan2(-f.x, -f.z)
	crew.heading = yaw
	crew.look_yaw = yaw
	if session.crew is CrewPlayerController:
		(session.crew as CrewPlayerController).look_yaw = yaw
	GroundEvents.bus().seat_changed.emit(session.peer_id, s, crew_seat)
	if crew_camera != null and crew_camera.has_method("update_now"):
		crew_camera.call("update_now")
	if hud != null and hud.combat != null:
		var where := "steht in der Halle – hinausschleppen lassen (Funk Kanal 4, an der Maschine) oder selbst am Spornrad schieben" \
			if HangarService.in_hall(player_aircraft) else "steht vor der Halle bereit"
		hud.combat.kill_feed.add_text(null, "Gefechtsstand: Rollen am Steckbrett wählen – Blau 1 %s." % where, player_aircraft)
	return true


## Figur sitzt im Pilotensitz (Rider), der FlightController steuert.
func _board_player_seat() -> void:
	var s := player_aircraft.pilot_seat
	seat_service.riders[s] = crew
	crew.on_entered_seat(s)
	session.take_seat(s)


func _setup_ground_hud() -> void:
	var gh := hud.ground_hud
	if gh == null:
		return
	gh.session = session            # Kontext lesen (NICHT session.ground_hud setzen)
	gh.character = crew
	gh.board = job_board
	gh.turnaround = turnaround
	gh.aircraft_list = [player_aircraft]
	if blue_ops != null:
		gh.depot = blue_ops.depot
		gh.bunker = blue_ops.bunker
		gh.dispatch = blue_ops.dispatch
		blue_ops.dispatch.follow_target = crew
	guide = InteractionGuide.new()
	guide.character = crew
	guide.aircraft = player_aircraft
	guide.board = job_board
	if blue_ops != null:
		guide.truck = blue_ops.truck
		guide.cart = blue_ops.cart
	add_child(guide)
	for ops in airfields.values():
		ops.dispatch.announced.connect(func(text, a):
			# M3.2: nur echte Landungen melden (nicht den Start am Abstellplatz)
			if hud.combat != null and ops == blue_ops and String(text).ends_with("gelandet"):
				hud.combat.kill_feed.add_text(a, text, a))


func _on_context_changed(ctx: int) -> void:
	if m4 != null:
		m4.on_context(ctx)   # M4: Übergabezettel beim Einsteigen, Bericht nach der Landung
	if ctx == InputBindings.Context.PLAN:
		return               # M4: Planungstisch – Maus bleibt frei, Figur steht
	if ctx != InputBindings.Context.FLIGHT and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	origin_shifter.focus = crew if ctx == InputBindings.Context.CREW else \
		(session.seat.vehicle if session.seat != null and session.seat.vehicle is Node3D else player_aircraft)
	if ctx == InputBindings.Context.CREW and session.seat != null and session.seat.vehicle == crew:
		# M3.15 (PO-Entscheid): Arcade stellt den laufenden Motor beim Aussteigen ab,
		# Realistisch lässt ihn laufen (abstellen ist Sache des Piloten)
		stop_engine_on_exit(player_aircraft, player.assist_mode if player != null else FlightAssist.Mode.ARCADE)
		# Ausgestiegen: Abfertigungsuhr bereit (M3.16 S8: sie läuft erst ab der ersten
		# Anforderung), Bodenmarke aus
		if hud.ground_hud != null:
			hud.ground_hud.has_parking_target = false
		var a := player_aircraft
		if not turnaround.running and blue_ops != null and blue_ops.dispatch.is_parked(a) \
				and blue_ops.dispatch.needs_service(a):
			turnaround.start(a, true)
			# M3.16 (Durchsicht S2): einmalig erklären, dass das Personal nur auf Funk kommt
			if hud.ground_hud != null and blue_ops.dispatch.radio_only(a):
				hud.ground_hud.show_radio_hint_once()


## M3.15: Beim Aussteigen am Boden: Arcade = Motor abstellen, Realistisch = weiterlaufen lassen.
## Rückgabe: abgestellt.
static func stop_engine_on_exit(a: Aircraft, assist_mode: int) -> bool:
	var ec := EngineControl.find(a)
	if ec == null or assist_mode != FlightAssist.Mode.ARCADE or not a.seat_on_ground():
		return false
	if ec.phase in [EngineControl.Phase.RUNNING, EngineControl.Phase.SPINUP, EngineControl.Phase.CRANK]:
		ec.stop()
		return true
	return false


func _player_positions() -> Array:
	if session != null and session.seat != null and session.seat.vehicle is Node3D:
		return [(session.seat.vehicle as Node3D).global_position]
	return [player_aircraft.global_position]


func trigger_alarm(seconds := Turnaround.ALARM_DEFAULT_S) -> void:
	if turnaround == null or turnaround.alarm_active():
		return
	var src: FuelSource = blue_ops.dispatch.fuel_source() if blue_ops != null else null
	var st: AmmoStore = blue_ops.dispatch.ammo_store() if blue_ops != null else null
	turnaround.start_alarm(seconds, player_aircraft, src, st)
	if not turnaround.running:
		turnaround.start(player_aircraft)
	if hud.combat != null:
		hud.combat.kill_feed.add_text(null, "ALARM: Roter Verband im Anflug, %d:%02d min" % [
			int(seconds) / 60, int(seconds) % 60], player_aircraft)
	print("Alarmstart: %.0f s" % seconds)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("alarm_debug"):
		trigger_alarm()
	elif event.is_action_pressed("release_mouse") and not get_tree().paused:
		open_pause_menu()   # M3.2: Esc / Menu-Taste: Pausenmenü (gibt die Maus frei)


## M3.2: Pausenmenü (Fortsetzen, Steuerung, Einstellungen, Zum Hauptmenü, Beenden).
var pause_menu: GameMenu


## M3.16 (PO-Wunsch K3): weiche Spielgrenze. Jenseits des Kartenrands gibt es nur noch den
## Außenring (ohne Kollision). Kommt der Spieler im Flugzeug näher als EDGE_WARN_M an den Rand,
## meldet die Bodenleitung „Rückkehr befohlen“ (alle EDGE_REPEAT_S Sekunden, solange er draußen ist).
const EDGE_WARN_M := 2000.0
const EDGE_REPEAT_S := 20.0
var _edge_t := 0.0
var edge_warnings := 0


## Abstand (m) der Szenenlage p zum Kartenrand (negativ = außerhalb), INF ohne Gelände.
func map_edge_distance(p: Vector3) -> float:
	if not (world is TerrainWorld):
		return INF
	var tw := world as TerrainWorld
	var t := p - tw.origin()
	return tw._half - maxf(absf(t.x), absf(t.z))


func _check_map_edge(dt: float) -> void:
	_edge_t = maxf(_edge_t - dt, 0.0)
	if player_aircraft == null or not is_instance_valid(player_aircraft) or player_aircraft.seat_on_ground():
		return
	if map_edge_distance(player_aircraft.global_position) > EDGE_WARN_M:
		_edge_t = 0.0
		return
	if _edge_t > 0.0:
		return
	_edge_t = EDGE_REPEAT_S
	edge_warnings += 1
	if hud != null and hud.combat != null:
		hud.combat.kill_feed.add_text(null, "Bodenleitung: Kartenrand – Rückkehr befohlen", player_aircraft)


## M4.1 (Feedback M4.0 H4): Partie/Freies Spiel/Tutorial beenden = zurück ins Hauptmenü (nicht das
## Programm schließen). Pause aufheben, Szene wechseln; das Hauptmenü setzt beim Start die
## Spiel-Statics zurück (AppShutdown.reset_session), danach kann erneut gestartet werden.
## Tests ersetzen den Szenenwechsel über menu_hook.
static var menu_hook := Callable()


func to_main_menu() -> void:
	var tree := get_tree()
	if tree == null:
		return
	tree.paused = false
	if pause_menu != null and is_instance_valid(pause_menu):
		pause_menu.queue_free()
		pause_menu = null
	if menu_hook.is_valid():
		menu_hook.call(self)
		return
	tree.change_scene_to_file.call_deferred(GameMenu.MENU_SCENE)


## M3.16 (Durchsicht S4/S13): Spiel aus dem Menü beenden. Pause aufheben und den Aufruf an
## das Bildende legen, damit kein Physik-/Audio-Schritt mitten im Abbau läuft.
static func quit_game(tree: SceneTree, code := 0) -> void:
	AppShutdown.quit(tree, code)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		AppShutdown.release_statics()    # M3.16 (S13): Fenster schließen


func open_pause_menu() -> void:
	if pause_menu != null and is_instance_valid(pause_menu):
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause_menu = GameMenu.new()
	pause_menu.mode = GameMenu.Mode.PAUSE
	pause_menu.game = self
	pause_menu.resume_requested.connect(close_pause_menu)
	pause_menu.tutorial_quit_requested.connect(func():
		close_pause_menu()
		if tutorial != null and is_instance_valid(tutorial):
			tutorial.quit())
	pause_menu.main_menu_requested.connect(func(): to_main_menu())
	add_child(pause_menu)
	get_tree().paused = true


func close_pause_menu() -> void:
	if pause_menu != null and is_instance_valid(pause_menu):
		pause_menu.queue_free()
	pause_menu = null
	get_tree().paused = false


func _physics_process(dt: float) -> void:
	if turnaround != null:
		turnaround.tick(dt)
		# Ohne Abfertigungsbedarf läuft die Zeit nicht weiter (z. B. Spieler startet ohne Jobs)
		if turnaround.running and turnaround.aircraft == player_aircraft and player_aircraft.seat_speed() > 5.0:
			turnaround.finish()
	if scenario != null and _alarm_next > 0.0:
		_alarm_next -= dt
		if _alarm_next <= 0.0:
			trigger_alarm()
			_alarm_next = _rng.randf_range(alarm_interval.x, alarm_interval.y)
	_update_parking_guide()
	_check_map_edge(dt)


## Nach der Landung (Spieler im Cockpit, am Boden, langsam): gelbe Bodenmarke zum freien Platz.
func _update_parking_guide() -> void:
	var gh := hud.ground_hud if hud != null else null
	if gh == null or session.context != InputBindings.Context.FLIGHT:
		return
	var t := player_aircraft.telemetry()
	if not t.on_ground:
		if t.height_agl > 30.0:
			_was_airborne = true
		return
	var lay := _player_layout()
	if _was_airborne and lay != null and player_aircraft.seat_speed() < 30.0:
		_was_airborne = false
		var spot := spawn_manager.free_spot(lay, player_aircraft)
		if spot >= 0:
			gh.parking_target = lay.parking_transform(spot).origin
			gh.has_parking_target = true
	if gh.has_parking_target and player_aircraft.global_position.distance_to(gh.parking_target) < 6.0 \
			and player_aircraft.seat_speed() < 1.0:
		gh.has_parking_target = false


## M4.7 (Feedback M4.6 L21): eigene Maschine verloren – Grund und Wartezeit sichtbar (vorher ohne Hinweis).
func _on_respawn_scheduled(a: Node3D, delay: float) -> void:
	if a != player_aircraft or hud == null or hud.combat == null:
		return
	var t := loss_text(a)
	hud.combat.show_loss(t, delay)
	hud.combat.kill_feed.add_text(null, "%s – neue Maschine in %d s." % [t, ceili(delay)], a)


static func loss_text(a: Node) -> String:
	var d = a.get("damage") if a != null else null
	if d is DamageModel:
		var dm := d as DamageModel
		if dm.outcome == DamageModel.Outcome.CRASHED and dm.crash_reason != "" and dm.killer == null:
			return "Bruchlandung – %s" % dm.crash_reason
		if dm.killer != null and is_instance_valid(dm.killer) and dm.killer != a:
			return "Abgeschossen"
		if dm.outcome == DamageModel.Outcome.CRASHED:
			return "Absturz"
	return "Maschine verloren"


func _on_respawned(a: Node3D) -> void:
	# M3.18 (Feedback G3): alte Aufträge der Maschine löschen, Personal räumt auf; eigene Maschine
	# „Nur auf Funk“: klare Meldung statt wartender Aufträge ohne Hinweis
	for ops in airfields.values():
		var msg: String = ops.dispatch.on_respawned(a)
		if msg != "" and ops == blue_ops and hud.combat != null:
			hud.combat.kill_feed.add_text(null, "Bodenpersonal: %s." % msg, a)
	if a != player_aircraft:
		return
	if hud != null and hud.combat != null:
		hud.combat.show_loss("", 0.0)
		# M4.7 (L21): Ersatzmaschine unversorgt? sagen, was zu tun ist
		var pa := player_aircraft as Aircraft
		if pa != null and HangarService.in_hall(pa):
			hud.combat.kill_feed.add_text(null, "Neue Maschine steht in der Halle – Funk Kanal 4 „Hinausschleppen“ (Motor erst draußen anlassen).", a)
		elif pa != null and (pa.damage.fuel.fraction() < 0.5 or pa.weapons.ammo() < pa.weapons.ammo_max() / 2):
			hud.combat.kill_feed.add_text(null, "Neue Maschine: Tank %d %%, MG %d %% – Bodenpersonal per Funk anfordern (Kanal 4)." % [
				roundi(pa.damage.fuel.fraction() * 100.0), roundi(100.0 * pa.weapons.ammo() / maxf(pa.weapons.ammo_max(), 1.0))], a)
	_was_airborne = false
	if session.seat == player_aircraft.pilot_seat or session.context == InputBindings.Context.FLIGHT:
		if player_aircraft.pilot_seat.controller != player:
			session.take_seat(player_aircraft.pilot_seat)
		player.reset_state(0.0)


func _print_ground_diagnostics() -> void:
	for i in airfields:
		print("Diagnose Boden ", airfields[i].diagnostics())
	var n := AirfieldOps.mesh_count(crew.visual) if crew != null else 0
	print("Diagnose Spielerfigur: Mesh %d, Animationen %d, AnimationTree %s" % [n,
		_anim_count(crew), str(crew != null and crew.anim_tree != null)])


static func _anim_count(c: CrewCharacter) -> int:
	if c == null or c.anim_tree == null:
		return 0
	var ap := c.anim_tree.get_node_or_null(c.anim_tree.anim_player) as AnimationPlayer
	return ap.get_animation_list().size() if ap != null else 0


func _exit_tree() -> void:
	Weather.reset()
	if GroundCrewBrain.player_probe.is_valid() and GroundCrewBrain.player_probe.get_object() == self:
		GroundCrewBrain.player_probe = Callable()


func _place_player_on_ground() -> void:
	player_aircraft.place_on_ground(_runway_spawn(0), TestWorld.RUNWAY_DIR)
	player.reset_state(0.0)   # Gas 0 → Parkbremse an


func _on_reset(in_air: bool) -> void:
	if not Authority.is_server():
		return
	if in_air:
		var b := Basis.looking_at(TestWorld.RUNWAY_DIR, Vector3.UP)
		var p := _runway_spawn(0) + Vector3(0, 500, 0)
		player_aircraft.place(Transform3D(b, p), 90.0, 0.8, false)
		player.reset_state(0.8, false)
	else:
		_place_player_on_ground()
	var ec := EngineControl.find(player_aircraft)
	if ec != null:
		ec.warm()                       # M3.5: Debug-Neustart (R/T) mit laufendem Motor
