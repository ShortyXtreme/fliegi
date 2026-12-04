extends TestSuite
## M3.17 (Tester-Wunsch 13-19-01): Höhenruder-Trimmung. Realistisch: Trimmung = Ruder-Grundausschlag
## (FlightAssist.TRIM_RANGE) zusätzlich zum Knüppel; Arcade: Auto-Trimm (Eingabe ohne Wirkung).
## Tastatur Bild↑/↓, Pad in der Luft B + Steuerkreuz ↑/↓ (dann kein Gas über das Kreuz).

const ARC := FlightAssist.Mode.ARCADE
const REAL := FlightAssist.Mode.REALISTIC


func _telemetry(on_ground: bool, v: float) -> FlightTelemetry:
	var t := FlightTelemetry.new()
	t.on_ground = on_ground
	t.airspeed = v
	t.ias = v
	t.stall_aoa = deg_to_rad(16.0)
	return t


## Ruderkommando: Realistisch Trimmung + Knüppel, Arcade unabhängig von der Trimmung.
func test_trim_elevator_command() -> Array:
	var fa := FlightAssist.new(load(FIGHTER))
	var i := PilotIntent.new()
	i.assist_mode = REAL
	i.trim = 1.0
	var t := _telemetry(false, 70.0)
	var e_trim := fa.apply(i, t, 1.0 / 60.0).elevator
	i.pitch = -0.2
	var e_mix := fa.apply(i, t, 1.0 / 60.0).elevator
	var scale := fa.realistic_elevator_scale(70.0)
	i.pitch = 0.0
	i.trim = 0.0
	var e0 := fa.apply(i, t, 1.0 / 60.0).elevator
	# Arcade: Trimmung ohne Wirkung (gleiches Kommando bei gleicher Lage)
	var fa2 := FlightAssist.new(load(FIGHTER))
	var fa3 := FlightAssist.new(load(FIGHTER))
	var ia := PilotIntent.new()
	ia.assist_mode = ARC
	var ea0 := fa2.apply(ia, t, 1.0 / 60.0).elevator
	ia.trim = 1.0
	var ea1 := fa3.apply(ia, t, 1.0 / 60.0).elevator
	var ok := absf(e_trim - FlightAssist.TRIM_RANGE) < 1e-4 and absf(e0) < 1e-4 \
		and absf(e_mix - (FlightAssist.TRIM_RANGE - 0.2 * scale)) < 1e-4 and absf(ea1 - ea0) < 1e-5
	return [ok, "Realistisch: Trimm +1 → Ruder %.3f, mit Knüppel −0,2 → %.3f, neutral %.3f; Arcade %.4f / %.4f" % [
		e_trim, e_mix, e0, ea0, ea1]]


## Flug: Realistisch, Knüppel los. Mit Trimmung „Nase hoch“ steigt der Anstellwinkel bzw. die Bahn.
func _hands_off(trim: float) -> Array:
	var a := _spawn(false, 1500.0, 65.0, 0.6)
	var c := ScriptedController.new()
	c.intent.assist_mode = REAL
	c.intent.throttle = 0.6
	c.intent.gear_down = false
	c.intent.trim = trim
	a.add_child(c)
	a.pilot_seat.possess(c)
	await _step(150)
	var t := a.telemetry()
	var r := [rad_to_deg(t.pitch_attitude), t.climb_rate]
	a.queue_free()
	await _step(1)
	return r


func test_trim_changes_attitude() -> Array:
	var down: Array = await _hands_off(-0.6)
	var neutral: Array = await _hands_off(0.0)
	var up: Array = await _hands_off(0.6)
	var ok: bool = up[0] > neutral[0] + 3.0 and neutral[0] > down[0] + 3.0 and up[1] > down[1]
	return [ok, "Nicklage nach 2,5 s: Trimm −0,6 %.1f°, 0 %.1f°, +0,6 %.1f° (Steigen %.1f / %.1f / %.1f m/s)" % [
		down[0], neutral[0], up[0], down[1], neutral[1], up[1]]]


## Eingabe: Bild↓ trimmt Nase hoch; Pad-Kombination nur in der Luft, dann bleibt das Gas stehen.
func test_trim_input_keys_and_pad() -> Array:
	var a := _spawn(false, 1500.0, 70.0, 0.6)
	var pc := PlayerController.new()
	a.add_child(pc)
	a.pilot_seat.possess(pc)
	pc.assist_mode = REAL
	pc.reset_state(0.6, false)
	Input.action_press("trim_nose_up")
	await _step(60)
	Input.action_release("trim_nose_up")
	var after_key := pc.trim
	var sent := a.pilot_seat.intent.trim
	# Pad: B + Kreuz ↑ (Nase runter) – Gas darf sich dabei nicht ändern, auch wenn throttle_up anliegt
	pc.pad_trim_override = -1.0
	Input.action_press("throttle_up")
	var thr0 := pc.throttle
	await _step(60)
	Input.action_release("throttle_up")
	var after_pad := pc.trim
	var thr1 := pc.throttle
	pc.pad_trim_override = null
	var none_ground := pc.pad_trim_input(false) == null
	var round_trip := PilotIntent.from_array(a.pilot_seat.intent.to_array()).trim
	a.queue_free()
	var ok := absf(after_key - PlayerController.TRIM_RATE) < 0.03 and absf(sent - after_key) < 0.02 \
		and absf(after_pad) < 0.03 and absf(thr1 - thr0) < 1e-4 and none_ground \
		and absf(round_trip - a.pilot_seat.intent.trim) < 1e-4
	return [ok, "Bild↓ 1 s → Trimm %+.2f (Intent %+.2f), Pad B+↑ 1 s → %+.2f, Gas %.2f → %.2f, am Boden keine Pad-Kombi %s" % [
		after_key, sent, after_pad, thr0, thr1, none_ground]]


## Belegung: Tasten in Kontext FLIGHT, ohne Konflikt; Anzeige im Flug-Panel (Realistisch Wert, Arcade auto).
func test_trim_binding_and_hud() -> Array:
	InputBindings.setup()
	var down := KeyGlyphs.token(&"trim_nose_down", false)
	var up := KeyGlyphs.token(&"trim_nose_up", false)
	var in_ctx := InputBindings.in_context(&"trim_nose_up", InputBindings.Context.FLIGHT)
	var a := _spawn(false, 1500.0, 70.0, 0.6)
	var pc := PlayerController.new()
	a.add_child(pc)
	a.pilot_seat.possess(pc)
	pc.assist_mode = REAL
	pc.trim = 0.4
	await _step(3)
	var d := FlightPanel.gather(a, pc, null)
	pc.assist_mode = ARC
	await _step(3)
	var d2 := FlightPanel.gather(a, pc, null)
	a.queue_free()
	var help := str(GroundHelp.help_rows(InputBindings.Context.FLIGHT))
	var ok: bool = down == "Bild↑" and up == "Bild↓" and in_ctx and absf(float(d.trim) - 0.4) < 1e-4 \
		and not d.trim_auto and d2.trim_auto and help.contains("Trimmung") and help.contains("Bild↑")
	return [ok, "Tasten %s / %s, Kontext Flug %s, Panel Realistisch %.2f (auto %s), Arcade auto %s" % [
		down, up, in_ctx, d.trim, d.trim_auto, d2.trim_auto]]
