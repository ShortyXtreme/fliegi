extends TestSuite
## M3.14 Echte Aufnahmen (assets/audio/real, tools/build_real_audio.py): alle Streams geladen,
## Loops nahtlos (in Godot dekodiert über die Loop-Grenze gemessen), Pegel in der Spanne
## (Messbericht real/manifest.json und dekodierter Pegel), Drehzahl-Mapping, stummes Spiel ohne
## Audio-Paket ohne Absturz.

const MANIFEST := "res://assets/audio/real/manifest.json"


func _manifest() -> Dictionary:
	var txt := FileAccess.get_file_as_string(MANIFEST)
	var d = JSON.parse_string(txt) if txt != "" else null
	return d.get("sounds", {}) if d is Dictionary else {}


## Dekodiert frames Stereo-Frames ab Sekunde from (Loop läuft weiter) -> Mono-Samples.
static func _decode(s: AudioStream, from: float, frames: int) -> PackedFloat32Array:
	var pb := s.instantiate_playback()
	pb.start(from)
	var buf := pb.mix_audio(1.0, frames)
	var out := PackedFloat32Array()
	out.resize(buf.size())
	for i in buf.size():
		out[i] = (buf[i].x + buf[i].y) * 0.5
	pb.stop()
	return out


static func _rms_db(x: PackedFloat32Array, a: int, b: int) -> float:
	var e := 0.0
	for i in range(a, b):
		e += x[i] * x[i]
	return 10.0 * log(e / maxf(b - a, 1) + 1e-12) / log(10.0)


## Naht-Kennzahl: größter Schritt um die Loop-Grenze (±3 ms) / größter Schritt im Rest der
## Messung, und Pegelsprung 25 ms vor/nach der Grenze (dB).
static func seam(s: AudioStreamOggVorbis) -> Array:
	var rate := float(AudioServer.get_mix_rate())
	var pre := 0.1
	var x := _decode(s, s.get_length() - pre, int(rate * 2.0 * pre))
	var b := int(rate * pre)
	var w := int(rate * 0.003)
	var at := 0.0
	var rest := 0.0
	for i in range(1, x.size()):
		var d := absf(x[i] - x[i - 1])
		if absf(i - b) <= w:
			at = maxf(at, d)
		else:
			rest = maxf(rest, d)
	var n := int(rate * 0.025)
	return [at / maxf(rest, 1e-9), absf(_rms_db(x, b - n, b) - _rms_db(x, b, b + n)), x.size()]


func test_real_streams_loaded() -> Array:
	GameAudio.setup()
	var man := _manifest()
	var missing := []
	for k in GameAudio.SOUNDS:
		if GameAudio.stream(k) == null:
			missing.append(k)
	var real := 0
	for k in GameAudio.SOUNDS:
		real += 1 if GameAudio.is_real(k) else 0
	var var_ok := GameAudio.variants("hit_metal").size() == 5 and GameAudio.variants("explosion").size() == 3 \
		and GameAudio.variants("hit_wood").size() == 3 and GameAudio.variants("whiz").size() == 3
	var eng_ok := GameAudio.engine_is_real("v12") and GameAudio.engine_layers("v12").size() == GameAudio.expected_engine_layers() - 3 \
		and GameAudio.engine_layers("radial").size() == 3
	# Bezugsdrehzahlen im Motor-Manifest = Messbericht der Aufnahmen
	for l in GameAudio.engine_layers("v12"):
		var e: Dictionary = man.get((l.stream as Resource).resource_path.get_file().get_basename().insert(0, "engines/v12/"), {})
		eng_ok = eng_ok and absf(float(e.get("ref_rpm", 0)) - float(l.ref)) < 1.0
	eng_ok = eng_ok and GameAudio.manifest_errors.is_empty()
	var bytes := 0
	for k in man:
		bytes += int(man[k].get("bytes", 0))
	var ok := missing.is_empty() and real >= 29 and var_ok and eng_ok and bytes < 8_000_000
	return [ok, "%s | fehlend %s, echt %d, Varianten %s, Motor %s, %.2f MB" % [GameAudio.diagnostics(), missing,
		real, var_ok, eng_ok, bytes / 1e6]]


## Alle Loops (Motor-Layer und Dauerklänge) nahtlos: kein Sprung an der Loop-Grenze.
func test_real_loops_seamless() -> Array:
	GameAudio.setup()
	var loops := []
	for l in GameAudio.engine_layers("v12"):
		loops.append(["v12@%d" % int(l.ref), l.stream])
	for k in GameAudio.SOUNDS:
		if GameAudio.SOUNDS[k] and GameAudio.is_real(k):
			loops.append([k, GameAudio.stream(k)])
	var bad := []
	var worst := 0.0
	for e in loops:
		var r := seam(e[1])
		worst = maxf(worst, r[0])
		# Glocke: stille Grenze (Ausklingen) – Pegelsprung dort bedeutungslos
		if r[2] < 1000 or r[0] > 1.0 or (r[1] > 4.0 and e[0] != "alarm_bell"):
			bad.append("%s %.2f/%.1f dB" % [e[0], r[0], r[1]])
	return [loops.size() >= 12 and bad.is_empty(), "%d Loops, größter Grenz-/Innenschritt %.2f, auffällig %s" % [
		loops.size(), worst, bad]]


## Pegel: Messbericht innerhalb ±1,5 LU des prozeduralen Vorgängers, Spitzen ≤ −0,5 dBFS,
## dekodierter Pegel jedes echten Klangs zwischen −45 und −3 dBFS RMS.
func test_real_levels() -> Array:
	GameAudio.setup()
	var man := _manifest()
	var bad := []
	for k in man:
		var e: Dictionary = man[k]
		if absf(float(e.lufs) - float(e.ref_lufs)) > 1.5 or float(e.peak_db) > -0.5:
			bad.append("%s %.1f/%.1f LUFS %.1f dB" % [k, e.lufs, e.ref_lufs, e.peak_db])
	var rate := float(AudioServer.get_mix_rate())
	for k in GameAudio.SOUNDS:
		if not GameAudio.is_real(k):
			continue
		var s: AudioStream = GameAudio.stream(k)
		var x := _decode(s, 0.0, int(rate * minf(s.get_length(), 1.0)))
		var db := _rms_db(x, 0, x.size())
		if db < -45.0 or db > -3.0:
			bad.append("%s %.1f dBFS" % [k, db])
	return [man.size() >= 50 and bad.is_empty(), "%d Einträge, außerhalb %s" % [man.size(), bad]]


## Drehzahl-Mapping: Leerlauf -> erster Bezug, Höchstdrehzahl -> letzter, monoton; Überblendung der
## fünf echten Layer gleichleistend.
func test_engine_rpm_mapping() -> Array:
	var refs: Array[float] = []
	refs.assign(GameAudio.engine_layers("v12").map(func(l): return float(l.ref)))
	var a := AircraftSound.sound_rpm(850.0, 850.0, 2800.0, refs)
	var b := AircraftSound.sound_rpm(2800.0, 850.0, 2800.0, refs)
	var ok := absf(a - refs[0]) < 1.0 and absf(b - refs[-1]) < 1.0
	var last := 0.0
	for r in range(850, 2801, 50):
		var s := AircraftSound.sound_rpm(float(r), 850.0, 2800.0, refs)
		ok = ok and s > last
		last = s
		var pw := 0.0
		for i in refs.size():
			pw += pow(AircraftSound.layer_weight(refs, i, s), 2)
		ok = ok and absf(pw - 1.0) < 0.01
	var proc: Array[float] = [850.0, 1800.0, 2750.0]
	ok = ok and absf(AircraftSound.sound_rpm(1800.0, 850.0, 2800.0, proc) - 1800.0) < 40.0
	return [ok, "850 -> %.0f, 2800 -> %.0f, monoton und gleichleistend %s" % [a, b, ok]]


## Ohne Audio-Paket (keine Streams, keine Layer): Spiel läuft stumm weiter, kein Absturz.
func test_silent_without_audio() -> Array:
	GameAudio.setup()
	var keep := [GameAudio._streams, GameAudio._variants, GameAudio._engines, GameAudio._real]
	GameAudio._streams = {}
	GameAudio._variants = {}
	GameAudio._engines = {}
	GameAudio._real = {}
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(5)
	EngineControl.of(g.player_aircraft).warm()
	var cb := CombatEvents.bus()
	cb.shot_fired.emit(g.player_aircraft, 0, 1)
	cb.hit_confirmed.emit(null, g.player_aircraft, DamageModel.Zone.WING_L, 5.0)
	GroundEvents.bus().alarm_started.emit(10.0)
	await _step(20)
	var s: AircraftSound = g.sound.aircraft.get(g.player_aircraft)
	var ok := s != null and not s.engine.playing and g.sound.voices() == 0 and GameAudio.stream("hit_metal") == null
	GroundEvents.bus().alarm_ended.emit(true)
	g.queue_free()
	await _step(2)
	GameAudio._streams = keep[0]
	GameAudio._variants = keep[1]
	GameAudio._engines = keep[2]
	GameAudio._real = keep[3]
	return [ok, "stumm ohne Streams: %s" % ok]


## Stottern bei Motorschaden / Überhitzung, Spucken bei leerem Tank (Klang über EngineControl).
func test_engine_trouble_misfires() -> Array:
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(5)
	var a := g.player_aircraft
	EngineControl.of(a).warm()
	await _step(5)
	var s: AircraftSound = g.sound.aircraft.get(a)
	var round := s.engine_trouble()
	a.flight.engine.coolant_temp = a.data.coolant_hot + 25.0
	await _step(2)
	var hot := s.engine_trouble()
	var n0 := s.misfires
	await _step(180)
	var n1 := s.misfires
	var ok := round == 0.0 and hot >= 0.99 and n1 - n0 >= 1
	g.queue_free()
	await _step(2)
	return [ok, "rund %.2f, überhitzt %.2f, Fehlzündungen in 3 s: %d" % [round, hot, n1 - n0]]


## Datengetriebene Layer: Manifest-Einträge -> Gruppen (Teil/Sicht/Entfernung/Last), fehlende Datei ->
## Typ fällt komplett auf prozedural zurück; Gruppengewichte gleichleistend.
func test_engine_manifest_layers() -> Array:
	GameAudio.setup()
	var t := {"layers": [
		{"file": "engines/v12/full.ogg", "ref_rpm": 2400, "load": "on", "part": "exhaust", "view": "outside", "dist": "near"},
		{"file": "engines/v12/idle.ogg", "ref_rpm": 900, "load": "on", "part": "exhaust", "view": "outside", "dist": "near"},
		{"file": "engines/v12/mid.ogg", "ref_rpm": 1500, "load": "off", "part": "prop", "view": "inside", "dist": "any", "gain_db": -3}]}
	var ls: Array = GameAudio._manifest_layers("test", t)
	var ok: bool = ls.size() == 3 and ls[0].ref == 900.0 and ls[0].group == "exhaust|outside|near|on" \
		and ls[1].group == "prop|inside|any|off" and ls[1].gain_db == -3.0
	var errs := GameAudio.manifest_errors.size()
	var bad: Array = GameAudio._manifest_layers("test", {"layers": [{"file": "engines/v12/fehlt.ogg", "ref_rpm": 1000}]})
	ok = ok and bad.is_empty() and GameAudio.manifest_errors.size() == errs + 1
	GameAudio.manifest_errors.resize(errs)
	# Last: an/ab gleichleistend; Entfernung: nah/fern gleichleistend; Sicht: exklusiv
	for x in [0.0, 0.3, 0.7, 1.0]:
		var on := AircraftSound.group_weight({"load": "on"}, x, false, 0.0)
		var off := AircraftSound.group_weight({"load": "off"}, x, false, 0.0)
		var d := lerpf(0.0, 1200.0, x)
		var nr := AircraftSound.group_weight({"dist": "near"}, 0.0, false, d)
		var fr := AircraftSound.group_weight({"dist": "far"}, 0.0, false, d)
		ok = ok and absf(on * on + off * off - 1.0) < 0.01 and absf(nr * nr + fr * fr - 1.0) < 0.01
	ok = ok and AircraftSound.group_weight({"view": "inside"}, 0.0, true, 0.0) == 1.0 \
		and AircraftSound.group_weight({"view": "outside"}, 0.0, true, 0.0) == 0.0
	return [ok, "3 Layer -> Gruppen %s, fehlende Datei -> Rückfall %s" % [ls.map(func(l): return l.group), bad.is_empty()]]
