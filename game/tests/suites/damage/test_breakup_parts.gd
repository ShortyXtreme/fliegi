extends TestSuite
## Schadensmodell P4/P6: Modellschnitt (Knoten, Bruchkappen) und Abtrennung aller Bauteile als
## Trümmer, Flugverhalten mit fehlender Spitze/Außenflügel (docs/recherche_schadensmodell.md §5.1).

const SUITE := "fast"


func _visual_ac(alt := 0.0, speed := 0.0) -> Aircraft:
	var a := Aircraft.create(load(FIGHTER), true)
	a.nation_id = Nations.BLUE
	world.add_child(a)
	if alt > 0.0:
		a.place(Transform3D(Basis.looking_at(TestWorld.RUNWAY_DIR, Vector3.UP), Vector3(0, alt, 0)), speed, 0.8, false)
	else:
		a.place_on_ground(world.runway_spawn(), TestWorld.RUNWAY_DIR)
	return a


func _debris() -> Array:
	var out := []
	for c in world.get_children():
		if c is Debris and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _node(a: Aircraft, nm: String) -> Node3D:
	return a.visual.model_root.find_child(nm, true, false) as Node3D


func test_model_cut_nodes_and_caps() -> Array:
	var a := _visual_ac()
	var ok := true
	var missing := []
	for nm in ["wing_L", "wing_outer_L", "wing_tip_L", "wing_outer_R", "wing_tip_R", "stab_L", "stab_R",
			"elevator_L", "elevator_R", "fin", "rudder", "canopy"]:
		if _node(a, nm) == null:
			missing.append(nm)
	var caps := a.visual.model_root.find_children("cap_*", "", true, false)
	var hidden := true
	for c in caps:
		hidden = hidden and not (c as Node3D).visible
	# Kaskade im Modell: Spitze unter Außenflügel unter Wurzel, Querruder am Außenflügel, Ruder an der Flosse
	var tree_ok: bool = _node(a, "wing_tip_L").get_parent() == _node(a, "wing_outer_L") \
		and _node(a, "wing_outer_L").get_parent() == _node(a, "wing_L") \
		and _node(a, "aileron_L").get_parent() == _node(a, "wing_outer_L") \
		and _node(a, "rudder").get_parent() == _node(a, "fin")
	var rig = JSON.parse_string(FileAccess.get_file_as_string(
			ProjectSettings.globalize_path("res://").path_join("../art/models/fighter_t1_rig.json")))
	var dp: bool = rig == null or (rig.has("damage_parts") and rig.damage_parts.size() >= 17)
	ok = missing.is_empty() and caps.size() == 14 and hidden and tree_ok and dp
	return [ok, "Knoten fehlen %s, Bruchkappen %d (versteckt %s), Baum %s, rig.json damage_parts %s" % [missing, caps.size(), hidden, tree_ok, dp]]


func test_tip_detaches_as_debris_with_caps() -> Array:
	var a := _visual_ac(900.0, 85.0)
	a.set_physics_process(false)
	var d := a.damage
	await _step(2)
	d.detach_part(d.layout.idx(&"wingtip_R"))
	await _step(2)
	var deb := _debris()
	var piece: Debris = deb[0] if deb.size() == 1 else null
	var stump := _node(a, "cap_wingtip_R_stump")
	var brk := piece.find_child("cap_wingtip_R_break", true, false) as Node3D if piece != null else null
	var ok := piece != null and piece.part == "wingtip_R" and not _node(a, "wing_tip_R").visible \
		and _node(a, "wing_outer_R").visible and stump != null and stump.visible and brk != null and brk.visible \
		and not d.is_destroyed and a.breakup.is_detached("wingtip_R") and not a.breakup.is_detached("wing_outer_R")
	# Kaskade später: Außenflügel ab -> zweites Trümmerstück (Spitze bleibt im ersten)
	d.detach_part(d.layout.idx(&"wing_outer_R"))
	await _step(2)
	var two := _debris().size() == 2 and a.breakup.is_detached("aileron_R")
	# Neustart: alles wieder da, Kappen versteckt
	d.reset()
	await _step(1)
	var back := _node(a, "wing_tip_R").visible and _node(a, "wing_outer_R").visible and not stump.visible
	return [ok and two and back, "Spitze ab: Trümmer %s, Stumpf-/Bruchkappe sichtbar %s/%s, Außenflügel danach: 2 Trümmer %s, Neustart heil %s" % [
		piece != null, stump != null and stump.visible, brk != null and brk.visible, two, back]]


func test_elevator_half_only() -> Array:
	var a := _visual_ac(900.0, 85.0)
	a.set_physics_process(false)
	var d := a.damage
	await _step(1)
	d.detach_part(d.layout.idx(&"elevator_L"))
	d._sync_facade()
	d._apply_modifiers()
	d._check_destroyed()
	await _step(2)
	var deb := _debris()
	var ok := deb.size() == 1 and (deb[0] as Debris).part == "elevator_L" and not _node(a, "elevator_L").visible \
		and _node(a, "elevator_R").visible and _node(a, "stab_L").visible and not d.is_destroyed \
		and d.modifiers.control[7] == 0.0 and d.modifiers.control[6] > 0.9
	return [ok, "Höhenruder L ab: Trümmer %d, rechts bleibt %s, Steuerwirkung L %.1f / R %.1f, flugfähig %s" % [
		deb.size(), _node(a, "elevator_R").visible, d.modifiers.control[7], d.modifiers.control[6], not d.is_destroyed]]


## Flugphysik: Spitze ab -> mit ≤ 35 % Querruder geradeaus beherrschbar (60 s);
## Außenflügel ab -> ohne Gegensteuern Querlage > 60° in < 3 s (nicht beherrschbar, Abschuss).
func test_flight_tip_controllable_outer_not() -> Array:
	var a := _spawn(false, 1500.0, 110.0, 0.8)
	var trim := [0.0, 0]
	var bank_of := func(ac: Aircraft) -> float:
		return rad_to_deg(atan2(-ac.global_transform.basis.x.y, ac.global_transform.basis.y.y))
	_seat(a, func(ac, i, _dt):
		i.throttle = 0.8
		var bank: float = bank_of.call(ac)
		var rr: float = ac.flight.telemetry.angular_velocity_local.z
		i.roll = clampf(-bank * 0.03 - rr * 0.4, -1.0, 1.0)
		i.pitch = clampf(-ac.flight.telemetry.climb_rate * 0.03, -0.3, 0.3)
		trim[0] += absf(i.roll)
		trim[1] += 1)
	await _step(60)
	a.damage.detach_part(a.damage.layout.idx(&"wingtip_R"))
	a.damage._sync_facade()
	a.damage._apply_modifiers()
	await _step(600)
	trim[0] = 0.0
	trim[1] = 0
	var bank_max := 0.0
	for k in 1800:
		await _step(1)
		bank_max = maxf(bank_max, absf(bank_of.call(a)))
	var avg: float = trim[0] / maxf(trim[1], 1)
	var tip_ok := avg <= 0.35 and bank_max < 30.0 and not a.damage.is_destroyed
	# Außenflügel ab
	var b := _spawn(false, 1500.0, 110.0, 0.8)
	_seat(b, func(_ac, i, _dt): i.throttle = 0.8)
	await _step(30)
	b.damage.detach_part(b.damage.layout.idx(&"wing_outer_L"))
	b.damage._sync_facade()
	b.damage._apply_modifiers()
	var t90 := -1.0
	for k in 180:
		await _step(1)
		if absf(bank_of.call(b)) > 60.0:
			t90 = k / 60.0
			break
	var outer_ok := t90 > 0.0 and t90 < 3.0
	return [tip_ok and outer_ok, "Spitze ab: mittleres Querruder %.0f %%, Querlage max %.0f° über 30 s; Außenflügel ab: 60° nach %.1f s" % [
		avg * 100.0, bank_max, t90]]
