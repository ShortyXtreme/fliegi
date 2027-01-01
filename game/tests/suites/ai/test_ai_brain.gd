extends TestSuite
## Paket 7: Wahrnehmung, Schwierigkeit und Grundverhalten der Kampf-KI.

const U := preload("res://tests/suites/ai/duel_util.gd")


func make_world() -> Node3D:
	return DuelArena.new(false)


func test_difficulty_levels() -> Array:
	var r := AIDifficulty.load_level("rekrut")
	var e := AIDifficulty.load_level("erfahren")
	var v := AIDifficulty.load_level("veteran")
	var ok := r != null and e != null and v != null \
		and is_equal_approx(r.reaction_time, 0.9) and is_equal_approx(e.reaction_time, 0.5) \
		and is_equal_approx(v.reaction_time, 0.25) and is_equal_approx(r.aim_error_mrad, 12.0) \
		and is_equal_approx(e.aim_error_mrad, 6.0) and is_equal_approx(v.aim_error_mrad, 2.5) \
		and is_equal_approx(r.g_use, 0.6) and is_equal_approx(v.g_use, 0.95) \
		and not r.has_maneuver(AIDifficulty.Maneuver.SPIRAL) \
		and v.has_maneuver(AIDifficulty.Maneuver.SPIRAL)
	return [ok, "Rekrut/Erfahren/Veteran geladen, Werte laut Plan"]


func test_perception_hostility_cones_delay() -> Array:
	MatchRules.spot_mode = 1  # Realistisch: Basis 3 km
	var me := U.spawn(world, Vector3(0, 1500, 0), Vector3.FORWARD, Nations.BLUE, 1)
	var foe_front := U.spawn(world, Vector3(0, 1500, -3500), Vector3.FORWARD, Nations.RED, 2)
	var foe_rear := U.spawn(world, Vector3(0, 1500, 2000), Vector3.FORWARD, Nations.RED, 3)
	var friend := U.spawn(world, Vector3(0, 1500, -500), Vector3.FORWARD, Nations.BLUE, 4)
	for a in [me, foe_front, foe_rear, friend]:
		a.freeze = true
	var p := AIPerception.new(me, 0.5)
	var dt := 1.0 / 60.0
	p.update(dt)
	var early := p.best_target() == null
	for i in 40:
		p.update(dt)
	var c: AIPerception.Contact = p.best_target()
	var front_known: bool = p.contacts.has(foe_front) and p.contacts[foe_front].known
	var rear_known: bool = p.contacts.has(foe_rear) and p.contacts[foe_rear].known
	var ok := early and c != null and c.node == foe_front and front_known \
		and not rear_known and not p.contacts.has(friend)
	return [ok, "Frontkegel %.0f m sieht 3,5 km, Heck %.0f m sieht 2 km nicht, Freund ignoriert, erst nach Reaktionszeit=%s" % [
		p.view_range(foe_front), p.view_range(foe_rear), early]]


func test_reaction_delay_buffer() -> Array:
	var me := U.spawn(world, Vector3(0, 1500, 0), Vector3.FORWARD, Nations.BLUE, 1)
	var foe := U.spawn(world, Vector3(0, 1500, -800), Vector3.FORWARD, Nations.RED, 2, 100.0)
	me.freeze = true
	var p := AIPerception.new(me, 0.5)
	for i in 60:
		await _step(1)
		p.update(1.0 / 60.0)
	var c: AIPerception.Contact = p.contacts[foe]
	var lag := c.pos.distance_to(foe.global_position)
	return [lag > 35.0 and lag < 65.0, "Wahrgenommene Lage hinkt %.1f m hinterher (≈ 0,5 s × 100 m/s)" % lag]


## Schadensmodell P2: Abschuss auch „verzögert kritisch“ (Brand, Kühlmittelverlust) – solche
## Treffer machen das Ziel erst nach 1–2 min kampfunfähig (Zieltabelle §4.12, 120-s-Regel).
func _mortal(a: Aircraft) -> bool:
	var d := a.damage
	return d.is_destroyed or d.is_disabled() or d.is_burning() or d.coolant_leaking()


func test_pursuit_fires_and_hits() -> Array:
	var tgt := U.spawn(world, Vector3(0, 1500, -300), Vector3.FORWARD, Nations.RED, 2, 110.0)
	_seat(tgt, func(_a, i: PilotIntent, _dt): i.throttle = 0.7; i.gear_down = false)
	var me := U.spawn(world, Vector3(30, 1520, 0), Vector3.FORWARD, Nations.BLUE, 1, 130.0)
	var brain := U.brain(me, "veteran", 1)
	var hits := [0]
	CombatEvents.bus().hit_confirmed.connect(func(s, t, _z, _d): if s == me and t == tgt: hits[0] += 1)
	var fired_states := {}
	for k in 600:
		await _step(1)
		fired_states[brain.state] = true
		if _mortal(tgt):
			break
	var shots := me.weapons.ammo_max() - me.weapons.ammo()
	return [_mortal(tgt) and hits[0] > 0 and fired_states.has(AIPilotBrain.State.FIRE),
			"%d Schuss, %d Treffer, Ziel abgeschossen=%s %s nach %.1f s (ps %d/%d abgelehnt, d %.0f)" % [shots, hits[0], tgt.damage.is_destroyed, tgt.damage.hp, tgt.damage.elapsed, projectiles.hits_total, projectiles.hits_rejected, me.global_position.distance_to(tgt.global_position)]]


func test_ground_avoid_from_dive() -> Array:
	var me := U.spawn(world, Vector3(0, 700, 0), Vector3(0, -1.7, -1), Nations.BLUE, 1, 140.0)
	var brain := U.brain(me, "rekrut", 2)
	brain.patrol_altitude = 0.0      # M3.11: Patrouille will tiefer, nur der Bodenschutz fängt ab
	var min_alt := INF
	var saw := false
	for k in 600:
		await _step(1)
		min_alt = minf(min_alt, me.global_position.y)
		saw = saw or brain.state == AIPilotBrain.State.GROUND_AVOID
	return [min_alt > 60.0 and saw, "60°-Sturz aus 700 m mit 140 m/s: tiefster Punkt %.0f m" % min_alt]


func test_ground_avoid_inverted() -> Array:
	var me := U.spawn(world, Vector3(0, 450, 0), Vector3(0, -0.6, -1), Nations.BLUE, 1, 120.0)
	me.global_transform.basis = me.global_transform.basis * Basis(Vector3.FORWARD, PI)
	var br := U.brain(me, "erfahren", 3)
	br.patrol_altitude = 0.0
	var min_alt := INF
	for k in 600:
		await _step(1)
		min_alt = minf(min_alt, me.global_position.y)
	return [min_alt > 60.0, "Rückenflug-Sinkflug aus 450 m: tiefster Punkt %.0f m" % min_alt]


## M3.11: Kurvenflug am Hang. Patrouille kreist in 1.500 m Abstand um die 1.000-m-Kuppe
## der Hügel-Arena, Sollhöhe 600 m liegt fast auf Geländehöhe (≈ 510 m): der Bodenschutz
## muss in der Kurve über die gekrümmte Bahn abfangen. 60 s ohne Bodenberührung.
func test_ground_avoid_hill_orbit() -> Array:
	(world as DuelArena).set_hills(true)
	await _step(1)
	var me := U.spawn(world, Vector3(1500, 800, 0), Vector3.FORWARD, Nations.BLUE, 1, 120.0)
	var brain := U.brain(me, "erfahren", 6)
	brain.patrol_center = Vector3.ZERO
	brain.patrol_radius = 1500.0
	brain.patrol_altitude = 600.0
	var min_agl := INF
	var gcas := 0
	for k in 3600:
		await _step(1)
		var p := me.global_position
		min_agl = minf(min_agl, p.y - WorldGround.height_at(p.x, p.z))
		gcas += 1 if brain.state == AIPilotBrain.State.GROUND_AVOID else 0
	(world as DuelArena).set_hills(false)
	return [min_agl > 40.0 and not me.damage.is_destroyed,
			"Hangkreis 60 s: tiefster Abstand %.0f m, Bodenschutz %.1f s" % [min_agl, gcas / 60.0]]


## M3.11: Vorausschau über die gekrümmte Bahn. 4-g-Kurve (75° Querlage) am steilsten Teil
## des Hangs (r = σ) zur Kuppe hin: die gerade Bahn (1/2/4 s) liegt über der Marge, die
## fortgeschriebene Kurve trifft den Hang -> Kurven-Freiheit < halbe Marge (60 m).
## Gleiche Kurve vom Hang weg: frei.
func test_ground_clearance_curved() -> Array:
	(world as DuelArena).set_hills(true)
	await _step(1)
	var me := U.spawn(world, Vector3(0, 760, 1300), Vector3.LEFT, Nations.BLUE, 1, 110.0)
	me.freeze = true
	var brain := U.brain(me, "erfahren", 7)
	await _step(1)
	var base := Basis.looking_at(Vector3.LEFT, Vector3.UP)
	# Rollen um die Längsachse: negativer Winkel um FORWARD (−z lokal) = rechte Fläche unten
	me.global_transform.basis = base * Basis(Vector3.FORWARD, deg_to_rad(-75.0))
	var right_down := me.global_transform.basis.y.z < 0.0   # Auftrieb zeigt zur Kuppe (−z)
	if not right_down:
		me.global_transform.basis = base * Basis(Vector3.FORWARD, deg_to_rad(75.0))
	me.linear_velocity = Vector3.LEFT * 110.0
	me.telemetry().g_load = 4.0
	var c_turn := brain.ground_clearance(me)
	var straight := INF
	for t in [1.0, 2.0, 4.0]:
		var q: Vector3 = me.global_position + me.linear_velocity * t
		straight = minf(straight, q.y - WorldGround.height_at(q.x, q.z))
	me.global_transform.basis = base * Basis(Vector3.FORWARD, deg_to_rad(75.0 if not right_down else -75.0) * -1.0)
	var c_away := brain.ground_clearance(me)
	(world as DuelArena).set_hills(false)
	return [c_turn.y < 60.0 and straight > 120.0 and c_away.y > 120.0 and c_turn.x > 60.0,
			"Kurve zur Kuppe: Kurve %.0f m / Abfangbahn %.0f m, gerade Bahn %.0f m, Kurve weg %.0f m" % [
				c_turn.y, c_turn.x, straight, c_away.y]]


func test_evade_when_attacked() -> Array:
	var me := U.spawn(world, Vector3(0, 1500, 0), Vector3.FORWARD, Nations.BLUE, 1, 120.0)
	var foe := U.spawn(world, Vector3(0, 1500, 350), Vector3.FORWARD, Nations.RED, 2, 130.0)
	_seat(foe, func(_a, i: PilotIntent, _dt): i.throttle = 0.8; i.gear_down = false)
	var brain := U.brain(me, "erfahren", 4)
	var saw := false
	for k in 120:
		await _step(1)
		saw = saw or brain.state == AIPilotBrain.State.EVADE
	return [saw, "Feind 350 m am Heck → Ausweichen=%s" % saw]


func test_energy_and_retreat() -> Array:
	var me := U.spawn(world, Vector3(0, 1500, 0), Vector3.FORWARD, Nations.BLUE, 1, 50.0)
	var brain := U.brain(me, "erfahren", 5)
	var energy := false
	for k in 30:
		await _step(1)
		energy = energy or brain.state == AIPilotBrain.State.ENERGY
	for m in me.weapons.magazines:
		m.take(int(m.capacity * 0.95) if m.get("capacity") != null else 0)
	var low_ammo := float(me.weapons.ammo()) / me.weapons.ammo_max() < 0.1
	for k in 600:
		await _step(1)
		if brain.state == AIPilotBrain.State.RETREAT:
			break
	var retreat := brain.state == AIPilotBrain.State.RETREAT
	return [energy and (retreat or not low_ammo), "Energie bei 180 km/h=%s, Rückzug bei Munition < 10 %%=%s" % [energy, retreat]]


## Paket 14: Nachführen im Kurvenkampf. Ziel fliegt eine stetige Kurve (60° Querlage,
## Höhe halten), Erfahren startet 300 m dahinter. Gemessen: wahre Ablage (m) im Bereich
## < 500 m / Nase < 20°, Abschuss in 40 s.
func test_tracking_turning_target() -> Array:
	var tgt := U.spawn(world, Vector3(0, 1500, -300), Vector3.FORWARD, Nations.RED, 2, 110.0)
	_seat(tgt, func(ac: Aircraft, i: PilotIntent, _dt):
		var b := ac.global_transform.basis
		var bank := atan2(-b.x.y, b.y.y)
		i.throttle = 1.0
		i.gear_down = false
		i.roll = clampf((deg_to_rad(60.0) - bank) * 2.0, -1.0, 1.0)
		i.pitch = clampf(0.25 - ac.telemetry().climb_rate * 0.05, -1.0, 1.0))
	var me := U.spawn(world, Vector3(0, 1500, 0), Vector3.FORWARD, Nations.BLUE, 1, 120.0)
	var brain := U.brain(me, "erfahren", 5)
	var miss_sum := 0.0
	var n := 0
	var good := 0
	var fire_n := 0
	var fire_miss := 0.0
	var t_kill := -1.0
	for k in 60 * 40:
		await _step(1)
		var d := me.global_position.distance_to(tgt.global_position)
		var nose := rad_to_deg((-me.global_transform.basis.z).angle_to(tgt.global_position - me.global_position))
		if d < 500.0 and nose < 20.0:
			var m := U.true_aim_error_mrad(me, tgt) * 0.001 * d
			miss_sum += m
			n += 1
			good += 1 if m < 4.0 else 0
			if brain.last_intent().fire_primary:
				fire_n += 1
				fire_miss += m
		if tgt.damage.is_destroyed:
			t_kill = k / 60.0
			break
	return [t_kill >= 0.0, "Abschuss nach %.1f s, Ablage Ø %.1f m (%d Ticks, %.0f %% < 4 m), beim Feuern Ø %.1f m (%d Ticks), Treffer/Schuss %d/%d" % [
		t_kill, miss_sum / maxf(n, 1), n, 100.0 * good / maxf(n, 1), fire_miss / maxf(fire_n, 1), fire_n,
		projectiles.hits_total, me.weapons.ammo_max() - me.weapons.ammo()]]


## M4.11 M4: Einschätz-Takt deterministisch – hängt an der Entitäts-Id des Ziels, nicht an get_instance_id()
## (früher je Lauf/Objekt anders → Kampf-KI und Partie-Hash nicht reproduzierbar).
func test_perception_assess_phase_deterministic() -> Array:
	MatchRules.spot_mode = 1
	var me := U.spawn(world, Vector3(0, 1500, 0), Vector3.FORWARD, Nations.BLUE, 1)
	var foe := U.spawn(world, Vector3(0, 1500, -1500), Vector3.FORWARD, Nations.RED, 2)
	for a in [me, foe]:
		a.freeze = true
	var dt := 1.0 / 60.0
	var phases := []
	var junk := []
	for run in 6:
		for k in run * 7 + 1:
			junk.append(RefCounted.new())        # andere Objekt-Ids je Lauf
		var p := AIPerception.new(me, 0.5)
		p.candidates = [foe]
		p.update(dt)
		var c: AIPerception.Contact = p.contacts.get(foe)
		if c == null:
			return [false, "kein Kontakt"]
		c.seen_flags = -1
		var at := -1
		for i in AIPerception.ASSESS_TICKS:
			p.update(dt)
			if c.seen_flags != -1:
				at = p._ticks % AIPerception.ASSESS_TICKS
				break
		phases.append(at)
	var ok: bool = phases.count(phases[0]) == phases.size() and phases[0] >= 0
	return [ok, "Einschätz-Takt je Lauf %s (Ziel-Id %d)" % [phases, foe.entity_id]]
