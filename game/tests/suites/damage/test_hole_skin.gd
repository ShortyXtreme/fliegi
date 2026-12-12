extends TestSuite
## Schadensmodell P5: Löcher am Modell (HoleSkin) und HitMark-Kodierung (P7).

func make_world() -> Node3D:
	return Node3D.new()


func _plane() -> Aircraft:
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"), true)
	world.add_child(a)
	a.place(Transform3D(Basis(), Vector3(0, 1500, 0)), 100.0, 0.8, false)
	return a


## Treffer von 6 Uhr in den Außenflügel: Eintritt + Austritt auf dem Netz, Shader-Material gesetzt.
func test_holes_on_mesh() -> Array:
	var a := _plane()
	await get_tree().process_frame
	var hs: HoleSkin = a.visual.holes
	var dm := a.damage
	var p := dm.layout.idx(&"wing_outer_L")
	var mi := hs.mesh_for_part(p)
	var c: Vector3 = dm.layout.parts[p].center
	hs.add_mark(HitMark.make(p, c + Vector3(0, 0, 0.2), Vector3(0, -0.3, -1), 0.005, 0.012, HitMark.Kind.KINETIC, 5))
	var n1 := hs.hole_count(mi)
	var shader_set := false
	for si in mi.mesh.get_surface_count():
		if mi.get_surface_override_material(si) is ShaderMaterial:
			shader_set = true
	for i in 60:
		hs.add_mark(HitMark.make(p, c + Vector3(randf_range(-0.6, 0.6), 0, 0.2), Vector3(0, -0.3, -1), 0.01, 0.02, HitMark.Kind.KINETIC, i))
	var capped := hs.hole_count(mi) <= HoleSkin.MAX_PER_MESH and hs.total <= HoleSkin.MAX_TOTAL
	dm.reset()
	var cleared := hs.hole_count(mi) == 0 and not (mi.get_surface_override_material(0) is ShaderMaterial)
	a.queue_free()
	return [mi != null and n1 == 2 and shader_set and capped and cleared,
		"Netz %s, Löcher nach 1 Treffer %d, Shader %s, nach 61 ≤ %d: %s (verschmolzen %d), Reset leer %s" % [
			mi.name if mi else "-", n1, shader_set, HoleSkin.MAX_PER_MESH, capped, hs.merged, cleared]]


## Echter Geschosstreffer über apply_projectile erzeugt eine Spur (Signal hit_mark).
func test_projectile_emits_mark() -> Array:
	var a := _plane()
	await get_tree().process_frame
	var marks := []
	a.damage.hit_mark.connect(func(m): marks.append(m))
	var hb := a.damage.hitboxes
	var h := hb.intersect_segment(Vector3(-3.5, 0.0, 10.0), Vector3(-3.5, 0.0, -10.0))
	var ammo: AmmoDef = load("res://weapons/data/ammo/792_smk.tres")
	if not h.is_empty():
		a.damage.apply_projectile(h, ammo, null, 77, 700.0)
	var ok: bool = not h.is_empty() and marks.size() == 1 and marks[0].r_in > 0.0
	a.queue_free()
	return [ok, "Treffer %s, Spuren %d" % [not h.is_empty(), marks.size()]]


## HitMark 16 Byte hin und zurück (mm-Genauigkeit, Richtung < 1°).
func test_hitmark_bytes() -> Array:
	var m := HitMark.make(7, Vector3(-3.512, 0.123, 1.5), Vector3(0.2, -0.3, -1), 0.006, 0.0125, HitMark.Kind.BLAST, 4242)
	var b := m.to_bytes()
	var r := HitMark.from_bytes(b)
	var ok: bool = b.size() == 16 and r.part == 7 and r.entry.distance_to(m.entry) < 0.002 \
		and rad_to_deg(r.dir.angle_to(m.dir)) < 1.5 and absf(r.r_out - m.r_out) < 0.002 \
		and r.kind == m.kind and r.seed == 4242
	return [ok, "%d Byte, Ort %.4f, Richtung %.2f°" % [b.size(), r.entry.distance_to(m.entry), rad_to_deg(r.dir.angle_to(m.dir))]]


## P7: Server-Flugzeug A und Client-Abbild B (gleiches Modell). A wird beschossen; Zustand und
## Spuren gehen als Bytes an B -> B trennt dieselben Bauteile ab und zeigt dieselben Löcher.
func test_net_state_and_marks_replicate() -> Array:
	var a := _plane()
	var b := _plane()
	b.place(Transform3D(Basis(), Vector3(50, 1500, 0)), 100.0, 0.8, false)
	await get_tree().process_frame
	var sent := [0, 0]
	a.damage_net.state_out.connect(func(_id, data):
		sent[0] += data.size()
		Authority.simulate_client = true
		DamageNet.apply_state(b.damage, data)
		Authority.simulate_client = false)
	a.damage_net.mark_out.connect(func(_id, data):
		sent[1] += 1
		b.visual.holes.add_mark(HitMark.from_bytes(data)))
	var hb := a.damage.hitboxes
	var mine: AmmoDef = load("res://weapons/data/ammo/20_mine.tres")
	var n := 0
	for i in 12:
		var h := hb.intersect_segment(Vector3(-3.8, 0.3, 0.2 + i * 0.01), Vector3(-3.8, -0.3, 0.2 + i * 0.01))
		if not h.is_empty():
			a.damage.apply_projectile(h, mine, null, 500 + i, 600.0)
			n += 1
	a.damage.coolant_leak = 0.3
	a.damage_net.flush()
	var same_off: bool = a.damage.part_off == b.damage.part_off
	var any_off: bool = a.damage.part_off.count(1) > 0
	var leak_ok := absf(b.damage.coolant_leak - 0.3) < 0.011
	for k in 5:
		await get_tree().physics_frame
	var det_same: bool = a.breakup.detached.keys() == b.breakup.detached.keys()
	var holes_same: bool = a.visual.holes.total == b.visual.holes.total and a.visual.holes.total > 0
	var size := DamageNet.encode_state(a.damage).size()
	a.queue_free()
	b.queue_free()
	return [n > 0 and same_off and any_off and leak_ok and det_same and holes_same and size <= 96,
		"Treffer %d, Abtrennung gleich %s (%s), Trümmer gleich %s, Löcher %d/%d, Kühlmittelleck %s, Zustand %d Byte, gesendet %d Byte + %d Spuren" % [
			n, same_off, any_off, det_same, a.visual.holes.total, b.visual.holes.total, leak_ok, size, sent[0], sent[1]]]
