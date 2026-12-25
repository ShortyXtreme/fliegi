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


## Wrack-Aussehen: Lack verbrannt, Abzeichen weg, Teile verbogen, Original unverändert.
func test_wreck_look() -> Array:
	var was := GroundTextures.force
	GroundTextures.force = true
	var m := AircraftVisual._load_rig_model(AircraftVisual.RIG_MODEL)
	AircraftPaint.apply(m, false)
	world.add_child(m)
	var wing := m.find_child("wing_L", true, false) as MeshInstance3D
	var before := wing.transform
	var live := wing.get_surface_override_material(0) as ShaderMaterial
	WreckLook.apply(m, true, 3)
	var sm := wing.get_surface_override_material(0) as ShaderMaterial
	var burnt: bool = sm != null and float(sm.get_shader_parameter(&"burn")) > 0.9
	var untouched: bool = live.get_shader_parameter(&"burn") == null
	var decal := m.find_child("decal_wing_L_top", true, false) as MeshInstance3D
	var ok: bool = burnt and untouched and not decal.visible and not wing.transform.is_equal_approx(before)
	m.queue_free()
	GroundTextures.force = was
	return [ok, "verbrannt %s, lebender Lack unberührt %s, Abzeichen aus %s" % [burnt, untouched, not decal.visible]]


## Halle und Fahrzeug: Verwitterungs-Materialien sitzen, Boden aus Beton-Shader.
func test_weather_materials() -> Array:
	var was := GroundTextures.force
	GroundTextures.force = true
	var h := AirfieldOps.load_model("hangar")
	world.add_child(h)
	AirfieldOps.dress_hangar(h)
	var floor_mi := h.get_node("concrete_floor") as MeshInstance3D
	var floor_ok: bool = (floor_mi.material_override as ShaderMaterial).shader == WeatherMaterials.SURFACE
	var t := AirfieldOps.load_model("fuel_truck")
	world.add_child(t)
	WeatherMaterials.apply(t, "fahrzeug")
	var tank := t.find_child("tank", true, false) as MeshInstance3D
	var tank_m := tank.get_surface_override_material(0) as ShaderMaterial
	var truck_ok: bool = tank_m != null and tank_m.shader == WeatherMaterials.PROP
	h.queue_free()
	t.queue_free()
	GroundTextures.force = was
	return [floor_ok and truck_ok, "Boden %s, Tankwagen %s" % [floor_ok, truck_ok]]
