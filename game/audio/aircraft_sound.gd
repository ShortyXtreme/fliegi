class_name AircraftSound
extends Node3D
## M3.3: Geräusche eines Flugzeugs (Kind des Aircraft, 3D mit Doppler): Motor aus Drehzahl-Layern
## (Leerlauf/Mitte/Vollgas je Typ AircraftData.engine_sound, gleichleistend überblendet, Pitch =
## Drehzahl/Bezugsdrehzahl, Lautstärke nach Drehzahl und Gas), Fahrtwind, MG-Feuer
## (solange Schüsse kommen), Fahrwerk, Klappen, Aufsetzen, Bauchlandung, Brand.
## Entfernte Flugzeuge (> SoundDirector.CULL_AIRCRAFT) werden angehalten.
## M3.14: Motor-Layer datengetrieben (GameAudio.ENGINE_MANIFEST): Gruppen nach Last/Sicht/Entfernung/Teil,
## je Gruppe Drehzahl-Überblendung mit log-linearer Klangdrehzahl (sound_rpm), Entfernungs-
## Luftdämpfung, Stottern/Fehlzündung bei Motorschaden oder Überhitzung (engine_misfire + kurzes
## Absacken der Layer), MG innen (Cockpit, eigenes Flugzeug) / außen und Nachhall beim Absetzen.

var aircraft: Aircraft
var director: SoundDirector
var last_shot := -100000
## Motor-Layer (je ein Loop-Player; Beschreibung in engine_layers, GameAudio._layer); engine = erster Layer
var engines: Array[AudioStreamPlayer3D] = []
var engine_layers: Array = []
## Gruppe (part|view|dist|load) -> [Layer-Indizes nach ref aufsteigend], [refs]
var _groups := {}
## Aktuelle Gewichte (Tests/Diagnose): Layer-Index -> Gesamtgewicht 0..1
var layer_gain: Array[float] = []
## Gemeinsame Bezugsliste aller Layer (Tests); je Gruppe eigene in _groups
var engine_ref: Array[float] = []
var engine: AudioStreamPlayer3D
var engine_type := ""
var wind: AudioStreamPlayer3D
var mg: AudioStreamPlayer3D
var fire: AudioStreamPlayer3D
## Zustand für Ereignis-Erkennung
var _gear_cmd = null
var _flaps := -1.0
var _wheels := -1
var _belly := false
var _air_t := 0.0
## Aktueller Drehzahl-Anteil 0..1 und Motordrehzahl U/min (Tests)
var rpm := 0.0
var engine_rpm := 0.0
## M3.14: Klangdrehzahl (Bezug der Layer), Fehlzündungen (Zähler), Absacken der Layer (s)
var snd_rpm := 0.0
var misfires := 0
var _duck := 0.0
var _mg_on := false


func _ready() -> void:
	name = "Sound"
	engine_type = aircraft.data.engine_sound if aircraft.data != null else "v12"
	for l in GameAudio.engine_layers(engine_type):
		var p := _loop("", "Motor", 30.0)
		p.stream = l.stream
		engines.append(p)
		engine_layers.append(l)
		engine_ref.append(l.ref)
	if engines.is_empty():
		engines.append(_loop("", "Motor", 30.0))   # Audio-Paket fehlt: stummer Platzhalter
		engine_layers.append({"ref": 1000.0, "group": "mix|any|any|any", "load": "any", "view": "any", "dist": "any", "gain_db": 0.0})
		engine_ref.append(1000.0)
	for i in engine_layers.size():
		var g: String = engine_layers[i].group
		if not _groups.has(g):
			_groups[g] = [[], [] as Array[float]]
		_groups[g][0].append(i)
		(_groups[g][1] as Array[float]).append(float(engine_layers[i].ref))
	layer_gain.resize(engines.size())
	engine = engines[0]
	wind = _loop("wind", "Motor", 12.0)
	mg = _loop("mg_loop", "Waffen", 30.0)
	fire = _loop("fire", "Waffen", 10.0)


func _loop(n: String, bus: String, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = GameAudio.stream(n)
	p.bus = bus
	p.unit_size = unit
	p.max_distance = SoundDirector.CULL_AIRCRAFT
	p.attenuation_filter_cutoff_hz = 3500.0     # Luftdämpfung: entfernte Flugzeuge dumpfer
	p.attenuation_filter_db = -18.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(p)
	return p


## Gleichleistende Überblendung: Gewicht von Layer i bei Drehzahl r (Nachbarn = Stützstellen).
static func layer_weight(refs: Array[float], i: int, r: float) -> float:
	var r0 := refs[i]
	var x := 1.0
	if r <= r0 and i > 0:
		x = clampf((r - refs[i - 1]) / (r0 - refs[i - 1]), 0.0, 1.0)
	elif r > r0 and i + 1 < refs.size():
		x = clampf((refs[i + 1] - r) / (refs[i + 1] - r0), 0.0, 1.0)
	return sin(x * PI / 2.0)


## M3.14: Drehzahl -> Klangdrehzahl, log-linear: Leerlauf -> erster, Höchstdrehzahl -> letzter Bezug.
## (Prozedurale Layer 850…2750: fast die Identität; echte Aufnahmen 1740…2750: gestaucht.)
static func sound_rpm(rpm: float, lo: float, hi: float, refs: Array[float]) -> float:
	if refs.is_empty():
		return rpm
	var g := log(refs[-1] / refs[0]) / maxf(log(hi / lo), 1e-3)     # M4.9: kein NaN bei hi == lo
	return refs[0] * pow(maxf(rpm, 1.0) / lo, g)


## M3.14: Gewicht einer Layer-Gruppe nach Last (Gas 0..1), Sicht (innen = Cockpit des eigenen
## Flugzeugs) und Entfernung (GameAudio.engine_cfg near_m/far_m), jeweils gleichleistend.
static func group_weight(l: Dictionary, eload: float, is_inside: bool, dist: float) -> float:
	var w := 1.0
	match String(l.get("load", "any")):
		"on":
			w *= sin(eload * PI / 2.0)
		"off":
			w *= cos(eload * PI / 2.0)
	match String(l.get("view", "any")):
		"inside":
			w *= 1.0 if is_inside else 0.0
		"outside":
			w *= 0.0 if is_inside else 1.0
	var n: float = GameAudio.engine_cfg.near_m
	var f: float = GameAudio.engine_cfg.far_m
	var x := clampf((dist - n) / maxf(f - n, 1.0), 0.0, 1.0)
	match String(l.get("dist", "any")):
		"near":
			w *= cos(x * PI / 2.0)
		"far":
			w *= sin(x * PI / 2.0)
	return w


## M3.14: Stärke der Motorstörung 0..1 (Schaden am Motor unter engine_light_below, Kühlmittel über
## coolant_hot); 0 = rund.
func engine_trouble() -> float:
	var sev := 0.0
	var dm = aircraft.damage
	if dm != null:
		var f: float = dm.hp_fraction(DamageModel.Zone.ENGINE)
		var lim: float = dm.profile.engine_light_below if dm.profile != null else 0.7
		sev = clampf((lim - f) / maxf(lim, 0.01), 0.0, 1.0)
	if aircraft.data != null:
		sev = maxf(sev, clampf((aircraft.flight.telemetry.coolant_temp - aircraft.data.coolant_hot) / 20.0, 0.0, 1.0))
	return sev


static func _run(p: AudioStreamPlayer3D, on: bool) -> void:
	if p.stream == null:
		return
	if on and not p.playing:
		p.play(randf() * 0.5)
	elif not on and p.playing:
		p.stop()


## Innenperspektive: eigenes Flugzeug in der Cockpit-Ansicht.
func inside() -> bool:
	return director != null and director.player == aircraft and GameAudio.cockpit


func _physics_process(dt: float) -> void:
	if aircraft == null or not is_instance_valid(aircraft) or aircraft.flight == null:
		return
	var t := aircraft.flight.telemetry
	var cam := director.cam if director != null else null
	var far := cam != null and cam.global_position.distance_to(aircraft.global_position) > SoundDirector.CULL_AIRCRAFT
	var dead := aircraft.damage != null and (aircraft.damage.is_destroyed or aircraft.damage.engine_dead)
	# M3.5: Motor aus (abgestellt/kalt) – kein Motorklang, sobald er ausgelaufen ist
	dead = dead or (not aircraft.flight.engine.running and t.throttle_actual < 0.02)
	# Motor: Drehzahl aus Gas (Fahrtwind treibt den Propeller mit), Layer überblenden
	rpm = clampf(0.25 + 0.6 * t.throttle_actual + 0.15 * clampf(t.airspeed / 120.0, 0.0, 1.0), 0.0, 1.0)
	var lo := aircraft.data.engine_rpm_idle if aircraft.data != null else 850.0
	var hi := aircraft.data.engine_rpm_max if aircraft.data != null else 2800.0
	engine_rpm = lerpf(lo, hi, (rpm - 0.25) / 0.75)
	var base_db := lerpf(-8.0, 0.0, rpm) + lerpf(-3.0, 2.0, clampf(t.throttle_actual, 0.0, 1.0))
	# Stottern: zufällige Fehlzündungen, Rate mit der Störung (bis ≈ 1,5/s)
	_duck = maxf(_duck - dt, 0.0)
	var sev := engine_trouble() if not dead and not far else 0.0
	if sev > 0.0 and randf() < sev * 1.5 * dt:
		misfires += 1
		_duck = randf_range(0.08, 0.22)
		if director != null:
			director.play_3d("engine_misfire", aircraft.global_position, "Motor", -2.0, randf_range(0.9, 1.1), 20.0)
	if _duck > 0.0:
		base_db -= 14.0
	var dist := cam.global_position.distance_to(aircraft.global_position) if cam != null else 0.0
	var eload := clampf(t.throttle_actual, 0.0, 1.0)
	for g in _groups:
		var idx: Array = _groups[g][0]
		var refs: Array[float] = _groups[g][1]
		var gs := sound_rpm(engine_rpm, lo, hi, refs)
		if g == engine_layers[0].group:
			snd_rpm = gs
		var gw := group_weight(engine_layers[idx[0]], eload, inside(), dist)
		for k in idx.size():
			var i: int = idx[k]
			var wgt := layer_weight(refs, k, gs) * gw
			layer_gain[i] = wgt
			var p := engines[i]
			_run(p, not far and not dead and wgt > 0.001)
			p.pitch_scale = clampf(gs / refs[k], 0.5, 2.0)
			p.volume_db = base_db + float(engine_layers[i].gain_db) + linear_to_db(maxf(wgt, 0.001))
	# Fahrtwind
	var w := clampf((t.airspeed - 12.0) / 110.0, 0.0, 1.0)
	_run(wind, not far and w > 0.02)
	wind.volume_db = linear_to_db(maxf(w, 0.001)) - 2.0 + GameAudio.gain_db("wind")
	wind.pitch_scale = 0.7 + 0.7 * w
	# MG: solange in den letzten 120 ms geschossen wurde; innen (Cockpit, eigenes Flugzeug) / außen,
	# beim Absetzen Nachhall
	var mg_on := not far and Time.get_ticks_msec() - last_shot < 120
	var want := GameAudio.stream("mg_int" if inside() else "mg_loop")
	if want != null and mg.stream != want and not mg.playing:
		mg.stream = want
		mg.volume_db = GameAudio.gain_db("mg_int" if inside() else "mg_loop")
	_run(mg, mg_on)
	if _mg_on and not mg_on and director != null and not far:
		director.play_3d("mg_tail", aircraft.global_position, "Waffen", -3.0 if inside() else 0.0, 1.0, 30.0)
	_mg_on = mg_on
	# Brand
	_run(fire, not far and aircraft.damage != null and aircraft.damage.is_burning())
	if far:
		return
	var pos := aircraft.global_position
	# Fahrwerk / Klappen (Kommando-Wechsel)
	if _gear_cmd != null and _gear_cmd != t.gear_down_cmd and not t.gear_blocked:
		director.play_3d("gear", pos, "Motor", -4.0, 1.0, 8.0)
	_gear_cmd = t.gear_down_cmd
	var fl := t.commands.flaps
	if _flaps >= 0.0 and absf(fl - _flaps) > 0.05:
		director.play_3d("flaps", pos, "Motor", -6.0, 1.0, 8.0)
	_flaps = fl
	# Aufsetzen (nach mindestens 0,5 s in der Luft) und Bauchlandung
	if t.wheels_in_contact == 0:
		_air_t += dt
	if _wheels == 0 and t.wheels_in_contact > 0 and _air_t > 0.5:
		var hard := clampf(-t.climb_rate / 4.0, 0.2, 1.0)
		director.play_3d("touchdown", pos, "Motor", linear_to_db(hard), 1.0, 10.0)
	if t.wheels_in_contact > 0:
		_air_t = 0.0
	_wheels = t.wheels_in_contact
	if t.belly_contact and not _belly and t.airspeed > 8.0:
		director.play_3d("crash", pos, "Motor", 0.0, 1.0, 14.0)
	_belly = t.belly_contact
