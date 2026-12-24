extends TestSuite
## M4.7 (Nebenbefund Feedback M4.6): Partieuhr oben Mitte statt am linken Rand; im Flug rechts neben dem Kompass.

const SUITE := "fast"


func test_clock_top_center() -> Array:
	var h := MatchHud.new()
	world.add_child(h)
	await _step(2)
	var vs := h.get_viewport_rect().size
	h.clock_label.text = "Schutzphase · noch 72 min"
	h._place_clock(false)
	var c := h.clock_label.position.x + h.clock_label.size.x * h.clock_label.scale.x * 0.5
	var ground_ok := absf(c - vs.x * 0.5) < 2.0 and h.clock_label.position.y < 20.0 * h.clock_label.scale.y
	h._place_clock(true)
	var s := HudStyle.ui_scale(vs)
	var right_of_compass := h.clock_label.position.x >= vs.x * 0.5 + CompassBand.W * 0.5 * s
	h.queue_free()
	return [ground_ok and right_of_compass, "Mitte %.0f von %.0f, im Flug x %.0f (Kompass bis %.0f)" % [c, vs.x * 0.5 * 2.0,
		h.clock_label.position.x, vs.x * 0.5 + CompassBand.W * 0.5 * s]]
