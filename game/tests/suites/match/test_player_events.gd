extends TestSuite
## M4.2 Punkt 2 (docs/m4_vertrag.md §12.2): Spielerlebnis der Partie gegen Rot im Zeitraffer – erstes
## sinnvolles Ereignis früh, eigene Angriffe/Aufklärer und Feindangriffe als Funkmeldung, Ende der
## Schutzphase gemeldet. Dazu F8-Marken über mehrere Bilder und Schrift-Vorbereitung (Punkt 4).

const SUITE := "fast"


func test_player_events_timelapse() -> Array:
	var r: Dictionary = await PlayerEvents.run(get_tree(), {seed = 1, minutes = 75})
	var a := PlayerEvents.analyze(r)
	var k: Dictionary = a.kinds
	var ok: bool = a.first_key_s >= 0.0 and a.first_key_s <= 120.0 and int(a.n_key) >= 20 \
		and k.has("protection_over") and int(k.get("raid_planned", 0)) >= 4 and int(k.get("raid_seen", 0)) >= 3 \
		and int(k.get("target_found", 0)) >= 1 and float(a.gap_key.median) <= 4.0
	return [ok, "erstes sinnvolles %.1f min, %d sinnvolle, Median-Abstand %.1f min, Arten %s" % [
		a.first_key_s / 60.0, a.n_key, a.gap_key.median, k]]


func test_frame_marks_and_font_warmup() -> Array:
	FrameProbe.clear()
	FrameProbe.note_for("Sitzwechsel (Aussteigen)", 3)
	var seen := 0
	for i in 5:
		if Array(FrameProbe.take()).has("Sitzwechsel (Aussteigen)"):
			seen += 1
	var ms := HudFontWarmup.run()
	var u := Time.get_ticks_usec()
	HudStyle.text_width(HudFontWarmup.SAMPLE, 13.0, true)
	var again := (Time.get_ticks_usec() - u) / 1000.0
	return [seen == 3 and again < 5.0, "Marke in %d Bildern, Schriften %.1f ms, danach Messen %.2f ms" % [seen, ms, again]]
