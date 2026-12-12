class_name MatchScenario
extends CombatScenario
## M4 (Integration, docs/m4_vertrag.md §7): Szenario „Partie“ gegen die KI-Nation Rot. Erweitert
## das M3-Szenario „Luftkampf“ (Rückfall: Startoption `--szenario=luftkampf`):
##  - Rot: `enemy_count` KI-Jäger am Platz Rot, Blau: `wing_count` KI-Flügelleute am Platz Blau.
##    Alle starten abgestellt und warten (AirfieldPhases.launch_hold), bis der Staffelplaner ihrer
##    Nation sie für eine Sortie einteilt (SortieDispatcher). Keine Bodenleitung, keine Patrouille.
##  - Neustart nach Verlust nur mit freier Maschine aus dem Kontingent (AircraftPool, MatchSetup).
## Einstellungen: user://flugkern.cfg Abschnitt [m4] (rot_ki = 1..6, blau_ki = 0..4) oder
## Startoptionen `--rot-ki=4 --blau-ki=2`. KI-Stufe wie M2 ([m2] ki_stufe / --ki=).

const RED_DEFAULT := 4
const BLUE_DEFAULT := 2

var wing_count := BLUE_DEFAULT
## Blaue KI-Maschinen und ihre Piloten (Flügelleute des Spielers).
var wingmen: Array[Aircraft] = []
var wing_brains: Array[AIPilotBrain] = []
var _wing_counter := 1


func load_config() -> void:
	super.load_config()
	enemy_count = RED_DEFAULT
	var cf := ConfigFile.new()
	if cf.load(CONFIG_PATH) == OK:
		enemy_count = int(cf.get_value("m4", "rot_ki", enemy_count))
		wing_count = int(cf.get_value("m4", "blau_ki", wing_count))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rot-ki="):
			enemy_count = int(a.substr(9))
		elif a.begins_with("--blau-ki="):
			wing_count = int(a.substr(10))
	enemy_count = clampi(enemy_count, 1, 6)
	wing_count = clampi(wing_count, 0, 4)
	gci_enabled = false


## Rot wie M3 (am Boden), dazu die blauen Flügelleute.
func spawn_enemies(data: AircraftData, spawn_manager: SpawnManager) -> void:
	super.spawn_enemies(data, spawn_manager)
	for k in wing_count:
		var a := Aircraft.create(data)
		a.name = "BlueAIAircraft%d" % (k + 1)
		a.nation_id = Nations.BLUE
		game.add_child(a)
		var br := AIPilotBrain.new()
		br.name = "BlueAIBrain%d" % (k + 1)
		br.difficulty = AIDifficulty.load_level(difficulty)
		br.rng_seed = 2000 + k
		game.add_child(br)
		wingmen.append(a)
		wing_brains.append(br)


## Rot auf Platz Rot (super), Blau auf Platz Blau; alle warten abgestellt auf einen Auftrag.
func spawn_enemies_on_ground(spawn_manager: SpawnManager, layout: AirfieldLayout) -> void:
	super.spawn_enemies_on_ground(spawn_manager, layout)
	var blue_layout: AirfieldLayout = world.airfield_layout(blue_field) if world.has_method("airfield_layout") else null
	for k in wingmen.size():
		var a := wingmen[k]
		var br := wing_brains[k]
		_wing_counter += 1
		a.set_meta("display_name", "Blau %d" % _wing_counter)
		var home := field_center(blue_field)
		br.patrol_center = home
		br.patrol_altitude = home.y + PATROL_AGL
		br.patrol_radius = 1500.0
		br.home = home + Vector3(0, 600.0, 0)
		if not Authority.is_server() or blue_layout == null:
			continue
		a.pilot_seat.possess(br)
		spawn_manager.register_ground(a, br, blue_layout,
				func(): return _rng.randf_range(enemy_respawn_min, enemy_respawn_max))
		spawn_manager.spawn_on_ground(a, blue_layout, MatchRules.StartKind.FIRST)
		a.pilot_seat.possess(br)
	for br in brains + wing_brains:
		hold(br)


## KI-Maschine bleibt abgestellt, bis der SortieDispatcher sie einteilt.
static func hold(br: AIPilotBrain) -> void:
	if br != null and br.airfield != null:
		br.airfield.launch_hold = true


## Alle KI-Maschinen einer Nation mit Pilot: [[Aircraft, AIPilotBrain], …].
func fleet(nation: int) -> Array:
	var out: Array = []
	var src_a: Array[Aircraft] = enemies if nation == Nations.RED else wingmen
	var src_b: Array[AIPilotBrain] = brains if nation == Nations.RED else wing_brains
	for k in src_a.size():
		out.append([src_a[k], src_b[k]])
	return out
