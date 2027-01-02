extends TestSuite
## Grafik „Clear Coat“: Klarlack hängt am Schalter „Oberflächen-Relief“; Glasmaterial und Wrack.

func make_world() -> Node3D:
	return Node3D.new()


## Mit Relief: Klarlack an, Grundschicht glatter. Ohne: Material wie vorher.
func test_clearcoat_switch() -> Array:
	var was := [GroundTextures.force, GroundTextures.level, GroundTextures.relief]
	GroundTextures.force = true
	GroundTextures.relief = true
	GroundTextures.set_level(1)
	var m := StandardMaterial3D.new()
	m.roughness = 0.6
	ClearcoatDetail.apply(m, 0.3, 0.75, 0.5)
	var on: bool = m.clearcoat_enabled and is_equal_approx(m.clearcoat, 0.3) and is_equal_approx(m.roughness, 0.5)
	var glass := AircraftPaint.glass()
	on = on and AircraftPaint.is_glass(glass) and glass.get_shader_parameter("relief") == 1.0
	GroundTextures.relief = false
	GroundTextures.set_level(1)
	NormalDetail.refresh()
	var off: bool = not m.clearcoat_enabled and is_equal_approx(m.roughness, 0.6) \
			and glass.get_shader_parameter("relief") == 0.0
	GroundTextures.force = was[0]
	GroundTextures.relief = was[2]
	GroundTextures.set_level(was[1])
	NormalDetail.refresh()
	return [on and off, "an %s, aus %s" % [on, off]]
