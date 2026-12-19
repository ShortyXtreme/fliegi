class_name MatchRules
extends RefCounted
## Lobby-/Partie-Einstellungen, die mehrere Systeme lesen. Nur der Server ändert sie
## (ab M3 repliziert). Vertrag aus Paket 0: Felder nur in Paket 14 ergänzen.
## M3 (Paket 0a): Realismus-Stufe Bodenbetrieb und Startzustände der Maschinen
## (Konfig user://flugkern.cfg [m3] bodenbetrieb = "einfach" | "standard" | "authentisch",
## Startoption `-- --boden=einfach`).
## M4 (Paket 0a, docs/m4_vertrag.md §2.1): Partie-Tempo, Zeitlimit, Schutzphase, Seed
## (Konfig [m4] tempo = "schnell" | "normal" | "lang", zeitlimit = 75, seed = 1;
## Startoptionen `--tempo=`, `--zeitlimit=`, `--seed=`). Tempo multipliziert Produktion,
## Forschung, Bau und Reparatur, nie Fahren und Fliegen.

enum SpotMode { ARCADE, REALISTIC }
## M2.1: Zoom im Realistisch-Modus – nach Flugzeug (Visier-Upgrade), immer, nie.
enum RealisticZoom { AIRCRAFT, ALWAYS, NEVER }

## Eigenbeschuss: Treffer werden immer erkannt, Schaden nur wenn true (Entscheidung 4).
static var friendly_fire_damage := false
## Ausfallzeit nach Verlust/Ausstieg bis zum Neustart (s, Entscheidung 3).
static var respawn_delay := 15.0
## Wracks verschwinden nach (s).
static var wreck_lifetime := 75.0
## Abschuss-Kredit: letzter Schütze innerhalb dieses Fensters (s).
static var kill_credit_window := 30.0
## Erkennungs-/Marker-Modus (Entscheidung 2): Arcade = Vorhalt, Radar-Light, frühe Marker.
static var spot_mode: int = SpotMode.ARCADE
## Vorhaltepunkt und Radar-Light im HUD (nur Arcade, Lobby-Option).
static var lead_indicator := true
static var radar_light := true
## M4.3 (K4) Lobby-Option: Kniekarte zeigt die eigene Position (nur im Arcade-Flug; Standard aus).
static var knee_map_position := false
## M2.1 Lobby-Option (Konfig [m2] zoom_realistisch = "flugzeug" | "immer" | "nie").
static var realistic_zoom: int = RealisticZoom.AIRCRAFT
## Zoom-Faktor im Arcade-Modus (70° → 30°).
static var arcade_zoom_factor := 2.33


## --- M3: Bodenbetrieb ---
enum GroundRealism { EINFACH, STANDARD, AUTHENTISCH }
## Wie eine Maschine am Abstellplatz erscheint (SpawnManager, Paket 10).
enum StartKind { FIRST, AFTER_LOSS, AFTER_LANDING }
const GROUND_REALISM_NAMES := ["einfach", "standard", "authentisch"]
const CONFIG_PATH := "user://flugkern.cfg"
static var ground_realism: int = GroundRealism.STANDARD
## Erste Maschine einer Partie (PO-Entscheidung 6): 50 % Treibstoff, volle Munition.
static var first_fuel := 0.5
static var first_ammo := 1.0
## Nach Abschuss/Verlust: neue Maschine mit 15 % Treibstoff, ohne Munition.
static var loss_fuel := 0.15
static var loss_ammo := 0.0


## Anteil Treibstoff/Munition (0..1) für einen Start; -1 = Restzustand behalten.
static func start_fuel(kind: int) -> float:
	match kind:
		StartKind.FIRST: return first_fuel
		StartKind.AFTER_LOSS: return loss_fuel
	return -1.0


static func start_ammo(kind: int) -> float:
	match kind:
		StartKind.FIRST: return first_ammo
		StartKind.AFTER_LOSS: return loss_ammo
	return -1.0


## "einfach" | "standard" | "authentisch" (auch "vereinfacht") -> GroundRealism, sonst -1.
static func parse_ground_realism(s: String) -> int:
	s = s.strip_edges().to_lower()
	if s == "vereinfacht":
		return GroundRealism.EINFACH
	return GROUND_REALISM_NAMES.find(s)


static func ground_realism_name(r: int = -1) -> String:
	if r < 0:
		r = ground_realism
	return GROUND_REALISM_NAMES[clampi(r, 0, 2)]


## Stufe aus Konfig ([m3] bodenbetrieb=) und Kommandozeile (--boden=). Kommandozeile gewinnt.
static func load_ground_config(path: String = CONFIG_PATH,
		args: PackedStringArray = OS.get_cmdline_user_args()) -> void:
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		var r := parse_ground_realism(str(cf.get_value("m3", "bodenbetrieb", "standard")))
		if r >= 0:
			ground_realism = r
		else:
			push_warning("Unbekannte Stufe [m3] bodenbetrieb, nehme 'standard'")
	for a in args:
		if a.begins_with("--boden="):
			var r2 := parse_ground_realism(a.substr(8))
			if r2 >= 0:
				ground_realism = r2
			else:
				push_warning("Unbekannte Stufe '%s', nehme 'standard'" % a)


## --- M4: Partie (Paket 0a) ---
enum Tempo { SCHNELL, NORMAL, LANG }
const TEMPO_NAMES := ["schnell", "normal", "lang"]
const TEMPO_MUL := [1.5, 1.0, 0.6]
static var tempo: int = Tempo.NORMAL
## Zeitlimit der Partie (Partieminuten, 0 = aus). Standard 75.
static var time_limit_min := 75.0
## Schutzphase zu Partiebeginn (min): keine Angriffe auf Kerngebiete (GDD §2).
static var protection_min := 10.0
## Kapitulation: Kriegskraft so lange (min) unter capitulation_frac des eigenen Höchstwerts.
static var capitulation_min := 10.0
static var capitulation_frac := 0.25
## Grundwert für SimRng (alle Wirtschafts-/Konvoi-/Rollen-Zufälle leiten sich davon ab).
static var match_seed := 1


## Multiplikator für Produktion, Forschung, Bau und Reparatur (1,5 / 1,0 / 0,6).
static func tempo_mul(t: int = -1) -> float:
	if t < 0:
		t = tempo
	return TEMPO_MUL[clampi(t, 0, TEMPO_MUL.size() - 1)]


## "schnell" | "normal" | "lang" -> Tempo, sonst -1.
static func parse_tempo(s: String) -> int:
	return TEMPO_NAMES.find(s.strip_edges().to_lower())


static func tempo_name(t: int = -1) -> String:
	if t < 0:
		t = tempo
	return TEMPO_NAMES[clampi(t, 0, TEMPO_NAMES.size() - 1)]


## Partie-Einstellungen aus [m4] und Kommandozeile (--tempo=, --zeitlimit=, --seed=).
## Die Kommandozeile gewinnt. Ungültige Werte: Warnung, Standard bleibt.
static func load_match_config(path: String = CONFIG_PATH,
		args: PackedStringArray = OS.get_cmdline_user_args()) -> void:
	var cf := ConfigFile.new()
	var vals := {}
	if cf.load(path) == OK:
		for k in ["tempo", "zeitlimit", "seed"]:
			if cf.has_section_key("m4", k):
				vals[k] = str(cf.get_value("m4", k))
	for a in args:
		for k in ["tempo", "zeitlimit", "seed"]:
			if a.begins_with("--%s=" % k):
				vals[k] = a.substr(k.length() + 3)
	if vals.has("tempo"):
		var t := parse_tempo(vals.tempo)
		if t >= 0:
			tempo = t
		else:
			push_warning("Unbekanntes Tempo '%s', nehme 'normal'" % vals.tempo)
	if vals.has("zeitlimit"):
		if String(vals.zeitlimit).is_valid_float() and float(vals.zeitlimit) >= 0.0:
			time_limit_min = float(vals.zeitlimit)
		else:
			push_warning("Ungültiges Zeitlimit '%s'" % vals.zeitlimit)
	if vals.has("seed"):
		if String(vals.seed).is_valid_int():
			match_seed = int(vals.seed)
		else:
			push_warning("Ungültiger Seed '%s'" % vals.seed)


static func reset() -> void:
	tempo = Tempo.NORMAL
	time_limit_min = 75.0
	protection_min = 10.0
	capitulation_min = 10.0
	capitulation_frac = 0.25
	match_seed = 1
	friendly_fire_damage = false
	respawn_delay = 15.0
	wreck_lifetime = 75.0
	kill_credit_window = 30.0
	spot_mode = SpotMode.ARCADE
	lead_indicator = true
	radar_light = true
	knee_map_position = false
	realistic_zoom = RealisticZoom.AIRCRAFT
	arcade_zoom_factor = 2.33
	ground_realism = GroundRealism.STANDARD
	first_fuel = 0.5
	first_ammo = 1.0
	loss_fuel = 0.15
	loss_ammo = 0.0
