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


# --- M3.18 (G6): Seitenruder-Trimmung, feste Querruder-Trimmkante für den Reiseflug -------------

## Ruderkommando: Realistisch Seitentrimm = Grundausschlag (auch am Boden), Arcade ohne Wirkung.
func test_rudder_trim_command() -> Array:
	var fa := FlightAssist.new(load(FIGHTER))
	var i := PilotIntent.new()
	i.assist_mode = REAL
	i.rudder_trim = 1.0
	var r_air := fa.apply(i, _telemetry(false, 70.0), 1.0 / 60.0).rudder
	var r_gnd := fa.apply(i, _telemetry(true, 10.0), 1.0 / 60.0).rudder
	i.yaw = -0.3
	var r_mix := fa.apply(i, _telemetry(false, 70.0), 1.0 / 60.0).rudder
	var fa2 := FlightAssist.new(load(FIGHTER))
	var fa3 := FlightAssist.new(load(FIGHTER))
	var ia := PilotIntent.new()
	ia.assist_mode = ARC
	var ra0 := fa2.apply(ia, _telemetry(false, 70.0), 1.0 / 60.0).rudder
	ia.rudder_trim = 1.0
	var ra1 := fa3.apply(ia, _telemetry(false, 70.0), 1.0 / 60.0).rudder
	var rt := FlightAssist.RUDDER_TRIM_RANGE
	var ok := absf(r_air - rt) < 1e-4 and absf(r_gnd - rt) < 1e-4 and absf(r_mix - (rt - 0.3)) < 1e-4 \
		and absf(ra1 - ra0) < 1e-5 and PilotIntent.from_array(i.to_array()).rudder_trim == 1.0
	return [ok, "Realistisch: Seitentrimm +1 → Ruder %.3f (Boden %.3f), mit Pedal −0,3 → %.3f; Arcade %.4f / %.4f" % [
		r_air, r_gnd, r_mix, ra0, ra1]]


## Reiseflug (70 % Leistung, Meereshöhe ≈ 410 km/h) ohne Eingabe: die feste Querruder-Trimmkante
## gleicht die Propellerwirkungen aus – Rollrate ~0 (Tester 14-37-31: „neigt immer nach links“).
## Vollgas-Steigflug rollt weiter leicht nach links (realistisch, Seitentrimm/Querruder nötig).
func _hands_off_roll(alt: float, v_kmh: float, thr: float, level: bool) -> float:
	var a := _spawn(false, alt, v_kmh / 3.6, thr)
	var c := ScriptedController.new()
	var st := {"sum": 0.0, "n": 0, "f": 0}
	var v_ref := v_kmh / 3.6
	c.logic = func(ac: Aircraft, it: PilotIntent, _dt: float) -> void:
		var t := ac.telemetry()
		it.assist_mode = REAL
		it.throttle = thr
		it.gear_down = false
		var want_vs := clampf((alt - ac.global_position.y) * 0.3, -8.0, 8.0) if level \
			else clampf((t.ias - v_ref) * 3.0, -30.0, 40.0)
		it.pitch = clampf((want_vs - t.climb_rate) * 0.03 - t.angular_velocity_local.x * 0.8 + 0.05, -1.0, 1.0)
		it.roll = 0.0
		st.f += 1
		if int(st.f) > 60 * 8:
			st.sum += rad_to_deg(-t.angular_velocity_local.z)
			st.n += 1
	a.add_child(c)
	a.pilot_seat.possess(c)
	await _step(60 * 12)
	a.queue_free()
	return float(st.sum) / maxi(int(st.n), 1)


func test_cruise_hands_off_roll() -> Array:
	var cruise := await _hands_off_roll(300.0, 413.0, 0.7, true)
	var climb := await _hands_off_roll(1000.0, 230.0, 1.0, false)
	var ok := absf(cruise) < 0.5 and climb < -0.5 and climb > -6.0
	return [ok, "Rollrate ohne Eingabe: Reiseflug 70 %% %+.2f °/s, Vollgas-Steigflug 230 km/h %+.2f °/s (links, Seitentrimm/Querruder)" % [
		cruise, climb]]


## Eingabe: Ende trimmt Nase rechts, Pad B + Kreuz ←; solange B in der Luft gehalten wird, lösen
## Kreuz → (Fahrwerk) und Kreuz ← (Notausstieg) nichts aus. Anzeige im Flug-Panel.
func test_rudder_trim_input_and_hud() -> Array:
	InputBindings.setup()
	var keys := "%s / %s" % [KeyGlyphs.token(&"trim_rudder_left", false), KeyGlyphs.token(&"trim_rudder_right", false)]
	var in_ctx := InputBindings.in_context(&"trim_rudder_right", InputBindings.Context.FLIGHT)
	var a := _spawn(false, 1500.0, 70.0, 0.6)
	var pc := PlayerController.new()
	a.add_child(pc)
	a.pilot_seat.possess(pc)
	pc.assist_mode = REAL
	pc.reset_state(0.6, false)
	Input.action_press("trim_rudder_right")
	await _step(60)
	Input.action_release("trim_rudder_right")
	var after_key := pc.rudder_trim
	var sent := a.pilot_seat.intent.rudder_trim
	pc.pad_rudder_trim_override = -1.0
	await _step(60)
	var after_pad := pc.rudder_trim
	# B gehalten: Kreuz → kein Fahrwerk, Kreuz ← kein Notausstieg
	var gear0 := pc.gear_down
	var ev := InputEventJoypadButton.new()
	ev.button_index = JOY_BUTTON_DPAD_RIGHT
	ev.pressed = true
	pc._unhandled_input(ev)
	Input.action_press("eject_hold")
	await _step(30)
	var eject_p := pc.eject_hold_progress
	Input.action_release("eject_hold")
	pc.pad_rudder_trim_override = null
	pc.rudder_trim = 0.5
	await _step(3)
	var d := FlightPanel.gather(a, pc, null)
	a.queue_free()
	var help := str(GroundHelp.help_rows(InputBindings.Context.FLIGHT))
	var ok: bool = keys == "Entf / Ende" and in_ctx and absf(after_key - PlayerController.TRIM_RATE) < 0.03 \
		and absf(sent - after_key) < 0.02 and absf(after_pad) < 0.03 and pc.gear_down == gear0 and eject_p == 0.0 \
		and absf(float(d.rudder_trim) - 0.5) < 1e-4 and help.contains("Seitentrimmung")
	return [ok, "Tasten %s (Flug %s), Ende 1 s → %+.2f (Intent %+.2f), Pad B+← 1 s → %+.2f, Fahrwerk unverändert %s, Notausstieg %.2f, Panel %.2f" % [
		keys, in_ctx, after_key, sent, after_pad, pc.gear_down == gear0, eject_p, float(d.rudder_trim)]]
