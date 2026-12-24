class_name RoadBridge
extends Node3D
## M4.7 (Feedback M4.6 „Brücke nicht schön und auch nicht ordentlich verbunden“): Bachbrücke im Stil der
## 1930er – hölzerne Jochbrücke mit gemauerten Widerlagern, Bohlenbelag und Geländer, dazu geschotterte
## Rampen bis an die beiden Straßenenden (die Brückenkante des Straßennetzes). Länge und Höhe richten sich
## nach dem Bach unter der Straße. Reine Darstellung (Treffer: GroundTargetRegistry wie bisher).
## Lokale Achsen: z längs der Straße, x quer, Ursprung = Brückenmitte auf Geländehöhe.
## surface_y() liefert die Fahrbahnhöhe aller Brücken (auch Flussbrücken, register_deck) für die Kolonnen.

const WIDTH := 5.6
## Mindesthöhe der Fahrbahn über dem Wasser (m).
const CLEARANCE := 2.0
const PIER_STEP := 5.0
## Rampen: höchstens diese Steigung; reicht die Strecke bis zum Straßenende nicht, wird sie steiler.
const RAMP_SLOPE := 0.09

static var _decks: Array = []   # [{node, half_w, profile: PackedVector2Array(z, y lokal)}]
static var _mats := {}

var half_len := 17.0
var deck_z0 := -12.0
var deck_z1 := 12.0
var deck_y := 3.0
## Mittleres Feld (verschwindet bei Zerstörung) und die Trümmer, die dann erscheinen.
var mid: Node3D
var wreck: Node3D


## Fahrbahnhöhe (Szenen-y) einer Brücke an (x, z); -INF, wenn dort keine Brücke ist.
static func surface_y(x: float, z: float) -> float:
	var best := -INF
	for d in _decks:
		if not is_instance_valid(d.node) or not d.node.is_inside_tree():
			continue
		var n: Node3D = d.node
		var o := n.global_position
		if absf(x - o.x) > 200.0 or absf(z - o.z) > 200.0:
			continue
		var l := n.to_local(Vector3(x, o.y, z))
		var across: float = l.x if d.axis_z else l.z
		var along: float = l.z if d.axis_z else l.x
		var pr: PackedVector2Array = d.profile
		if absf(across) > float(d.half_w) or along < pr[0].x or along > pr[pr.size() - 1].x:
			continue
		for i in range(1, pr.size()):
			if along <= pr[i].x:
				var f := (along - pr[i - 1].x) / maxf(pr[i].x - pr[i - 1].x, 0.001)
				best = maxf(best, o.y + lerpf(pr[i - 1].y, pr[i].y, f))
				break
	return best


## Fahrbahn einer anderen Brücke anmelden: profile = (Lage längs, Höhe lokal); axis_z: längs = lokal z.
static func register_deck(node: Node3D, half_w: float, profile: PackedVector2Array, axis_z := true) -> void:
	_decks = _decks.filter(func(d): return is_instance_valid(d.node) and not is_same(d.node, node))
	_decks.append({node = node, half_w = half_w, profile = profile, axis_z = axis_z})


## site_id = Kennung der Brücke im Straßennetz, fallback_len = Länge ohne Geländedaten.
## Aufruf, nachdem der Knoten (Elternteil: StructureVisual) an seinem Platz steht.
func build(site_id: StringName, fallback_len: float, visuals: bool) -> void:
	var tw := WorldGround.provider as TerrainWorld
	half_len = fallback_len * 0.5
	if tw != null:
		for e in tw.data.roads.get("edges", []):
			if e.get("bridge_site", &"") == site_id:
				var nodes: PackedVector3Array = tw.data.roads.nodes
				var a: Vector3 = nodes[int(e.a)]
				var b: Vector3 = nodes[int(e.b)]
				half_len = maxf(Vector2(a.x - b.x, a.z - b.z).length() * 0.5, 10.0)
				break
	# Bach unter der Achse: erster und letzter nasser Punkt, Wasserspiegel
	var wet0 := INF
	var wet1 := -INF
	var level := -INF
	var z := -half_len
	while z <= half_len:
		var p := to_global(Vector3(0, 0, z))
		if tw != null and tw.water_net != null:
			var o := tw.origin()
			var q := tw.water_net.query(p.x - o.x, p.z - o.z)
			if not q.is_empty() and float(q.edge) < 0.0:
				wet0 = minf(wet0, z)
				wet1 = maxf(wet1, z)
				level = maxf(level, float(q.level) + o.y)
		z += 0.5
	if wet1 < wet0:
		wet0 = -half_len * 0.35
		wet1 = half_len * 0.35
		level = global_position.y
	deck_z0 = maxf(wet0 - 3.0, -half_len + 4.0)
	deck_z1 = minf(wet1 + 3.0, half_len - 4.0)
	deck_y = level - global_position.y + CLEARANCE
	for dz in [deck_z0, deck_z1]:
		deck_y = maxf(deck_y, _ground(dz) + 0.5)
	# lieber etwas tiefer als steile Rampen
	for end in [[deck_z0, -half_len], [deck_z1, half_len]]:
		var run := absf(float(end[0]) - float(end[1]))
		deck_y = minf(deck_y, maxf(_ground(end[1]) + run * RAMP_SLOPE, level - global_position.y + 1.2))
	register_deck(self, WIDTH * 0.5, road_profile())
	if visuals:
		_build_meshes(level - global_position.y)


## Fahrbahn vom einen Straßenende über die Brücke zum anderen (z, y lokal).
func road_profile() -> PackedVector2Array:
	var out := PackedVector2Array()
	for side in [0, 1]:
		var from := -half_len if side == 0 else deck_z1
		var to := deck_z0 if side == 0 else half_len
		var n := 8
		for i in n + 1:
			var f := float(i) / n
			var z := lerpf(from, to, f)
			var k := f if side == 0 else 1.0 - f   # 0 am Straßenende, 1 an der Brücke
			var end_y := _ground(from if side == 0 else to) + RoadsVisual.LIFT
			var y := maxf(lerpf(end_y, deck_y, k * k * (3.0 - 2.0 * k)), _ground(z) + RoadsVisual.LIFT)
			out.append(Vector2(z, y))
	return out


func _ground(z: float, x := 0.0) -> float:
	var p := to_global(Vector3(x, 0, z))
	return WorldGround.height_at(p.x, p.z) - global_position.y


func _build_meshes(water_y: float) -> void:
	var parts := {}
	var span := deck_z1 - deck_z0
	var z_a := deck_z0 + span / 3.0
	var z_b := deck_z1 - span / 3.0
	var mid_parts := {}
	# Belag: Bohlen quer (abwechselnd getönt), darunter zwei Längsträger
	var n := maxi(int(span / 0.6), 1)
	var bl := span / n
	for i in n:
		var z := deck_z0 + (i + 0.5) * bl
		var target := mid_parts if z > z_a and z < z_b else parts
		_box(target, "plank" if i % 2 == 0 else "plank_dark", Vector3(0, deck_y - 0.09, z), Vector3(WIDTH, 0.18, bl - 0.04))
	for seg in [[deck_z0, z_a, parts], [z_a, z_b, mid_parts], [z_b, deck_z1, parts]]:
		var zc: float = (float(seg[0]) + float(seg[1])) * 0.5
		var zl: float = float(seg[1]) - float(seg[0])
		var target: Dictionary = seg[2]
		for x in [-WIDTH * 0.32, WIDTH * 0.32]:
			_box(target, "beam", Vector3(x, deck_y - 0.38, zc), Vector3(0.28, 0.4, zl))
		# Geländer: Pfosten, Handlauf, Knielauf
		var posts := maxi(int(zl / 2.0), 1)
		for x in [-WIDTH * 0.5 + 0.12, WIDTH * 0.5 - 0.12]:
			for k in posts + 1:
				_box(target, "beam", Vector3(x, deck_y + 0.5, float(seg[0]) + zl * k / posts), Vector3(0.16, 1.1, 0.16))
			_box(target, "rail", Vector3(x, deck_y + 1.05, zc), Vector3(0.18, 0.12, zl))
			_box(target, "rail", Vector3(x, deck_y + 0.55, zc), Vector3(0.08, 0.1, zl))
	# Holzjoche: je drei Pfähle mit Holm und Strebe
	var piers := maxi(int(round(span / PIER_STEP)), 1)
	for k in range(1, piers):
		var z := deck_z0 + span * k / piers
		var target := mid_parts if z > z_a + 0.5 and z < z_b - 0.5 else parts
		var bottom := minf(_ground(z), water_y - 1.6) - 0.3
		var top := deck_y - 0.55
		for x in [-WIDTH * 0.36, 0.0, WIDTH * 0.36]:
			_box(target, "pile", Vector3(x, (bottom + top) * 0.5, z), Vector3(0.32, top - bottom, 0.32))
		_box(target, "beam", Vector3(0, top, z), Vector3(WIDTH * 0.9, 0.3, 0.42))
		_beam(target, "beam", Vector3(-WIDTH * 0.36, water_y + 0.2, z + 0.2), Vector3(WIDTH * 0.36, top - 0.2, z + 0.2), 0.14)
	# Widerlager aus Bruchstein mit Flügelmauern
	for side in [-1.0, 1.0]:
		var z: float = deck_z0 if side < 0.0 else deck_z1
		var bottom := minf(_ground(z), water_y - 0.8) - 0.5
		_box(parts, "stone", Vector3(0, (bottom + deck_y - 0.18) * 0.5, z + side * 0.7), Vector3(WIDTH + 0.5, deck_y - 0.18 - bottom, 1.6))
		for x in [-WIDTH * 0.5 - 0.15, WIDTH * 0.5 + 0.15]:
			_box(parts, "stone_light", Vector3(x, deck_y + 0.1, z + side * 0.9), Vector3(0.5, 0.7, 2.0))
	_ramps(parts)
	_emit(parts, self)
	mid = Node3D.new()
	mid.name = "Mid"
	add_child(mid)
	_emit(mid_parts, mid)
	# Trümmer: abgeknickte Trägerstücke im Bach (nur sichtbar, wenn zerstört)
	wreck = Node3D.new()
	wreck.name = "Wreck"
	wreck.visible = false
	add_child(wreck)
	var w_parts := {}
	for s in [[z_a, -1.0], [z_b, 1.0]]:
		var z0: float = s[0]
		var z1 := (z_a + z_b) * 0.5 + float(s[1]) * 0.8
		for x in [-WIDTH * 0.32, WIDTH * 0.2]:
			_beam(w_parts, "beam", Vector3(x, deck_y - 0.3, z0), Vector3(x + 0.4, water_y - 0.3, z1), 0.34)
		_beam(w_parts, "plank_dark", Vector3(0.6, deck_y - 0.2, z0), Vector3(-0.4, water_y, z1), 1.1)
	_emit(w_parts, wreck)


## Geschotterte Rampen (Fahrbahn und Böschungen) vom Widerlager bis zum Straßenende.
func _ramps(parts: Dictionary) -> void:
	var prof := road_profile()
	var half := prof.size() / 2
	for side in 2:
		var prev := []
		for i in half:
			var p := prof[side * half + i]
			var hgt := maxf(p.y - _ground(p.x), 0.0)
			# am Straßenende schmal wie die Straße, an der Brücke so breit wie diese
			var k := float(i) / (half - 1) if side == 0 else 1.0 - float(i) / (half - 1)
			var hw := lerpf(2.5, WIDTH * 0.5, k)
			var wb := hw + 0.6 + hgt * 1.4
			var cur := [Vector3(-wb, _ground(p.x, -wb) - 0.25, p.x), Vector3(-hw, p.y, p.x),
				Vector3(hw, p.y, p.x), Vector3(wb, _ground(p.x, wb) - 0.25, p.x)]
			if not prev.is_empty():
				_quad(parts, "earth", prev[0], prev[1], cur[1], cur[0])
				_quad(parts, "gravel", prev[1], prev[2], cur[2], cur[1])
				_quad(parts, "earth", prev[2], prev[3], cur[3], cur[2])
			prev = cur


# --- Mesh-Helfer -------------------------------------------------------------------------------

static func _st(parts: Dictionary, m: String) -> SurfaceTool:
	if not parts.has(m):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		s.set_smooth_group(-1)
		parts[m] = s
	return parts[m]


static func _quad(parts: Dictionary, m: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var s := _st(parts, m)
	for p: Vector3 in [a, b, c, a, c, d]:
		s.add_vertex(p)


static func _box(parts: Dictionary, m: String, c: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var p := []
	for i in 8:
		p.append(c + basis * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 2, 6, 4], [1, 5, 7, 3], [2, 3, 7, 6], [0, 4, 5, 1]]:
		_quad(parts, m, p[f[0]], p[f[1]], p[f[2]], p[f[3]])


static func _beam(parts: Dictionary, m: String, a: Vector3, b: Vector3, t: float) -> void:
	var d := b - a
	if d.length() < 0.01:
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	_box(parts, m, (a + b) * 0.5, Vector3(t, t, d.length()), Basis.looking_at(d.normalized(), up))


static func _emit(parts: Dictionary, parent: Node3D) -> void:
	for m in parts:
		var st: SurfaceTool = parts[m]
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = "Mesh_" + m
		mi.mesh = st.commit()
		mi.material_override = _mat(m)
		mi.visibility_range_end = 6000.0
		parent.add_child(mi)


static func _mat(m: String) -> StandardMaterial3D:
	if not _mats.has(m):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = {"plank": Color(0.40, 0.31, 0.21), "plank_dark": Color(0.33, 0.25, 0.17),
			"beam": Color(0.27, 0.20, 0.13), "pile": Color(0.20, 0.16, 0.11), "rail": Color(0.52, 0.43, 0.30),
			"stone": Color(0.45, 0.42, 0.36), "stone_light": Color(0.56, 0.53, 0.46),
			"gravel": RoadsVisual.ROAD_COLOR, "earth": Color(0.27, 0.31, 0.14)}.get(m, Color.GRAY)
		mat.roughness = 0.95
		mat.metallic_specular = 0.2
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[m] = mat
	return _mats[m]
