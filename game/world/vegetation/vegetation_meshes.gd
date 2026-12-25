class_name VegetationMeshes
extends RefCounted
## Grafik G8: Baum- und Buschmodelle mit Blattkarten, zur Laufzeit erzeugt (ersetzt die Low-Poly-Kugeln
## aus vegetation.glb). Stamm und Äste als Röhren, Krone als Alpha-Karten aus dem Atlas
## assets/textures/vegetation/laub_atlas.webp (tools/gen_vegetation_tex.py). Fern zeichnet die
## Vegetation Bildkarten (Impostoren, tools/bake_tree_impostors.gd) – siehe tree_far.gdshader.
## Vertex: COLOR = Tönung/Selbstverschattung (Laub) bzw. Rindenfarbe, UV = Atlas, UV2.x = 1 Laub / 0 Rinde,
## UV2.y = Flattern. Laub-Normalen zeigen von der Kronenmitte weg (weiche, runde Beleuchtung).
## Arten und Höhen wie VegetationGen.SPECIES/HEIGHT (Kollisionszylinder), deterministisch (feste Seeds).

const LEAF_TEX := "res://assets/textures/vegetation/laub_atlas.webp"
const IMPOSTOR_TEX := "res://assets/textures/vegetation/impostor_atlas.webp"
## Blickhöhen (Grad) der Impostor-Spalten
const IMPOSTOR_ELEV := [6.0, 36.0, 72.0]
const IMPOSTOR_CELL := 192
## Atlas-Felder (linke obere Ecke, Größe 0,5)
const OAK := Vector2(0.0, 0.0)
const POPLAR := Vector2(0.5, 0.0)
const SPRUCE := Vector2(0.0, 0.5)
const PINE := Vector2(0.5, 0.5)
## Busch: Maße wie das frühere Modell busch_1 (Hecke am Platzrand rechnet damit, AirfieldDressing)
const BUSH_AABB := AABB(Vector3(-1.5711, -0.2665, -1.3885), Vector3(3.1183, 2.4860, 2.9782))
const BARK := Color(0.105, 0.082, 0.062)
const BARK_PINE := Color(0.20, 0.105, 0.060)

static var _cache := {}

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var idx := PackedInt32Array()
var rng := RandomNumberGenerator.new()


## Mesh der Art sp (VegetationGen.SPECIES-Index), lod 0 (nah) oder 1 (mittel).
static func mesh(sp: int, lod: int) -> ArrayMesh:
	var key := sp * 2 + lod
	if not _cache.has(key):
		var b := VegetationMeshes.new()
		b.rng.seed = 100 + sp
		match sp:
			VegetationGen.LAUB_A: b._oak(lod)
			VegetationGen.LAUB_B: b._poplar(lod)
			VegetationGen.NADEL_A: b._spruce(lod)
			VegetationGen.NADEL_B: b._pine(lod)
			_: b._bush(lod)
		if sp == VegetationGen.BUSCH:
			b._fit(BUSH_AABB)
		_cache[key] = b._commit()
	return _cache[key]


static func release_statics() -> void:
	_cache.clear()


## Bildkarte: Quadratseite (m) und Mittelhöhe der Art – gleich im Bake-Werkzeug und zur Laufzeit.
static func impostor_frame(sp: int) -> Vector2:
	var bb := mesh(sp, 0).get_aabb()
	var w := 2.0 * maxf(maxf(-bb.position.x, bb.end.x), maxf(-bb.position.z, bb.end.z))
	return Vector2(maxf(bb.size.y * 1.04, w * 1.1), bb.position.y + bb.size.y * 0.5)


func _commit() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _fit(box: AABB) -> void:
	var lo := v[0]
	var hi := v[0]
	for p in v:
		lo = lo.min(p)
		hi = hi.max(p)
	var s := box.size / (hi - lo)
	for i in v.size():
		v[i] = box.position + (v[i] - lo) * s


func _vert(p: Vector3, nrm: Vector3, col: Color, t: Vector2, t2: Vector2) -> void:
	v.append(p)
	n.append(nrm)
	c.append(col)
	uv.append(t)
	uv2.append(t2)


## Stamm/Ast: Röhre von a nach b (Radien r0, r1), seg Seiten, ohne Deckel.
func _tube(a: Vector3, b: Vector3, r0: float, r1: float, seg: int, col: Color) -> void:
	var d := (b - a).normalized()
	var s1 := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.FORWARD).normalized()
	var s2 := d.cross(s1)
	var base := v.size()
	for k in seg + 1:
		var ang := TAU * k / seg
		var o := s1 * cos(ang) + s2 * sin(ang)
		var f := 0.8 + 0.3 * rng.randf()
		var cc := Color(col.r * f, col.g * f, col.b * f)
		_vert(a + o * r0, o, cc, Vector2.ZERO, Vector2.ZERO)
		_vert(b + o * r1, o, cc, Vector2.ZERO, Vector2.ZERO)
	for k in seg:
		var i := base + k * 2
		idx.append_array([i, i + 1, i + 2, i + 2, i + 1, i + 3])


## Blattkarte: Mitte p, Achsen ax (Bild rechts) und ay (Bild oben), halbe Größen, Atlasfeld.
## Normale je Ecke von der Kronenmitte weg (nc/nr = Mitte und Halbachsen der Krone), gemischt mit oben.
func _card(p: Vector3, ax: Vector3, ay: Vector3, hx: float, hy: float, cell: Vector2, col: Color,
		nc: Vector3, nr: Vector3, flut := 1.0, mirror := false) -> void:
	var base := v.size()
	var corners := [[-1.0, 1.0], [1.0, 1.0], [1.0, -1.0], [-1.0, -1.0]]
	for k in 4:
		var sx: float = corners[k][0]
		var sy: float = corners[k][1]
		var q := p + ax * sx * hx + ay * sy * hy
		var out := ((q - nc) / (nr * nr)).normalized()
		var nrm := (out + Vector3(0, 0.35, 0)).normalized()
		var u := (0.5 + 0.5 * sx) if not mirror else (0.5 - 0.5 * sx)
		var t := cell + Vector2(clampf(u, 0.004, 0.996), clampf(0.5 - 0.5 * sy, 0.004, 0.996)) * 0.5
		_vert(q, nrm, col, t, Vector2(1.0, flut))
	idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


func _rand_dir() -> Vector3:
	var z := rng.randf_range(-1.0, 1.0)
	var a := rng.randf() * TAU
	var r := sqrt(1.0 - z * z)
	return Vector3(r * cos(a), z, r * sin(a))


## Selbstverschattung + Streuung: rel = Lage in der Krone (−1..1 je Achse)
func _shade(rel: Vector3, tint: Color) -> Color:
	var outer := clampf(rel.length(), 0.0, 1.0)
	var ao := 0.42 + 0.38 * outer + 0.28 * clampf(rel.y * 0.5 + 0.5, 0.0, 1.0)
	var j := rng.randf_range(0.86, 1.14)
	var warm := rng.randf_range(-0.07, 0.07)
	return Color(tint.r * ao * j * (1.0 + warm), tint.g * ao * j, tint.b * ao * j * (1.0 - warm))


## Laubkrone: count Karten in Büscheln (blobs: [Mitte, Radius]), Gesamtkrone nc/nr.
func _crown(blobs: Array, count: int, half: float, cell: Vector2, tint: Color, nc: Vector3, nr: Vector3) -> void:
	var total := 0.0
	for b in blobs:
		total += b[1] * b[1]
	for b in blobs:
		var k := maxi(int(round(count * b[1] * b[1] / total)), 2)
		var bc: Vector3 = b[0]
		var br: float = b[1]
		for i in k:
			var d := _rand_dir()
			var p: Vector3 = bc + d * br * rng.randf_range(0.45, 0.9)
			# Karte steht grob quer zur Richtung nach außen, zufällig verkippt
			var face := (d + _rand_dir() * 0.8).normalized()
			var ax := face.cross(Vector3.UP if absf(face.y) < 0.95 else Vector3.RIGHT).normalized()
			ax = ax.rotated(face, rng.randf_range(-0.9, 0.9))
			var ay := face.cross(ax)
			var h := half * rng.randf_range(0.8, 1.2)
			_card(p, ax, ay, h, h, cell, _shade((p - nc) / nr, tint), nc, nr, 1.0, rng.randf() < 0.5)


func _oak(lod: int) -> void:
	_tube(Vector3(0, -0.3, 0), Vector3(0.1, 2.0, 0.05), 0.52, 0.34, 7 if lod == 0 else 5, BARK)
	_tube(Vector3(0.1, 2.0, 0.05), Vector3(0.25, 8.5, 0.1), 0.34, 0.14, 7 if lod == 0 else 4, BARK)
	if lod == 0:
		for a in [0.3, 1.7, 3.0, 4.4, 5.5]:
			var from := Vector3(0.15, rng.randf_range(3.6, 6.0), 0.05)
			_tube(from, from + Vector3(cos(a) * 2.9, rng.randf_range(2.2, 3.4), sin(a) * 2.9), 0.17, 0.05, 4, BARK)
	var nc := Vector3(0.2, 8.4, 0.1)
	var nr := Vector3(4.6, 4.8, 4.6)
	var tint := Color(0.84, 0.87, 0.9)
	if lod == 0:
		_crown([[nc + Vector3(0, 2.2, 0), 2.5], [nc + Vector3(2.3, 0.2, 0.6), 2.3], [nc + Vector3(-2.1, 0.4, 1.2), 2.2],
			[nc + Vector3(0.4, -0.2, -2.4), 2.2], [nc + Vector3(-0.6, 1.0, -1.0), 2.4], [nc + Vector3(0.9, 0.8, 2.0), 2.2],
			[nc + Vector3(-1.6, -1.8, -0.6), 1.6], [nc + Vector3(1.5, -1.9, -0.6), 1.6]], 150, 1.05, OAK, tint, nc, nr)
	else:
		_crown([[nc + Vector3(0, 1.6, 0), 2.7], [nc + Vector3(2.0, -0.4, 0.5), 2.4], [nc + Vector3(-1.9, -0.3, 0.9), 2.4],
			[nc + Vector3(0.0, -0.7, -2.1), 2.4]], 34, 1.85, OAK, tint, nc, nr)


func _poplar(lod: int) -> void:
	_tube(Vector3(0, -0.3, 0), Vector3(0, 9.0, 0), 0.40, 0.22, 6 if lod == 0 else 4, BARK)
	_tube(Vector3(0, 9.0, 0), Vector3(0, 16.0, 0), 0.22, 0.05, 5 if lod == 0 else 3, BARK)
	var nc := Vector3(0, 10.8, 0)
	var nr := Vector3(2.4, 8.4, 2.4)
	var blobs := []
	var parts := 8 if lod == 0 else 5
	for i in parts:
		var t := float(i) / (parts - 1)
		var y := lerpf(4.3, 17.6, t)
		var r := 1.1 + 1.15 * sin(PI * (0.12 + 0.76 * t))
		blobs.append([Vector3(rng.randf_range(-0.3, 0.3), y, rng.randf_range(-0.3, 0.3)), r])
	_crown(blobs, 150 if lod == 0 else 34, 0.82 if lod == 0 else 1.45, POPLAR, Color(0.9, 0.93, 0.86), nc, nr)


## Fichte: Kern aus drei stehenden Zweigkarten (Kegelumriss), außen Lagen hängender Zweige.
func _spruce(lod: int) -> void:
	_tube(Vector3(0, -0.3, 0), Vector3(0, 9.0, 0), 0.36, 0.20, 6 if lod == 0 else 4, BARK)
	_tube(Vector3(0, 9.0, 0), Vector3(0, 15.8, 0), 0.20, 0.03, 5 if lod == 0 else 3, BARK)
	var nc := Vector3(0, 7.0, 0)
	var nr := Vector3(3.2, 10.0, 3.2)
	var tint := Color(0.98, 0.94, 0.86)
	for i in 3:
		var a := PI * i / 3.0 + 0.3
		var ax := Vector3(cos(a), 0, sin(a))
		# Bild auf dem Kopf: schmale Triebspitze = Wipfel
		_card(Vector3(0, 9.0, 0), ax, Vector3.DOWN, 2.5, 7.6, SPRUCE,   # gleicher Umriss in beiden Stufen (Überblendung)
			_shade(Vector3(0.45, 0.1, 0), tint), nc, nr, 0.15)
	var tiers := 13 if lod == 0 else 6
	var per := 6 if lod == 0 else 5
	for i in tiers:
		var t := float(i) / (tiers - 1)
		var y := lerpf(2.4, 14.6, t)
		var r := 3.3 * (1.0 - t) + 0.65
		var a0 := rng.randf() * TAU
		for k in per:
			var a := a0 + TAU * k / per + rng.randf_range(-0.25, 0.25)
			var out := Vector3(cos(a), 0, sin(a))
			var droop := rng.randf_range(0.28, 0.55) * (1.0 - 0.6 * t)
			var along := (out - Vector3(0, droop, 0)).normalized()
			var side := out.cross(Vector3.UP)
			# Ansatz (Bildoberkante) am Stamm, Spitze außen; Quer leicht verdreht, damit auch von der Seite sichtbar
			side = side.rotated(along, rng.randf_range(-0.7, 0.7))
			var len := r * rng.randf_range(0.85, 1.12)
			var centre := Vector3(0, y + rng.randf_range(-0.3, 0.3), 0) + along * len * 0.55
			var rel := Vector3(cos(a) * (0.5 + 0.5 * (1.0 - t)), t * 1.6 - 0.8, sin(a) * 0.7)
			_card(centre, side, -along, len * 0.52, len * 0.55, SPRUCE, _shade(rel, tint), nc, nr, 0.5)


func _pine(lod: int) -> void:
	_tube(Vector3(0, -0.3, 0), Vector3(0.15, 7.0, 0), 0.36, 0.25, 7 if lod == 0 else 4, BARK)
	_tube(Vector3(0.15, 7.0, 0), Vector3(0.35, 13.2, 0), 0.25, 0.10, 6 if lod == 0 else 3, BARK_PINE)
	if lod == 0:
		for b in [[9.6, 2.1, 12.3, 0.7], [10.4, -1.7, 12.9, -1.1], [11.2, 0.4, 13.6, 1.9], [8.4, -1.3, 10.4, 0.8]]:
			_tube(Vector3(0.25, b[0], 0), Vector3(b[1], b[2], b[3]), 0.12, 0.04, 4, BARK_PINE)
	var nc := Vector3(0.4, 12.8, 0)
	var nr := Vector3(4.2, 3.2, 4.2)
	var tint := Color(0.98, 0.95, 0.92)
	if lod == 0:
		_crown([[nc + Vector3(0, 1.3, 0), 1.9], [nc + Vector3(2.1, 0.0, 0.8), 1.6], [nc + Vector3(-1.9, 0.2, -1.0), 1.6],
			[nc + Vector3(0.5, -0.4, -2.0), 1.4], [nc + Vector3(-0.8, -0.1, 1.8), 1.5], [nc + Vector3(-1.4, -2.4, 0.8), 0.9]],
			110, 0.95, PINE, tint, nc, nr)
	else:
		_crown([[nc + Vector3(0, 0.9, 0), 2.3], [nc + Vector3(1.7, -0.3, 0.6), 1.9], [nc + Vector3(-1.6, -0.2, -0.8), 1.9]],
			26, 1.65, PINE, tint, nc, nr)


func _bush(lod: int) -> void:
	var nc := Vector3(0, 0.8, 0)
	var nr := Vector3(1.6, 1.4, 1.6)
	var tint := Color(0.9, 0.98, 0.92)
	var blobs := [[Vector3(0, 1.0, 0), 1.0], [Vector3(0.8, 0.55, 0.3), 0.8], [Vector3(-0.75, 0.6, 0.45), 0.75],
		[Vector3(0.15, 0.55, -0.8), 0.75], [Vector3(-0.3, 1.35, -0.2), 0.65]]
	_crown(blobs, 46 if lod == 0 else 12, 0.55 if lod == 0 else 0.95, OAK, tint, nc, nr)
