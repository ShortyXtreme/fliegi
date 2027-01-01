class_name HangarDressing
extends RefCounted
## M4.9b (PO-Folgeauftrag 25.12.2026): Ausstattung jeder Flugzeughalle, epochengerecht späte 1930er.
##  * Bodenmarkierungen je Stellplatz (HangarService.BERTHS): Rahmen um die Maschine, Mittellinie zum Tor, Radstopper-
##    Punkte unter Haupt- und Spornrad, Platznummer auf dem Boden; Hallennummer über dem Tor (Farbe je Halle).
##  * Hallenvorfeld vor dem Tor: Betonplatten mit Fugen, Leitlinien in der Flucht der Stellplätze (Schleppweg) und
##    Abstell-T-Marken dort, wo der Schlepper die Maschine vor dem Tor ausrichtet (HangarService.EXIT_Z).
##  * Licht: Hängelampen an Kabeln vom Bogen (Kabel bis zur Dachhaut), Oberlichter im First, ein weiches Fülllicht von oben.
##  * Deko nach Hallenart (Halle 1 Einsatzhalle mit Tür zum Gefechtsstand, Halle 2 Werkstatt, Halle 3 Lager) und Seed:
##    Ölfässer, Werkbänke, Werkzeugwagen, Leitern, Ersatzpropeller, Motorständer mit Kettenzug, Reifen, Kisten,
##    Feuerlöscher, „Rauchen verboten“, Ölflecken, Kabeltrommeln. Kollision nur für größere Teile; Stellplätze,
##    Schleppwege (geradeaus hinaus) und der Gang zur Anbau-Tür bleiben frei (Tests: free_zones()).
## Alles Hallen-lokal unter einem Knoten „Ausstattung“, feste Teile zusammengefasst (HallProps.merge_static).

const FLOOR_Y := 0.075
const KINDS := [&"einsatz", &"werkstatt", &"lager"]
const TITLES := ["EINSATZHALLE", "WERKSTATT", "LAGER"]
const TRIM := [Color(0.62, 0.16, 0.10), Color(0.14, 0.28, 0.55), Color(0.20, 0.42, 0.20)]
## Bogen des Modells (unskaliert: x → Höhe), aus den Eckpunkten der Rückwand.
const ARCH := [[0.0, 8.5], [1.2, 8.4], [2.3, 8.3], [3.5, 8.1], [4.6, 7.8], [5.7, 7.5], [6.7, 7.0], [7.6, 6.6],
	[8.5, 6.0], [9.3, 5.4], [10.0, 4.7], [10.6, 4.0], [11.1, 3.2], [11.5, 2.4], [11.8, 1.6], [12.0, 0.0]]
## Gang von der Anbau-Tür nach vorn (|x| < WALK_HALF) bleibt frei.
const WALK_HALF := 1.6


## Höhe der Dachhaut innen über dem Hallenboden an Hallen-lokal x.
static func arch_height(x: float) -> float:
	var ux := absf(x) / AirfieldOps.HANGAR_SCALE.x
	for i in ARCH.size() - 1:
		var a: Array = ARCH[i]
		var b: Array = ARCH[i + 1]
		if ux <= b[0]:
			return lerpf(a[1], b[1], (ux - a[0]) / (b[0] - a[0])) * AirfieldOps.HANGAR_SCALE.y - 0.25
	return 0.0


## Halle ausstatten. index = Halle am Platz (0 = mit Anbau), seed_v = Variation (Platz/Halle).
static func dress(h: Node3D, index: int, seed_v: int, decor_only := false) -> Node3D:
	if h == null or h.get_node_or_null("Ausstattung") != null:
		return null
	var root := Node3D.new()
	root.name = "Ausstattung"
	h.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var kind: int = index % KINDS.size()
	root.set_meta("kind", KINDS[kind])
	root.set_meta("solids", [])
	root.set_meta("seed", seed_v)
	_markings(root, index, rng)
	_apron(root, rng)
	_number(root, index, kind)
	_lights(root, rng)
	_stains(root, rng)
	match kind:
		0:
			_deco_einsatz(root, rng, not decor_only)
		1:
			_deco_werkstatt(root, rng, not decor_only)
		_:
			_deco_lager(root, rng, not decor_only)
	_sides(root, rng, kind, not decor_only)
	_corner_shadows(root)
	HallProps.merge_static(root)
	return root


## Kollisionsboxen der Ausstattung [Mitte, Größe] (Hallen-lokal).
static func solids(h: Node3D) -> Array:
	var r := h.get_node_or_null("Ausstattung")
	return r.get_meta("solids", []) if r != null else []


## Freizuhaltende Bereiche (Hallen-lokal, Rechtecke [x0, x1, z0, z1]): Stellplätze mit Rand, Schleppwege geradeaus
## bis zum Tor, Gang zur Anbau-Tür.
static func free_zones() -> Array:
	var out := []
	for b: Vector2 in HangarService.BERTHS:
		out.append([b.x - 5.9, b.x + 5.9, b.y - 3.6, b.y + 6.4])
		out.append([b.x - 5.9, b.x + 5.9, AirfieldOps.HANGAR_FRONT_Z - 0.5, b.y])
	out.append([-WALK_HALF, WALK_HALF, AirfieldOps.HANGAR_FRONT_Z, AirfieldOps.HANGAR_BACK_Z])
	return out


# --- Markierungen, Vorfeld, Nummer --------------------------------------------------------------------------

static func _paint(root: Node3D, a: Vector3, b: Vector3, w: float, m: Material) -> void:
	var d := b - a
	d.y = 0.0
	var mi := HallProps.box(root, Vector3(w, 0.006, d.length()), m, (a + b) * 0.5 + Vector3(0, FLOOR_Y + 0.003, 0))
	mi.rotation.y = atan2(d.x, d.z)


static func _markings(root: Node3D, index: int, rng: RandomNumberGenerator) -> void:
	var yel := HallProps.mat("farbe_gelb_%d" % (index % 2), Color(0.86, 0.72, 0.22).darkened(rng.randf_range(0.0, 0.25)), 0.9)
	var wht := HallProps.mat("farbe_weiss", Color(0.88, 0.86, 0.80), 0.9)
	for i in HangarService.BERTHS.size():
		var b: Vector2 = HangarService.BERTHS[i]
		var x0 := b.x - 5.7
		var x1 := b.x + 5.7
		var z0 := b.y - 3.4
		var z1 := b.y + 6.3
		for e in [[Vector3(x0, 0, z0), Vector3(x1, 0, z0)], [Vector3(x0, 0, z1), Vector3(x1, 0, z1)],
				[Vector3(x0, 0, z0), Vector3(x0, 0, z1)], [Vector3(x1, 0, z0), Vector3(x1, 0, z1)]]:
			_paint(root, e[0], e[1], 0.1, yel)
		# Mittellinie gestrichelt bis zum Tor
		var z := z0 - 0.6
		while z > AirfieldOps.HANGAR_FRONT_Z + 0.6:
			_paint(root, Vector3(b.x, 0, z), Vector3(b.x, 0, z - 1.2), 0.12, wht)
			z -= 2.2
		# M4.11 (Tester „Stellplatz-Markierungen wirken wie Fehler“): statt roter Platten unter den Rädern, rotem Kreis am
		# Spornrad und loser schwarzer Klötze auf leerem Platz – aufgemalte Haltebalken (gelb, wie der Rahmen) vor den
		# Haupträdern und ein Querstrich am Spornrad; die Radkeile liegen paarweise neben dem Rahmen bereit.
		for sx in [-1.55, 1.55]:
			_paint(root, Vector3(b.x + sx - 0.35, 0, b.y - 0.85), Vector3(b.x + sx + 0.35, 0, b.y - 0.85), 0.08, yel)
		_paint(root, Vector3(b.x - 0.3, 0, b.y + 5.84), Vector3(b.x + 0.3, 0, b.y + 5.84), 0.06, yel)
		var wedge := HallProps.wood("radkeil", Color(0.56, 0.42, 0.26), 2.0)
		var cx := x1 + 0.45 if b.x < 0.0 else x0 - 0.45
		for k in 2:
			var w := HallProps.box(root, Vector3(0.3, 0.12, 0.16), wedge, Vector3(cx + (k - 0.5) * 0.06, FLOOR_Y + 0.06, z0 + 0.6 + k * 0.22),
				Vector3(0, 0.15 * (k * 2 - 1), 0))
			w.set_meta("keep", true)
		var n := HallProps.label(root, str(index * 2 + i + 1), Vector3(b.x, FLOOR_Y + 0.008, z0 - 1.6), 0.02, 64, Color(0.88, 0.86, 0.80),
			0, Vector3(-PI * 0.5, 0, 0))
		n.double_sided = true


static func _apron(root: Node3D, rng: RandomNumberGenerator) -> void:
	var fz := AirfieldOps.HANGAR_FRONT_Z - 0.32
	var depth := 14.0
	var half := AirfieldOps.HANGAR_DOOR_HALF_W + 3.0
	var key := "vorfeld_%d" % rng.randi_range(0, 2)
	var tone := Color(0.42, 0.41, 0.38).darkened(rng.randf_range(0.0, 0.12))
	var conc: Material = HallProps.mat(key, tone, 0.95)
	if WeatherMaterials.enabled():
		conc = WeatherMaterials.apron(tone)   # Grafik „Roughness“: Fahrspuren, Ölflecken
	HallProps.box(root, Vector3(half * 2.0, 0.08, depth), conc, Vector3(0, 0.02, fz - depth * 0.5), Vector3.ZERO, false)
	var joint := HallProps.mat("fuge", Color(0.1, 0.1, 0.1))
	var px := -half
	while px <= half + 0.01:
		HallProps.box(root, Vector3(0.03, 0.005, depth), joint, Vector3(px, 0.062, fz - depth * 0.5))
		px += 4.5
	var pz := fz
	while pz >= fz - depth - 0.01:
		HallProps.box(root, Vector3(half * 2.0, 0.005, 0.03), joint, Vector3(0, 0.062, pz))
		pz -= 4.5
	var yel := HallProps.mat("farbe_gelb_0", Color(0.86, 0.72, 0.22), 0.9)
	for b: Vector2 in HangarService.BERTHS:
		_paint(root, Vector3(b.x, -FLOOR_Y + 0.06, fz), Vector3(b.x, -FLOOR_Y + 0.06, fz - depth + 0.5), 0.15, yel)
		var tz := HangarService.EXIT_Z
		_paint(root, Vector3(b.x - 2.0, -FLOOR_Y + 0.06, tz), Vector3(b.x + 2.0, -FLOOR_Y + 0.06, tz), 0.15, yel)


static func _number(root: Node3D, index: int, kind: int) -> void:
	var y := AirfieldOps.HANGAR_DOOR_H + 0.9
	var z := AirfieldOps.HANGAR_FRONT_Z - 0.35
	HallProps.box(root, Vector3(7.0, 1.2, 0.08), HallProps.mat("hallenschild_%d" % index, TRIM[index % TRIM.size()], 0.8), Vector3(0, y, z))
	HallProps.label(root, "HALLE %d · %s" % [index + 1, TITLES[kind]], Vector3(0, y, z - 0.05), 0.012, 64, Color(0.95, 0.92, 0.82), 0, Vector3(0, PI, 0))


# --- Licht ---------------------------------------------------------------------------------------------

static func _lights(root: Node3D, rng: RandomNumberGenerator) -> void:
	for x in [-6.6, 6.6]:
		for z in [-5.5, 5.5]:
			var ay := arch_height(x)
			var l := HallProps.lamp(root, Vector3(x, 6.2, z), 2.6, 17.0, ay)
			l.omni_attenuation = 1.0
			l.light_energy *= rng.randf_range(0.9, 1.1)
			l.distance_fade_enabled = true
			l.distance_fade_begin = 90.0
			l.distance_fade_length = 30.0
	# Oberlichter im First (hell, ohne eigenes Licht) und ein weiches Fülllicht durch sie
	var sky := HallProps.mat("oberlicht", Color(0.85, 0.88, 0.90), 0.3, 0.0, Color(0.55, 0.58, 0.60))
	for x in [-2.6, 2.6]:
		HallProps.box(root, Vector3(1.2, 0.04, AirfieldOps.HANGAR_BACK_Z * 1.5), sky, Vector3(x, arch_height(x) + 0.12, 0))
	var fill := SpotLight3D.new()
	fill.name = "Oberlicht_Fuell"
	fill.light_color = Color(0.92, 0.94, 1.0)
	fill.light_energy = 0.8
	fill.spot_range = 14.0
	fill.spot_angle = 70.0
	fill.shadow_enabled = false
	fill.position = Vector3(0, arch_height(0.0) - 0.1, 0)
	fill.rotation.x = -PI * 0.5
	fill.set_meta("mount", &"decke")
	fill.set_meta("anchor_y", arch_height(0.0))
	fill.set_meta("cable_top", arch_height(0.0))
	fill.distance_fade_enabled = true
	fill.distance_fade_begin = 90.0
	fill.distance_fade_length = 30.0
	root.add_child(fill)


## Ölflecken. M4.11 (Tester „gelbes Ding“/„grauer Kreis um die Figur“): vorher je Stellplatz eine glänzende, halb
## durchsichtige Scheibe (r 0,9 m, Rauheit 0,25) – spiegelte die Halle und wirkte als grauer Kreis um die Figur. Jetzt
## unregelmäßige Gruppen kleiner, matter, ungleich gestreckter Flecken (Tropfstelle unter dem Motor) und weniger lose.
static func _stains(root: Node3D, rng: RandomNumberGenerator) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.04, 0.03, 0.18)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.75
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for b: Vector2 in HangarService.BERTHS:
		_stain_cluster(root, m, Vector3(b.x + rng.randf_range(-0.2, 0.2), 0, b.y - 2.5), 0.55, rng)
	for i in rng.randi_range(3, 6):
		_stain_cluster(root, m, Vector3(rng.randf_range(-14.0, 14.0), 0, rng.randf_range(-10.0, 10.0)), rng.randf_range(0.2, 0.4), rng)


static func _stain_cluster(root: Node3D, m: Material, c: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	for k in rng.randi_range(3, 5):
		var r := size * rng.randf_range(0.35, 0.7)
		var off := Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0)) * size * 0.6
		var s := HallProps.cyl(root, r, r, 0.002, m, c + off + Vector3(0, FLOOR_Y + 0.002 + k * 0.0004, 0), Vector3(0, rng.randf_range(0.0, PI), 0))
		s.scale = Vector3(rng.randf_range(0.6, 1.0), 1.0, rng.randf_range(1.0, 1.7))
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.set_meta("keep", true)


# --- Eckenschatten (Grafik „Ambient Occlusion“) -------------------------------------------------------------

## Sockel innen und außen, Bogenkante an Rück- und Vorderwand.
static func _corner_shadows(root: Node3D) -> void:
	var hw := AirfieldOps.HANGAR_HALF_W
	var zf := AirfieldOps.HANGAR_FRONT_Z
	var zb := AirfieldOps.HANGAR_BACK_Z
	var door := AirfieldOps.HANGAR_DOOR_HALF_W
	var y := FLOOR_Y + 0.003
	var inner := ContactShadow.begin()
	var outer := ContactShadow.begin()
	for s in [-1.0, 1.0]:
		ContactShadow.add_edge(inner, Vector3(s * (hw - 0.4), y, zf), Vector3(s * (hw - 0.4), y, zb), Vector3(-s * 1.4, 0, 0))
		ContactShadow.add_edge(outer, Vector3(s * hw, 0.02, zf), Vector3(s * hw, 0.02, zb), Vector3(s * 0.9, 0, 0))
		# Torpfeiler: Streifen innen vor der Vorderwand
		ContactShadow.add_edge(inner, Vector3(s * door, y, zf + 0.12), Vector3(s * (hw - 0.15), y, zf + 0.12), Vector3(0, 0, 0.8))
		ContactShadow.add_edge(outer, Vector3(s * door, 0.02, zf - 0.12), Vector3(s * hw, 0.02, zf - 0.12), Vector3(0, 0, -0.7))
	var dh := Workplaces.DOOR_HALF
	for s in [-1.0, 1.0]:
		ContactShadow.add_edge(inner, Vector3(s * dh, y, zb - 0.12), Vector3(s * (hw - 0.15), y, zb - 0.12), Vector3(0, 0, -0.9))
	ContactShadow.add_edge(outer, Vector3(-hw, 0.02, zb + 0.12), Vector3(hw, 0.02, zb + 0.12), Vector3(0, 0, 0.8))
	# Bogen: Dachhaut stößt an die Stirnwände
	for end in [[zb - 0.14, false], [zf + 0.14, true]]:
		var e := PackedVector3Array()
		var i := PackedVector3Array()
		var n := 24
		for k in n + 1:
			var x := lerpf(-hw + 0.2, hw - 0.2, float(k) / n)
			var h := arch_height(x)
			e.append(Vector3(x, h + 0.15, end[0]))
			i.append(Vector3(x * 0.88, maxf(h - 1.5, 0.0), end[0]))
		ContactShadow.add_strip(inner, e, i)
	ContactShadow.commit(root, inner, 0.65)
	ContactShadow.commit(root, outer, 0.4)


# --- Deko -------------------------------------------------------------------------------------------------

static func _solid(root: Node3D, c: Vector3, size: Vector3, coll: bool) -> void:
	var list: Array = root.get_meta("solids")
	list.append([c, size])
	# Grafik „Ambient Occlusion“: Fässer, Kisten, Bänke und Reifen stehen auf einem weichen Fleck
	ContactShadow.blob(root, Vector2(size.x + 0.9, size.z + 0.9), Vector3(c.x, FLOOR_Y + 0.004, c.z), 0.68)
	if not coll:
		return
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = c
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	root.add_child(b)


static func drum(root: Node3D, p: Vector3, rng: RandomNumberGenerator) -> void:
	var cols := [Color(0.25, 0.30, 0.22), Color(0.45, 0.14, 0.10), Color(0.18, 0.22, 0.32), Color(0.5, 0.42, 0.2)]
	var m := HallProps.mat("fass_%d" % rng.randi_range(0, 3), cols[rng.randi_range(0, 3)], 0.6, 0.4)
	# Grafik „High-Poly + LOD“: Fass mit Sicken und Falzrändern (vorher Zylinder mit zwei Ringen)
	HallProps.shape(root, MeshShapes.barrel(0.29, 0.88), m, p + Vector3(0, 0.44 + FLOOR_Y, 0))


static func drums(root: Node3D, c: Vector3, n: int, rng: RandomNumberGenerator, coll: bool) -> void:
	var cols := ceili(sqrt(float(n)))
	for i in n:
		drum(root, c + Vector3((i % cols) * 0.62 - (cols - 1) * 0.31, 0, (i / cols) * 0.62), rng)
	var rows := ceili(float(n) / cols)
	_solid(root, c + Vector3(0, 0.5, (rows - 1) * 0.31), Vector3(cols * 0.62, 1.0, rows * 0.62), coll)


static func workbench(root: Node3D, c: Vector3, yaw: float, coll: bool) -> void:
	var n := Node3D.new()
	n.name = "Werkbank"
	root.add_child(n)
	n.position = c + Vector3(0, FLOOR_Y, 0)
	n.rotation.y = yaw
	var wm := HallProps.wood("werkbank", Color(0.48, 0.34, 0.20), 1.4)
	HallProps.box(n, Vector3(2.4, 0.08, 0.8), wm, Vector3(0, 0.9, 0), Vector3.ZERO, true)
	for sx in [-1.1, 1.1]:
		for sz in [-0.32, 0.32]:
			HallProps.box(n, Vector3(0.08, 0.9, 0.08), wm, Vector3(sx, 0.45, sz))
	HallProps.box(n, Vector3(2.3, 0.04, 0.7), wm, Vector3(0, 0.25, 0))
	var iron := HallProps.mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6)
	HallProps.box(n, Vector3(0.22, 0.16, 0.2), iron, Vector3(0.9, 1.02, 0.25))      # Schraubstock
	HallProps.box(n, Vector3(2.4, 1.0, 0.03), HallProps.mat("lochwand", Color(0.55, 0.50, 0.40), 0.9), Vector3(0, 1.5, -0.4))
	for i in 7:
		HallProps.box(n, Vector3(0.04, 0.3, 0.02), iron, Vector3(-1.0 + i * 0.3, 1.55, -0.37), Vector3(0, 0, 0.2 * (i % 3) - 0.2))
	HallProps.box(n, Vector3(0.5, 0.12, 0.3), HallProps.mat("werkzeugkiste", Color(0.55, 0.12, 0.10), 0.6, 0.2), Vector3(-0.6, 1.0, 0.1))
	_solid(root, c + Vector3(0, 0.6, 0), Vector3(2.5, 1.2, 0.9) if absf(sin(yaw)) < 0.5 else Vector3(0.9, 1.2, 2.5), coll)


static func tool_cart(root: Node3D, c: Vector3, coll: bool) -> void:
	var red := HallProps.mat("werkzeugwagen", Color(0.58, 0.14, 0.10), 0.6, 0.3)
	HallProps.box(root, Vector3(0.9, 0.7, 0.5), red, c + Vector3(0, FLOOR_Y + 0.5, 0))
	for i in 3:
		HallProps.box(root, Vector3(0.8, 0.01, 0.01), HallProps.mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6), c + Vector3(0, FLOOR_Y + 0.3 + i * 0.22, 0.255))
	for sx in [-0.38, 0.38]:
		for sz in [-0.2, 0.2]:
			HallProps.cyl(root, 0.07, 0.07, 0.04, HallProps.mat("reifen", Color(0.06, 0.06, 0.06), 0.9), c + Vector3(sx, FLOOR_Y + 0.07, sz), Vector3(0, 0, PI * 0.5))
	_solid(root, c + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 0.6), coll)


static func ladder(root: Node3D, c: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.name = "Leiter"
	root.add_child(n)
	n.position = c + Vector3(0, FLOOR_Y, 0)
	n.rotation.y = yaw
	var wm := HallProps.wood("leiter", Color(0.62, 0.50, 0.32), 2.0)
	for side in [-1.0, 1.0]:
		HallProps.box(n, Vector3(0.05, 3.0, 0.06), wm, Vector3(side * 0.25, 1.45, 0.45 * side * 0.0 - 0.3), Vector3(0.18, 0, 0))
		HallProps.box(n, Vector3(0.05, 3.0, 0.06), wm, Vector3(side * 0.25, 1.45, 0.3), Vector3(-0.18, 0, 0))
	for i in 9:
		HallProps.box(n, Vector3(0.5, 0.03, 0.04), wm, Vector3(0, 0.3 + i * 0.3, -0.3 + i * 0.03))


static func spare_prop(root: Node3D, c: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.name = "Ersatzpropeller"
	root.add_child(n)
	n.position = c + Vector3(0, FLOOR_Y, 0)
	n.rotation.y = yaw
	var wm := HallProps.wood("propeller", Color(0.38, 0.24, 0.12), 3.0)
	HallProps.box(n, Vector3(0.22, 3.0, 0.05), wm, Vector3(0, 1.5, 0.12), Vector3(-0.08, 0, 0))
	HallProps.cyl(n, 0.12, 0.12, 0.2, HallProps.mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8), Vector3(0, 1.5, 0.14), Vector3(PI * 0.5, 0, 0))


static func engine_stand(root: Node3D, c: Vector3, yaw: float, coll: bool) -> void:
	var n := Node3D.new()
	n.name = "Motorstaender"
	root.add_child(n)
	n.position = c + Vector3(0, FLOOR_Y, 0)
	n.rotation.y = yaw
	var iron := HallProps.mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6)
	var olive := HallProps.mat("motor", Color(0.22, 0.24, 0.22), 0.5, 0.6)
	for sx in [-0.5, 0.5]:
		HallProps.box(n, Vector3(0.08, 0.9, 1.4), iron, Vector3(sx, 0.45, 0))
	HallProps.box(n, Vector3(1.1, 0.08, 1.4), iron, Vector3(0, 0.05, 0))
	HallProps.box(n, Vector3(0.75, 0.6, 1.3), olive, Vector3(0, 1.2, 0), Vector3.ZERO, true)        # V12-Block
	for i in 6:
		HallProps.cyl(n, 0.06, 0.06, 0.12, iron, Vector3(-0.42, 1.4, -0.55 + i * 0.22), Vector3(0, 0, PI * 0.5))
		HallProps.cyl(n, 0.06, 0.06, 0.12, iron, Vector3(0.42, 1.4, -0.55 + i * 0.22), Vector3(0, 0, PI * 0.5))
	HallProps.cyl(n, 0.18, 0.18, 0.2, iron, Vector3(0, 1.2, -0.75), Vector3(PI * 0.5, 0, 0))
	_solid(root, c + Vector3(0, 0.8, 0), Vector3(1.3, 1.6, 1.6) if absf(sin(yaw)) < 0.5 else Vector3(1.6, 1.6, 1.3), coll)
	# Kettenzug am Bogen darüber
	var top := arch_height(c.x)
	HallProps.box(root, Vector3(0.18, 0.18, 3.0), iron, Vector3(c.x, top - 0.1, c.z))
	HallProps.box(root, Vector3(0.25, 0.3, 0.3), iron, Vector3(c.x, top - 0.4, c.z))
	HallProps.cyl(root, 0.015, 0.015, top - 2.2, HallProps.mat("kette", Color(0.3, 0.3, 0.3), 0.5, 0.8), Vector3(c.x, (top - 0.55 + 1.65) * 0.5, c.z))
	HallProps.box(root, Vector3(0.1, 0.15, 0.04), iron, Vector3(c.x, 1.6, c.z))


static func tires(root: Node3D, c: Vector3, n: int, coll: bool) -> void:
	var tm := HallProps.mat("reifen", Color(0.06, 0.06, 0.06), 0.9)
	for i in n:
		# Grafik „High-Poly + LOD“: Reifen mit Flanken und Stollen, Felge mit Bolzen
		HallProps.shape(root, MeshShapes.tyre(0.36, 0.17), tm, c + Vector3(0.02 * (i % 2), FLOOR_Y + 0.09 + i * 0.18, 0))
		HallProps.shape(root, MeshShapes.rim(0.2, 0.15), HallProps.mat("felge", Color(0.4, 0.4, 0.38), 0.5, 0.7),
				c + Vector3(0.02 * (i % 2), FLOOR_Y + 0.09 + i * 0.18, 0))
	_solid(root, c + Vector3(0, n * 0.09, 0), Vector3(0.8, n * 0.18, 0.8), coll)


static func crates(root: Node3D, c: Vector3, nx: int, nz: int, ny: int, rng: RandomNumberGenerator, coll: bool) -> void:
	var wm := HallProps.wood("kiste_%d" % rng.randi_range(0, 2), Color(0.52, 0.42, 0.26).darkened(rng.randf_range(0.0, 0.2)), 1.6)
	for ix in nx:
		for iz in nz:
			for iy in ny:
				if iy > 0 and rng.randf() < 0.25:
					continue
				HallProps.box(root, Vector3(1.0, 0.68, 0.78), wm, c + Vector3(ix * 1.04, FLOOR_Y + 0.34 + iy * 0.7, iz * 0.82), Vector3(0, rng.randf_range(-0.05, 0.05), 0))
	_solid(root, c + Vector3((nx - 1) * 0.52, ny * 0.35, (nz - 1) * 0.41), Vector3(nx * 1.04 + 0.05, ny * 0.7, nz * 0.82 + 0.05), coll)


static func cable_drum(root: Node3D, c: Vector3) -> void:
	var wm := HallProps.wood("trommel", Color(0.50, 0.36, 0.22), 2.0)
	for sz in [-0.3, 0.3]:
		HallProps.shape(root, MeshShapes.disc(0.55, 0.05), wm, c + Vector3(0, FLOOR_Y + 0.55, sz), Vector3(PI * 0.5, 0, 0))
	HallProps.shape(root, MeshShapes.coil(0.4, 0.55), HallProps.mat("kabel", Color(0.05, 0.05, 0.05)), c + Vector3(0, FLOOR_Y + 0.55, 0),
			Vector3(PI * 0.5, 0, 0))
	HallProps.cyl(root, 0.09, 0.09, 0.66, HallProps.mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6), c + Vector3(0, FLOOR_Y + 0.55, 0),
			Vector3(PI * 0.5, 0, 0))


static func extinguisher(root: Node3D, c: Vector3, yaw: float) -> void:
	var red := HallProps.mat("feuerloescher", Color(0.75, 0.10, 0.08), 0.4, 0.3)
	HallProps.cyl(root, 0.08, 0.08, 0.55, red, c + Vector3(0, FLOOR_Y + 1.0, 0))
	HallProps.box(root, Vector3(0.3, 0.42, 0.02), HallProps.mat("schild_rot", Color(0.75, 0.10, 0.08), 0.8), c + Vector3(-sin(yaw) * -0.1, FLOOR_Y + 1.7, 0), Vector3(0, yaw, 0))


static func wall_sign(root: Node3D, c: Vector3, yaw: float, text: String) -> void:
	HallProps.box(root, Vector3(1.6, 0.5, 0.03), HallProps.mat("schild_weiss", Color(0.92, 0.90, 0.84), 0.8), c, Vector3(0, yaw, 0))
	HallProps.label(root, text, c + Vector3(sin(yaw), 0, cos(yaw)) * 0.02, 0.004, 48, Color(0.70, 0.08, 0.06), 0, Vector3(0, yaw, 0))


## Seitenstreifen (|x| > 11,6): Fässer, Reifen, Kabeltrommeln, Leitern, Feuerlöscher und Schilder an den Wänden.
static func _sides(root: Node3D, rng: RandomNumberGenerator, kind: int, coll: bool) -> void:
	var wx := AirfieldOps.HANGAR_HALF_W - 0.45
	for sx in [-1.0, 1.0]:
		var z := -10.0 + rng.randf_range(0.0, 1.5)
		var k := rng.randi_range(0, 3)
		while z < 10.5:
			var x: float = sx * (wx - 1.6)
			match (k + kind) % 4:
				0:
					drums(root, Vector3(x, 0, z), rng.randi_range(2, 4), rng, coll)
				1:
					tires(root, Vector3(x, 0, z), rng.randi_range(3, 6), coll)
					tires(root, Vector3(x, 0, z + 0.9), rng.randi_range(2, 4), coll)
				2:
					cable_drum(root, Vector3(x, 0, z))
					_solid(root, Vector3(x, 0.55, z), Vector3(1.1, 1.1, 0.7), false)
				_:
					crates(root, Vector3(x - 0.5, 0, z), 2, 1, rng.randi_range(1, 2), rng, coll)
			z += rng.randf_range(2.2, 3.2)
			k += 1
		ladder(root, Vector3(sx * (wx - 3.4), 0, rng.randf_range(-9.0, 9.0)), PI * 0.5 * sx)
		extinguisher(root, Vector3(sx * (wx - 0.2), 0, -10.6), -PI * 0.5 * sx)
		wall_sign(root, Vector3(sx * (wx - 1.2), 2.6, rng.randf_range(-4.0, 4.0)), -PI * 0.5 * sx, "RAUCHEN VERBOTEN")


## Halle 1 (Einsatzhalle, Tür zum Anbau in der Mitte hinten): Werkbank, Werkzeugwagen, Fässer, Feuerlöscher an der Tür.
static func _deco_einsatz(root: Node3D, rng: RandomNumberGenerator, coll: bool) -> void:
	workbench(root, Vector3(-6.5, 0, 11.4), 0.0, coll)
	tool_cart(root, Vector3(-3.2 + rng.randf_range(-0.3, 0.3), 0, 9.6), coll)
	drums(root, Vector3(-9.8, 0, 6.0), 3, rng, coll)
	spare_prop(root, Vector3(-9.6, 0, 11.8), PI)
	extinguisher(root, Vector3(-2.2, 0, 12.15), PI)
	wall_sign(root, Vector3(-8.9, 2.8, 12.2), PI, "RAUCHEN VERBOTEN")


## Halle 2 (Werkstatt): Motorständer mit Kettenzug, zwei Werkbänke, Ersatzpropeller, Werkzeugwagen.
static func _deco_werkstatt(root: Node3D, rng: RandomNumberGenerator, coll: bool) -> void:
	engine_stand(root, Vector3(-6.0 + rng.randf_range(-0.4, 0.4), 0, 6.2), rng.randf_range(-0.3, 0.3), coll)
	workbench(root, Vector3(-6.5, 0, 11.4), 0.0, coll)
	workbench(root, Vector3(-10.1, 0, 9.0), PI * 0.5, coll)
	tool_cart(root, Vector3(-3.4, 0, 6.4), coll)
	for i in 3:
		spare_prop(root, Vector3(-3.5 + i * 0.5, 0, 12.0), PI + rng.randf_range(-0.1, 0.1))
	tires(root, Vector3(-9.6, 0, 3.2), 4, coll)


## Halle 3 (Lager): Kistenstapel, Fässer auf Paletten, Reifen, Kabeltrommeln.
static func _deco_lager(root: Node3D, rng: RandomNumberGenerator, coll: bool) -> void:
	crates(root, Vector3(-10.0, 0, 8.0), 3, 2, rng.randi_range(2, 3), rng, coll)
	crates(root, Vector3(-5.5, 0, 10.6), 3, 1, 2, rng, coll)
	drums(root, Vector3(-4.4, 0, 3.6), rng.randi_range(4, 6), rng, coll)
	cable_drum(root, Vector3(-8.0, 0, 3.5))
	_solid(root, Vector3(-8.0, 0.55, 3.5), Vector3(1.1, 1.1, 0.7), false)
	tires(root, Vector3(-2.6, 0, 9.0), 5, coll)
