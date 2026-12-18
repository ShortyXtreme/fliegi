class_name TerrainBake
extends SubViewport
## Grafik-Schritt 2 (G3): vorberechnete Geländeschatten. Die Sonne steht fest (Nachmittag, PO 04.12.), also
## werden Schlagschatten der Hügel, Horizont-AO und Geländenormalen EINMAL beim Laden auf der GPU gerechnet
## (terrain_bake.gdshader, ein Pixel je Höhenpunkt, 2049² RGBA8 ≈ 16 MB VRAM) und vom Gelände-Shader als
## Textur gelesen. Keine Datei im Paket, kein Neu-Backen bei Änderungen der Höhenkarte nötig.
## Die Schattenkarte (Shadowmap) braucht das Gelände so nicht: Hänge bleiben aus jeder Höhe lesbar, auch
## jenseits der 300–1.200 m der Kaskaden (siehe GraphicsQuality.shadow_settings).

const SHADER := "res://world/terrain/terrain_bake.gdshader"

var rect: ColorRect


## heightmap: RF-Textur der Höhen (samples²). sun_dir: Richtung zur Sonne (Welt).
static func create(heightmap: Texture2D, samples: int, spacing: float, sun_dir: Vector3) -> TerrainBake:
	var b := TerrainBake.new()
	b.name = "TerrainBake"
	b.size = Vector2i(samples, samples)
	b.disable_3d = true
	b.transparent_bg = true   # Alpha trägt die Normale (z)
	b.use_hdr_2d = false
	b.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	b.render_target_update_mode = SubViewport.UPDATE_ONCE
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	m.set_shader_parameter("heightmap", heightmap)
	m.set_shader_parameter("samples", samples)
	m.set_shader_parameter("spacing", spacing)
	m.set_shader_parameter("sun_dir", sun_dir.normalized())
	b.rect = ColorRect.new()
	b.rect.material = m
	b.rect.position = Vector2.ZERO
	b.rect.size = Vector2(samples, samples)
	b.add_child(b.rect)
	return b


## Ergebnis (R Sonne, G Himmel, B/A Normale x/z), gültig ab dem ersten gezeichneten Bild.
func result() -> Texture2D:
	return get_texture()
