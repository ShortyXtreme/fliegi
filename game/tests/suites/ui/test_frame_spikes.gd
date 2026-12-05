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


## M3.18 (G5): mehr als 48 Spitzen in 60 s werden gezählt (vorher immer „48“), die Liste behält die
## längsten, alte Spitzen (> 60 s) fallen aus der Zählung; Ursachen-Zeile im Bericht.
func test_spike_count_not_capped() -> Array:
	var r := FeedbackRecorder.new()
	var t0 := 1000000
	for i in 40:   # alt: 70 s vor dem Bericht
		r.note_spike(t0 + i * 10, 1.0, 30.0, "")
	for i in 400:  # 400 Spitzen in den letzten 50 s, eine lange dazwischen
		r.note_spike(t0 + 20000 + i * 120, 20.0 + i * 0.12, 99.0 if i == 7 else 18.0 + (i % 5), "Vegetation 9.0 ms" if i % 2 == 0 else "")
	var now := t0 + 70000
	var n := r.spike_count(now)
	r.frozen_at_ms = now
	var lines := FeedbackReport.spike_lines(r)
	var txt := "\n".join(lines)
	var w := r.worst_spikes(3, now)
	var ok: bool = n == 400 and r.spikes.size() == FeedbackRecorder.SPIKE_MAX and txt.contains(": 400, die längsten") \
		and absf(float(w[0][2]) - 99.0) < 0.1 and txt.contains("Ursachen") and txt.contains("Vegetation")
	return [ok, "gezählt %d (Liste %d), längste %.0f ms\n%s" % [n, r.spikes.size(), float(w[0][2]) if not w.is_empty() else 0.0, txt]]
