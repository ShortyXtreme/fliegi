extends TestSuite
## M3.17 (Ruckler): Bild-Spitzen im F8-Bericht – Erkennung gegen das gleitende Mittel, Ursachen aus
## FrameProbe, die 5 längsten der letzten 60 s mit Spielzeit; Vorwärm-Knoten headless ohne Wirkung.


func test_spike_detection_and_report() -> Array:
	var r := FeedbackRecorder.new()
	for i in 300:
		r.tick_fps(1.0 / 144.0, i / 144.0)
	FrameProbe.clear()
	FrameProbe.note("Vegetation 9.1 ms")
	r.tick_fps(0.025, 3.0, FrameProbe.take())
	for i in 50:
		r.tick_fps(1.0 / 144.0, 3.1)
	r.tick_fps(0.040, 75.5, PackedStringArray(["Wrack", "Shader-Kompilierung ×3"]))
	r.tick_fps(0.012, 76.0)   # 12 ms bei 7 ms Mittel: keine Spitze (< Mittel + 8 ms)
	var w := r.worst_spikes(5)
	var fz := r.freeze()
	var lines := FeedbackReport.spike_lines(fz)
	var txt := "\n".join(lines)
	var ok: bool = w.size() == 2 and absf(float(w[0][2]) - 40.0) < 0.5 and String(w[0][3]).contains("Wrack") \
		and String(w[1][3]).contains("Vegetation") and txt.contains("1:15") and txt.contains("40.0 ms") \
		and fz.spikes.size() == 2
	return [ok, txt]


func test_warmup_headless_noop() -> Array:
	var cam := Camera3D.new()
	world.add_child(cam)
	var w := ShaderWarmup.run(world, cam)
	cam.queue_free()
	return [w == null, "headless: kein Vorwärmen (%s)" % w]
