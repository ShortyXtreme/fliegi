class_name OfficeAnnex
extends RefCounted
## M4.9 (PO-Entscheidung 25.12.2026): Büro-Anbau hinten an der ersten Halle – der Gefechtsstand bekommt einen eigenen
## Raum statt einer Ecke in der Flugzeughalle. Aufbau (Hallen-lokal wie Workplaces.*, Ursprung Anbau-Boden):
##  * Durchgang in der Hallen-Rückwand (Workplaces.DOOR_HALF/DOOR_H): Die Rückwand des Modells (back_wall) wird durch
##    eine gleich geformte Bretterwand mit Türöffnung ersetzt, die Kollision der Halle bekommt dort eine Lücke.
##  * Bretterwände außen, innen Holz-Lamberie bis Brüstungshöhe und gekalkter Putz darüber, Fenster mit Sprossen,
##    niedrige Bretterdecke (Workplaces.CEILING_Y) auf Querbalken, Teerpappendach mit Ofenrohr.
##  * Licht nur von Lampen, die an etwas hängen oder stehen (Kabel bis zum Balken, Tischlampen auf den Pulten), warmes
##    Raumlicht (ReflectionProbe „innen“: dunkle Ecken, aber lesbar), Staub im Lichtkegel über dem Lagetisch.
##  * Möbel als geordnete Ecken: Regale an der Hallenwand, Aktenschränke neben den Pulten, Teppich unter dem Lagetisch,
##    Kabel am Boden, Ofen, Garderobe. Die Pulte selbst baut Workplace.

const WALL_MAT_OUT := Color(0.42, 0.33, 0.24)
const PLASTER := Color(0.80, 0.77, 0.68)
const PANEL := Color(0.40, 0.27, 0.16)
## Lambrie (Holz) bis zur Fensterbrüstung.
const PANEL_H := 1.0
## Außenhöhe der Wände bis Dachunterkante.
const WALL_H := Workplaces.CEILING_Y + 0.42


## Anbau unter post (Gefechtsstand, Hallen-lokal) aufbauen; solid(Mitte, Größe) legt je Wand/Möbel eine Kollisionsbox an.
static func build(post: Node3D, solid: Callable) -> void:
	var z0 := Workplaces.AREA_Z.x
	var z1 := Workplaces.AREA_Z.y
	var ax := Workplaces.AREA_X
	var t := Workplaces.WALL_T
	var cy := Workplaces.CEILING_Y
	var out_m := HallProps.wood("anbau_aussen", WALL_MAT_OUT, 1.4)
	var pl := HallProps.mat("kalkputz", PLASTER, 0.95)
	var pn := HallProps.wood("lambrie", PANEL, 1.8)
	# Sockel (Beton) und Dielenboden
	HallProps.box(post, Vector3(ax * 2.0 + t * 2.0 + 0.1, 0.8, z1 - z0 + t + 0.05), HallProps.mat("sockel", Color(0.46, 0.45, 0.42), 0.95),
		Vector3(0, -0.4, (z0 + z1 + t) * 0.5))
	HallProps.box(post, Vector3(ax * 2.0, 0.04, z1 - z0), HallProps.wood("dielen", Color(0.50, 0.36, 0.23), 0.8), Vector3(0, 0.02, (z0 + z1) * 0.5))
	# Seitenwände (x = ±(ax + t/2)) und Rückwand (z = z1 + t/2) mit Fenstern
	for side in [&"links", &"rechts"]:
		var sx := -1.0 if side == &"links" else 1.0
		var opens := []
		for w in Workplaces.WINDOWS:
			if w[0] == side:
				opens.append([float(w[1]), float(w[2])])
		_wall(post, solid, Vector3(sx * (ax + t * 0.5), 0, 0), true, z0, z1 + t, opens, out_m, pl, pn, -sx)
	var back_opens := []
	for w in Workplaces.WINDOWS:
		if w[0] == &"hinten":
			back_opens.append([float(w[1]), float(w[2])])
	_wall(post, solid, Vector3(0, 0, z1 + t * 0.5), false, -ax, ax, back_opens, out_m, pl, pn, -1.0)
	# Innenseite der Hallen-Rückwand (Anbau-Seite): Lamberie und Putz, Tür ausgespart
	var dh := Workplaces.DOOR_HALF
	for s2 in [-1.0, 1.0]:
		var w2 := ax - dh
		var cx: float = s2 * (dh + w2 * 0.5)
		HallProps.box(post, Vector3(w2, PANEL_H, 0.03), pn, Vector3(cx, PANEL_H * 0.5, z0 + 0.015))
		HallProps.box(post, Vector3(w2, cy - PANEL_H, 0.03), pl, Vector3(cx, PANEL_H + (cy - PANEL_H) * 0.5, z0 + 0.015))
	HallProps.box(post, Vector3(dh * 2.0, cy - Workplaces.DOOR_H, 0.03), pl, Vector3(0, Workplaces.DOOR_H + (cy - Workplaces.DOOR_H) * 0.5, z0 + 0.015))
	# Decke, Balken, Dach
	HallProps.box(post, Vector3(ax * 2.0, 0.04, z1 - z0), HallProps.wood("decke", Color(0.56, 0.45, 0.32), 1.0), Vector3(0, cy + 0.02, (z0 + z1) * 0.5))
	var beam := HallProps.wood("balken", Color(0.34, 0.23, 0.14), 2.0)
	for bz in Workplaces.BEAM_Z:
		HallProps.box(post, Vector3(ax * 2.0, cy - Workplaces.BEAM_Y, 0.16), beam, Vector3(0, (cy + Workplaces.BEAM_Y) * 0.5, bz), Vector3.ZERO, true)
	var roof := HallProps.mat("teerpappe", Color(0.16, 0.16, 0.15), 0.9)
	HallProps.box(post, Vector3(ax * 2.0 + t * 2.0 + 0.6, 0.12, z1 - z0 + t + 0.5), roof, Vector3(0, WALL_H + 0.06, (z0 + z1 + t) * 0.5 + 0.2),
		Vector3(deg_to_rad(-2.0), 0, 0), true)
	# Tür: Zarge auf beiden Seiten, offenes Türblatt an der Wand, Schild über dem Durchgang (Hallenseite)
	_door(post)
	# Teppich unter dem Lagetisch
	HallProps.rug(post, Vector3(Workplaces.TABLE_POS.x, 0.04, Workplaces.TABLE_POS.z), Vector2(4.6, 3.6))
	# Regale an der Hallenwand (Anbau-Seite), Aktenschränke neben den Pulten
	var i := 0
	for x in [-4.1, -5.4, -6.7, 4.7, 6.0, 7.3]:
		HallProps.shelf(post, Vector3(x, 0.04, z0 + 0.25), 0.0, i)
		solid.call(Vector3(x, 0.9, z0 + 0.25), Vector3(1.2, 1.8, 0.42))
		i += 1
	for c in [[-8.5, 13.2, PI * 0.5], [8.5, 13.2, -PI * 0.5], [-8.5, 18.55, PI * 0.5], [8.5, 15.4, -PI * 0.5]]:
		HallProps.cabinet(post, Vector3(c[0], 0.04, c[1]), c[2])
		solid.call(Vector3(c[0], 0.7, c[1]), Vector3(0.62, 1.4, 0.5))
	HallProps.stove(post, Vector3(-6.0, 0.04, 18.5), cy)
	solid.call(Vector3(-6.0, 0.5, 18.5), Vector3(0.6, 1.0, 0.6))
	HallProps.coat_rack(post, Vector3(-2.45, 0.04, z0 + 0.45))
	# Kabel am Boden: Feldtelefone der Pulte an der Wand entlang zum Durchgang (Vermittlung in der Halle)
	HallProps.floor_cable(post, PackedVector3Array([Vector3(-8.0, 0, 12.1), Vector3(-8.8, 0, 12.3), Vector3(-8.8, 0, 9.1), Vector3(-1.25, 0, 9.1)]))
	HallProps.floor_cable(post, PackedVector3Array([Vector3(8.0, 0, 12.1), Vector3(8.8, 0, 12.3), Vector3(8.8, 0, 9.1), Vector3(1.25, 0, 9.1)]))
	HallProps.floor_cable(post, PackedVector3Array([Vector3(-8.0, 0, 16.4), Vector3(-8.8, 0, 16.2), Vector3(-8.8, 0, 12.3)]))
	HallProps.floor_cable(post, PackedVector3Array([Vector3(8.0, 0, 16.4), Vector3(8.8, 0, 16.2), Vector3(8.8, 0, 12.3)]))
	# Licht: zwei Hängelampen am Balken über dem Lagetisch, mit Staub im Lichtkegel
	var tz: float = Workplaces.BEAM_Z[2]
	for lx in [-0.8, 0.8]:
		HallProps.lamp(post, Vector3(lx, 2.15, tz), 1.5, 6.5, Workplaces.BEAM_Y)
		HallProps.dust_cone(post, Vector3(lx, 2.05, tz), 1.05, 0.75)
	_ambient(post)


## Wand mit Fenstern. along_z: Wand läuft längs z (Seitenwand), sonst längs x (Rückwand). a..b = Bereich längs der Wand,
## opens = [[Mitte, Breite]], inner = Richtung zum Raum (±1 auf der Querachse).
static func _wall(post: Node3D, solid: Callable, at: Vector3, along_z: bool, a: float, b: float, opens: Array,
		out_m: Material, pl: Material, pn: Material, inner: float) -> void:
	var t := Workplaces.WALL_T
	var cy := Workplaces.CEILING_Y
	var wy := Workplaces.WINDOW_Y
	var cuts := []                      # [von, bis] längs der Wand
	for o in opens:
		cuts.append([float(o[0]) - float(o[1]) * 0.5, float(o[0]) + float(o[1]) * 0.5])
	cuts.sort_custom(func(p, q): return p[0] < q[0])
	var pieces := []                    # [von, bis, y0, y1]
	var cur := a
	for c in cuts:
		pieces.append([cur, c[0], 0.0, WALL_H])
		pieces.append([c[0], c[1], 0.0, wy.x])
		pieces.append([c[0], c[1], wy.y, WALL_H])
		cur = c[1]
	pieces.append([cur, b, 0.0, WALL_H])
	for p in pieces:
		var l: float = p[1] - p[0]
		if l <= 0.01:
			continue
		var mid: float = (p[0] + p[1]) * 0.5
		var y0: float = p[2]
		var y1: float = p[3]
		_wall_box(post, at, along_z, mid, l, y0, y1, t * 0.7, -inner * t * 0.15, out_m, true)
		# Innenhaut: Lamberie bis PANEL_H, darüber Putz bis zur Decke
		var lo := maxf(y0, 0.0)
		if lo < PANEL_H and y1 > lo:
			_wall_box(post, at, along_z, mid, l, lo, minf(y1, PANEL_H), t * 0.3, inner * t * 0.35, pn, false)
		var hi0 := maxf(y0, PANEL_H)
		var hi1 := minf(y1, cy)
		if hi1 > hi0:
			_wall_box(post, at, along_z, mid, l, hi0, hi1, t * 0.3, inner * t * 0.35, pl, false)
		var c := Vector3(at.x, (y0 + y1) * 0.5, mid) if along_z else Vector3(mid, (y0 + y1) * 0.5, at.z)
		var sz := Vector3(t + 0.05, y1 - y0, l) if along_z else Vector3(l, y1 - y0, t + 0.05)
		solid.call(c, sz, true)
	for o in opens:
		_window(post, at, along_z, float(o[0]), float(o[1]), inner)


static func _wall_box(post: Node3D, at: Vector3, along_z: bool, mid: float, l: float, y0: float, y1: float, thick: float,
		off: float, m: Material, shadow: bool) -> void:
	var c := Vector3(at.x + off, (y0 + y1) * 0.5, mid) if along_z else Vector3(mid, (y0 + y1) * 0.5, at.z + off)
	var sz := Vector3(thick, y1 - y0, l) if along_z else Vector3(l, y1 - y0, thick)
	HallProps.box(post, sz, m, c, Vector3.ZERO, shadow)


## Fenster: Rahmen, Kreuzsprosse, Glas (leicht grünlich, durchscheinend), Fensterbank innen.
static func _window(post: Node3D, at: Vector3, along_z: bool, mid: float, w: float, inner: float) -> void:
	var wy := Workplaces.WINDOW_Y
	var h := wy.y - wy.x
	var fr := HallProps.wood("fensterrahmen", Color(0.86, 0.84, 0.78), 3.0)
	var n := Node3D.new()
	n.name = "Fenster"
	post.add_child(n)
	n.position = Vector3(at.x, wy.x, mid) if along_z else Vector3(mid, wy.x, at.z)
	n.rotation.y = PI * 0.5 if along_z else 0.0
	# lokal: x längs der Wand (bei along_z gedreht), z quer
	for sy in [0.0, h]:
		HallProps.box(n, Vector3(w, 0.07, 0.12), fr, Vector3(0, sy, 0))
	for sx in [-w * 0.5, w * 0.5]:
		HallProps.box(n, Vector3(0.07, h, 0.12), fr, Vector3(sx, h * 0.5, 0))
	HallProps.box(n, Vector3(0.05, h, 0.06), fr, Vector3(0, h * 0.5, 0))
	HallProps.box(n, Vector3(w, 0.05, 0.06), fr, Vector3(0, h * 0.6, 0))
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.70, 0.80, 0.78, 0.22)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.05
	g.metallic_specular = 0.8
	var glass := HallProps.box(n, Vector3(w - 0.1, h - 0.06, 0.01), g, Vector3(0, h * 0.5, 0))
	glass.set_meta("keep", true)
	var sill_z := inner * 0.14            # lokales +z zeigt (gedreht) nach +x bzw. +z: Fensterbank zur Raumseite
	HallProps.box(n, Vector3(w + 0.1, 0.04, 0.2), HallProps.wood("fensterbank", Color(0.50, 0.36, 0.22), 2.0), Vector3(0, -0.02, sill_z))


static func _door(post: Node3D) -> void:
	var z0 := Workplaces.AREA_Z.x
	var dh := Workplaces.DOOR_HALF
	var dy := Workplaces.DOOR_H
	var fr := HallProps.wood("zarge", Color(0.36, 0.24, 0.14), 2.0)
	for side in [-1.0, 1.0]:
		for zz in [z0 - 0.17, z0 + 0.03]:
			HallProps.box(post, Vector3(0.1, dy + 0.08, 0.06), fr, Vector3(side * (dh + 0.05), (dy + 0.08) * 0.5, zz))
	for zz in [z0 - 0.17, z0 + 0.03]:
		HallProps.box(post, Vector3(dh * 2.0 + 0.2, 0.1, 0.06), fr, Vector3(0, dy + 0.05, zz))
	HallProps.box(post, Vector3(dh * 2.0, 0.03, 0.22), HallProps.wood("schwelle", Color(0.30, 0.20, 0.12), 2.0), Vector3(0, 0.055, z0 - 0.07))
	# offenes Türblatt (Angel links), an die Wand geklappt
	var leaf := Node3D.new()
	leaf.name = "Tuerblatt"
	post.add_child(leaf)
	leaf.position = Vector3(-dh, 0.05, z0 + 0.06)
	leaf.rotation.y = deg_to_rad(-80.0)
	var dm := HallProps.wood("tuer", Color(0.44, 0.31, 0.19), 1.6)
	HallProps.box(leaf, Vector3(dh * 2.0 - 0.1, dy - 0.08, 0.04), dm, Vector3(-(dh - 0.05), (dy - 0.08) * 0.5, 0.0))
	HallProps.box(leaf, Vector3(0.12, 0.03, 0.03), HallProps.mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8), Vector3(-(dh * 2.0 - 0.25), 1.05, 0.04))
	# Schild über der Tür (Hallenseite, lesbar aus der Halle)
	HallProps.box(post, Vector3(2.6, 0.34, 0.05), HallProps.wood("schild", Color(0.30, 0.20, 0.11), 2.5), Vector3(0, dy + 0.42, z0 - 0.2))
	HallProps.label(post, "GEFECHTSSTAND", Vector3(0, dy + 0.42, z0 - 0.23), 0.0045, 52, Color(0.95, 0.90, 0.75), 0, Vector3(0, PI, 0))
	# kleine Lampe über dem Schild an einem Wandarm (Hallenseite)
	HallProps.wall_lamp(post, Vector3(0, dy + 0.9, z0 - 0.2), PI, 0.9)


## Raumlicht: ReflectionProbe „innen“ mit warmem Umgebungslicht statt Himmelsblau (dunkle Ecken, lesbar).
static func _ambient(post: Node3D) -> void:
	var rp := ReflectionProbe.new()
	rp.name = "Raumlicht"
	var z0 := Workplaces.AREA_Z.x
	var z1 := Workplaces.AREA_Z.y
	rp.size = Vector3(Workplaces.AREA_X * 2.0 + 0.2, Workplaces.CEILING_Y + 0.2, z1 - z0 + 0.2)
	rp.position = Vector3(0, Workplaces.CEILING_Y * 0.5, (z0 + z1) * 0.5)
	rp.interior = true
	rp.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	rp.ambient_color = Color(0.42, 0.34, 0.26)
	rp.ambient_color_energy = 0.55
	rp.intensity = 0.35
	rp.max_distance = 20.0
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	rp.box_projection = true
	post.add_child(rp)


# --- Hallen-Rückwand mit Durchgang --------------------------------------------------------------------------------

## Rückwand des Hallenmodells (back_wall, Bogenform) durch eine gleich geformte Wand mit Türöffnung ersetzen und die
## Kollision der Halle (HangarCollision, Rückwand-Box) an der Tür öffnen. Rückgabe: true, wenn ersetzt.
static func open_back_wall(hall: Node3D) -> bool:
	if hall == null or hall.get_node_or_null("RueckwandMitTuer") != null:
		return false
	var src: MeshInstance3D = null
	for mi in hall.find_children("back_wall*", "MeshInstance3D", true, false):
		src = mi
		break
	if src == null or src.mesh == null:
		return false
	# Bogen-Oberkante aus den Eckpunkten (x -> größtes y auf der Außenseite)
	var xf := _rel(hall, src)
	var tops := {}
	var zmin := INF
	var zmax := -INF
	var vs: PackedVector3Array = src.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in vs:
		var w := xf * v
		var k := snappedf(w.x, 0.05)
		tops[k] = maxf(float(tops.get(k, 0.0)), w.y)
		zmin = minf(zmin, w.z)
		zmax = maxf(zmax, w.z)
	var xs: Array = tops.keys()
	xs.sort()
	var dh := Workplaces.DOOR_HALF
	var dy := Workplaces.DOOR_H + Gefechtsstand.HALL_FLOOR_Y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in xs.size() - 1:
		var xa: float = xs[i]
		var xb: float = xs[i + 1]
		var ya: float = tops[xa]
		var yb: float = tops[xb]
		# Abschnitte ohne Tür und Türbereich (nur über dem Sturz)
		var cuts := [xa]
		for e in [-dh, dh]:
			if e > xa and e < xb:
				cuts.append(e)
		cuts.append(xb)
		for c in cuts.size() - 1:
			var p0: float = cuts[c]
			var p1: float = cuts[c + 1]
			var h0 := lerpf(ya, yb, (p0 - xa) / maxf(xb - xa, 1e-4))
			var h1 := lerpf(ya, yb, (p1 - xa) / maxf(xb - xa, 1e-4))
			var mid := (p0 + p1) * 0.5
			var bottom := dy if absf(mid) < dh else 0.0
			if h0 <= bottom and h1 <= bottom:
				continue
			for z in [zmin, zmax]:
				_quad(st, Vector3(p0, bottom, z), Vector3(p1, bottom, z), Vector3(p1, h1, z), Vector3(p0, h0, z), z > (zmin + zmax) * 0.5)
	# Türlaibung und Sturz-Unterseite
	for e in [-dh, dh]:
		_quad(st, Vector3(e, 0, zmin), Vector3(e, 0, zmax), Vector3(e, dy, zmax), Vector3(e, dy, zmin), e < 0.0)
	_quad(st, Vector3(-dh, dy, zmin), Vector3(dh, dy, zmin), Vector3(dh, dy, zmax), Vector3(-dh, dy, zmax), true)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "RueckwandMitTuer"
	mi.mesh = st.commit()
	mi.material_override = src.material_override if src.material_override != null else src.mesh.surface_get_material(0)
	hall.add_child(mi)
	src.visible = false
	# Kollision: Rückwand-Box durch zwei Teile und den Sturz ersetzen
	var body := hall.get_node_or_null("HangarCollision") as StaticBody3D
	if body != null:
		for cs: CollisionShape3D in body.get_children():
			var bs := cs.shape as BoxShape3D
			if bs != null and absf(cs.position.z - AirfieldOps.HANGAR_BACK_Z) < 0.01 and bs.size.x > AirfieldOps.HANGAR_HALF_W:
				var full := bs.size
				var c0 := cs.position
				cs.queue_free()
				body.remove_child(cs)
				var hw := AirfieldOps.HANGAR_HALF_W
				for s in [-1.0, 1.0]:
					_box_shape(body, Vector3(hw - dh, full.y, full.z), Vector3(s * (dh + (hw - dh) * 0.5), c0.y, c0.z))
				_box_shape(body, Vector3(dh * 2.0, full.y - dy, full.z), Vector3(0, dy + (full.y - dy) * 0.5, c0.z))
				break
	return true


static func _box_shape(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.name = "Rueckwand_%d" % body.get_child_count()
	body.add_child(cs)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, flip: bool) -> void:
	var pts := [a, b, c, a, c, d] if not flip else [a, c, b, a, d, c]
	for p: Vector3 in pts:
		st.set_uv(Vector2(p.x, p.y) * 0.25)
		st.add_vertex(p)


static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D()
	var c: Node = n
	while c != null and c != root:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t
