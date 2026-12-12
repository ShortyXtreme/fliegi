class_name GroundAttack
extends RefCounted
## M4 Paket A5 (docs/m4_vertrag.md §3.10): fliegt eine Sortie für den AIPilotBrain. Der Brain
## ruft tick() je Physik-Tick, solange brain.sortie gesetzt ist; true = Intent ist gesetzt.
## Vorrang bleibt beim Brain: Bodenschutz (GCAS), Feind am Heck (Ausweichen) und Rückzug
## (Schaden/Treibstoff) – dann liefert tick() false und die Kampf-KI fliegt.
##
## Arten:
## - STRIKE mit Bomben: Anflug in ATTACK_ALT über Grund, Sturzangriff 45–60°, sobald das Ziel
##   unter DIVE_DEG gesehen wird; im Sturz wird die Aufschlag-Vorhersage (OrdnanceSystem.
##   predict_impact) über einen Zielversatz aufs Ziel gezogen; Abwurf bei 600–800 m über Grund
##   (spätestens RELEASE_MIN), dann Abfangen und Abflug in Steigflug. Danach Tiefangriffe mit
##   Bordwaffen auf dasselbe Ziel, bis die Munition knapp ist.
## - STRIKE ohne Bomben / CONVOY_HUNT: Tiefangriff mit Bordwaffen (flacher Sturz 8–20° aus
##   STRAFE_ALT, Feuer ab STRAFE_FIRE_M bei kleinem Zielfehler, Abfangen bei STRAFE_PULL_M,
##   Ablaufen und Wenden für den nächsten Anflug). Kolonnen: Ziel ist der nächste fahrende Lkw.
## - ESCORT: hinter/über dem Schützling (Sortie-Id = escort_of); Feinde bekämpft der Brain.
## - INTERCEPT / PATROL / RECON_FLIGHT: zum Zielort (target_pos), Feinde bekämpft der Brain.
## Bodenziele kennt die KI nur über das Register (Position) – ob sie das Ziel angreifen darf,
## hat Sortie.validate() beim Planen geprüft (Intel).

enum Phase { TRANSIT, DIVE, PULL_OUT, STRAFE_RUN, EXTEND, RETURN }
const PHASE_NAMES := ["Anflug", "Sturz", "Abfangen", "Tiefangriff", "Ablaufen", "Rückflug"]

const ATTACK_ALT := 1600.0
const DIVE_DEG := 45.0
const RELEASE_AGL := 700.0
const RELEASE_MIN := 600.0
const RELEASE_MAX := 800.0
const RELEASE_TOL_M := 12.0
const STRAFE_ALT := 280.0
const STRAFE_FIRE_M := 900.0
const STRAFE_PULL_M := 260.0
const STRAFE_PULL_AGL := 90.0
const STRAFE_EXTEND_M := 2200.0
const STRAFE_FIRE_DEG := 1.2
const MAX_PASSES := 6
const ESCORT_OFFSET := Vector3(0, 300, 400)
const AMMO_LOW := 0.15

var brain: AIPilotBrain
var sortie: Sortie
var phase: int = Phase.TRANSIT
var passes := 0
var released := false
var release_agl := -1.0
var release_dive_deg := -1.0
## Zielversatz im Sturz (Welt, waagerecht), Integrator Vorhersage -> Ziel.
var aim_offset := Vector3.ZERO
var last_target_pos := Vector3.ZERO
var _phase_t := 0.0
## Restfehler-Integrator im Sturz (Lenkverzug).
var _trim := Vector3.ZERO
var _verr := Vector3.ZERO
var _ierr := Vector2.ZERO


func _init(b: AIPilotBrain, s: Sortie) -> void:
	brain = b
	sortie = s


func phase_name() -> String:
	return PHASE_NAMES[phase]


func _set_phase(p: int) -> void:
	if p != phase:
		phase = p
		_phase_t = 0.0


static func _agl(p: Vector3) -> float:
	return p.y - WorldGround.height_at(p.x, p.z)


static func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length() > 1e-3 else Vector3.FORWARD


## Zielposition (Welt) aus Register bzw. Kolonne; INF = Ziel weg/zerstört.
func target_position() -> Vector3:
	var s := sortie
	if s.kind == Sortie.Kind.CONVOY_HUNT or s.kind == Sortie.Kind.STRIKE:
		var cs := ConvoyService.current
		var c := cs.get_convoy(s.target_id) if cs != null else null
		if c != null:
			var best := Vector3.INF
			var d := INF
			var here := brain.get_vehicle().global_position if brain.get_vehicle() != null else Vector3.ZERO
			for t in c.trucks:
				if not t.lost and here.distance_to(t.position) < d:
					d = here.distance_to(t.position)
					best = t.position + Vector3(0, 1.3, 0)
			return best
		var reg := GroundTargetRegistry.current
		var gt := reg.get_target(s.target_id) if reg != null else null
		if gt != null:
			if not gt.enabled:
				return Vector3.INF
			var o = gt.owner
			if o is Structure and (o as Structure).state == Structure.State.DESTROYED:
				return Vector3.INF
			var top: float = 0.0
			for b in gt.boxes:
				top = maxf(top, (b.center as Vector3).y + (b.half as Vector3).y * 0.6)
			return gt.position + Vector3(0, top, 0)
	return s.target_pos


func _target_vel() -> Vector3:
	var cs := ConvoyService.current
	var c := cs.get_convoy(sortie.target_id) if cs != null else null
	if c != null and c.state == Convoy.State.DRIVING:
		var p := target_position()
		if last_target_pos != Vector3.ZERO and p != Vector3.INF:
			return Vector3.ZERO   # Lkw ziehen je Schritt um ≤ 9 m: Vorhalt über die Position reicht
	return Vector3.ZERO


func _has_bombs(a: Aircraft) -> bool:
	return a.stores != null and not a.stores.is_empty()


## Ein Tick. true = Intent gesetzt (Brain gibt ihn zurück).
func tick(a: Aircraft, i: PilotIntent, dt: float) -> bool:
	_phase_t += dt
	if sortie == null or sortie.state == Sortie.State.DONE or sortie.state == Sortie.State.ABORTED:
		return false
	# Vorrang des Brains: Bodenschutz (außer kontrolliert im Sturz über der Abwurfhöhe), Heck, Rückzug
	var in_dive := phase == Phase.DIVE and _agl(a.global_position) > RELEASE_MIN
	# Tiefangriff: kleinerer Sicherheitsabstand (flacher Anflug, Abfangen ist eingeplant)
	var margin := 0.6 if phase == Phase.STRAFE_RUN else 1.0
	if not in_dive and (brain._ground_threat(a, margin) or brain.state == AIPilotBrain.State.GROUND_AVOID):
		return false
	if brain._threat(a) != null:
		return false
	match sortie.kind:
		Sortie.Kind.STRIKE, Sortie.Kind.CONVOY_HUNT:
			return _strike(a, i, dt)
		Sortie.Kind.ESCORT:
			return _escort(a, i)
		_:
			if brain.target != null:
				return false
			_fly_to(a, i, sortie.target_pos, maxf(sortie.target_pos.y, 1200.0))
			return true


func _strike(a: Aircraft, i: PilotIntent, dt: float) -> bool:
	var tp := target_position()
	if tp == Vector3.INF or (phase != Phase.DIVE and phase != Phase.PULL_OUT and not _has_bombs(a) \
			and (a.weapons.ammo_max() <= 0 or float(a.weapons.ammo()) / a.weapons.ammo_max() < AMMO_LOW \
				or passes >= MAX_PASSES)):
		if phase != Phase.RETURN:
			_set_phase(Phase.RETURN)
			sortie.state = Sortie.State.RETURN
		_fly_to(a, i, brain.home, 1200.0)
		return true
	last_target_pos = tp
	var p := a.global_position
	var to := tp - p
	var hd := Vector2(to.x, to.z).length()
	var agl := _agl(p)
	i.throttle = 1.0
	match phase:
		Phase.TRANSIT:
			sortie.state = Sortie.State.EN_ROUTE
			if _has_bombs(a):
				var depression := rad_to_deg(atan2(p.y - tp.y, maxf(hd, 1.0)))
				if depression >= DIVE_DEG and agl > RELEASE_MAX + 300.0:
					aim_offset = Vector3.ZERO
					_trim = Vector3.ZERO
					_set_phase(Phase.DIVE)
					sortie.state = Sortie.State.ATTACK
				else:
					# Anflug in Angriffshöhe, Ziel leicht seitlich
					_fly_to(a, i, tp, tp.y + ATTACK_ALT)
					return true
			else:
				if hd < 3500.0 and agl < STRAFE_ALT + 250.0:
					_set_phase(Phase.STRAFE_RUN)
					sortie.state = Sortie.State.ATTACK
				else:
					_fly_to(a, i, tp, tp.y + STRAFE_ALT)
					return true
	match phase:
		Phase.DIVE:
			return _dive(a, i, tp, agl)
		Phase.PULL_OUT:
			i.throttle = 1.0
			var b := a.global_transform.basis
			var climb := _flat(-b.z) + Vector3.UP * 0.6
			_steer(a, i, climb, false)
			if a.linear_velocity.y > 5.0 and _phase_t > 2.0:
				# nach den Bomben: Tiefangriff mit Bordwaffen auf dasselbe Ziel
				_set_phase(Phase.EXTEND)
			return true
		Phase.STRAFE_RUN:
			return _strafe(a, i, tp, hd, agl)
		Phase.EXTEND:
			# vom Ziel ablaufen, steigen auf Tiefangriffshöhe, dann wenden
			var away := _flat(p - tp)
			_steer(a, i, away + Vector3.UP * clampf((tp.y + STRAFE_ALT - p.y) / 300.0, -0.2, 0.15), false)
			if hd > STRAFE_EXTEND_M or _phase_t > 25.0:
				_set_phase(Phase.STRAFE_RUN)
			return true
	_fly_to(a, i, tp, tp.y + STRAFE_ALT)
	return true


## Sturzangriff: Bahn so lenken, dass der vorhergesagte Aufschlag auf dem Ziel liegt.
func _dive(a: Aircraft, i: PilotIntent, tp: Vector3, agl: float) -> bool:
	var p := a.global_position
	var st := a.stores
	var def: OrdnanceDef = BombSight.next_def(a)
	if def == null:
		_set_phase(Phase.PULL_OUT)
		return true
	i.throttle = 0.35      # Fahrt im Sturz begrenzen (keine Sturzflugbremse)
	var pred := BombSight.predict(a)
	var v := a.linear_velocity
	if not pred.is_empty():
		var err: Vector3 = tp - (pred.point as Vector3)
		err.y = 0.0
		var miss := err.length()
		# Vorhalt: Bombe fällt kürzer als die Bahnlinie -> Bahnlinie um diesen Fehlbetrag hinter
		# das Ziel legen (direkt, tiefpassgefiltert, kein Integrator).
		if v.y < -0.5 * v.length():      # erst ab 30° Sturz (flacher: Bahnlinie trifft weit weg)
			# Fehlbetrag am geplanten Abwurfpunkt (auf der Bahnlinie in RELEASE_AGL), nicht hier:
			# so ändert er sich im Sturz kaum.
			var g := p + v * ((p.y - tp.y) / -v.y)
			var rel := p + v * maxf((p.y - (tp.y + RELEASE_AGL)) / -v.y, 0.0)
			var pr := OrdnanceSystem.predict_impact(def, rel, v * 1.04)
			if not pr.is_empty():
				var short: Vector3 = g - (pr.point as Vector3)
				short.y = 0.0
				aim_offset = aim_offset.lerp(short.limit_length(500.0), 0.1)
				if OS.has_environment("GA_DEBUG") and Engine.get_physics_frames() % 15 == 0:
					print("   T %s G %s Prel %s Pnow %s rel %s p %s" % [tp, g, pr.point, pred.point, rel, p])
			pass
		var dive := rad_to_deg(asin(clampf(-v.normalized().y, -1.0, 1.0)))
		if OS.has_environment("GA_DEBUG") and Engine.get_physics_frames() % 15 == 0:
			print("DIVE agl %.0f miss %.0f off %s v %.0f dive %.0f" % [agl, miss, aim_offset, v.length(), dive])
		if agl <= RELEASE_MAX and (miss < RELEASE_TOL_M or agl <= RELEASE_AGL) or agl <= RELEASE_MIN:
			release_agl = agl
			release_dive_deg = dive
			while not st.is_empty():
				st.on_trigger(WeaponSystem.Group.SECONDARY, true)
			released = true
			_set_phase(Phase.PULL_OUT)
			return true
	var aim := tp + aim_offset + _trim
	# Bahn (Geschwindigkeitsvektor) aufs Ziel, nicht die Nase: Anstellwinkel ausgleichen.
	var d := (aim - p).normalized()
	var fwd := -a.global_transform.basis.z
	var vd := v.normalized() if v.length() > 10.0 else fwd
	_verr = _verr.lerp(d - vd, 0.0) + (d - vd) * 0.05
	_verr = _verr.limit_length(0.3)
	if OS.has_environment("GA_DEBUG") and Engine.get_physics_frames() % 15 == 0:
		print("  track %.2f°" % rad_to_deg(d.angle_to(vd)))
	_track(a, i, d, vd)
	if OS.has_environment("GA_DEBUG") and Engine.get_physics_frames() % 15 == 0:
		print("  track %.2f°" % rad_to_deg(d.angle_to(vd)))
	# Bahnregler (Arcade: Knüppel = Nick-/Rollrate): Fehler Bahn -> Soll im Flugzeug-System,
	# Nicken mit Schwerkraft-Vorsteuerung, seitlich über Seitenruder, Flügel waagerecht.
	var b := a.global_transform.basis
	var el := b.inverse() * (d - vd)
	var vs := maxf(v.length(), 30.0)
	var gam := asin(clampf(-vd.y, -1.0, 1.0))
	var q := el.y * 3.0 + 9.81 * cos(gam) / vs
	i.pitch = clampf(q / a.data.arcade_max_pitch_rate, -1.0, 1.0)
	i.yaw = clampf(el.x * 6.0, -1.0, 1.0)
	var bank := atan2(-b.x.y, b.y.y)
	i.roll = clampf((-bank * 2.0 + el.x * 4.0) / a.data.arcade_max_roll_rate, -1.0, 1.0)
	if OS.has_environment("GA_DEBUG") and Engine.get_physics_frames() % 15 == 0:
		print("  track %.2f°" % rad_to_deg(d.angle_to(vd)))
	return true


## Tiefangriff mit Bordwaffen.
func _strafe(a: Aircraft, i: PilotIntent, tp: Vector3, hd: float, agl: float) -> bool:
	var p := a.global_position
	var to := tp - p
	var d := to.length()
	var w := a.weapons.weapon_of_group()
	var aim := tp
	if w != null:
		var sol := LeadSolver.solve(p, a.linear_velocity, tp, _target_vel(), w.muzzle_velocity, w.ballistic_k,
			Vector3.ZERO, 2000.0)
		if sol.valid:
			aim = p + (sol.dir as Vector3) * d
	var fwd := -a.global_transform.basis.z
	var err_deg := rad_to_deg(fwd.angle_to(aim - p))
	# Anflug flach halten, bis das Ziel 8–20° unter dem Horizont liegt
	var depression := rad_to_deg(atan2(p.y - tp.y, maxf(hd, 1.0)))
	var dir: Vector3
	if depression < 8.0 and hd > STRAFE_FIRE_M:
		dir = _flat(to) + Vector3.UP * clampf((tp.y + STRAFE_ALT - p.y) / 400.0, -0.15, 0.2)
	else:
		dir = (aim - p).normalized()
	if d < 1800.0 and depression >= 8.0:
		_track(a, i, (aim - p).normalized(), -a.global_transform.basis.z, 4.0)
	else:
		_steer(a, i, dir, false)
	i.throttle = 0.8
	i.fire_primary = d < STRAFE_FIRE_M and err_deg < STRAFE_FIRE_DEG and brain._friendly_clear(a)
	if OS.has_environment("GA_DEBUG") and Engine.get_physics_frames() % 15 == 0:
		print("STRAFE d %.0f hd %.0f agl %.0f err %.1f° fire %s dep %.0f v %.0f" % [d, hd, agl, err_deg, i.fire_primary, depression, a.linear_velocity.length()])
	if d < STRAFE_PULL_M or agl < STRAFE_PULL_AGL or (hd < 80.0):
		passes += 1
		i.fire_primary = false
		_set_phase(Phase.EXTEND)
	return true


func _escort(a: Aircraft, i: PilotIntent) -> bool:
	if brain.target != null and a.global_position.distance_to(brain.target.pos) < 3000.0:
		return false
	var lead: Node3D = null
	for t in ProjectileSystem.targets():
		var n = t.node
		if n is Aircraft and is_instance_valid(n) and n != a:
			var c = (n as Aircraft).pilot_seat.controller
			if c is AIPilotBrain and (c as AIPilotBrain).sortie != null and (c as AIPilotBrain).sortie.id == sortie.escort_of:
				lead = n
				break
	if lead == null:
		_fly_to(a, i, sortie.target_pos, maxf(sortie.target_pos.y, 1500.0))
		return true
	var b := lead.global_transform.basis
	var spot := lead.global_position + _flat(b.z) * ESCORT_OFFSET.z + Vector3.UP * ESCORT_OFFSET.y
	var dir := spot - a.global_position
	_steer(a, i, (dir.normalized() + _flat(-b.z)).normalized(), false)
	i.throttle = clampf(0.75 + (dir.length() - 200.0) / 1500.0, 0.5, 1.0)
	return true


func _fly_to(a: Aircraft, i: PilotIntent, pos: Vector3, alt: float) -> void:
	var p := a.global_position
	var dir := _flat(pos - p) + Vector3.UP * clampf((alt - p.y) / 400.0, -0.25, 0.3)
	_steer(a, i, dir.normalized(), false)
	i.throttle = 1.0


func _steer(a: Aircraft, i: PilotIntent, dir: Vector3, fine: bool) -> void:
	var b := a.global_transform.basis
	var s := brain._steer(b, dir.normalized(), fine)
	var v := maxf(a.telemetry().airspeed, 30.0)
	var stick_max := clampf(brain._diff.g_use * AIPilotBrain.MAX_G * 9.81 / (v * a.data.arcade_max_pitch_rate), 0.1, 1.0)
	i.pitch = minf(s.x, stick_max)
	i.roll = s.y
	i.yaw = s.z


## Richtungsregler (Arcade: Knüppel = Nick-/Rollrate): Ist-Richtung cur (Bahn oder Nase) auf
## want ziehen; Nicken mit Schwerkraft-Vorsteuerung, seitlich Seitenruder, Flügel waagerecht.
func _track(a: Aircraft, i: PilotIntent, want: Vector3, cur: Vector3, gain := 3.0) -> void:
	var b := a.global_transform.basis
	var el := b.inverse() * (want - cur)
	var v := a.linear_velocity
	var vs := maxf(v.length(), 30.0)
	var gam := asin(clampf(-v.normalized().y, -1.0, 1.0)) if v.length() > 1.0 else 0.0
	# Integrator gegen bleibenden Fehler (nur bei kleinem Fehler, sonst abbauen)
	if el.length() < 0.08:
		_ierr += Vector2(el.x, el.y) * gain * 0.6 / 60.0
	else:
		_ierr *= 0.95
	_ierr = _ierr.limit_length(0.25)
	var q := el.y * gain + _ierr.y * gain + 9.81 * cos(gam) / vs
	i.pitch = clampf(q / a.data.arcade_max_pitch_rate, -1.0, 1.0)
	i.yaw = clampf((el.x + _ierr.x) * 2.0 * gain, -1.0, 1.0)
	var bank := atan2(-b.x.y, b.y.y)
	i.roll = clampf((-bank * 2.0 + el.x * 4.0) / a.data.arcade_max_roll_rate, -1.0, 1.0)
