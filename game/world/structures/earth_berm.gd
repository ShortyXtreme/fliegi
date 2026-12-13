class_name EarthBerm
extends RefCounted
## M4.1 (Feedback M4.0 H1/H2): Erdwälle für Splitterschutzwall (revetment) und Flak-Stellung statt
## der braunen Platzhalter-Quader ohne Kollision. Ein Wall besteht aus geraden Abschnitten mit
## trapezförmigem Querschnitt (Krone TOP_HW, Fuß BASE_HW, Höhe H), Enden senkrecht (verdeckt im
## Nachbarabschnitt) oder abgeschrägt (offene Enden, Ecken).
##
## Splitterschutzwall (lokal, Öffnung nach +Z; MapPlanner dreht ihn mit Gier PI/2, Öffnung damit nach
## Osten zur Fahrspur x = -74 und zu den Abstellplätzen):
##   Stellplatz des Wagens = Ursprung, Wagen steht längs lokal X (Kurs Nord).
##   Rückwand innen bei z = BACK_Z (4 m hinter dem Stellplatz), Seitenarme innen bei x = ±inner_hl,
##   offene Arm-Enden (Fuß) bei z = ARM_END_Z (2 m vor dem Stellplatz). Bucht 15 × 6 m für den
##   6,4 m langen Tankwagen bzw. 14 × 6 m für den 5,6 m langen Munitionswagen: Ein- und Ausfahrt schräg
##   von der Fahrspur bleiben frei (Abstand > Wagenbreite/2 + 0,6 m, siehe Test test_revetment_*).
## Kollision: je Abschnitt ein konvexer Körper (Layers.WORLD, Gruppe solid_obstacle wie Hecken und
## Hallen); Wegsuche: Fußfläche je Abschnitt als GroundNav-Hindernis. Beides auch headless.

const H := 2.0
const TOP_HW := 0.35
const BASE_HW := 1.6
## Fuß etwas unter dem Boden (unebenes Gelände, keine Lücke unten).
const SINK := 0.4
const BACK_Z := -4.0
const ARM_END_Z := 2.0
## Bucht je Wagen (halbe Innenlänge längs des Wagens).
const INNER_HL_TRUCK := 7.5
const INNER_HL_CART := 7.0
## Flak-Stellung: Ringwall (Achteck) mit Zugang nach +Z.
const FLAK_R := 4.2
const FLAK_H := 1.6
const FLAK_SIDES := 8


## Abschnitte des Splitterschutzwalls: [{a: Vector2, b: Vector2, cap_a, cap_b}] (lokal x/z).
static func revetment_segments(inner_hl: float) -> Array:
	var cap := BASE_HW - TOP_HW
	var zb := BACK_Z - BASE_HW
	var xo := inner_hl + BASE_HW
	return [
		{a = Vector2(-(xo + BASE_HW), zb), b = Vector2(xo + BASE_HW, zb), cap_a = cap, cap_b = cap, h = H},
		{a = Vector2(-xo, zb), b = Vector2(-xo, ARM_END_Z), cap_a = 0.0, cap_b = cap, h = H},
		{a = Vector2(xo, zb), b = Vector2(xo, ARM_END_Z), cap_a = 0.0, cap_b = cap, h = H},
	]


## Ringwall der Flak-Stellung (ein Abschnitt fehlt: Zugang nach +Z).
static func flak_segments() -> Array:
	var out := []
	var r := FLAK_R + BASE_HW
	var cap := BASE_HW - TOP_HW
	for k in FLAK_SIDES:
		if k == 0:
			continue          # Abschnitt um +Z = Zugang
		var a0 := TAU * (float(k) - 0.5) / FLAK_SIDES
		var a1 := TAU * (float(k) + 0.5) / FLAK_SIDES
		var pa := Vector2(sin(a0), cos(a0)) * r
		var pb := Vector2(sin(a1), cos(a1)) * r
		# überlappend verlängern (Ecken geschlossen), offene Enden am Zugang abgeschrägt
		var d := (pb - pa).normalized()
		pa -= d * 0.6
		pb += d * 0.6
		out.append({a = pa, b = pb, cap_a = cap if k == 1 else 0.0, cap_b = cap if k == FLAK_SIDES - 1 else 0.0,
			h = FLAK_H})
	return out


## Halbe Innenlänge der Bucht für den Wall am Wagen-Stellplatz (Standort …revetment_1 = Tankwagen).
static func inner_hl_for(site_id: StringName) -> float:
	return INNER_HL_CART if String(site_id).ends_with("_2") else INNER_HL_TRUCK


## Eckpunkte eines Abschnitts (ohne Unebenheit): [Fuß a-links, a-rechts, b-links, b-rechts,
## Krone a-links, a-rechts, b-links, b-rechts]; hmul = Höhenfaktor (zerstört: abgesackt).
static func segment_points(s: Dictionary, hmul := 1.0) -> PackedVector3Array:
	var a: Vector2 = s.a
	var b: Vector2 = s.b
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	var h: float = s.h * hmul
	var ta := a + d * float(s.cap_a)
	var tb := b - d * float(s.cap_b)
	var out := PackedVector3Array()
	for p in [a + n * BASE_HW, a - n * BASE_HW, b + n * BASE_HW, b - n * BASE_HW]:
		out.append(Vector3(p.x, -SINK, p.y))
	for p in [ta + n * TOP_HW, ta - n * TOP_HW, tb + n * TOP_HW, tb - n * TOP_HW]:
		out.append(Vector3(p.x, h, p.y))
	return out


## Kollision: StaticBody3D (WORLD, solid_obstacle) mit einem konvexen Körper je Abschnitt, dazu die
## Fußflächen als Hindernisse der Wegsuche (lokal zum Körper, dreht mit dem Gebäude).
static func build_solid(parent: Node3D, segs: Array, hmul := 1.0, nav := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "BermSolid"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.add_to_group(&"solid_obstacle")
	parent.add_child(body)
	for s in segs:
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = segment_points(s, hmul)
		cs.shape = sh
		body.add_child(cs)
		if nav:
			var a: Vector2 = s.a
			var b: Vector2 = s.b
			var d := (b - a).normalized()
			var c := (a + b) * 0.5
			var hl := a.distance_to(b) * 0.5
			# Abschnitte sind achsparallel (Splitterschutz) oder schräg (Flak): achsparallele Hülle
			var hx := absf(d.x) * hl + absf(d.y) * BASE_HW
			var hz := absf(d.y) * hl + absf(d.x) * BASE_HW
			GroundNav.register_static(body, Vector3(c.x, 0.0, c.y), Vector2(hx, hz))
	return body


static var _mat: ShaderMaterial = null


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://world/structures/berm.gdshader")
		GroundTextures.bind(_mat, "decal")
	return _mat


## Low-Poly-Mesh (flache Schattierung): je Abschnitt Querschnitte alle ~2,5 m, Krone und Fuß leicht
## unregelmäßig (fester Zufall aus seed), Vertexfarbe für Grasnarbe/Erde-Fleckung.
static func build_mesh(segs: Array, seed: int, hmul := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for s in segs:
		_segment_mesh(st, s, rng, hmul)
	return st.commit()


static func _segment_mesh(st: SurfaceTool, s: Dictionary, rng: RandomNumberGenerator, hmul: float) -> void:
	var a: Vector2 = s.a
	var b: Vector2 = s.b
	var len := a.distance_to(b)
	var d := (b - a) / maxf(len, 0.01)
	var n := Vector2(-d.y, d.x)
	var cap_a: float = s.cap_a
	var cap_b: float = s.cap_b
	var h: float = s.h * hmul
	var k := maxi(int(ceil(len / 2.5)), 1)
	var mid := (a + b) * 0.5
	_mid = Vector3(mid.x, -SINK, mid.y)
	var rings := []          # je Querschnitt: [Fuß L, Krone L, Krone R, Fuß R]
	for i in k + 1:
		var t := float(i) / k
		var pb := a + d * (len * t)
		var pt := a + d * (cap_a + (len - cap_a - cap_b) * t)
		var jh := 1.0 + rng.randf_range(-0.08, 0.06)
		var jw := TOP_HW * rng.randf_range(0.8, 1.3)
		var jb := BASE_HW * rng.randf_range(0.95, 1.08)
		if i == 0 or i == k:
			jh = 1.0
			jw = TOP_HW
			jb = BASE_HW
		var hh := h * jh
		rings.append([Vector3((pb + n * jb).x, -SINK, (pb + n * jb).y), Vector3((pt + n * jw).x, hh, (pt + n * jw).y),
			Vector3((pt - n * jw).x, hh, (pt - n * jw).y), Vector3((pb - n * jb).x, -SINK, (pb - n * jb).y)])
	for i in k:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for f in 3:       # Flanke L, Krone, Flanke R
			var c := Color(0.0 if f == 1 else 0.4, 1.0 if f == 1 else 0.0, rng.randf())
			_quad(st, r0[f], r1[f], r1[f + 1], r0[f + 1], c)
	# Stirnflächen (bei abgeschrägtem Ende eine Rampe, bei senkrechtem verdeckt, aber geschlossen)
	var r0: Array = rings[0]
	var rk: Array = rings[k]
	_quad(st, r0[3], r0[2], r0[1], r0[0], Color(0.5, 0.0, rng.randf()))
	_quad(st, rk[0], rk[1], rk[2], rk[3], Color(0.5, 0.0, rng.randf()))


static var _mid := Vector3.ZERO


## Viereck p0-p1-p2-p3 (zwei Dreiecke) mit flacher Normale nach außen (weg von der Abschnittsmitte
## bzw. nach oben); Shader ohne Rückseiten-Culling, die Wicklung ist damit gleichgültig.
static func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, c: Color) -> void:
	var n := (p1 - p0).cross(p2 - p0)
	if n.length_squared() < 1e-8:
		n = (p2 - p0).cross(p3 - p0)
	n = n.normalized() if n.length_squared() > 1e-8 else Vector3.UP
	var ctr := (p0 + p1 + p2 + p3) * 0.25
	var out := ctr - _mid
	out.y = maxf(out.y, 0.0) * 0.2
	if n.dot(out) < 0.0:
		n = -n
	for p in [p0, p1, p2, p0, p2, p3]:
		st.set_color(c)
		st.set_normal(n)
		st.add_vertex(p)
