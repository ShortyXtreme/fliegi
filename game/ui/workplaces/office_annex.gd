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
	# Innenseite der Hallen-Rückwand (Anbau-Seite): Lamberie und Putz, Tür und Hallenfenster (M4.9b) ausgespart
	var dh := Workplaces.DOOR_HALF
	var front_opens := []
	for w in Workplaces.WINDOWS:
		if w[0] == &"vorn":
			front_opens.append([float(w[1]), float(w[2])])
	for seg in [[-ax, -dh], [dh, ax]]:
		var op := front_opens.filter(func(o): return float(o[0]) > seg[0] and float(o[0]) < seg[1])
		_wall(post, solid, Vector3(0, 0, z0 - 0.0375), false, seg[0], seg[1], op, out_m, pl, pn, 1.0, true)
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
	for x in [-6.9, 7.3]:              # M4.9b: zwischen den Hallenfenstern nur noch zwei Regale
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
	_corner_shadows(post)


## Grafik „Ambient Occlusion“: weiche Schatten in den Raumkanten (Boden, Decke, senkrechte Ecken) und an den
## Deckenbalken – vorab als Flächen gebaut (LightmapGI geht für zur Laufzeit erzeugte Räume nicht).
static func _corner_shadows(post: Node3D) -> void:
	var ax := Workplaces.AREA_X - 0.004
	var z0 := Workplaces.AREA_Z.x + 0.025
	var z1 := Workplaces.AREA_Z.y - 0.004
	var cy := Workplaces.CEILING_Y - 0.004
	var fy := 0.046
	var dh := Workplaces.DOOR_HALF
	var st := ContactShadow.begin()
	# Wände: [Anfang, Ende, ins Zimmer]
	var walls := [[Vector3(-ax, 0, z0), Vector3(-ax, 0, z1), Vector3(1, 0, 0)],
		[Vector3(ax, 0, z0), Vector3(ax, 0, z1), Vector3(-1, 0, 0)],
		[Vector3(-ax, 0, z1), Vector3(ax, 0, z1), Vector3(0, 0, -1)],
		[Vector3(-ax, 0, z0), Vector3(-dh, 0, z0), Vector3(0, 0, 1)],
		[Vector3(dh, 0, z0), Vector3(ax, 0, z0), Vector3(0, 0, 1)]]
	for w in walls:
		var a: Vector3 = w[0]
		var b: Vector3 = w[1]
		var n: Vector3 = w[2]
		var up := Vector3(0, cy, 0)
		# Boden und Decke: je ein Streifen auf der Fläche und an der Wand
		ContactShadow.add_edge(st, a + Vector3(0, fy, 0), b + Vector3(0, fy, 0), n * 0.55)
		ContactShadow.add_edge(st, a + Vector3(0, fy, 0), b + Vector3(0, fy, 0), Vector3(0, 0.3, 0))
		ContactShadow.add_edge(st, a + up, b + up, n * 0.5)
		ContactShadow.add_edge(st, a + up, b + up, Vector3(0, -0.45, 0))
	# senkrechte Ecken: an beiden Wänden
	for c in [[-ax, z0, 1.0, 1.0], [ax, z0, -1.0, 1.0], [-ax, z1, 1.0, -1.0], [ax, z1, -1.0, -1.0]]:
		var p := Vector3(c[0], fy, c[1])
		var q := Vector3(c[0], cy, c[1])
		ContactShadow.add_edge(st, p, q, Vector3(c[2] * 0.4, 0, 0))
		ContactShadow.add_edge(st, p, q, Vector3(0, 0, c[3] * 0.4))
	# Decke beiderseits der Balken
	for bz in Workplaces.BEAM_Z:
		for s in [-1.0, 1.0]:
			var z: float = bz + s * 0.08
			ContactShadow.add_edge(st, Vector3(-ax, cy, z), Vector3(ax, cy, z), Vector3(0, 0, s * 0.35))
	ContactShadow.commit(post, st, 0.5)


## Wand mit Fenstern. along_z: Wand läuft längs z (Seitenwand), sonst längs x (Rückwand). a..b = Bereich längs der Wand,
## opens = [[Mitte, Breite]], inner = Richtung zum Raum (±1 auf der Querachse).
static func _wall(post: Node3D, solid: Callable, at: Vector3, along_z: bool, a: float, b: float, opens: Array,
		out_m: Material, pl: Material, pn: Material, inner: float, skin_only := false) -> void:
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
		if not skin_only:
			_wall_box(post, at, along_z, mid, l, y0, y1, t * 0.7, -inner * t * 0.15, out_m, true)
		# Innenhaut: Lamberie bis PANEL_H, darüber Putz bis zur Decke
		var lo := maxf(y0, 0.0)
		if lo < PANEL_H and y1 > lo:
			_wall_box(post, at, along_z, mid, l, lo, minf(y1, PANEL_H), t * 0.3, inner * t * 0.35, pn, false)
		var hi0 := maxf(y0, PANEL_H)
		var hi1 := minf(y1, cy)
		if hi1 > hi0:
			_wall_box(post, at, along_z, mid, l, hi0, hi1, t * 0.3, inner * t * 0.35, pl, false)
		if skin_only:
			continue
		var c := Vector3(at.x, (y0 + y1) * 0.5, mid) if along_z else Vector3(mid, (y0 + y1) * 0.5, at.z)
		var sz := Vector3(t + 0.05, y1 - y0, l) if along_z else Vector3(l, y1 - y0, t + 0.05)
		solid.call(c, sz, true)
	for o in opens:
		_window(post, at if not skin_only else Vector3(at.x, at.y, at.z - 0.06), along_z, float(o[0]), float(o[1]), inner)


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
	post.add_child(n, true)
	n.position = Vector3(at.x, wy.x, mid) if along_z else Vector3(mid, wy.x, at.z)
	n.rotation.y = PI * 0.5 if along_z else 0.0
	# lokal: x längs der Wand (bei along_z gedreht), z quer
	for sy in [0.0, h]:
		HallProps.box(n, Vector3(w, 0.07, 0.12), fr, Vector3(0, sy, 0))
	for sx in [-w * 0.5, w * 0.5]:
		HallProps.box(n, Vector3(0.07, h, 0.12), fr, Vector3(sx, h * 0.5, 0))
	HallProps.box(n, Vector3(0.05, h, 0.06), fr, Vector3(0, h * 0.5, 0))
	HallProps.box(n, Vector3(w, 0.05, 0.06), fr, Vector3(0, h * 0.6, 0))
	var glass := HallProps.box(n, Vector3(w - 0.1, h - 0.06, 0.01), glass_mat(), Vector3(0, h * 0.5, 0))
	glass.set_meta("keep", true)
	var sill_z := inner * 0.14            # lokales +z zeigt (gedreht) nach +x bzw. +z: Fensterbank zur Raumseite
	HallProps.box(n, Vector3(w + 0.1, 0.04, 0.2), HallProps.wood("fensterbank", Color(0.50, 0.36, 0.22), 2.0), Vector3(0, -0.02, sill_z))


## M4.9b: Fensterglas mit leichter Spiegelung und Schmutzschleier (Rauschtextur in Farbe und Deckkraft), gemeinsam.
static var _glass: StandardMaterial3D = null


static func glass_mat() -> StandardMaterial3D:
	if _glass != null:
		return _glass
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.78, 0.84, 0.80, 0.30)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.12
	g.metallic = 0.15
	g.metallic_specular = 0.9
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	var nt := NoiseTexture2D.new()
	nt.width = 128
	nt.height = 128
	nt.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	nt.noise = fn
	var grad := Gradient.new()
	grad.set_color(0, Color(0.95, 0.97, 0.95, 0.55))
	grad.set_color(1, Color(0.70, 0.66, 0.55, 1.0))
	nt.color_ramp = grad
	g.albedo_texture = nt
	g.uv1_triplanar = true
	g.uv1_scale = Vector3(0.8, 0.8, 0.8)
	_glass = g
	return g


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
	AoInterior.add(post, rp.position, rp.size)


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
	# Öffnungen [x0, x1, y0, y1]: Tür und (M4.9b) die Fenster zum Anbau
	var opens := [[-dh, dh, 0.0, dy]]
	for w in Workplaces.WINDOWS:
		if w[0] == &"vorn":
			opens.append([float(w[1]) - float(w[2]) * 0.5, float(w[1]) + float(w[2]) * 0.5,
				Workplaces.WINDOW_Y.x + Gefechtsstand.HALL_FLOOR_Y, Workplaces.WINDOW_Y.y + Gefechtsstand.HALL_FLOOR_Y])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in xs.size() - 1:
		var xa: float = xs[i]
		var xb: float = xs[i + 1]
		var ya: float = tops[xa]
		var yb: float = tops[xb]
		var cuts := [xa]
		for o in opens:
			for e in [o[0], o[1]]:
				if e > xa and e < xb and not cuts.has(e):
					cuts.append(e)
		cuts.append(xb)
		cuts.sort()
		for c in cuts.size() - 1:
			var p0: float = cuts[c]
			var p1: float = cuts[c + 1]
			var h0 := lerpf(ya, yb, (p0 - xa) / maxf(xb - xa, 1e-4))
			var h1 := lerpf(ya, yb, (p1 - xa) / maxf(xb - xa, 1e-4))
			var mid := (p0 + p1) * 0.5
			var bands := [[0.0, 99.0]]
			for o in opens:
				if mid > o[0] and mid < o[1]:
					bands = [[0.0, o[2]], [o[3], 99.0]]
			for bd in bands:
				var lo: float = bd[0]
				var hi: float = bd[1]
				if lo >= minf(h0, h1) and lo >= maxf(h0, h1):
					continue
				var t0 := minf(h0, hi)
				var t1 := minf(h1, hi)
				if t0 <= lo and t1 <= lo:
					continue
				for z in [zmin, zmax]:
					_quad(st, Vector3(p0, lo, z), Vector3(p1, lo, z), Vector3(p1, maxf(t1, lo), z), Vector3(p0, maxf(t0, lo), z), z > (zmin + zmax) * 0.5)
	# Laibungen (Seiten, Sturz, Brüstung)
	for o in opens:
		for e in [o[0], o[1]]:
			_quad(st, Vector3(e, o[2], zmin), Vector3(e, o[2], zmax), Vector3(e, o[3], zmax), Vector3(e, o[3], zmin), e == o[0])
		_quad(st, Vector3(o[0], o[3], zmin), Vector3(o[1], o[3], zmin), Vector3(o[1], o[3], zmax), Vector3(o[0], o[3], zmax), true)
		if o[2] > 0.01:
			_quad(st, Vector3(o[0], o[2], zmin), Vector3(o[1], o[2], zmin), Vector3(o[1], o[2], zmax), Vector3(o[0], o[2], zmax), false)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "RueckwandMitTuer"
	mi.mesh = st.commit()
	mi.material_override = src.material_override if src.material_override != null else src.mesh.surface_get_material(0)
	hall.add_child(mi)
	src.visible = false
	# M4.11: Rückwand-Streifen (bis Bogenhöhe) mit Türöffnung neu aufbauen
	var body := hall.get_node_or_null("HangarCollision") as StaticBody3D
	if body != null:
		AirfieldOps.add_back_wall(body, dh, dy)
	return true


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
