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
	c.radial_segments = 16
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	box(n, Vector3(0.21, 0.004, 0.297), mat("papier", Color(0.94, 0.91, 0.83), 0.9), Vector3(-0.2, h + 0.009, 0.08), Vector3(0, 0.12, 0))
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


## Emaille-Hängelampe (grün) mit Glühbirne und OmniLight (ohne Schatten).
static func lamp(parent: Node3D, pos: Vector3, energy := 1.4, rng := 6.5) -> OmniLight3D:
	var shade := mat("emaille", Color(0.10, 0.28, 0.18), 0.4)
	cyl(parent, 0.06, 0.28, 0.18, shade, pos)
	cyl(parent, 0.004, 0.004, 1.2, mat("kabel", Color(0.05, 0.05, 0.05)), pos + Vector3(0, 0.69, 0))
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	bulb.mesh = sm
	bulb.material_override = mat("birne", Color(1, 0.95, 0.8), 0.3, 0.0, Color(1.0, 0.85, 0.55))
	bulb.position = pos + Vector3(0, -0.08, 0)
	parent.add_child(bulb)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.86, 0.66)
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	l.position = pos + Vector3(0, -0.15, 0)
	parent.add_child(l)
	return l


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


static func phone(parent: Node3D, pos: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Feldtelefon"
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var leather := mat("leder", Color(0.30, 0.20, 0.12), 0.7)
	box(n, Vector3(0.26, 0.14, 0.18), leather, Vector3(0, 0.07, 0))
	box(n, Vector3(0.24, 0.035, 0.05), mat("bakelit", Color(0.05, 0.05, 0.05), 0.3), Vector3(0, 0.16, 0))
	cyl(n, 0.012, 0.012, 0.08, mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8), Vector3(0.15, 0.08, 0), Vector3(0, 0, PI * 0.5))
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
		if mi.has_meta("keep") or not (mi.mesh is PrimitiveMesh) or mi.material_override == null or not mi.visible:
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
		var arr := (mi.mesh as PrimitiveMesh).get_mesh_arrays()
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
		out.mesh = (g.st as SurfaceTool).commit()
		out.material_override = g.mat
		out.cast_shadow = g.shadow
		out.visibility_range_end = VIS_RANGE
		root.add_child(out)
	return removed
