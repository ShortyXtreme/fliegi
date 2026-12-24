extends TestSuite
## Grafik G9: Lackmaterial (AircraftPaint) und Zusammenspiel mit dem Loch-Shader.

func make_world() -> Node3D:
	return Node3D.new()


## Lack auf Flügel/Rumpf, Loch-Material übernimmt ihn, Reset stellt den Lack wieder her.
func test_paint_and_holes() -> Array:
	var was := GroundTextures.force
	GroundTextures.force = true
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"), true)
	world.add_child(a)
	a.place(Transform3D(Basis(), Vector3(0, 1500, 0)), 100.0, 0.8, false)
	await get_tree().process_frame
	var hs: HoleSkin = a.visual.holes
	var p := a.damage.layout.idx(&"wing_outer_L")
	var mi := hs.mesh_for_part(p)
	var painted := AircraftPaint.is_paint(mi.get_surface_override_material(0))
	var pose: Variant = mi.get_instance_shader_parameter(&"part_x")
	hs.add_mark(HitMark.make(p, a.damage.layout.parts[p].center + Vector3(0, 0, 0.2), Vector3(0, -0.3, -1),
			0.005, 0.012, HitMark.Kind.KINETIC, 5))
	var sm := mi.get_surface_override_material(0) as ShaderMaterial
	var holed: bool = sm != null and sm.shader == HoleSkin.SHADER and sm.get_shader_parameter(&"albedo_tex") != null \
			and int(sm.get_shader_parameter(&"skin_kind")) == 1
	a.damage.reset()
	var back := AircraftPaint.is_paint(mi.get_surface_override_material(0))
	a.queue_free()
	GroundTextures.force = was
	return [painted and pose != null and holed and back,
		"Lack %s, Ruhelage %s, Lochmaterial mit Lack %s, nach Reset Lack %s" % [painted, pose != null, holed, back]]
