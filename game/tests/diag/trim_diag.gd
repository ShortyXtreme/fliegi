extends SceneTree
## M3.18 (G6 „Flugzeug neigt immer nach links“): Propellerwirkungen und Trimmung des Falke,
## Realistisch. Je Fall: 25 s mit Höhen-/Fahrtregler und Flächen waagerecht (Querruder-Regler; die
## Seitentrimmung stellt sich optional wie beim Piloten nach der Kugel ein), dann 4 s Knüppel
## seitlich los: mittlere Rollrate (°/s, + = rechts). Dazu die Momente (N m) der Propellerwirkungen.
##   godot --headless --path . --fixed-fps 60 --script res://tests/diag/trim_diag.gd

const FIGHTER := "res://vehicles/aircraft/data/fighter_t1.tres"


func _initialize() -> void:
	_run.call_deferred()


## mode "level": Höhe halten (Fahrt stellt sich ein); "climb": Fahrt v_kmh (IAS) halten.
## auto_rudder: 1 = Seitentrimm nach der Kugel (Schiebewinkel 0), 2 = so weit, dass die Flächen ohne
## Querruder waagerecht bleiben (leicht geschoben, Flächen-V gegen das Rollmoment).
func _case(mode: String, alt: float, v_kmh: float, thr: float, auto_rudder: int) -> Dictionary:
	var w := TestWorld.new()
	root.add_child(w)
	await physics_frame
	var a := Aircraft.create(load(FIGHTER), false)
	w.add_child(a)
	a.place(Transform3D(Basis.looking_at(TestWorld.RUNWAY_DIR, Vector3.UP), Vector3(0, alt, 0)), v_kmh / 3.6, thr, false)
	var c := ScriptedController.new()
	var st := {"phase": 0, "ail": 0.0, "ail_n": 0, "rt": 0.0, "rate": 0.0, "rate_n": 0, "beta": 0.0}
	var v_ref := v_kmh / 3.6
	c.logic = func(ac: Aircraft, i: PilotIntent, dt: float) -> void:
		var t := ac.telemetry()
		i.assist_mode = FlightAssist.Mode.REALISTIC
		i.throttle = thr
		i.gear_down = false
		var want_vs := 0.0
		if mode == "level":
			want_vs = clampf((alt - ac.global_position.y) * 0.3, -8.0, 8.0)
		else:
			want_vs = clampf((t.ias - v_ref) * 3.0, -30.0, 40.0)
		i.pitch = clampf((want_vs - t.climb_rate) * 0.03 - t.angular_velocity_local.x * 0.8 + 0.05, -1.0, 1.0)
		var bank := asin(clampf(-ac.global_transform.basis.x.y, -1.0, 1.0))   # + = rechts hängend
		var rr: float = -t.angular_velocity_local.z
		if int(st.phase) == 0:
			i.roll = clampf(-bank * 2.0 - rr * 0.6, -1.0, 1.0)
			if auto_rudder == 1:
				st.rt = clampf(float(st.rt) + t.sideslip * dt * 2.0, -1.0, 1.0)
			elif auto_rudder == 2:
				st.rt = clampf(float(st.rt) + i.roll * dt * 0.6, -1.0, 1.0)
			st.ail += i.roll
			st.ail_n += 1
			st.beta = t.sideslip
		else:
			i.roll = 0.0
			st.rate += rad_to_deg(rr)
			st.rate_n += 1
		i.rudder_trim = st.rt
	a.add_child(c)
	a.pilot_seat.possess(c)
	for f in 60 * 40:
		if f == 60 * 35:
			st.ail = 0.0
			st.ail_n = 0
		await physics_frame
	var t := a.telemetry()
	var m: Vector3 = a.flight.prop_moments(t.airspeed, a.flight.engine.last_thrust, a.flight.engine.shaft_power, t.aoa, FlightModel.air_density(alt))
	var res := {"ias": t.ias * 3.6, "ail": float(st.ail) / maxi(int(st.ail_n), 1), "beta": rad_to_deg(float(st.beta)),
		"rt": float(st.rt), "m": m, "net": t.prop_moment}
	st.phase = 1
	for f in 60 * 4:
		await physics_frame
	res["rate"] = float(st.rate) / maxi(int(st.rate_n), 1)
	res["bank"] = rad_to_deg(asin(clampf(-a.global_transform.basis.x.y, -1.0, 1.0)))
	w.queue_free()
	await physics_frame
	return res


func _print(title: String, r: Dictionary) -> void:
	print("%s: IAS %.0f km/h, Querruder zum Halten %+.3f, Schiebewinkel %+.2f°, Seitentrimm %+.2f | Knüppel los 4 s: Rollrate %+.2f °/s, Querlage danach %+.1f° | Propeller roh %s, nach Trimmkanten %s" % [
		title, r.ias, r.ail, r.beta, r.rt, r.rate, r.bank, Vector3(r.m).round(), Vector3(r.net).round()])


func _run() -> void:
	var d: AircraftData = load(FIGHTER)
	print("Falke: %.0f kW, Propeller %.0f U/min (%.0f N m Rückdrehmoment, Stil-B-Anteil %.2f), Trimmkanten bei %.0f km/h, %.0f %% Leistung" % [
		d.engine_power_w / 1000.0, d.prop_rpm, d.engine_power_w / (d.prop_rpm * TAU / 60.0), d.prop_effects_scale,
		d.prop_rigging_speed * 3.6, (d.get("prop_rigging_power") if d.get("prop_rigging_power") != null else 1.0) * 100.0])
	for thr in [0.7, 0.85, 1.0]:
		_print("Horizontalflug 300 m, Gas %.0f %%" % (thr * 100.0), await _case("level", 300.0, 420.0, thr, 0))
	_print("Vollgas-Steigflug 214 km/h, 1000 m, ohne Seitentrimm", await _case("climb", 1000.0, 214.0, 1.0, 0))
	_print("Vollgas-Steigflug 214 km/h, 1000 m, Seitentrimm nach Kugel", await _case("climb", 1000.0, 214.0, 1.0, 1))
	_print("Vollgas-Steigflug 214 km/h, 1000 m, Seitentrimm auf Flächen waagerecht", await _case("climb", 1000.0, 214.0, 1.0, 2))
	_print("Gleitflug Leerlauf 250 km/h, 1500 m, ohne Seitentrimm", await _case("climb", 1500.0, 250.0, 0.0, 0))
	quit(0)
