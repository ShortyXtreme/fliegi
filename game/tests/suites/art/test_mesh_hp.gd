extends TestSuite
## Grafik „High-Poly + LOD“: verfeinerte Modelle (refine_aircraft.py/refine_props.py), Cockpit und Kleinteile,
## Sichtweiten/Mesh-LOD je Stufe, runde Laufzeit-Netze (MeshShapes), Maße der Modelle unverändert.

const SUITE := "fast"
## Modellmaße vor dem Paket (GroundNav.model_aabb, Modellraum) – Wegsuche, Stellplätze, Kollisionsboxen
const AABB_BEFORE := {
	"fuel_truck": [Vector3(-1.12, 0, -3.04), Vector3(2.24, 2.364401, 6.4684606)],
	"ammo_cart": [Vector3(-1.12, 0, -3.04), Vector3(2.24, 2.5198512, 6.4399996)],
	"hangar": [Vector3(-17.289999, -0.0069049564, -21), Vector3(34.579998, 10.806905, 34.02)],
	"fuel_depot": [Vector3(-6, 0, -4), Vector3(12, 4.6, 8)],
	"ammo_bunker": [Vector3(-6.5, -0.08, -4.6790695), Vector3(13, 4.75, 11.1790695)],
}
const AIRCRAFT_AABB := [Vector3(-5.35, -1.8200002, -6.392091), Vector3(10.7, 3.44, 9.792731)]


func _visual_aircraft() -> Aircraft:
	var a := Aircraft.create(load(FIGHTER), true)
	world.add_child(a)
	a.place_on_ground(world.runway_spawn(), TestWorld.RUNWAY_DIR)
	return a


static func _tris(root: Node, prefix := "") -> int:
	var n := 0
	for mi: MeshInstance3D in root.find_children(prefix + "*", "MeshInstance3D", true, false):
		if mi.mesh != null:
			n += MeshShapes.tri_count(mi.mesh)
	return n


func test_aircraft_refined_parts() -> Array:
	var a := _visual_aircraft()
	await _step(2)
	var v := a.visual
	if not v.using_rig:
		return [false, "kein Rig-Modell"]
	var need := ["ckp_interior", "ckp_stick", "hp_exhaust", "hp_radiator", "hp_muzzle_L", "hp_muzzle_R", "hp_pitot",
		"hp_trim_elev_L", "hp_trim_elev_R", "hp_trim_rudder", "hp_gear_L", "hp_hub_R", "hp_hinges_L"]
	var miss := []
	for k in need:
		if v.model_root.find_child(k, true, false) == null:
			miss.append(k)
	# Schadensteile und Bruchkappen wie vorher, Zusatzteile hängen am richtigen Bauteil (fliegen mit ab)
	var parents_ok := true
	for pair in [["hp_trim_elev_L", "elevator_L"], ["hp_pitot", "wing_outer_L"], ["hp_muzzle_L", "wing_L"],
			["hp_gear_L", "gear_main_L"], ["ckp_stick", "fuselage"]]:
		var n := v.model_root.find_child(pair[0], true, false)
		parents_ok = parents_ok and n != null and String(n.get_parent().name) == pair[1]
	var caps := v.model_root.find_children("cap_*", "", true, false).size()
	var total := _tris(v.model_root)
	var ckp := _tris(v.model_root, "ckp_")
	var ck: MeshInstance3D = v.model_root.find_child("ckp_interior", true, false)
	var hp: MeshInstance3D = v.model_root.find_child("hp_exhaust", true, false)
	var ranges_ok := ck != null and hp != null and ck.visibility_range_end > 10.0 and ck.visibility_range_end < 100.0 \
		and hp.visibility_range_end > ck.visibility_range_end
	var ok := miss.is_empty() and parents_ok and caps == 14 and total > 60000 and total < 120000 and ckp < 15000 and ranges_ok
	return [ok, "fehlt %s, Eltern %s, Kappen %d, Dreiecke %d (Cockpit %d), Sichtweite Cockpit %.0f m / Kleinteile %.0f m" % [
		miss, parents_ok, caps, total, ckp, ck.visibility_range_end if ck else -1.0, hp.visibility_range_end if hp else -1.0]]


func test_stick_follows_controls_and_ammo_box_hidden() -> Array:
	var a := _visual_aircraft()
	await _step(2)
	var v := a.visual
	var st := v.model_root.find_child("ckp_stick", true, false) as Node3D
	var box := v.model_root.find_child("ammo_box_L", true, false) as Node3D
	if st == null or box == null:
		return [false, "Knüppel/Kasten fehlt"]
	var rest := st.transform.basis
	var t := a.telemetry()
	t.commands.elevator = 1.0
	t.commands.aileron = 0.0
	v.update_controls(t, 0.016)
	var top := st.transform.basis * Vector3.UP
	var pulled := top.z < -0.2   # Modell: +Z Nase -> gezogen = Griff nach hinten
	t.commands.elevator = 0.0
	t.commands.aileron = 1.0
	v.update_controls(t, 0.016)
	var right := (st.transform.basis * Vector3.UP).x < -0.2   # Pilot rechts = Modell -X
	t.commands.aileron = 0.0
	v.update_controls(t, 0.016)
	var back := st.transform.basis.is_equal_approx(rest)
	var hidden := not box.visible
	v.set_service_part_open("gun_hatch_L", true, true)
	var shown := box.visible
	return [pulled and right and back and hidden and shown, "gezogen %s, rechts %s, Ruhe %s, Kasten zu/offen %s/%s" % [
		pulled, right, back, not hidden, shown]]


func test_lod_threshold_and_ranges_per_stage() -> Array:
	var old := GroundTextures.level
	var th := []
	var rg := []
	for l in 3:
		GroundTextures.level = l as GroundTextures.Level
		th.append(MeshDetail.lod_threshold())
		rg.append(MeshDetail.RANGES["ckp_"][MeshDetail.stage()])
	GroundTextures.level = old
	var vp := SubViewport.new()
	add_child(vp)
	MeshDetail.apply_viewport(vp)
	var applied := is_equal_approx(vp.mesh_lod_threshold, MeshDetail.lod_threshold())
	vp.queue_free()
	var ok: bool = th[0] > th[1] and th[1] > th[2] and th[2] >= 1.0 and rg[0] < rg[1] and rg[1] < rg[2] and applied
	return [ok, "Schwelle %s px, Cockpit-Sichtweite %s m, Viewport %s" % [th, rg, applied]]


func test_mesh_shapes_closed_and_oriented() -> Array:
	var shapes := {"reifen": MeshShapes.tyre(0.58, 0.3), "felge": MeshShapes.rim(0.33, 0.28, 8), "fass": MeshShapes.barrel(0.29, 0.88),
		"scheibe": MeshShapes.disc(0.55, 0.05), "wicklung": MeshShapes.coil(0.4, 0.55), "ring": MeshShapes.torus(0.175, 0.014),
		"rundquader": MeshShapes.rounded_box(Vector3(0.86, 0.6, 1.45), 0.07), "kotfluegel": MeshShapes.fender(0.66, 0.36, 0.3, PI - 0.3),
		"lampe": MeshShapes.lamp(0.094, 0.09)}
	var bad := []
	var tris := {}
	for k in shapes:
		var m: ArrayMesh = shapes[k]
		var arr := m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var wrong := 0
		for t in range(0, ix.size(), 3):
			var cr := (v[ix[t + 1]] - v[ix[t]]).cross(v[ix[t + 2]] - v[ix[t]])
			if cr.dot(nr[ix[t]] + nr[ix[t + 1]] + nr[ix[t + 2]]) > 1e-9:
				wrong += 1
		tris[k] = ix.size() / 3
		if wrong > 0 or arr[Mesh.ARRAY_TANGENT] == null or (arr[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
			bad.append(k)
	# Rundquader bleibt in seinen Maßen, Reifen hat Stollen (größer als reiner Drehkörper)
	var rb := (shapes["rundquader"] as ArrayMesh).get_aabb()
	var sizes_ok := rb.size.is_equal_approx(Vector3(0.86, 0.6, 1.45)) and (shapes["reifen"] as ArrayMesh).get_aabb().size.x > 1.16
	return [bad.is_empty() and sizes_ok, "falsch %s, Maße %s, Dreiecke %s" % [bad, sizes_ok, tris]]


func test_props_refined_sizes_unchanged() -> Array:
	var out := []
	var ok := true
	for k in AABB_BEFORE:
		var m := AirfieldOps.load_model(k)
		if m == null:
			return [false, "Modell %s fehlt" % k]
		var bb := GroundNav.model_aabb(m)
		var want: Array = AABB_BEFORE[k]
		var same := bb.position.is_equal_approx(want[0]) and bb.size.is_equal_approx(want[1])
		var t := _tris(m)
		ok = ok and same
		out.append("%s %s (%d Dreiecke)" % [k, "gleich" if same else "anders %s" % bb, t])
		m.free()
	var ac := AircraftVisual._load_rig_model(AircraftVisual.RIG_MODEL)
	var abb := GroundNav.model_aabb(ac)
	var ac_same := abb.position.is_equal_approx(AIRCRAFT_AABB[0]) and abb.size.is_equal_approx(AIRCRAFT_AABB[1])
	ac.free()
	ok = ok and ac_same
	out.append("Flugzeug %s" % ("gleich" if ac_same else "anders %s" % abb))
	var crew: Node = (load("res://assets/ground/crew_mechanic.glb") as PackedScene).instantiate()
	var ct := _tris(crew)
	var skel := crew.find_children("*", "Skeleton3D", true, false).size() == 1
	crew.free()
	ok = ok and ct > 6000 and skel
	return [ok, "%s, Figur %d Dreiecke, Skelett %s" % [", ".join(out), ct, skel]]
