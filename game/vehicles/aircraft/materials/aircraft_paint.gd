class_name AircraftPaint
extends RefCounted
## Grafik G9: ersetzt die Bake-Materialien des Flugzeugmodells (M_Wings, M_Fuselage, M_Details)
## durch den Lack-Shader (Verwitterung im Flugzeugraum) und setzt je Netz die Ruhelage.
## Nur Darstellung. Headless bleibt das Modell unverändert (GroundTextures.force: auch dort).
## Stufe = Texturqualität: Niedrig nur Bake, Mittel Verwitterung, Hoch dazu Nieten.

const SHADER := preload("res://vehicles/aircraft/materials/aircraft_skin.gdshader")
const KINDS := {&"M_Fuselage": 0, &"M_Wings": 1, &"M_Details": 2}
## Kennfarben der fiktiven Nationen (Blau / Rot)
const BAND_OWN := Color(0.07, 0.14, 0.36)
const BAND_ENEMY := Color(0.36, 0.035, 0.03)
## stoffbespannte Ruder -> Rippenbänder quer zu x (0) bzw. y (1)
const FABRIC := {"aileron_L": 0.0, "aileron_R": 0.0, "elevator_L": 0.0, "elevator_R": 0.0, "rudder": 1.0}
## Parameter, die HoleSkin und Wracks aus dem Lackmaterial übernehmen
const PARAMS := [&"albedo_tex", &"normal_tex", &"orm_tex", &"albedo_color", &"band_color",
	&"skin_kind", &"detail", &"noise_tex", &"burn", &"crumple"]

const GLASS := preload("res://world/materials/glass.gdshader")

static var _cache := {}
static var _glass: ShaderMaterial


static func enabled() -> bool:
	return DisplayServer.get_name() != "headless" or GroundTextures.force


static func apply(root: Node3D, enemy: bool) -> void:
	if root == null or not enabled():
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var used := false
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si) as StandardMaterial3D
			# Grafik „Clear Coat“: Glas mit Glanzschicht, Kennzeichen etwas glänzender als der Tarnlack
			if src != null and src.resource_name == "M_Glass":
				mi.set_surface_override_material(si, glass())
				continue
			if src != null and src.resource_name == "M_Insignia":
				ClearcoatDetail.apply(src, 0.28, 0.75, 0.52)
				continue
			if src == null or not KINDS.has(StringName(src.resource_name)):
				continue
			mi.set_surface_override_material(si, material(src, enemy))
			used = true
		if used:
			set_pose(mi, root)


## Ruhelage Netz -> Modellraum (Nase +Z) und Stoff-Kennzeichen als Instanz-Parameter.
static func set_pose(mi: MeshInstance3D, root: Node3D) -> void:
	var xf := mi.transform
	var p := mi.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	var b := xf.basis
	mi.set_instance_shader_parameter(&"part_x", Vector4(b.x.x, b.y.x, b.z.x, xf.origin.x))
	mi.set_instance_shader_parameter(&"part_y", Vector4(b.x.y, b.y.y, b.z.y, xf.origin.y))
	mi.set_instance_shader_parameter(&"part_z", Vector4(b.x.z, b.y.z, b.z.z, xf.origin.z))
	var nm := String(mi.name)
	if FABRIC.has(nm):
		mi.set_instance_shader_parameter(&"fabric", 1.0)
		mi.set_instance_shader_parameter(&"rib_axis", FABRIC[nm])


static func material(src: StandardMaterial3D, enemy: bool) -> ShaderMaterial:
	var key := "%d_%s" % [src.get_instance_id(), enemy]
	if not _cache.has(key):
		var m := build(src, enemy)
		_cache[key] = m
	return _cache[key]


## Neues Lackmaterial mit den Texturen eines Bake-Materials (auch Gegner-Bemalung).
static func build(src: StandardMaterial3D, enemy := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.resource_name = src.resource_name
	m.set_shader_parameter(&"albedo_tex", src.albedo_texture)
	m.set_shader_parameter(&"normal_tex", src.normal_texture)
	m.set_shader_parameter(&"orm_tex", src.roughness_texture)
	m.set_shader_parameter(&"albedo_color", src.albedo_color)
	m.set_shader_parameter(&"band_color", BAND_ENEMY if enemy else BAND_OWN)
	m.set_shader_parameter(&"skin_kind", KINDS.get(StringName(src.resource_name), 2))
	m.set_shader_parameter(&"noise_tex", WeatherNoise.texture())
	GroundTextures.bind(m, "paint")
	return m


## Grafik „Clear Coat“: gemeinsames Glas der Haube/Frontscheibe (glass.gdshader).
static func glass() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = GLASS
		_glass.resource_name = "M_Glass"
		_glass.set_shader_parameter(&"noise_tex", WeatherNoise.texture())
		GroundTextures.bind(_glass, "ao")   # nur „relief“ schalten
	return _glass


static func is_glass(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader == GLASS


static func is_paint(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader == SHADER


## Alle Lack-Parameter von einem Material auf ein anderes übertragen.
static func copy_params(from: ShaderMaterial, to: ShaderMaterial) -> void:
	for p in PARAMS:
		var v: Variant = from.get_shader_parameter(p)
		if v != null:
			to.set_shader_parameter(p, v)
