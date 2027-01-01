extends TestSuite
## Grafik „Roughness“: Rauheitskarten der Requisiten, Schalter „Oberflächen-Relief“, Hallendach.

func make_world() -> Node3D:
	return Node3D.new()


## Mit Relief: Karte mit Mipmaps, Mittelwert = alte Rauheit. Ohne: wieder der konstante Wert.
func test_rough_switch() -> Array:
	var was := [GroundTextures.force, GroundTextures.level, GroundTextures.relief]
	GroundTextures.force = true
	GroundTextures.relief = true
	GroundTextures.set_level(1)
	var m := StandardMaterial3D.new()
	m.roughness = 0.6
	NormalDetail.apply(m, "blech")
	var mean: float = NormalDetail.roughness("blech")[1]
	var on: bool = m.roughness_texture != null and m.roughness_texture.get_image().has_mipmaps() \
			and absf(m.roughness * mean - 0.6) < 0.01
	GroundTextures.relief = false
	GroundTextures.set_level(1)
	NormalDetail.refresh()
	var off: bool = m.roughness_texture == null and is_equal_approx(m.roughness, 0.6)
	GroundTextures.force = was[0]
	GroundTextures.relief = was[2]
	GroundTextures.set_level(was[1])
	NormalDetail.refresh()
	return [on and off, "an %s (Mittel %.2f), aus %s" % [on, mean, off]]


## Jede Art hat eine ortsabhängige Karte (nicht konstant).
func test_rough_maps_vary() -> Array:
	var flat: Array = []
	for kind: String in NormalDetail.KINDS:
		var v := NormalDetail.rough_values(kind)
		var lo := 1.0
		var hi := 0.0
		for x in v:
			lo = minf(lo, x)
			hi = maxf(hi, x)
		if hi - lo < 0.05:
			flat.append(kind)
	return [flat.is_empty(), "konstant: %s" % [flat]]


func test_hangar_roof_kind() -> Array:
	var was := GroundTextures.force
	GroundTextures.force = true
	var h := AirfieldOps.load_model("hangar")
	world.add_child(h)
	WeatherMaterials.apply(h, "gebaeude")
	var roof := h.find_child("roof", true, false) as MeshInstance3D
	var ok: bool = roof != null and roof.get_instance_shader_parameter(&"part_kind") == 6
	h.queue_free()
	GroundTextures.force = was
	return [ok, "Dach: Wellblech"]
