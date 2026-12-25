class_name GameAudio
extends RefCounted
## M3.3: Audio-Grundlage. Busse Master/Motor/Waffen/Umgebung/UI (zur Laufzeit angelegt),
## Lautstärken aus GameSettings ([audio] in user://flugkern.cfg), Klänge aus res://assets/audio.
## M3.14: echte Aufnahmen (res://assets/audio/real/, tools/build_real_audio.py, CC0/CC BY) sind die
## Hauptschicht; die prozeduralen Klänge (tools/gen_audio*.py) bleiben Rückfall (FALLBACK). Varianten
## heißen <name>_1.ogg … <name>_9.ogg, stream() wählt zufällig. Fehlen die Klänge (Audio-Paket nicht
## geladen), bleibt das Spiel stumm, läuft aber weiter. Headless: Master stumm.
## Cockpit-Ansicht: Tiefpass auf Motor/Waffen (set_cockpit).

const DIR := "res://assets/audio/%s.ogg"
const REAL_DIR := "res://assets/audio/real/%s.ogg"
const BUSES := ["Motor", "Waffen", "Umgebung", "UI"]
## Klang -> Loop?
const SOUNDS := {
	"wind": true, "gear": false, "flaps": false,
	"touchdown": false, "crash": false, "mg_loop": true, "hit_own": false, "hit_enemy": false,
	"explosion": false, "fire": true, "eject": false, "step_grass": false, "truck_idle": true,
	"pump": true, "crate_down": false, "crate_up": false, "hatch": false, "belt": false,
	"tool": true, "enter": false, "alarm_siren": true, "alarm_bell": true, "ambient": true, "ui_click": false,
	"ui_confirm": false, "ui_step": false,
	"starter_whine": false, "engine_catch": false, "engine_stop": false, "switch": false,   # M3.5
	# M3.14 (nur echte Aufnahmen; Rückfall siehe FALLBACK)
	"mg_int": true, "mg_tail": false, "hit_metal": false, "hit_wood": false, "ricochet": false, "whiz": false,
	"crash_impact": false, "engine_misfire": false, "engine_starve": false, "truck_start": false,
	"truck_drive": true, "hatch_open": false,
	# M4.3 (K9): Flak, Bomben, Gebäudetreffer (prozedural, tools/gen_audio_m4_3.py; real/<name>.ogg ersetzt sie)
	"flak_shot": false, "flak_burst": false, "bomb_impact": false, "building_hit": false,
}
## M3.14: fehlt die echte Aufnahme, gilt der prozedurale Klang dieses Namens ("" = kein Rückfall).
const FALLBACK := {"mg_int": "mg_loop", "mg_tail": "", "hit_metal": "hit_enemy", "hit_wood": "hit_own",
	"ricochet": "", "whiz": "", "crash_impact": "explosion", "engine_misfire": "", "engine_starve": "engine_stop",
	"truck_start": "", "truck_drive": "truck_idle", "hatch_open": "hatch"}

## Motor-Klänge je Typ (AircraftData.engine_sound): Drehzahl-Layer als Loops in
## res://assets/audio/engines/<typ>/<layer>.ogg – austauschbar gegen Aufnahmen (gleiche Namen;
## die Bezugsdrehzahl des Layers steht in ENGINE_RPM). Fehlende Layer werden übersprungen.
const ENGINE_DIR := "res://assets/audio/engines/%s/%s.ogg"
const ENGINE_LAYERS := ["idle", "mid", "full"]
const ENGINE_RPM := {"v12": [850.0, 1800.0, 2750.0], "radial": [700.0, 1550.0, 2450.0]}
## M3.14: echte Motor-Layer, datengetrieben aus ENGINE_MANIFEST (real/engines.json) – neue Aufnahmen
## ohne Codeänderung: Dateien nach real/ legen und im Manifest eintragen. Aufbau:
##   {"near_m": 150, "far_m": 900, "cockpit_lowpass_hz": 1600,
##    "types": {"v12": {"layers": [{"file": "engines/v12/idle.ogg", "ref_rpm": 1740,
##        "load": "any|on|off", "part": "mix|prop|exhaust", "view": "any|inside|outside",
##        "dist": "any|near|far", "gain_db": 0.0}, …]}}}
## Layer gleicher Gruppe (part, view, dist, load) werden nach Drehzahl überblendet (Pitch = Klang-
## drehzahl/ref_rpm, Klangdrehzahl log-linear auf [kleinste, größte] ref_rpm der Gruppe), die Gruppen
## nach Last (Gas), Sicht (Cockpit des eigenen Flugzeugs) und Entfernung gewichtet (AircraftSound).
## Typ fehlt im Manifest oder eine Datei fehlt -> prozedurale Layer (ENGINE_RPM) als Rückfall.
const ENGINE_MANIFEST := "res://assets/audio/real/engines.json"
## M3.14: optionale Mischung je Klang (real/sounds.json): {"<name>": {"gain_db": -3.0, "loop": true}}
const SOUND_MANIFEST := "res://assets/audio/real/sounds.json"
const LAYER_KEYS := {"load": ["any", "on", "off"], "part": ["mix", "prop", "exhaust"],
	"view": ["any", "inside", "outside"], "dist": ["any", "near", "far"]}
## Alarmton-Einstellung -> Klang
const ALARM := {"sirene": "alarm_siren", "glocke": "alarm_bell"}

static var _streams := {}
## Klang -> [Varianten] (echte Aufnahmen); _streams hält die erste
static var _variants := {}
static var _real := {}
static var _engines := {}
static var _engine_real := {}
## Motor-Einstellungen aus dem Manifest (Entfernungsgrenzen nah/fern, Cockpit-Tiefpass)
static var engine_cfg := {"near_m": 150.0, "far_m": 900.0, "cockpit_lowpass_hz": 1600.0}
## Klang -> Pegel (dB) aus SOUND_MANIFEST
static var _gain := {}
## Fehler beim Lesen der Manifeste (Diagnose/Tests)
static var manifest_errors: Array[String] = []
static var _ready := false
static var cockpit := false


static func setup() -> void:
	if _ready:
		return
	_ready = true
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, &"Master")
	for b in ["Motor", "Waffen"]:
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 1600.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(b), lpf)
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(b), 0, false)
	var smf := _json(SOUND_MANIFEST)
	for k in SOUNDS:
		var e: Dictionary = smf.get(k, {})
		var loop: bool = e.get("loop", SOUNDS[k])
		_gain[k] = float(e.get("gain_db", 0.0))
		var vars := []
		for p in [REAL_DIR % k] + range(1, 10).map(func(i): return REAL_DIR % ("%s_%d" % [k, i])):
			var s := _load(p, loop)
			if s != null:
				vars.append(s)
		if not vars.is_empty():
			_real[k] = true
		else:
			var fb: String = FALLBACK.get(k, k)
			var s := _load(DIR % fb, SOUNDS[k]) if fb != "" else null
			if s != null:
				vars.append(s)
		if not vars.is_empty():
			_variants[k] = vars
			_streams[k] = vars[0]
	var emf := _json(ENGINE_MANIFEST)
	for key in ["near_m", "far_m", "cockpit_lowpass_hz"]:
		if emf.has(key):
			engine_cfg[key] = float(emf[key])
	var types: Dictionary = emf.get("types", {})
	var names := ENGINE_RPM.keys()
	for t in types:
		if not t in names:
			names.append(t)
	for typ in names:
		var layers := _manifest_layers(typ, types.get(typ, {}))
		_engine_real[typ] = not layers.is_empty()
		if layers.is_empty():
			for i in ENGINE_LAYERS.size():
				var s := _load(ENGINE_DIR % [typ, ENGINE_LAYERS[i]], true)
				if s != null:
					layers.append(_layer(s, float(ENGINE_RPM[typ][i]), {}))
		_engines[typ] = layers
	for b in ["Motor", "Waffen"]:
		var i := AudioServer.get_bus_index(b)
		var lpf := AudioServer.get_bus_effect(i, 0) as AudioEffectLowPassFilter if i >= 0 else null
		if lpf != null and engine_cfg.cockpit_lowpass_hz > 0.0:
			lpf.cutoff_hz = engine_cfg.cockpit_lowpass_hz
	apply_volumes()


static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		manifest_errors.append("%s: kein gültiges JSON" % path.get_file())
		return {}
	return d


## Ein Motor-Layer: {stream, ref, load, part, view, dist, gain_db, group}.
static func _layer(s: AudioStream, ref: float, e: Dictionary) -> Dictionary:
	var l := {"stream": s, "ref": ref, "gain_db": float(e.get("gain_db", 0.0))}
	for k in LAYER_KEYS:
		var v := String(e.get(k, LAYER_KEYS[k][0]))
		if not v in LAYER_KEYS[k]:
			manifest_errors.append("Layer %s: %s=%s unbekannt" % [e.get("file", "?"), k, v])
			v = LAYER_KEYS[k][0]
		l[k] = v
	l["group"] = "%s|%s|%s|%s" % [l.part, l.view, l.dist, l.load]
	return l


## Layer eines Typs aus dem Manifest; leer, wenn der Typ fehlt oder eine Datei nicht lädt (dann
## gilt der Typ komplett prozedural – keine halbe Mischung).
static func _manifest_layers(typ: String, t: Dictionary) -> Array:
	var out := []
	for e in t.get("layers", []):
		var s := _load(REAL_DIR.replace("%s.ogg", "%s") % String(e.get("file", "")), true)
		if s == null or float(e.get("ref_rpm", 0.0)) <= 0.0:
			manifest_errors.append("Motor %s: Layer %s fehlt oder ohne ref_rpm" % [typ, e.get("file", "?")])
			return []
		out.append(_layer(s, float(e.ref_rpm), e))
	out.sort_custom(func(a, b): return a.ref < b.ref)
	return out


## Pegel (dB) eines Klangs aus real/sounds.json (0 ohne Eintrag).
static func gain_db(n: String) -> float:
	return float(_gain.get(n, 0.0))


static func _load(p: String, loop: bool) -> AudioStreamOggVorbis:
	if not ResourceLoader.exists(p):
		return null
	var s := load(p) as AudioStreamOggVorbis
	if s != null:
		s.loop = loop
	return s


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func stream(n: String) -> AudioStream:
	var v: Array = _variants.get(n, [])
	if v.size() > 1:
		return v[randi() % v.size()]
	return _streams.get(n, _synth.get(n))


## M4.8: zur Laufzeit erzeugten Klang anmelden (SynthBells: Tischglocke, Feldtelefon).
static func register_stream(n: String, s: AudioStream) -> void:
	if s != null:
		_synth[n] = s


## M4.8: zur Laufzeit erzeugte Klänge (eigene Liste – loaded_count/Diagnose zählen nur Dateien).
static var _synth := {}


## Klang stammt aus einer echten Aufnahme (nicht prozedural)?
static func is_real(n: String) -> bool:
	return _real.has(n)


static func variants(n: String) -> Array:
	return _variants.get(n, [])


## Motor-Layer des Typs sind echte Aufnahmen?
static func engine_is_real(typ: String) -> bool:
	return bool(_engine_real.get(typ, false))


## Erwartete Anzahl Motor-Layer bei vollständigem Audio-Paket (Diagnose/Selbsttest).
static func expected_engine_layers() -> int:
	var n := 0
	var types: Dictionary = _json(ENGINE_MANIFEST).get("types", {})
	var names := ENGINE_RPM.keys()
	for t in types:
		if not t in names:
			names.append(t)
	for typ in names:
		n += (types[typ] as Dictionary).get("layers", []).size() if types.has(typ) else ENGINE_LAYERS.size()
	return n


## Motor-Layer eines Typs (Dictionaries, siehe _layer), nach ref aufsteigend; unbekannt -> v12.
static func engine_layers(typ: String) -> Array:
	return _engines.get(typ, _engines.get("v12", []))


## Klang des eingestellten Alarmtons.
static func alarm_sound() -> String:
	return ALARM.get(String(GameSettings.get_value("alarmton")), "alarm_siren")


static func loaded_count() -> int:
	return _streams.size()


## Lautstärke 0..1 je Bus aus den Einstellungen; Headless immer stumm.
static func apply_volumes() -> void:
	for pair in [["Master", "vol_master"], ["Motor", "vol_motor"], ["Waffen", "vol_waffen"],
			["Umgebung", "vol_umgebung"], ["UI", "vol_ui"]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i < 0:
			continue
		var v := float(GameSettings.get_value(pair[1]))
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001 or (pair[0] == "Master" and is_headless()))


## Cockpit: Motor/Waffen gedämpft und tiefpassgefiltert (geschlossene Haube).
static func set_cockpit(on: bool) -> void:
	if on == cockpit:
		return
	cockpit = on
	for b in ["Motor", "Waffen"]:
		var i := AudioServer.get_bus_index(b)
		if i >= 0 and AudioServer.get_bus_effect_count(i) > 0:
			AudioServer.set_bus_effect_enabled(i, 0, on)


## Diagnose (Selbsttest/Log).
static func diagnostics() -> String:
	var b := []
	for n in ["Master"] + BUSES:
		var i := AudioServer.get_bus_index(n)
		if i >= 0:
			b.append("%s %.0f dB%s" % [n, AudioServer.get_bus_volume_db(i), " stumm" if AudioServer.is_bus_mute(i) else ""])
	var el := 0
	for typ in _engines:
		el += (_engines[typ] as Array).size()
	return "Audio-Busse %d (%s), Streams geladen %d/%d (echt %d), Motor-Layer %d/%d" % [b.size(), ", ".join(b),
		_streams.size(), SOUNDS.size(), _real.size(), el, expected_engine_layers()]


## Einmal-Klang ohne Position (UI); braucht einen Knoten im Baum.
static func ui(host: Node, n: String) -> void:
	var d: SoundDirector = SoundDirector.instance
	if d != null and is_instance_valid(d) and host != null:
		d.play_2d(n, "UI")
