class_name ScorchMark
extends RefCounted
## Grafik G9: Brandfleck am Boden – an das Gelände angepasstes Netz mit unregelmäßiger,
## prozeduraler Textur (dunkler Kern, Asche, Strahlen nach außen). Ersetzt den runden
## Verlaufs-Decal und ist in beiden Renderern sichtbar. Nur Darstellung.

const TEX := 256
const GRID := 20
const LIFT := 0.08
static var _mat: StandardMaterial3D


static func _texture() -> ImageTexture:
	var img := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 41
	n.frequency = 0.028
	n.fractal_octaves = 4
	var fine := FastNoiseLite.new()
	fine.seed = 42
	fine.frequency = 0.14
	for y in TEX:
		for x in TEX:
			var p := Vector2(x, y) / float(TEX) * 2.0 - Vector2.ONE
			var ang := p.angle()
			var k := n.get_noise_2d(x, y)
			var f := fine.get_noise_2d(x, y)
			# Strahlen: Rauschen über den Winkel
			var ray := n.get_noise_2d(cos(ang) * 140.0, sin(ang) * 140.0)
			var r := p.length() * (1.0 - ray * 0.4) + k * 0.3 + f * 0.08
			var a := clampf((0.82 - r) / 0.42, 0.0, 1.0)
			a *= clampf(1.0 - p.length() * p.length() * p.length(), 0.0, 1.0)
			var col := Color(0.035, 0.028, 0.022).lerp(Color(0.12, 0.085, 0.05), clampf(r * 1.3 + f, 0.0, 1.0))
			# helle Aschesprenkel im Kern
			col = col.lerp(Color(0.2, 0.19, 0.175), clampf((f - 0.35) * 2.5, 0.0, 0.6) if r < 0.45 else 0.0)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a * 0.96))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_texture = _texture()
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.roughness = 1.0
		_mat.metallic_specular = 0.1
		_mat.render_priority = -1
	return _mat


## Netz um die Stelle center (Weltkoordinaten); Eckpunkte relativ zu center.
static func build(center: Vector3, size: float, yaw: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rot := Basis(Vector3.UP, yaw)
	for iz in GRID + 1:
		for ix in GRID + 1:
			var uv := Vector2(ix, iz) / float(GRID)
			var o := rot * Vector3((uv.x - 0.5) * size, 0.0, (uv.y - 0.5) * size)
			o.y = WorldGround.height_at(center.x + o.x, center.z + o.z) + LIFT - center.y
			st.set_uv(uv)
			st.set_normal(Vector3.UP)
			st.add_vertex(o)
	for iz in GRID:
		for ix in GRID:
			var i := iz * (GRID + 1) + ix
			for j in [i, i + 1, i + GRID + 1, i + 1, i + GRID + 2, i + GRID + 1]:
				st.add_index(j)
	var mi := MeshInstance3D.new()
	mi.name = "Scorch"
	mi.mesh = st.commit()
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
