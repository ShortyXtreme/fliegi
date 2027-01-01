extends TestSuite
## Grafik „Ambient Occlusion“: Einstellung je Stufe, Material-AO, Kontaktschatten (ohne Einfluss auf Modellmaße).

func make_world() -> Node3D:
	return Node3D.new()


## „Umgebungsverdeckung“: Aus schaltet SSAO, Material-AO und Kontaktschatten ab; SSIL nur Hoch und innen.
func test_ao_levels() -> Array:
	var was := [GraphicsQuality.ao, GraphicsQuality.interior]
	var env := Environment.new()
	var m := GroundTextures.bind(ShaderMaterial.new(), "ao")
	var s := ContactShadow.material(ContactShadow.Shape.BOX, 0.5)
	var seen := []
	for lv: String in ["aus", "niedrig", "hoch"]:
		GraphicsQuality.configure("fsr2_77", lv, "an", "einfach")
		GraphicsQuality.interior = 1.0
		GraphicsQuality.apply_environment(env)
		seen.append([env.ssao_enabled, env.ssil_enabled, float(m.get_shader_parameter("cavity")),
			float(s.get_shader_parameter("strength")) > 0.0, env.ssao_light_affect > 0.0])
	GraphicsQuality.interior = 0.0
	GraphicsQuality.apply_environment(env)
	var outside := env.ssao_light_affect == 0.0 and env.ssao_ao_channel_affect == 0.0 and not env.ssil_enabled
	GraphicsQuality.configure("fsr2_77", was[0], "an", "einfach")
	GraphicsQuality.interior = was[1]
	var ok: bool = seen == [[false, false, 0.0, false, false], [true, false, 1.0, true, true], [true, true, 1.0, true, true]] \
			and outside and GraphicsQuality.AO_LABELS == ["Aus", "Mittel", "Hoch"] \
			and GraphicsQuality.PRESETS.niedrig.ssao == "aus"
	return [ok, "%s, außen %s" % [seen, outside]]


## Streifen und Flecken zählen nicht zu Modellmaßen (Wegsuche/Kollision wie ohne Bildschirm).
func test_shadows_keep_bounds() -> Array:
	var was := GroundTextures.force
	GroundTextures.force = true
	var h := Node3D.new()
	world.add_child(h)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	h.add_child(box)
	var before := GroundNav.model_aabb(h)
	AirfieldOps.ground_shadow(h, 3.0)
	ContactShadow.blob(h, Vector2(9, 9), Vector3.ZERO)
	var after := GroundNav.model_aabb(h)
	var n := h.find_children("*", "MeshInstance3D", true, false).size()
	GroundTextures.force = was
	var none := ContactShadow.blob(h, Vector2.ONE, Vector3.ZERO) == null or was
	h.queue_free()
	return [before == after and n == 3 and none, "%s / %s, Netze %d" % [before, after, n]]


## Halle ausgestattet: Eckenschatten und Flecken unter den Requisiten (zusammengefasst).
func test_hangar_shadows() -> Array:
	var was := GroundTextures.force
	GroundTextures.force = true
	var h := AirfieldOps.load_model("hangar")
	world.add_child(h)
	var root := HangarDressing.dress(h, 2, 5)
	var count := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if ContactShadow.is_shadow(mi):
			count += 1
	GroundTextures.force = was
	h.queue_free()
	return [count >= 3 and count <= 5, "%d Schattennetze" % count]


## AO-Karte der Requisiten: Fugen dunkler als die Fläche.
func test_cavity_map() -> Array:
	var img := NormalDetail.ao_image(NormalDetail.height("bretter"), NormalDetail.SIZE)
	var joint := 0.0
	var face := 0.0
	for x in NormalDetail.SIZE:
		joint += img.get_pixel(x, 0).r
		face += img.get_pixel(x, 16).r
	return [joint < face - 0.15 * NormalDetail.SIZE, "Fuge %.2f, Brett %.2f" % [joint / 256.0, face / 256.0]]
