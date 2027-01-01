extends TestSuite
## Grafik „Normal Mapping“: Ausrichtung der erzeugten Normal-Maps, Schalter und Bauart-Kennung.

func make_world() -> Node3D:
	return Node3D.new()


## Godot/OpenGL: steigt die Höhe nach rechts, zeigt die Normale nach links; steigt sie im Bild nach unten,
## zeigt sie nach oben (Grün > 0,5).
func test_normal_orientation() -> Array:
	var h := PackedFloat32Array()
	h.resize(16)
	for y in 4:
		for x in 4:
			h[y * 4 + x] = float(x) + float(y)
	var c := NormalDetail.normal_image(h, 4, 1.0).get_pixel(1, 1)
	return [c.r < 0.4 and c.g > 0.6 and c.b > 0.5, "Normale %s" % c]


## „Oberflächen-Relief“ aus bzw. Texturqualität Niedrig schaltet Shader und Requisiten ab.
func test_relief_switch() -> Array:
	var was := [GroundTextures.force, GroundTextures.level, GroundTextures.relief]
	GroundTextures.force = true
	GroundTextures.relief = true
	GroundTextures.set_level(1)
	var m := GroundTextures.bind(ShaderMaterial.new(), "paint")
	var s := StandardMaterial3D.new()
	NormalDetail.apply(s, "blech")
	var on: bool = m.get_shader_parameter("relief") == 1.0 and s.normal_enabled \
			and s.normal_texture.get_image().has_mipmaps()
	GroundTextures.relief = false
	GroundTextures.set_level(1)
	NormalDetail.refresh()
	var off: bool = m.get_shader_parameter("relief") == 0.0 and not s.normal_enabled
	GroundTextures.relief = true
	GroundTextures.set_level(0)
	var low: bool = m.get_shader_parameter("relief") == 0.0
	GroundTextures.force = was[0]
	GroundTextures.relief = was[2]
	GroundTextures.set_level(was[1])
	var preset: bool = GraphicsQuality.PRESETS.niedrig.relief == "aus" and GraphicsQuality.PRESETS.mittel.relief == "an"
	return [on and off and low and preset, "an %s, aus %s, Niedrig %s, Voreinstellung %s" % [on, off, low, preset]]


func test_relief_kinds() -> Array:
	var was := GroundTextures.force
	GroundTextures.force = true
	var t := AirfieldOps.load_model("fuel_truck")
	world.add_child(t)
	WeatherMaterials.apply(t, "fahrzeug")
	var wheel := t.find_child("wheel_FL", true, false) as MeshInstance3D
	var tank := t.find_child("tank", true, false) as MeshInstance3D
	var r: float = wheel.get_instance_shader_parameter(&"wheel_r")
	var ok: bool = wheel.get_instance_shader_parameter(&"part_kind") == 3 and absf(r - 0.46) < 0.01 \
			and tank.get_instance_shader_parameter(&"part_kind") == 4
	t.queue_free()
	GroundTextures.force = was
	return [ok, "Rad r %.2f" % r]
