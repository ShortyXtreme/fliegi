class_name FlightModel
extends RefCounted
## Schmale Schnittstelle zur Flugphysik:
##   var fm := FlightModel.new(data)
##   fm.integrate(state, commands, exclude_rids)  # in _integrate_forces
##   fm.telemetry                                 # Messwerte
## Alles Aerodynamische (Flächen, Motor, Fahrwerk) steckt hier drin und kann
## später durch ein anderes Modell ersetzt werden, ohne Sitz/Controller zu ändern.

const SEA_LEVEL_RHO := 1.225
## Audit 11/2026: ISA (ICAO-Normatmosphäre) statt Exponentialmodell (H = 8.500 m lag in
## 4–8 km 7–9 % zu niedrig). Troposphäre bis 11 km, darüber isotherm.
const ISA_T0 := 288.15            # K
const ISA_LAPSE := 0.0065         # K/m
const ISA_R := 287.053            # J/(kg K)
const ISA_GAMMA := 1.4
const ISA_EXP := 5.25588          # g/(R·L)
const ISA_TROPOPAUSE := 11000.0
const ISA_H_STRAT := 6341.6       # m, Skalenhöhe über der Tropopause (R·T11/g)
## Kompressibilität: Widerstandsanstieg ab der kritischen Machzahl (dicke Profile der 30er,
## t/c 14–18 %). ΔCD = WAVE_K · ((M − M_crit) / WAVE_SPAN)³, bezogen auf die Flügelfläche.
const WAVE_SPAN := 0.1
const WAVE_K := 0.1
## Vorwarnung (Buffet) beginnt so viele Grad vor dem Abriss-Anstellwinkel.
## Vorwarnung (Rütteln/Ton/HUD) ab so vielen Grad vor dem Abriss (Tester M1.1: 3° war zu früh).
const BUFFET_ONSET := deg_to_rad(1.5)

var data: AircraftData
var surfaces: Array[AeroSurface] = []
var engine: PropEngine
var gear: LandingGear
var telemetry := FlightTelemetry.new()
## Schadens-Hooks (geschrieben vom DamageModel, gelesen nur hier). Neutral = M1.1-Verhalten.
var modifiers := FlightModifiers.new()
## M4 (Paket 0b): Zusatzwiderstand Cd·A (m²) der Außenlasten (Aircraft setzt ihn aus
## StoresState.stores_drag_area()). Getrennt von modifiers.extra_drag_area, weil DamageModel jenen
## Wert absolut schreibt und bei reset() zurücksetzt. 0 = bitgenau wie M3.
var external_drag_area := 0.0
## Wenn true, werden Kraftpfeile für das Debug-Overlay gesammelt: [ort, kraft, farbe].
var collect_debug: bool = false
var debug_vectors: Array = []
var _prev_velocity := Vector3.ZERO
## M3.8: Wind am Flugzeug in diesem Tick (m/s, Welt), Luftgeschwindigkeit = Bahn − Wind
var wind := Vector3.ZERO
## M3.9: Anteile des Windes (mittel, Böe, Hang, Thermik, Rollböe) für Debug/Tests
var wind_sample := WindSample.new()
var _span := 10.0
var _order: Array[AeroSurface] = []   # Flügel zuerst, dann Flächen im Abwind
var _wing_area := 0.0
var _wing_slope := 4.4
var _wing_cl_ref := 0.0               # Flügel-CL bei Rumpf-AoA 0 (Bezug für den Abwind)
var _downwash := 0.0                  # verzögerter Abwindwinkel am Leitwerk (rad)
var _tail_arm := 5.4
var _prev_aoa := 0.0
## M3.11: Seitenleitwerk (Drall im Strahl): Lage, Fläche × Auftriebsanstieg, Strahlanteil.
var _fin_pos := Vector3(0, 0.8, 5.5)
var _fin_cla := 0.0
var _fin_wash := 0.0
## Moment der festen Trimmkanten bei prop_rigging_speed (Körper, N m) und dessen Staudruck.
var _rig_moment := Vector3.ZERO
var _rig_q := 1.0


func _init(d: AircraftData) -> void:
	data = d
	for k in d.surfaces.size():
		surfaces.append(AeroSurface.new(d.surfaces[k], k))
	modifiers.setup(surfaces.size())
	engine = PropEngine.new(d)
	gear = LandingGear.new(d)
	var cl_ref_sum := 0.0
	for s in surfaces:
		if s.def.downwash_factor <= 0.0:
			_order.append(s)
		if s.def.is_main_wing:
			_wing_area += s.area
			_wing_slope = s.lift_slope
			cl_ref_sum += s.lift_slope * (deg_to_rad(s.def.rotation_deg.x) - s.alpha0) * s.area
	for s in surfaces:
		if s.def.downwash_factor > 0.0:
			_order.append(s)
			_tail_arm = absf(s.def.position.z)
	_wing_cl_ref = cl_ref_sum / maxf(_wing_area, 1e-3)
	var half_span := 0.0
	for s in surfaces:
		if s.def.is_main_wing:
			half_span = maxf(half_span, absf(s.def.position.x) + s.def.span * 0.5)
	if half_span > 1.0:
		_span = 2.0 * half_span
	for s in surfaces:
		if s.def.is_main_wing:
			telemetry.stall_aoa = s.body_stall_aoa()
			break
	telemetry.stall_aoa_base = telemetry.stall_aoa
	for s in surfaces:
		if s.def.control_axis == AeroSurfaceDef.ControlAxis.YAW and s.def.prop_wash > 0.0:
			_fin_pos = s.def.position
			_fin_cla = s.area * s.lift_slope
			_fin_wash = s.def.prop_wash
			break
	# Feste Trimmkanten: Reiseflug (prop_rigging_power) bei prop_rigging_speed, Meereshöhe, α ≈ 1°
	if d.prop_rigging_speed > 1.0:
		var vr := d.prop_rigging_speed
		var pr := d.engine_power_w * clampf(d.prop_rigging_power, 0.0, 1.0)
		var tr := d.prop_efficiency * pr / vr
		_rig_q = 0.5 * SEA_LEVEL_RHO * vr * vr
		_rig_moment = prop_moments(vr, tr, pr, deg_to_rad(1.0), SEA_LEVEL_RHO)


## Temperatur (K) der Normatmosphäre.
static func air_temperature(altitude: float) -> float:
	return ISA_T0 - ISA_LAPSE * clampf(altitude, -500.0, ISA_TROPOPAUSE)


static func air_density(altitude: float) -> float:
	var h := maxf(altitude, -500.0)
	if h <= ISA_TROPOPAUSE:
		return SEA_LEVEL_RHO * pow(air_temperature(h) / ISA_T0, ISA_EXP - 1.0)
	var rho11 := SEA_LEVEL_RHO * pow(air_temperature(ISA_TROPOPAUSE) / ISA_T0, ISA_EXP - 1.0)
	return rho11 * exp(-(h - ISA_TROPOPAUSE) / ISA_H_STRAT)


## Schallgeschwindigkeit (m/s) der Normatmosphäre.
static func speed_of_sound(altitude: float) -> float:
	return sqrt(ISA_GAMMA * ISA_R * air_temperature(altitude))


## Angezeigte Fahrt (≈ EAS/IAS, ohne Einbau- und Kompressibilitätsfehler) aus der wahren Fahrt.
static func indicated_airspeed(tas: float, altitude: float) -> float:
	return tas * sqrt(air_density(altitude) / SEA_LEVEL_RHO)


## Zusätzlicher Widerstandsbeiwert durch Kompressibilität (auf die Flügelfläche bezogen).
static func wave_drag_coef(mach: float, mach_crit: float) -> float:
	if mach <= mach_crit:
		return 0.0
	var u := (mach - mach_crit) / WAVE_SPAN
	return WAVE_K * u * u * u


## M3.11: Propellerwirkungen als Moment im Körpersystem (N m; x Nicken, y Gieren, z Rollen;
## +y = Nase links, +z = links rollen), ohne Trimmung und Flughilfe. Für rechtsdrehende
## Propeller (prop_rotation +1, von hinten gesehen im Uhrzeigersinn):
## - Rückdrehmoment Q = P/ω rollt nach links (Gegenmoment zur Propellerdrehung); M3.18: davon
##   richten die Flügelwurzeln im Strahl den Anteil wing_swirl_recovery wieder auf (Rollen rechts).
## - P-Faktor: bei Anstellwinkel α hat das abwärtslaufende (rechte) Blatt mehr Anstellung,
##   der Schubschwerpunkt wandert um p_factor_per_rad·α·R nach rechts -> Nase links.
## - Drall: der Strahl dreht mit dem Propeller; oben (am Seitenleitwerk) strömt er nach
##   rechts -> Seitenkraft nach rechts am Heck -> Nase links. Umfangsgeschwindigkeit aus
##   dem Drehimpulsstrom v_t = Q/(ṁ·0,7R), ṁ = ρA(v + Δv/2).
## Skaliert mit prop_effects_scale (Stil B).
func prop_moments(v_ax: float, thrust: float, shaft_power: float, alpha: float, rho: float) -> Vector3:
	var d := data
	var k := d.prop_effects_scale * d.prop_rotation
	if k == 0.0 or shaft_power <= 0.0 and thrust <= 0.0:
		return Vector3.ZERO
	var omega := maxf(d.prop_rpm, 100.0) * TAU / 60.0
	var radius := d.prop_diameter * 0.5
	var q_torque := maxf(shaft_power, 0.0) / omega
	# M3.18: Flügelwurzeln richten einen Teil des Dralls gerade -> Rollmoment gegen das Rückdrehmoment
	var m := Vector3(0.0, 0.0, q_torque * (1.0 - clampf(d.wing_swirl_recovery, 0.0, 1.0)))
	m.y += maxf(thrust, 0.0) * radius * d.p_factor_per_rad * clampf(alpha, -0.35, 0.35)
	if _fin_cla > 0.0:
		var va := maxf(v_ax, 0.0)
		var disk := PI * radius * radius
		var dv := sqrt(va * va + 2.0 * maxf(thrust, 0.0) / (rho * maxf(disk, 0.1))) - va
		var mdot := rho * disk * (va + 0.5 * dv)
		var vt := q_torque / maxf(mdot * 0.7 * radius, 1.0) * _fin_wash * d.swirl_efficiency
		var vf := va + dv * _fin_wash
		if vf > 1.0:
			var side := 0.5 * rho * vf * vf * _fin_cla * atan(vt / vf)
			# Kraft +x am Seitenleitwerk (r = _fin_pos): Moment r × F
			m += _fin_pos.cross(Vector3(side, 0.0, 0.0))
	return m * k


## Leistungsfaktor des Motors (Lader): bis zur Volldruckhöhe 1, darüber ∝ Luftdichte.
func power_factor(altitude: float) -> float:
	var crit := data.engine_critical_altitude
	if altitude <= crit:
		return 1.0
	return air_density(altitude) / air_density(crit)


## Anstellwinkel (Rumpf), bei dem der Hauptflügel mit der aktuellen Klappenstellung abreißt.
func effective_stall_aoa(flaps: float) -> float:
	var best := INF
	for s in surfaces:
		if not s.def.is_main_wing:
			continue
		var cmd := flaps if s.def.control_axis == AeroSurfaceDef.ControlAxis.FLAPS else 0.0
		best = minf(best, s.body_stall_aoa_with(cmd))
	return best if best < INF else telemetry.stall_aoa_base


func integrate(state: PhysicsDirectBodyState3D, cmd: ControlCommands, exclude: Array[RID]) -> void:
	var xf := state.transform
	var b := xf.basis
	# M3.8: Aerodynamik relativ zur Luftmasse (Wind aus Weather; aus = Vector3.ZERO, altes Verhalten).
	# Fahrwerk, Steigrate und Bodenbezug rechnen weiter mit der Geschwindigkeit über Grund.
	var ground_vel := state.linear_velocity
	# M3.9: eine Abfrage je Tick mit Rollböe (Vertikalwind-Differenz an den Flügelspitzen)
	var roll_g := 0.0
	if Weather.enabled():
		Weather.sample(wind_sample, xf.origin, NAN, b.x, _span)
		wind = wind_sample.total
		roll_g = wind_sample.roll_grad
	else:
		wind = Vector3.ZERO
		wind_sample.clear()
	var vel := ground_vel - wind
	var ang := state.angular_velocity
	var dt := state.step
	var rho := air_density(xf.origin.y)
	debug_vectors.clear()
	var dbg = debug_vectors if collect_debug else null
	var v_local := b.transposed() * vel
	var speed := vel.length()
	var ang_local := b.transposed() * ang

	# --- Aerodynamik je Fläche (Flügel zuerst, dann Leitwerk im Abwind) ---
	var aero_total := Vector3.ZERO
	# Propellerstrahl (Audit 11/2026, Strahltheorie): Fernstrahl v_w = √(v² + 2T/(ρA)).
	# Leitwerk im Strahl sieht zusätzlich Δv entlang der Längsachse (Anteil prop_wash der
	# Fläche) -> Seitenruder wirkt im Stand und beim Rollen mit Gas (Seitenwind, Heck oben).
	var v_ax := maxf(-v_local.z, 0.0)
	var disk := PI * 0.25 * data.prop_diameter * data.prop_diameter
	var wash_dv := sqrt(v_ax * v_ax + 2.0 * maxf(engine.last_thrust, 0.0) / (rho * maxf(disk, 0.1))) - v_ax
	var stall_sum := 0.0
	var stall_n := 0
	var wing_cl := 0.0
	var dw_done := false
	for s in _order:
		var r := b * s.def.position
		var v_point := vel + ang.cross(r)
		if roll_g != 0.0:
			v_point -= Vector3.UP * (roll_g * r.dot(b.x))
		var eps := 0.0
		if s.def.downwash_factor > 0.0:
			if not dw_done:
				dw_done = true
				var cl_w := wing_cl / maxf(_wing_area, 1e-3)
				var target := data.downwash_gradient * (cl_w - _wing_cl_ref) / maxf(_wing_slope, 0.1)
				# Abwind braucht die Laufzeit Flügel -> Leitwerk (α̇-Effekt, dämpft Überschwingen)
				var k := clampf(dt * maxf(speed, 1.0) / _tail_arm, 0.0, 1.0)
				_downwash = lerpf(_downwash, target, k)
			eps = _downwash * s.def.downwash_factor
		var m := modifiers
		var c_eff := m.control_command(s.index, cmd.axis_value(s.def.control_axis))
		var air := -v_point
		if s.def.prop_wash > 0.0:
			air += b.z * (wash_dv * s.def.prop_wash)
		var f := s.compute(air, b, rho, c_eff, eps, m.lift_mul(s.index), m.drag_add(s.index))
		state.apply_force(f, r)
		aero_total += f
		if s.def.is_main_wing:
			stall_sum += s.last_stall_t
			stall_n += 1
			wing_cl += s.last_lift_coef * s.area
		if dbg != null:
			dbg.append([xf.origin + r, f, Color(0.2, 1.0, 0.3)])

	# --- Nickdämpfung (Flügel/Rumpf, Cmq) ---
	var q_dyn := 0.5 * rho * speed * speed
	if speed > 5.0:
		var c := data.mean_chord
		var m_damp := data.pitch_damping_cmq * ang_local.x * c / (2.0 * speed) * q_dyn * _wing_area * c
		state.apply_torque(b.x * m_damp)

	# --- Rumpf- und Fahrwerkswiderstand ---
	var q := 0.5 * rho
	var drag_area := data.fuselage_drag_area + data.gear_drag_area * gear.extension \
		+ modifiers.extra_drag_area + external_drag_area + data.radiator_drag_area * (engine.radiator - 0.5)
	var fus_local := Vector3(
		-v_local.x * absf(v_local.x) * q * data.fuselage_side_area * 0.5,
		-v_local.y * absf(v_local.y) * q * data.fuselage_side_area * 0.5,
		-v_local.z * absf(v_local.z) * q * drag_area)
	var fus := b * fus_local
	# Kompressibilität (Audit 11/2026): Wellenwiderstand ab M_crit, wirkt entlang der Bahn.
	var mach := speed / speed_of_sound(xf.origin.y)
	var cd_wave := wave_drag_coef(mach, data.mach_critical)
	if cd_wave > 0.0:
		fus -= vel / speed * (q_dyn * _wing_area * cd_wave)
	state.apply_central_force(fus)
	aero_total += fus

	# --- Antrieb ---
	var axial := -v_local.z
	var thrust := engine.update(dt, cmd.throttle, axial, power_factor(xf.origin.y), modifiers)
	var thrust_vec := -b.z * thrust
	var r_eng := b * data.engine_position
	state.apply_force(thrust_vec, r_eng)
	# M3.11: Propellerwirkungen, feste Trimmkanten (∝ q), Ausgleich der Flughilfe
	var alpha_p := atan2(-v_local.y, maxf(-v_local.z, 1.0))
	var m_prop := prop_moments(axial, thrust, engine.shaft_power, alpha_p, rho)
	m_prop -= _rig_moment * (q_dyn / _rig_q)
	m_prop *= 1.0 - clampf(cmd.prop_compensation, 0.0, 1.0)
	state.apply_torque(b * m_prop)
	# M3.11: Kühlung
	engine.update_cooling(dt, speed, wash_dv, air_temperature(xf.origin.y) - 273.15)
	if dbg != null:
		dbg.append([xf.origin + r_eng, thrust_vec, Color(1.0, 0.6, 0.1)])

	# Schadensmodell P3: abgetrennte Teile -> ihr Gewicht fehlt an ihrer Stelle (Rollmoment)
	if modifiers.missing_mass_kg > 0.0:
		state.apply_force(Vector3.UP * (modifiers.missing_mass_kg * 9.81), b * modifiers.missing_mass_pos)

	# --- Fahrwerk (inkl. Ein-/Ausfahren und Bauchkufen) ---
	gear.failed = modifiers.gear_failed
	var contacts := gear.integrate(state, cmd, exclude, dbg)

	# --- Telemetrie ---
	var t := telemetry
	t.airspeed = speed
	t.ias = indicated_airspeed(speed, xf.origin.y)
	t.mach = mach
	t.wave_drag_coef = cd_wave
	t.altitude = xf.origin.y
	t.aoa = atan2(-v_local.y, -v_local.z) if speed > 1.0 else 0.0
	t.aoa_rate = (t.aoa - _prev_aoa) / dt if speed > 10.0 else 0.0
	_prev_aoa = t.aoa
	t.sideslip = atan2(v_local.x, -v_local.z) if speed > 1.0 else 0.0
	t.stall_amount = stall_sum / maxf(stall_n, 1)
	t.stall_aoa = effective_stall_aoa(cmd.flaps)
	t.downwash = _downwash
	t.prop_wash = wash_dv
	t.thrust = thrust
	t.throttle_actual = engine.throttle_actual
	t.engine_power_fraction = engine.power_fraction
	t.coolant_temp = engine.coolant_temp
	t.radiator = engine.radiator
	t.prop_moment = m_prop
	t.wheels_in_contact = contacts
	t.belly_contact = gear.belly_contacts > 0
	t.on_ground = contacts > 0 or t.belly_contact
	t.gear_extension = gear.extension
	t.gear_down_cmd = gear.target_down
	t.gear_blocked = gear.blocked
	t.gear_overspeed = gear.extension > 0.02 and speed > data.gear_max_speed
	t.climb_rate = ground_vel.y
	t.ground_speed = ground_vel.length()
	t.wind = wind
	t.wind_info = wind_sample
	t.pitch_attitude = asin(clampf(-b.z.y, -1.0, 1.0))
	t.pitch_up_vector = b.y
	t.angular_velocity_local = ang_local
	t.aero_force = aero_total
	t.thrust_force = thrust_vec
	t.weight_force = Vector3.DOWN * state.total_gravity.length() / maxf(state.inverse_mass, 1e-6)
	t.commands = cmd
	# Buffet (Vorwarnung): steigt in den letzten BUFFET_ONSET Grad vor dem Abriss an,
	# im Abriss voll.
	if t.on_ground or speed < 15.0:
		t.buffet = 0.0
	else:
		# progressiv: erst leicht (0,1), kurz vor dem Abriss stark (0,75)
		var pre := clampf((t.aoa - (t.stall_aoa - BUFFET_ONSET)) / BUFFET_ONSET, 0.0, 1.0)
		var warn := 0.1 + 0.65 * pre * pre if pre > 0.0 else 0.0
		t.buffet = clampf(maxf(warn, t.stall_amount), 0.0, 1.0) * clampf(speed / 40.0, 0.3, 1.0)
	if speed > 1.0:
		var vdir := vel / speed
		var total_nongrav := aero_total + thrust_vec
		t.drag = -total_nongrav.dot(vdir) + thrust_vec.dot(vdir)
		t.lift = (aero_total - vdir * aero_total.dot(vdir)).length()
	else:
		t.drag = 0.0
		t.lift = 0.0
	var accel := (ground_vel - _prev_velocity) / dt
	_prev_velocity = ground_vel
	var g := state.total_gravity.length()
	if g > 0.0:
		t.g_load = (accel - state.total_gravity).dot(b.y) / g
	var ray := PhysicsRayQueryParameters3D.create(xf.origin, xf.origin + Vector3.DOWN * 5000.0)
	ray.exclude = exclude
	ray.collision_mask = Layers.MASK_GROUND_RAY
	var hit := state.get_space_state().intersect_ray(ray)
	t.height_agl = xf.origin.y - hit.position.y if not hit.is_empty() else xf.origin.y


func reset(gear_down: bool = true) -> void:
	gear.reset(gear_down)
	_prev_velocity = Vector3.ZERO
	_downwash = 0.0
	_prev_aoa = 0.0
	engine.throttle_actual = 0.0
