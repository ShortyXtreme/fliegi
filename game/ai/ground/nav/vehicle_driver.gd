class_name VehicleDriver
extends RefCounted
## M4.13 Boden-KI: fährt einen GroundVehicle auf dem Weg eines VehiclePlanner ab – wie ein Fahrer: Lenkung nach
## Vorausblick (Pure Pursuit, Vorausblick wächst mit der Fahrt), rückwärts mit umgekehrter Lenkung, an
## Richtungswechseln anhalten und umschalten, Tempo nach Kurve (Querbeschleunigung A_LAT), Haltepunkt (Bremsweg mit
## A_DEC) und Verkehr (stop_at/v_limit von GroundTraffic); Gas und Bremse werden sanft (ruckbegrenzt) gestellt –
## kein Springen, kein Vollgas-Vollbremse-Wechsel. Kommt der Wagen nicht voran (ohne Verkehrsgrund) oder weit vom Weg
## ab, setzt er need_replan (der Fahrer plant neu). Eingaben wie GroundVehicle.drive (PilotIntent).

const A_ACC := 1.1
const A_DEC := 1.5
const A_LAT := 1.6
const V_MAX := GroundVehicle.MAX_SPEED * 0.8
const V_REV := 1.8
const V_CREEP := 0.6
const END_TOL := 0.4
const NO_PROGRESS_S := 6.0
const OFF_PATH_M := 2.5

var v: GroundVehicle
var pp := PackedVector3Array()
var py := PackedFloat32Array()
var pr := PackedByteArray()
var ps := PackedFloat32Array()
var i := 0
var s_proj := 0.0
var finished := false
var need_replan := false
var replan_reason := ""
## Vom Verkehr je Bild gesetzt: Halt in so vielen Metern Weg (INF = frei) und Höchstfahrt (m/s).
var stop_at := INF
var v_limit := INF
var thr := 0.0
var brk := 0.0
var v_target := 0.0
var cross := 0.0
var _seg_end := 0
var _best_rem := INF
var _no_prog := 0.0
var _switch_t := 0.0


func _init(veh: GroundVehicle, plan: VehiclePlanner) -> void:
	v = veh
	pp = plan.path_p
	py = plan.path_yaw
	pr = plan.path_rev
	ps.resize(pp.size())
	var acc := 0.0
	for k in pp.size():
		if k > 0:
			acc += Vector2(pp[k].x - pp[k - 1].x, pp[k].z - pp[k - 1].z).length()
		ps[k] = acc
	i = 0
	_seg_end = _find_seg_end(0)
	if pp.size() < 2:
		finished = true


func total() -> float:
	return ps[ps.size() - 1] if ps.size() > 0 else 0.0


func remaining() -> float:
	return total() - s_proj


## Fährt das aktuelle Stück rückwärts?
func reversing() -> bool:
	return pp.size() > 1 and pr[mini(i + 1, pp.size() - 1)] == 1


func _find_seg_end(from: int) -> int:
	var n := pp.size()
	if from >= n - 1:
		return n - 1
	var d := pr[from + 1]
	var k := from + 1
	while k + 1 < n and pr[k + 1] == d:
		k += 1
	return k


## Ein Bild: Eingaben für den Wagen setzen.
func update(inp: PilotIntent, dt: float) -> void:
	inp.throttle = 0.0
	inp.brakes = 0.0
	inp.yaw = 0.0
	if finished or pp.size() < 2:
		_hold(inp, dt)
		return
	var pos := Vector2(v.global_position.x, v.global_position.z)
	var rev := reversing()
	# Fortschritt: nächster Punkt im aktuellen Stück
	var best := i
	var bd := INF
	for k in range(i, mini(_seg_end, i + 40) + 1):
		var d := pos.distance_squared_to(Vector2(pp[k].x, pp[k].z))
		if d < bd:
			bd = d
			best = k
	i = best
	# Lage zwischen i und i+1 (Projektion)
	var a := Vector2(pp[i].x, pp[i].z)
	var b := Vector2(pp[mini(i + 1, _seg_end)].x, pp[mini(i + 1, _seg_end)].z)
	var ab := b - a
	var t := 0.0
	if ab.length_squared() > 1e-6:
		t = clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var proj := a + ab * t
	cross = pos.distance_to(proj)
	s_proj = ps[i] + ab.length() * t
	var d_end := ps[_seg_end] - s_proj
	# über das Stückende hinaus? (Projektion jenseits des letzten Punkts)
	var end_p := Vector2(pp[_seg_end].x, pp[_seg_end].z)
	var end_dir := VehiclePlanner.fwd(py[_seg_end]) * (-1.0 if rev else 1.0)
	if d_end < 3.0:
		var past := (pos - end_p).dot(end_dir)
		if past > 0.0:
			d_end = -past
	var spd := v.speed
	# Stückende erreicht
	if d_end < END_TOL and absf(spd) < 0.25:
		if _seg_end >= pp.size() - 1:
			finished = true
			_hold(inp, dt)
			return
		i = _seg_end
		_seg_end = _find_seg_end(i)
		_switch_t = 0.0
		rev = reversing()
		d_end = ps[_seg_end] - ps[i]
	# Ziel des Vorausblicks
	var ld := clampf(2.0 + 0.45 * absf(spd), 2.2, 6.0)
	var tgt := Vector2.ZERO
	var k2 := mini(i + 1, _seg_end)
	while k2 < _seg_end and ps[k2] - s_proj < ld:
		k2 += 1
	var rest := ps[k2] - s_proj
	if rest >= ld or k2 < _seg_end:
		tgt = Vector2(pp[k2].x, pp[k2].z)
	else:
		var ed := VehiclePlanner.fwd(py[_seg_end]) * (-1.0 if rev else 1.0)
		tgt = Vector2(pp[_seg_end].x, pp[_seg_end].z) + ed * maxf(ld - maxf(rest, 0.0), 0.0)
	var to := tgt - pos
	var myaw := v.heading + (PI if rev else 0.0)
	var tyaw := atan2(-to.x, -to.y) if to.length_squared() > 1e-4 else myaw
	var alpha := wrapf(tyaw - myaw, -PI, PI)
	var delta := atan2(2.0 * v.wheelbase * sin(alpha), maxf(to.length(), 0.5))
	var steer := delta if rev else -delta
	inp.yaw = clampf(steer / maxf(v.max_steer_at(absf(spd)), 0.05), -1.0, 1.0)
	# Tempo
	var cap := V_REV if rev else V_MAX
	var look := spd * spd / (2.0 * A_DEC) + 6.0
	var kk := i
	while kk < _seg_end and ps[kk] - s_proj < look:
		var ds := ps[kk + 1] - ps[kk]
		if ds > 1e-3:
			var kap := absf(wrapf(py[kk + 1] - py[kk], -PI, PI)) / ds
			if kap > 1e-3:
				var vk := sqrt(A_LAT / kap)
				var dk := maxf(ps[kk] - s_proj, 0.0)
				cap = minf(cap, sqrt(vk * vk + 2.0 * A_DEC * dk))
		kk += 1
	# Haltepunkte mit Vorhalt (Stellzeit von Gas/Bremse): so früh bremsen, dass der Wagen am Punkt steht
	var lag := absf(spd) * 0.3
	cap = minf(cap, _stop_speed(d_end - lag))
	if stop_at < INF:
		cap = minf(cap, _stop_speed(stop_at - 0.2 - lag) if stop_at > 0.25 else 0.0)
	cap = minf(cap, v_limit)
	# nicht anfahren, solange die Front stark vom Weg wegzeigt (erst im Stand einlenken)
	if absf(alpha) > 1.2 and absf(spd) < 0.5:
		cap = minf(cap, V_CREEP)
	v_target = maxf(cap, 0.0)
	_longitudinal(inp, dt, rev)
	if OS.has_environment("VNAVDBG") and Engine.get_physics_frames() % 60 == 0:
		print("  FAHRER %s i %d/%d Stück bis %d %s Rest %.1f quer %.2f alpha %.0f° v %.2f Soll %.2f Gas %.2f Bremse %.2f Lenk %.2f Halt %.1f" % [
			v.name, i, pp.size(), _seg_end, "rück" if rev else "vor", d_end, cross, rad_to_deg(alpha), spd, v_target, inp.throttle, inp.brakes, inp.yaw, stop_at])
	# Fortschritt / Abkommen
	var rem := remaining()
	if rem < _best_rem - 0.5:
		_best_rem = rem
		_no_prog = 0.0
	elif stop_at == INF and v_limit == INF:
		_no_prog += dt
		if _no_prog > NO_PROGRESS_S:
			need_replan = true
			replan_reason = "kein Fortschritt"
	else:
		_no_prog = 0.0
	if cross > OFF_PATH_M:
		need_replan = true
		replan_reason = "vom Weg abgekommen (%.1f m)" % cross


func _stop_speed(d: float) -> float:
	if d <= END_TOL * 0.5:
		return 0.0
	return maxf(sqrt(2.0 * A_DEC * maxf(d - END_TOL * 0.5, 0.0)), V_CREEP if d > END_TOL else 0.0)


func _longitudinal(inp: PilotIntent, dt: float, rev: bool) -> void:
	var spd := v.speed
	var thr_t := 0.0
	var brk_t := 0.0
	var hard := false
	if not rev:
		if spd < -0.05:
			thr_t = 0.7                    # rollt rückwärts: mit Gas abfangen (Fahrmodell bremst so)
		else:
			var a_des := clampf((v_target - spd) * 1.4, -A_DEC * 2.0, A_ACC)
			if v_target <= 0.01 and spd < 0.06:
				a_des = 0.0                # stehen: keine Bremse halten (sonst Rückwärtsgang)
			if a_des > 0.0:
				thr_t = a_des / GroundVehicle.drive_accel(spd)
			elif a_des < 0.0:
				brk_t = -a_des / GroundVehicle.BRAKE_DECEL
				hard = v_target <= 0.01
	else:
		var back := -spd
		if spd > 0.05:
			brk_t = 0.8
		elif v_target <= 0.01:
			if back > 0.06:
				thr_t = clampf(back * 1.5, 0.2, 1.0)   # rückwärts: Gas bremst
		else:
			var a_des := clampf((v_target - back) * 1.4, -A_DEC * 2.0, A_ACC)
			if a_des > 0.0 or back < 0.06:
				brk_t = clampf(maxf(a_des, 0.2) / GroundVehicle.REVERSE_ACCEL, 0.2, 1.0)
			else:
				thr_t = -a_des / GroundVehicle.BRAKE_DECEL
	# Gas bzw. Bremse: was bremst (vorwärts die Bremse, rückwärts das Gas), wird schnell gestellt, was antreibt, sanft
	var thr_brakes := rev and spd < -0.05
	var brk_brakes := not rev or spd > 0.05
	var thr_up := 7.0 if thr_brakes else 2.0
	var brk_up := (9.0 if hard else 6.0) if brk_brakes else 3.0
	thr = move_toward(thr, clampf(thr_t, 0.0, 1.0), (thr_up if thr_t > thr else 5.0) * dt)
	brk = move_toward(brk, clampf(brk_t, 0.0, 1.0), (brk_up if brk_t > brk else 6.0) * dt)
	if thr_t <= 0.0 and thr > 0.0 and brk_t > 0.0:
		thr = 0.0
	inp.throttle = thr
	inp.brakes = brk


func _hold(inp: PilotIntent, dt: float) -> void:
	v_target = 0.0
	thr = 0.0
	if absf(v.speed) > 0.06:
		brk = move_toward(brk, 0.8, 6.0 * dt)
		if v.speed < 0.0:
			inp.throttle = 0.6
			brk = 0.0
	else:
		brk = 0.0
	inp.brakes = brk


## Weg vor dem Wagen (aktuelles Stück, höchstens dist m): [[x, z, yaw, s_ab_jetzt]] im Abstand ≈ 1 m.
func corridor(dist: float) -> Array:
	var out := []
	if pp.size() < 2 or finished:
		return out
	var k := i
	var last := -INF
	while k <= _seg_end:
		var s := ps[k] - s_proj
		if s > dist:
			break
		if s >= 0.0 and s - last >= 0.9:
			out.append([pp[k].x, pp[k].z, py[k], s])
			last = s
		k += 1
	return out


## Restlicher Weg (alle Stücke bis zum Ziel) als Punkte im Abstand step (höchstens max_len m) – für den Verkehr.
func route(max_len := 90.0, step := 2.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pp.size() < 2 or finished:
		return out
	var last := -INF
	for k in range(i, pp.size()):
		var s := ps[k] - s_proj
		if s > max_len:
			break
		if s - last >= step:
			out.append(Vector2(pp[k].x, pp[k].z))
			last = s
	return out
