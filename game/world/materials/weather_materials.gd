class_name WeatherMaterials
extends RefCounted
## Grafik G9: Verwitterung für Fahrzeuge, Kleinteile, Halle und Gebäude. Nur Darstellung.
## apply() ersetzt die Bake-Materialien eines Modells durch prop_weather.gdshader, surface() liefert
## prozedurales Wellblech/Beton/Ziegel. Stufe wie die Texturqualität (detail); headless bleibt alles
## unverändert (GroundTextures.force: auch dort). Instanz-Parameter „scorch“ = Ruß nach Treffern.

const PROP := preload("res://world/materials/prop_weather.gdshader")
const SURFACE := preload("res://world/materials/surface.gdshader")
enum Surface { WELLBLECH, BETON, ZIEGEL, BODEN }
const KINDS := {
	"fahrzeug": {"rust": 0.35, "streak": 0.45, "mud": 0.95, "mud_h": 0.85},
	"kleinteil": {"rust": 0.6, "streak": 0.6, "mud": 0.7, "mud_h": 0.3},
	"holz": {"rust": 0.0, "streak": 0.0, "mud": 0.6, "mud_h": 0.2},
	"gebaeude": {"rust": 0.4, "streak": 0.7, "mud": 0.7, "mud_h": 0.7},
}

static var _cache := {}


static func enabled() -> bool:
	return DisplayServer.get_name() != "headless" or GroundTextures.force


static func apply(root: Node3D, kind: String) -> void:
	if root == null or not enabled():
		return
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.material_override != null:
			continue
		var used := false
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si) as StandardMaterial3D
			if src == null or src.albedo_texture == null \
					or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			mi.set_surface_override_material(si, material(src, kind))
			used = true
		if used:
			AircraftPaint.set_pose(mi, root)


static func material(src: StandardMaterial3D, kind: String) -> ShaderMaterial:
	var key := "%d_%s" % [src.get_instance_id(), kind]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = PROP
		m.resource_name = src.resource_name
		m.set_shader_parameter(&"albedo_tex", src.albedo_texture)
		m.set_shader_parameter(&"normal_tex", src.normal_texture)
		m.set_shader_parameter(&"orm_tex", src.roughness_texture)
		m.set_shader_parameter(&"albedo_color", src.albedo_color)
		m.set_shader_parameter(&"noise_tex", WeatherNoise.texture())
		for p in KINDS[kind]:
			m.set_shader_parameter(p, KINDS[kind][p])
		_cache[key] = GroundTextures.bind(m, "paint")
	return _cache[key]


static func surface(mode: Surface, a: Color, b: Color, ground_y := 0.0, rust := 0.4,
		ridge_axis := Vector3(0, 0, 1)) -> ShaderMaterial:
	var key := "s%d_%s_%s_%.2f_%.2f_%s" % [mode, a.to_html(), b.to_html(), ground_y, rust, ridge_axis]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = SURFACE
		m.set_shader_parameter(&"mode", int(mode))
		m.set_shader_parameter(&"color_a", a)
		m.set_shader_parameter(&"color_b", b)
		m.set_shader_parameter(&"ground_y", ground_y)
		m.set_shader_parameter(&"rust", rust)
		m.set_shader_parameter(&"ridge_axis", ridge_axis)
		m.set_shader_parameter(&"noise_tex", WeatherNoise.texture())
		_cache[key] = GroundTextures.bind(m, "paint")
	return _cache[key]
