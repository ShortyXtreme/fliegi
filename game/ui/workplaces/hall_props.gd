class_name HallProps
extends RefCounted
## Gefechtsstand in der Halle: prozedurale Möbel und Requisiten im Stil der späten 1930er (keine Bilddateien außer der
## vorhandenen Bretter-Textur von Poly Haven): Pulte, Stühle, Kreide-/Plan-/Wartungstafeln, Regale, Bretterwand,
## Holzboden, Emaille-Lampen, Leuchttisch, Empfänger, Feldtelefon, Eingangskorb. Alle Teile ohne Schatten bis auf große
## Flächen; Kollision liefern die Aufrufer (Gefechtsstand) als wenige Boxen.

const WOOD_TEX := "res://assets/textures/polyhaven/bretter_col_1k.webp"
const WOOD_NRM := "res://assets/textures/polyhaven/bretter_nrm_1k.webp"

static var _mats := {}


static func mat(key: String, c: Color, rough := 0.85, metal := 0.0, emission := Color.BLACK) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
	NormalDetail.apply(m, NormalDetail.kind_for(key))
	_mats[key] = m
	return m


## Holz (Bretter-Textur, triplanar), getönt.
static func wood(key: String, tint: Color, scale := 1.2) -> StandardMaterial3D:
	if _mats.has("wood_" + key):
		return _mats["wood_" + key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.82
	if ResourceLoader.exists(WOOD_TEX):
		m.albedo_texture = load(WOOD_TEX)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(scale, scale, scale)
		if ResourceLoader.exists(WOOD_NRM):
			m.normal_enabled = true
			m.normal_texture = load(WOOD_NRM)
			m.normal_scale = 0.6
	_mats["wood_" + key] = m
	return m


static func box(parent: Node3D, size: Vector3, m: Material, pos: Vector3, rot := Vector3.ZERO, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = 28   # Grafik „High-Poly + LOD“: vorher 16 (Fässer, Lampen, Rohre sichtbar eckig)
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Grafik „High-Poly + LOD“: Netz aus MeshShapes (Fass, Reifen, Felge …) wie cyl() platzieren; wird von merge_static
## wie ein PrimitiveMesh zusammengefasst.
static func shape(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta(&"merge", true)
	parent.add_child(mi)
	return mi


static func label(parent: Node3D, text: String, pos: Vector3, px := 0.004, size := 48, col := Color(0.12, 0.08, 0.04),
		outline := 0, rot := Vector3.ZERO) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = px
	l.font_size = size
	l.modulate = col
	l.outline_size = outline
	l.outline_modulate = Color(0, 0, 0, 0.6)
	l.position = pos
	l.rotation = rot
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	var f := PeriodTheme.head_font()
	if f != null:
		l.font = f
	parent.add_child(l)
	return l


## Schreibpult 1,6 × 0,8 m (Platte 0,78 m) mit Schubladenblock; Ursprung = Boden unter der Plattenmitte, Vorderkante +Z.
static func desk(parent: Node3D, w := 1.6, d := 0.8, h := 0.78) -> Node3D:
	var n := Node3D.new()
	n.name = "Pult"
	parent.add_child(n)
	var wm := wood("pult", Color(0.62, 0.44, 0.28), 1.6)
	box(n, Vector3(w, 0.05, d), wm, Vector3(0, h - 0.025, 0), Vector3.ZERO, true)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(n, Vector3(0.06, h - 0.05, 0.06), wm, Vector3(sx * (w * 0.5 - 0.06), (h - 0.05) * 0.5, sz * (d * 0.5 - 0.06)))
	box(n, Vector3(0.42, h - 0.12, d - 0.1), wm, Vector3(w * 0.5 - 0.27, (h - 0.12) * 0.5 + 0.04, 0))
	var brass := mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8)
	for i in 3:
		box(n, Vector3(0.1, 0.015, 0.015), brass, Vector3(w * 0.5 - 0.27, 0.2 + i * 0.2, d * 0.5 - 0.04))
	# Schreibunterlage, Papiere, Tintenfass
	box(n, Vector3(0.6, 0.006, 0.42), mat("filz", Color(0.16, 0.30, 0.18), 0.95), Vector3(-0.15, h + 0.003, 0.05))
	cyl(n, 0.025, 0.03, 0.05, mat("tinte", Color(0.06, 0.06, 0.08), 0.2), Vector3(0.25, h + 0.025, -0.2))
	return n


static func chair(parent: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Stuhl"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var wm := wood("stuhl", Color(0.50, 0.34, 0.20), 2.0)
	box(n, Vector3(0.44, 0.04, 0.42), wm, Vector3(0, 0.46, 0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(n, Vector3(0.04, 0.46, 0.04), wm, Vector3(sx * 0.19, 0.23, sz * 0.18))
	box(n, Vector3(0.44, 0.4, 0.03), wm, Vector3(0, 0.7, 0.2))
	return n


## Wandtafel (Kreide/Plan/Wartung) mit Holzrahmen. face = Farbe der Fläche. Ursprung = Mitte, Vorderseite +Z.
static func board(parent: Node3D, w: float, h: float, face: Color, title := "", pos := Vector3.ZERO, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Tafel"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	n.set_meta("size", Vector2(w, h))
	var fr := wood("rahmen", Color(0.45, 0.30, 0.17), 3.0)
	box(n, Vector3(w, h, 0.03), mat("tafel_%s" % face.to_html(), face, 0.95), Vector3.ZERO)
	box(n, Vector3(w + 0.1, 0.05, 0.05), fr, Vector3(0, h * 0.5, 0.01))
	box(n, Vector3(w + 0.1, 0.05, 0.05), fr, Vector3(0, -h * 0.5, 0.01))
	box(n, Vector3(0.05, h, 0.05), fr, Vector3(-w * 0.5, 0, 0.01))
	box(n, Vector3(0.05, h, 0.05), fr, Vector3(w * 0.5, 0, 0.01))
	box(n, Vector3(w * 0.6, 0.03, 0.06), fr, Vector3(0, -h * 0.5 - 0.02, 0.04))   # Kreideleiste
	if title != "":
		label(n, title, Vector3(0, h * 0.5 - 0.1, 0.02), 0.0035, 40, Color(0.93, 0.92, 0.85))
	return n


## Kreidestriche (Spalten/Zeilen) auf einer Tafel – nur Optik, keine Zahlen (Sichtbarkeitsregel gilt am Pult).
static func chalk_grid(b: Node3D, w: float, h: float, cols: int, rows: int) -> void:
	var cm := mat("kreide", Color(0.85, 0.85, 0.80), 1.0)
	for c in range(1, cols):
		box(b, Vector3(0.008, h * 0.7, 0.002), cm, Vector3(-w * 0.5 + w * c / cols, -0.05, 0.017))
	for r in range(1, rows + 1):
		box(b, Vector3(w * 0.9, 0.006, 0.002), cm, Vector3(0, h * 0.3 - h * 0.7 * r / (rows + 1), 0.017))


## Regal 1,2 × 0,4 × 1,8 m mit Ordnern/Kisten. Ursprung = Boden Mitte, Vorderseite +Z.
static func shelf(parent: Node3D, pos: Vector3, yaw: float, seed_i := 0) -> Node3D:
	var n := Node3D.new()
	n.name = "Regal"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var wm := wood("regal", Color(0.55, 0.40, 0.25), 1.8)
	for sx in [-0.58, 0.58]:
		box(n, Vector3(0.04, 1.8, 0.4), wm, Vector3(sx, 0.9, 0))
	for i in 5:
		box(n, Vector3(1.16, 0.03, 0.4), wm, Vector3(0, 0.05 + i * 0.42, 0))
	var cols := [Color(0.35, 0.22, 0.14), Color(0.22, 0.28, 0.36), Color(0.55, 0.45, 0.28), Color(0.30, 0.32, 0.22)]
	for i in 4:
		var x := -0.5
		var k := 0
		while x < 0.48:
			var bw := 0.06 + 0.03 * float((seed_i * 7 + i * 3 + k) % 3)
			var hh := 0.28 + 0.04 * float((seed_i + i + k) % 2)
			box(n, Vector3(bw - 0.01, hh, 0.3), mat("ordner_%d" % ((seed_i + i + k) % 4), cols[(seed_i + i + k) % 4], 0.9),
				Vector3(x + bw * 0.5, 0.07 + i * 0.42 + hh * 0.5, 0.02))
			x += bw
			k += 1
	return n


## Emaille-Hängelampe (grün) mit Glühbirne und OmniLight (ohne Schatten). M4.9 (PO 25.12.: „nichts schwebt“): das Kabel
## reicht von der Lampe bis anchor_y (Unterkante Deckenbalken/Decke im selben Knoten-System) und endet an einer
## Deckenrosette; die Lampe trägt Meta mount = &"decke" und anchor_y (Tests prüfen, dass jede Lampe an etwas hängt).
static func lamp(parent: Node3D, pos: Vector3, energy := 1.4, rng := 6.5, anchor_y := NAN) -> OmniLight3D:
	var shade := mat("emaille", Color(0.10, 0.28, 0.18), 0.4)
	cyl(parent, 0.06, 0.28, 0.18, shade, pos)
	var top := pos.y + 0.09
	var ay := anchor_y if not is_nan(anchor_y) else top + 1.2
	var len := maxf(ay - top, 0.02)
	cyl(parent, 0.004, 0.004, len, mat("kabel", Color(0.05, 0.05, 0.05)), Vector3(pos.x, top + len * 0.5, pos.z))
	cyl(parent, 0.05, 0.05, 0.03, mat("rosette", Color(0.80, 0.78, 0.72), 0.5), Vector3(pos.x, ay - 0.015, pos.z))
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 16   # Grafik „High-Poly + LOD“: vorher 64 × 32 (4.096 Dreiecke je Birne)
	sm.rings = 8
	bulb.mesh = sm
	bulb.material_override = mat("birne", Color(1, 0.95, 0.8), 0.3, 0.0, Color(1.0, 0.85, 0.55))
	bulb.position = pos + Vector3(0, -0.08, 0)
	parent.add_child(bulb)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.80, 0.56)
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.position = pos + Vector3(0, -0.15, 0)
	l.set_meta("mount", &"decke")
	l.set_meta("anchor_y", ay)
	l.set_meta("cable_top", top + len)
	parent.add_child(l)
	return l


## M4.9: Schreibtischlampe (Messingfuß, grüner Schirm) auf einer Pultplatte; pos = Fuß auf der Platte. SpotLight nach
## unten auf das Pult (warm, ohne Schatten). Meta mount = &"pult", base_y = Höhe des Fußes.
static func desk_lamp(parent: Node3D, pos: Vector3, yaw := 0.0, energy := 2.2) -> SpotLight3D:
	var n := Node3D.new()
	n.name = "Tischlampe"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var brass := mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8)
	cyl(n, 0.07, 0.08, 0.025, brass, Vector3(0, 0.0125, 0))
	cyl(n, 0.008, 0.008, 0.36, brass, Vector3(0, 0.2, 0.0))
	box(n, Vector3(0.012, 0.012, 0.2), brass, Vector3(0, 0.38, 0.1))
	var shade := cyl(n, 0.035, 0.09, 0.08, mat("emaille", Color(0.10, 0.28, 0.18), 0.4), Vector3(0, 0.36, 0.2))
	shade.rotation.x = -0.35
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.05
	sm.radial_segments = 16
	sm.rings = 8
	bulb.mesh = sm
	bulb.material_override = mat("birne", Color(1, 0.95, 0.8), 0.3, 0.0, Color(1.0, 0.85, 0.55))
	bulb.position = Vector3(0, 0.33, 0.21)
	n.add_child(bulb)
	var l := SpotLight3D.new()
	l.light_color = Color(1.0, 0.78, 0.52)
	l.light_energy = energy
	l.spot_range = 2.6
	l.spot_angle = 58.0
	l.spot_attenuation = 1.2
	l.shadow_enabled = false
	l.position = Vector3(0, 0.32, 0.22)
	l.rotation.x = -PI * 0.5 + 0.25
	l.set_meta("mount", &"pult")
	l.set_meta("base_y", pos.y)
	n.add_child(l)
	return l


## M4.9: Bilderlampe über einer Wandtafel (Messingarm an der Wand). Meta mount = &"wand".
static func wall_lamp(parent: Node3D, pos: Vector3, yaw := 0.0, energy := 1.4) -> SpotLight3D:
	var n := Node3D.new()
	n.name = "Tafellampe"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var brass := mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8)
	box(n, Vector3(0.12, 0.12, 0.02), brass, Vector3(0, 0, 0.01))
	box(n, Vector3(0.015, 0.015, 0.32), brass, Vector3(0, 0.02, 0.17))
	var shade := cyl(n, 0.03, 0.07, 0.1, mat("emaille", Color(0.10, 0.28, 0.18), 0.4), Vector3(0, 0.0, 0.33))
	shade.rotation.x = 0.9
	var l := SpotLight3D.new()
	l.light_color = Color(1.0, 0.80, 0.56)
	l.light_energy = energy
	l.spot_range = 3.2
	l.spot_angle = 50.0
	l.shadow_enabled = false
	l.position = Vector3(0, -0.02, 0.33)
	l.rotation.x = -PI * 0.5 - 0.55
	l.set_meta("mount", &"wand")
	n.add_child(l)
	return l


## M4.9: Staub im Lichtkegel – heller, fast durchsichtiger Kegel (additiv, unbeleuchtet) und ein paar schwebende
## Staubkörnchen. top = Spitze (Lampe), Kegel nach unten.
static func dust_cone(parent: Node3D, top: Vector3, h := 1.6, r := 0.9, alpha := 0.045) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_color = Color(1.0, 0.86, 0.62, alpha)
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.6
	var mi := MeshInstance3D.new()
	mi.name = "Lichtkegel"
	var c := CylinderMesh.new()
	c.top_radius = 0.06
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 20
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	mi.mesh = c
	mi.material_override = m
	mi.position = top - Vector3(0, h * 0.5, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("keep", true)
	parent.add_child(mi)
	var p := CPUParticles3D.new()
	p.name = "Staub"
	p.amount = 24
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(r * 0.5, h * 0.4, r * 0.5)
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.gravity = Vector3(0, -0.004, 0)
	p.initial_velocity_min = 0.005
	p.initial_velocity_max = 0.03
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var pm := QuadMesh.new()
	pm.size = Vector2(0.006, 0.006)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.albedo_color = Color(1.0, 0.9, 0.7, 0.7)
	pm.material = dm
	p.mesh = pm
	p.position = top - Vector3(0, h * 0.55, 0)
	p.visibility_range_end = 25.0
	parent.add_child(p)
	return mi


## M4.9: Wandhalter einer Tafel (zwei dunkle Leisten zwischen Tafel und Wand) – Tafel hängt sichtbar an der Wand.
static func board_cleats(b: Node3D, w: float, h: float, gap: float) -> void:
	var m := wood("leiste", Color(0.30, 0.20, 0.12), 2.0)
	for sy in [-0.3, 0.3]:
		box(b, Vector3(w * 0.8, 0.06, gap), m, Vector3(0, h * sy, -0.015 - gap * 0.5))


## M4.9: Aktenschrank (Blech, 4 Schubladen) – Ursprung Boden Mitte, Vorderseite +Z.
static func cabinet(parent: Node3D, pos: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Aktenschrank"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var gm := mat("blech_oliv", Color(0.30, 0.33, 0.27), 0.55, 0.45)
	box(n, Vector3(0.48, 1.32, 0.6), gm, Vector3(0, 0.66, 0), Vector3.ZERO, true)
	var brass := mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8)
	for i in 4:
		var y := 0.18 + i * 0.32
		box(n, Vector3(0.44, 0.005, 0.005), mat("fuge", Color(0.1, 0.1, 0.1)), Vector3(0, y + 0.15, 0.301))
		box(n, Vector3(0.12, 0.02, 0.02), brass, Vector3(0, y + 0.02, 0.31))
		box(n, Vector3(0.08, 0.035, 0.004), mat("papier", Color(0.94, 0.91, 0.83), 0.9), Vector3(0, y + 0.08, 0.302))
	box(n, Vector3(0.22, 0.08, 0.3), mat("ordner_1", Color(0.22, 0.28, 0.36), 0.9), Vector3(-0.05, 1.36, 0.0), Vector3(0, 0.2, 0))
	return n


## M4.9: Schreibmaschine (schwarz, Walze, Tasten) – Ursprung auf der Pultplatte.
static func typewriter(parent: Node3D, pos: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Schreibmaschine"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var bk := mat("bakelit", Color(0.05, 0.05, 0.05), 0.3)
	box(n, Vector3(0.34, 0.07, 0.28), bk, Vector3(0, 0.035, 0))
	box(n, Vector3(0.30, 0.06, 0.12), bk, Vector3(0, 0.09, -0.08), Vector3(0.35, 0, 0))
	cyl(n, 0.025, 0.025, 0.42, mat("walze", Color(0.12, 0.12, 0.12), 0.4), Vector3(0, 0.14, -0.1), Vector3(0, 0, PI * 0.5))
	box(n, Vector3(0.21, 0.16, 0.003), mat("papier", Color(0.94, 0.91, 0.83), 0.9), Vector3(0, 0.22, -0.11), Vector3(-0.2, 0, 0))
	var key := mat("taste", Color(0.85, 0.83, 0.78), 0.5)
	for r in 3:
		box(n, Vector3(0.26 - r * 0.02, 0.012, 0.03), key, Vector3(0, 0.075 + r * 0.012, 0.08 - r * 0.04))
	return n


## M4.9: Kaffeetasse (Porzellan) – Ursprung auf der Platte. M4.13 Büro 3D: Untertasse, gewölbter Körper mit
## Goldrand, runder Henkel (Torus) statt Platzhalter-Quader.
static func mug(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "Tasse"
	parent.add_child(n)
	n.position = pos
	var por := mat("porzellan", Color(0.92, 0.90, 0.85), 0.22)
	cyl(n, 0.068, 0.055, 0.008, por, Vector3(0, 0.004, 0))
	cyl(n, 0.034, 0.025, 0.018, por, Vector3(0, 0.017, 0))
	cyl(n, 0.041, 0.034, 0.05, por, Vector3(0, 0.051, 0))
	cyl(n, 0.0415, 0.0412, 0.004, mat("goldrand", Color(0.78, 0.62, 0.28), 0.3, 0.8), Vector3(0, 0.077, 0))
	cyl(n, 0.037, 0.037, 0.002, mat("kaffee", Color(0.16, 0.09, 0.04), 0.12), Vector3(0, 0.072, 0))
	var h := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.011
	tm.outer_radius = 0.017
	tm.rings = 16
	tm.ring_segments = 8
	h.mesh = tm
	h.material_override = por
	h.position = Vector3(0.046, 0.05, 0)
	h.rotation = Vector3(PI * 0.5, 0, 0)
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(h)
	return n


## M4.9: Teppich (dunkelrot mit Rand) – Ursprung Boden Mitte.
static func rug(parent: Node3D, pos: Vector3, size: Vector2) -> Node3D:
	var n := Node3D.new()
	n.name = "Teppich"
	parent.add_child(n)
	n.position = pos
	box(n, Vector3(size.x, 0.012, size.y), mat("teppich", Color(0.36, 0.12, 0.09), 1.0), Vector3(0, 0.006, 0))
	var edge := mat("teppich_rand", Color(0.62, 0.48, 0.25), 1.0)
	for sz in [-1.0, 1.0]:
		box(n, Vector3(size.x - 0.2, 0.014, 0.08), edge, Vector3(0, 0.007, sz * (size.y * 0.5 - 0.16)))
	for sx in [-1.0, 1.0]:
		box(n, Vector3(0.08, 0.014, size.y - 0.2), edge, Vector3(sx * (size.x * 0.5 - 0.16), 0.007, 0))
	box(n, Vector3(size.x * 0.4, 0.013, size.y * 0.35), mat("teppich_mitte", Color(0.22, 0.10, 0.08), 1.0), Vector3(0, 0.0065, 0))
	return n


## M4.9: Kabel am Boden (Feldtelefon → Wand): Punkte auf dem Boden (y wird 0,01), dünne schwarze Stücke.
static func floor_cable(parent: Node3D, pts: PackedVector3Array) -> void:
	var cm := mat("kabel", Color(0.05, 0.05, 0.05))
	for i in pts.size() - 1:
		var a := Vector3(pts[i].x, 0.01, pts[i].z)
		var b := Vector3(pts[i + 1].x, 0.01, pts[i + 1].z)
		var d := b - a
		if d.length() < 0.01:
			continue
		var mi := box(parent, Vector3(0.012, 0.012, d.length()), cm, (a + b) * 0.5)
		mi.rotation.y = atan2(d.x, d.z)


## M4.9: Kanonenofen mit Rohr bis zur Decke (warmer Schein) – Ursprung Boden Mitte.
static func stove(parent: Node3D, pos: Vector3, ceiling_y: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Ofen"
	parent.add_child(n)
	n.position = pos
	var iron := mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6)
	cyl(n, 0.24, 0.26, 0.85, iron, Vector3(0, 0.5, 0))
	box(n, Vector3(0.5, 0.06, 0.5), iron, Vector3(0, 0.05, 0))
	box(n, Vector3(0.16, 0.1, 0.01), mat("glut", Color(0.9, 0.35, 0.1), 0.5, 0.0, Color(1.0, 0.35, 0.08)), Vector3(0, 0.35, 0.255))
	cyl(n, 0.07, 0.07, ceiling_y - 0.92, iron, Vector3(0, 0.92 + (ceiling_y - 0.92) * 0.5, 0))
	return n


## M4.9: Garderobe (Ständer mit Mänteln und Mützen) – Ursprung Boden.
static func coat_rack(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "Garderobe"
	parent.add_child(n)
	n.position = pos
	var wm := wood("stuhl", Color(0.50, 0.34, 0.20), 2.0)
	cyl(n, 0.025, 0.03, 1.8, wm, Vector3(0, 0.9, 0))
	cyl(n, 0.22, 0.25, 0.04, wm, Vector3(0, 0.02, 0))
	var coat := mat("mantel", Color(0.30, 0.31, 0.26), 0.95)
	box(n, Vector3(0.38, 0.85, 0.16), coat, Vector3(0.12, 1.25, 0.05), Vector3(0, 0.4, 0.05))
	cyl(n, 0.11, 0.12, 0.08, mat("muetze", Color(0.22, 0.24, 0.20), 0.9), Vector3(-0.1, 1.8, 0))
	return n


## M4.9: Kartenstapel/Akten auf dem Pult (ein paar Blätter, leicht verdreht).
static func papers(parent: Node3D, pos: Vector3, n := 4) -> void:
	for i in n:
		box(parent, Vector3(0.21, 0.003, 0.297), mat("papier_%d" % (i % 2), [Color(0.94, 0.91, 0.83), Color(0.88, 0.86, 0.74)][i % 2], 0.9),
			pos + Vector3(0.004 * i, 0.002 + i * 0.003, -0.003 * i), Vector3(0, 0.15 * (i % 3) - 0.12, 0))


## Eingangskorb (Drahtkorb) mit bis zu 6 Laufzetteln; Ursprung auf der Pultplatte.
static func inbox(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "Eingangskorb"
	parent.add_child(n)
	n.position = pos
	var wire := mat("draht", Color(0.30, 0.30, 0.28), 0.5, 0.7)
	box(n, Vector3(0.34, 0.01, 0.26), wire, Vector3(0, 0.005, 0))
	for sx in [-0.17, 0.17]:
		box(n, Vector3(0.01, 0.08, 0.26), wire, Vector3(sx, 0.04, 0))
	for sz in [-0.13, 0.13]:
		box(n, Vector3(0.34, 0.08, 0.01), wire, Vector3(0, 0.04, sz))
	var slips := Node3D.new()
	slips.name = "Zettel"
	n.add_child(slips)
	for i in 6:
		var z := box(slips, Vector3(0.21, 0.004, 0.15), mat("laufzettel", Color(0.98, 0.86, 0.80), 0.9),
			Vector3(0.01 * (i % 2), 0.014 + i * 0.008, -0.01 * (i % 3)), Vector3(0, 0.1 * (i % 3) - 0.1, 0))
		z.visible = false
		z.set_meta("keep", true)        # wechselt die Sichtbarkeit – nicht zusammenfassen
	label(n, "EINGANG", Vector3(0, 0.05, 0.135), 0.0014, 36, Color(0.9, 0.9, 0.85))
	return n


## Sichtbare Zettel im Korb = offene Laufzettel.
static func set_inbox_count(basket: Node3D, count: int) -> void:
	var z := basket.get_node_or_null("Zettel") if basket != null else null
	if z == null:
		return
	for i in z.get_child_count():
		(z.get_child(i) as Node3D).visible = i < count


## M4.8: Alarmglocke an der Wand (Messingschale an einem Winkel, Klöppel). Schale schwingt (Knoten „Schale“, keep).
static func alarm_bell(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "Alarmglocke"
	parent.add_child(n)
	n.position = pos
	var iron := mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6)
	box(n, Vector3(0.04, 0.22, 0.03), iron, Vector3(0, 0.05, -0.02))
	box(n, Vector3(0.03, 0.03, 0.16), iron, Vector3(0, 0.15, 0.05))
	var bowl := Node3D.new()
	bowl.name = "Schale"
	n.add_child(bowl)
	bowl.position = Vector3(0, 0.12, 0.12)
	var m := cyl(bowl, 0.035, 0.1, 0.11, mat("messing", Color(0.78, 0.60, 0.26), 0.35, 0.9), Vector3(0, -0.06, 0))
	m.set_meta("keep", true)
	var k := cyl(bowl, 0.015, 0.015, 0.03, iron, Vector3(0, -0.13, 0))
	k.set_meta("keep", true)
	return n


## M4.13 Büro 3D: Feldtelefon der späten 1930er – Holzkasten mit Lederriemen und Messingbeschlägen, Kurbel seitlich,
## Bakelit-Hörer auf der Gabel (Hör- und Sprechmuschel), Wählscheibe vorn. Ursprung auf der Platte.
static func phone(parent: Node3D, pos: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Feldtelefon"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var case_w := wood("telefonkasten", Color(0.48, 0.32, 0.18), 6.0)
	var brass := mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8)
	var bak := mat("bakelit", Color(0.05, 0.05, 0.05), 0.25)
	var leather := mat("leder", Color(0.30, 0.20, 0.12), 0.7)
	box(n, Vector3(0.22, 0.10, 0.16), case_w, Vector3(0, 0.05, 0), Vector3.ZERO, true)
	box(n, Vector3(0.226, 0.012, 0.166), case_w, Vector3(0, 0.106, 0))           # Deckelkante
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(n, Vector3(0.016, 0.016, 0.016), brass, Vector3(sx * 0.106, 0.008, sz * 0.076))
	box(n, Vector3(0.03, 0.115, 0.172), leather, Vector3(-0.05, 0.056, 0))        # Riemen
	# Wählscheibe vorn
	cyl(n, 0.034, 0.034, 0.008, bak, Vector3(0.04, 0.055, 0.082), Vector3(PI * 0.5, 0, 0))
	cyl(n, 0.026, 0.026, 0.004, mat("zifferblatt", Color(0.90, 0.86, 0.76), 0.5), Vector3(0.04, 0.055, 0.087), Vector3(PI * 0.5, 0, 0))
	# Kurbel rechts
	cyl(n, 0.006, 0.006, 0.03, brass, Vector3(0.125, 0.06, 0), Vector3(0, 0, PI * 0.5))
	box(n, Vector3(0.008, 0.05, 0.008), brass, Vector3(0.14, 0.04, 0))
	cyl(n, 0.007, 0.007, 0.025, bak, Vector3(0.152, 0.018, 0), Vector3(0, 0, PI * 0.5))
	# Gabel und Hörer
	for sz in [-0.05, 0.05]:
		box(n, Vector3(0.012, 0.03, 0.012), bak, Vector3(0.0, 0.127, sz))
	cyl(n, 0.011, 0.011, 0.17, bak, Vector3(0.0, 0.148, 0), Vector3(PI * 0.5, 0, 0))
	cyl(n, 0.026, 0.018, 0.026, bak, Vector3(0.0, 0.14, -0.085), Vector3(PI * 0.5, 0, 0))
	cyl(n, 0.018, 0.026, 0.026, bak, Vector3(0.0, 0.14, 0.085), Vector3(PI * 0.5, 0, 0))
	return n


## Funk-Empfänger (Horchdienst) mit Skala und Kopfhörer.
static func receiver(parent: Node3D, pos: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Empfaenger"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	box(n, Vector3(0.5, 0.28, 0.3), mat("funkgrau", Color(0.24, 0.26, 0.24), 0.6, 0.3), Vector3(0, 0.14, 0))
	box(n, Vector3(0.22, 0.08, 0.005), mat("skala", Color(0.95, 0.85, 0.55), 0.4, 0.0, Color(0.5, 0.38, 0.12)), Vector3(-0.08, 0.19, 0.152))
	for i in 3:
		cyl(n, 0.025, 0.025, 0.03, mat("bakelit", Color(0.05, 0.05, 0.05), 0.3), Vector3(-0.15 + i * 0.12, 0.07, 0.16), Vector3(PI * 0.5, 0, 0))
	cyl(n, 0.05, 0.05, 0.03, mat("bakelit", Color(0.05, 0.05, 0.05), 0.3), Vector3(0.32, 0.02, 0.05))
	cyl(n, 0.05, 0.05, 0.03, mat("bakelit", Color(0.05, 0.05, 0.05), 0.3), Vector3(0.42, 0.02, 0.05))
	return n


## Leuchttisch (Luftbilder): Pult mit milchig leuchtender Glasplatte und Fotos darauf.
static func light_table(parent: Node3D) -> Node3D:
	var n := desk(parent, 1.6, 0.8, 0.82)
	box(n, Vector3(0.9, 0.01, 0.6), mat("leuchtglas", Color(0.95, 0.96, 0.92), 0.2, 0.0, Color(0.75, 0.78, 0.72)), Vector3(-0.25, 0.83, 0.0))
	for i in 3:
		box(n, Vector3(0.18, 0.003, 0.18), mat("foto", Color(0.32, 0.32, 0.30), 0.6), Vector3(-0.5 + i * 0.25, 0.837, -0.05 + 0.08 * (i % 2)), Vector3(0, 0.2 * i - 0.2, 0))
	return n


## Zeichenbrett (schräg) auf Böcken.
static func drafting_board(parent: Node3D, pos: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Zeichenbrett"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var wm := wood("bock", Color(0.58, 0.42, 0.26), 2.0)
	for sx in [-0.45, 0.45]:
		box(n, Vector3(0.05, 0.95, 0.5), wm, Vector3(sx, 0.475, 0))
	box(n, Vector3(1.1, 0.03, 0.75), mat("zeichenpapier", Color(0.90, 0.92, 0.95), 0.9), Vector3(0, 1.02, 0), Vector3(deg_to_rad(-25.0), 0, 0))
	box(n, Vector3(0.5, 0.005, 0.35), mat("blaupause", Color(0.18, 0.30, 0.58), 0.9), Vector3(-0.1, 1.04, 0.02), Vector3(deg_to_rad(-25.0), 0, 0))
	return n


## Bank (Bereitschaftsraum).
static func bench(parent: Node3D, pos: Vector3, yaw := 0.0, w := 2.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Bank"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var wm := wood("bank", Color(0.52, 0.37, 0.22), 1.8)
	box(n, Vector3(w, 0.05, 0.35), wm, Vector3(0, 0.45, 0))
	for sx in [-w * 0.5 + 0.1, w * 0.5 - 0.1]:
		box(n, Vector3(0.05, 0.45, 0.3), wm, Vector3(sx, 0.225, 0))
	# M4.7 (Feedback M4.6 L8 „bank“): die Figur stand mitten in der Bank – Kollision (WORLD) wie die Pulte
	var body := StaticBody3D.new()
	body.name = "Kollision"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, 0.5, 0.38)
	cs.shape = bs
	cs.position = Vector3(0, 0.25, 0)
	body.add_child(cs)
	n.add_child(body)
	return n


## Leistung: alle festen Requisiten unter root zu einem Mesh je Material (und Schattenart) zusammenfassen – aus einigen
## hundert Kästen werden ≈ 30 Draw-Calls. Ausgenommen: Knoten mit Meta „keep“ (Laufzettel im Korb, Namensschilder) und
## alles unter einem PlanningTable (Lagetisch mit eigener Darstellung). Danach sind die zusammengefassten Meshes nur bis
## VIS_RANGE m sichtbar (von außen sieht man ohnehin nicht in die Halle). Rückgabe: Anzahl entfernter MeshInstances.
const VIS_RANGE := 260.0


static func merge_static(root: Node3D) -> int:
	var groups := {}
	var removed := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("keep") or not (mi.mesh is PrimitiveMesh or mi.has_meta(&"merge")) or mi.material_override == null \
				or not mi.visible:
			continue
		var skip := false
		var xf := Transform3D()
		var n: Node = mi
		while n != root and n != null:
			if n is PlanningTable:
				skip = true
				break
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		if skip or n == null:
			continue
		var key := "%d_%d" % [mi.material_override.get_instance_id(), mi.cast_shadow]
		if not groups.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = {st = st, mat = mi.material_override, shadow = mi.cast_shadow}
		var arr := (mi.mesh as PrimitiveMesh).get_mesh_arrays() if mi.mesh is PrimitiveMesh else mi.mesh.surface_get_arrays(0)
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		(groups[key].st as SurfaceTool).append_from(am, 0, xf)
		mi.get_parent().remove_child(mi)
		mi.queue_free()
		removed += 1
	var keys := groups.keys()
	keys.sort()
	for k in keys:
		var g: Dictionary = groups[k]
		var out := MeshInstance3D.new()
		out.name = "Zusammengefasst"
		out.mesh = MeshShapes.with_lods((g.st as SurfaceTool).commit_to_arrays())   # Grafik „High-Poly + LOD“: LODs
		out.material_override = g.mat
		out.cast_shadow = g.shadow
		out.visibility_range_end = VIS_RANGE
		root.add_child(out)
	return removed
