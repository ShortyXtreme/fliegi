class_name MapPlanner
extends RefCounted
## M4 (Paket W5, docs/m4_vertrag.md §3.1/§3.2, plan_m4 §2.3): legt auf einer fertigen Höhenkarte
## die Standorte (TerrainData.sites) und den Straßengraphen (TerrainData.roads) an. Die Höhen
## bleiben unverändert (Straßen folgen dem Gelände, Steigung ≤ 12 % über die Wegsuche statt über
## eine geebnete Trasse). Aufruf aus tools/build_terrain.gd nach TerrainGenerator.build().
##
## Wegsuche: A* auf einem 50-m-Gitter, Kosten Länge × (1 + 2·Steigung/12 %), Wasser gesperrt
## (Fluss nur über die beiden Flussbrücken, Bach nur an der Bachbrücke der Hauptroute und an der
## Furt). Eine Sperrlinie verlängert jeden Bach von seiner Quelle bergauf, damit keine Straße um
## die Quelle herum die Engstelle umgeht. Hauptroute Depot → Flugplatz kreuzt den Bach über eine
## Bachbrücke; die Furt liegt bachabwärts so weit, dass der Umweg 60–100 % länger dauert.
## Deterministisch (keine Zufallszahlen, feste Reihenfolge).

const CELL := 50.0
const MAX_SLOPE := 0.12
const CREEK_PENALTY_M := 120.0
const SHORE_OFF := 64
const SHORE_ENC := 2.0
const WATER_MARGIN := 6.0
## Piste samt Rollweg sperren (halbe Maße um die Platzmitte).
const RUNWAY_KEEP := Vector2(80.0, 700.0)
## Sperrlinie hinter der Bachquelle (Länge, halbe Breite).
const BARRIER_LEN := 7000.0
const BARRIER_HW := 40.0
const FORD_RATIO_MIN := 1.6
const FORD_RATIO_MAX := 2.0
const AIRFIELD_LAYOUT_PATH := "res://ground_ops/airfield/data/airfield_%d.tres"
const CREEKS := {0: "Wiesenbach", 1: "Mühlbach"}

var td: TerrainData
var hs := PackedFloat32Array()
var ns := 0
var sp := 0.0
var half := 0.0
var shore := PackedByteArray()
var water_net: RiverNet
var gn := 0
var gh := PackedFloat32Array()
## 0 trocken, 1 Bach, 2 Fluss
var wat := PackedByteArray()
var blk := PackedByteArray()
var nodes := PackedVector3Array()
var edges: Array[Dictionary] = []
var node_nation := PackedInt32Array()
var _cell_node := {}
var _edge_key := {}
var sites: Array[Dictionary] = []
var report := PackedStringArray()
# A*-Puffer
var _g := PackedFloat32Array()
var _came := PackedInt32Array()
var _closed := PackedByteArray()


static func plan(p_td: TerrainData) -> PackedStringArray:
	var m := MapPlanner.new()
	m.run(p_td)
	return m.report


func run(p_td: TerrainData) -> void:
	td = p_td
	hs = td.decode_heights()
	ns = td.samples
	sp = td.spacing()
	half = td.size_m * 0.5
	shore = td.decode_shore().get_data() if not td.shore_png.is_empty() else PackedByteArray()
	water_net = RiverNet.from_data(td.waters, td.size_m)
	_build_grid()
	var hubs := []
	for n in [Nations.BLUE, Nations.RED]:
		hubs.append(_make_sites(n))
	for n in [Nations.BLUE, Nations.RED]:
		_build_nation_roads(n, hubs[n])
	_river_bridges()
	for n in [Nations.BLUE, Nations.RED]:
		_spurs(n)
	_simplify()
	for s in sites:
		s.road_node = _nearest_node(s.pos, int(s.nation))
	td.roads = {nodes = nodes, edges = edges}
	td.sites = sites
	_verify()


# --- Gelände ------------------------------------------------------------------------------

func h_at(x: float, z: float) -> float:
	var fx := clampf((x + half) / sp, 0.0, ns - 1.001)
	var fz := clampf((z + half) / sp, 0.0, ns - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := hs[j * ns + i]
	var b := hs[j * ns + i + 1]
	var c := hs[(j + 1) * ns + i]
	var d := hs[(j + 1) * ns + i + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


## 0 trocken, 1 Bach, 2 Fluss (Uferabstand aus TerrainData.shore_png, Sicherheitsabstand 6 m).
func water_at(x: float, z: float) -> int:
	if shore.is_empty():
		return 0
	var i := clampi(int(roundf((x + half) / sp)), 0, ns - 1)
	var j := clampi(int(roundf((z + half) / sp)), 0, ns - 1)
	var k := (j * ns + i) * 4
	if shore[k] >= SHORE_OFF + int(SHORE_ENC * WATER_MARGIN):
		return 0
	return 1 if shore[k + 3] == 255 else 2


func _build_grid() -> void:
	gn = int(td.size_m / CELL)
	var cnt := gn * gn
	gh.resize(cnt)
	wat.resize(cnt)
	blk.resize(cnt)
	_g.resize(cnt)
	_came.resize(cnt)
	_closed.resize(cnt)
	for j in gn:
		for i in gn:
			var p := cell_pos(j * gn + i)
			var k := j * gn + i
			gh[k] = h_at(p.x, p.y)
			wat[k] = water_at(p.x, p.y)
	# Pisten sperren
	for af in td.airfields:
		var c: Vector3 = af.center
		_block_rect(Vector2(c.x, c.z), RUNWAY_KEEP)
	# Sperrlinien hinter den Bachquellen
	for w in td.waters:
		if int(w.kind) != RiverNet.KIND_STREAM:
			continue
		var pts: PackedVector2Array = w.pts
		var dir := (pts[0] - pts[mini(10, pts.size() - 1)]).normalized()
		_block_segment(pts[0], pts[0] + dir * BARRIER_LEN, BARRIER_HW)


func cell_of(p: Vector2) -> int:
	var i := clampi(int((p.x + half) / CELL), 0, gn - 1)
	var j := clampi(int((p.y + half) / CELL), 0, gn - 1)
	return j * gn + i


func cell_pos(c: int) -> Vector2:
	return Vector2(-half + (c % gn + 0.5) * CELL, -half + (c / gn + 0.5) * CELL)


func _block_rect(c: Vector2, hw: Vector2) -> void:
	var a := cell_of(c - hw)
	var b := cell_of(c + hw)
	for j in range(a / gn, b / gn + 1):
		for i in range(a % gn, b % gn + 1):
			blk[j * gn + i] = 1


func _block_segment(a: Vector2, b: Vector2, hw: float) -> void:
	var l := a.distance_to(b)
	var steps := int(l / (CELL * 0.5)) + 1
	for s in steps + 1:
		var p := a.lerp(b, float(s) / steps)
		if absf(p.x) > half - CELL or absf(p.y) > half - CELL:
			break
		var r := int(ceil(hw / CELL))
		var c := cell_of(p)
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				var i := c % gn + di
				var j := c / gn + dj
				if i >= 0 and j >= 0 and i < gn and j < gn and cell_pos(j * gn + i).distance_to(p) <= hw + CELL * 0.5:
					blk[j * gn + i] = 1


## Wasser zwischen zwei Nachbarzellen (Mitte und Viertelpunkte).
func _move_water(a: int, b: int) -> int:
	var w := maxi(wat[a], wat[b])
	if w == 2:
		return 2
	var pa := cell_pos(a)
	var pb := cell_pos(b)
	for t in [0.25, 0.5, 0.75]:
		var p := pa.lerp(pb, t)
		w = maxi(w, water_at(p.x, p.y))
	return w


# --- Wegsuche -----------------------------------------------------------------------------

## A* zwischen Zellen. allow_creek: Bach darf (mit Aufschlag) gekreuzt werden. avoid: gesperrte Zellen.
## targets: wenn nicht leer, endet die Suche an der ersten erreichten Zelle daraus (Heuristik 0).
func astar(s: int, t: int, allow_creek: bool, avoid := {}, targets := {}) -> PackedInt32Array:
	_g.fill(INF)
	_came.fill(-1)
	_closed.fill(0)
	var hf := PackedFloat64Array()
	var hn := PackedInt32Array()
	var tp := cell_pos(t)
	var multi := not targets.is_empty()
	_g[s] = 0.0
	RoadNet._push(hf, hn, 0.0, s)
	var found := -1
	var nb := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	while not hn.is_empty():
		var cur := hn[0]
		RoadNet._pop(hf, hn)
		if _closed[cur] != 0:
			continue
		if (multi and targets.has(cur)) or (not multi and cur == t):
			found = cur
			break
		_closed[cur] = 1
		var ci := cur % gn
		var cj := cur / gn
		for o: Vector2i in nb:
			var ni := ci + o.x
			var nj := cj + o.y
			if ni < 0 or nj < 0 or ni >= gn or nj >= gn:
				continue
			var k := nj * gn + ni
			if _closed[k] != 0 or (blk[k] != 0 and k != t and not targets.has(k)) or avoid.has(k):
				continue
			var d := CELL * (1.4142135 if o.x != 0 and o.y != 0 else 1.0)
			var w := _move_water(cur, k)
			if w == 2 or (w == 1 and not allow_creek):
				continue
			var slope := absf(gh[k] - gh[cur]) / d
			if w == 0 and slope > MAX_SLOPE:
				continue
			var cost := d * (1.0 + 2.0 * minf(slope, MAX_SLOPE) / MAX_SLOPE) + (CREEK_PENALTY_M if w == 1 else 0.0)
			var ng := _g[cur] + cost
			if ng < _g[k]:
				_g[k] = ng
				_came[k] = cur
				var hh := 0.0 if multi else cell_pos(k).distance_to(tp)
				RoadNet._push(hf, hn, ng + hh, k)
	var out := PackedInt32Array()
	if found < 0:
		return out
	var c := found
	while c >= 0:
		out.append(c)
		c = _came[c]
	out.reverse()
	return out


func path_len(cells: PackedInt32Array) -> float:
	var l := 0.0
	for i in range(1, cells.size()):
		l += cell_pos(cells[i - 1]).distance_to(cell_pos(cells[i]))
	return l


# --- Graph --------------------------------------------------------------------------------

func _node_at_cell(c: int, nation: int) -> int:
	if _cell_node.has(c):
		return _cell_node[c]
	var p := cell_pos(c)
	nodes.append(Vector3(p.x, gh[c], p.y))
	node_nation.append(nation)
	_cell_node[c] = nodes.size() - 1
	return nodes.size() - 1


func _add_edge(a: int, b: int, kind: int, extra := {}) -> void:
	if a == b:
		return
	var key := Vector2i(mini(a, b), maxi(a, b))
	if _edge_key.has(key):
		var e: Dictionary = edges[_edge_key[key]]
		if kind < int(e.kind) and int(e.kind) != RoadNet.EdgeKind.BRIDGE and int(e.kind) != RoadNet.EdgeKind.FORD:
			e.kind = kind
			e.speed_kmh = RoadNet.SPEED_KMH[kind]
		return
	var e := {a = a, b = b, kind = kind, width = 5.0 if kind == RoadNet.EdgeKind.ROAD else 4.0,
		speed_kmh = RoadNet.SPEED_KMH[kind], bridge_site = StringName(extra.get("bridge_site", &"")),
		ford_site = StringName(extra.get("ford_site", &""))}
	_edge_key[key] = edges.size()
	edges.append(e)


## Zellweg in den Graphen. Bachquerungen werden zu einer Kante der Art cross_kind (Brücke/Furt).
## Rückgabe: [Knoten vor, Knoten nach] der ersten Querung bzw. [].
func add_path(cells: PackedInt32Array, nation: int, kind: int, cross_kind := RoadNet.EdgeKind.BRIDGE,
		extra := {}) -> Array:
	var crossing := []
	var prev := -1
	var i := 0
	while i < cells.size():
		var c := cells[i]
		if i > 0 and wat[c] == 0 and _move_water(cells[i - 1], c) == 0 or i == 0:
			var n := _node_at_cell(c, nation)
			if prev >= 0:
				_add_edge(prev, n, kind)
			prev = n
			i += 1
			continue
		# Querung: bis zur nächsten trockenen Zelle
		var k := i
		while k < cells.size() - 1 and wat[cells[k]] != 0:
			k += 1
		var n2 := _node_at_cell(cells[k], nation)
		_add_edge(prev, n2, cross_kind, extra)
		if crossing.is_empty():
			crossing = [prev, n2]
		prev = n2
		i = k + 1
	return crossing


func _nearest_node(p: Vector3, nation := -1) -> int:
	var best := -1
	var bd := INF
	for i in nodes.size():
		if nation >= 0 and node_nation[i] != nation and node_nation[i] >= 0:
			continue
		var d := Vector2(nodes[i].x - p.x, nodes[i].z - p.z).length_squared()
		if d < bd:
			bd = d
			best = i
	return best


# --- Standorte -----------------------------------------------------------------------------

## Seite des Hauptflusses (+1/−1) über den nächsten Punkt der Flusslinie.
func river_side(p: Vector2) -> float:
	var rp := td.river
	var bi := 1
	var bd := INF
	for i in range(1, rp.size() - 1):
		var d := rp[i].distance_squared_to(p)
		if d < bd:
			bd = d
			bi = i
	var t := (rp[bi + 1] - rp[bi - 1]).normalized()
	return signf(t.cross(p - rp[bi]))


## Nation, auf deren Flussseite p liegt (Seite ihres Flugplatzes).
func side_nation(p: Vector2) -> int:
	for af in td.airfields:
		if river_side(Vector2(af.center.x, af.center.z)) == river_side(p):
			return int(af.nation)
	return Nations.NONE


func _layout(i: int) -> AirfieldLayout:
	var p := AIRFIELD_LAYOUT_PATH % i
	if ResourceLoader.exists(p):
		return load(p) as AirfieldLayout
	return AirfieldLayout.make_default(i, 1300.0, 60.0)


func _target(type: String, nation: int) -> Dictionary:
	for t in td.targets:
		if t.type == type and int(t.nation) == nation:
			return t
	return {}


func _site(id: String, type: StringName, nation: int, p: Vector2, group: StringName, yaw := 0.0, radius := 40.0) -> Dictionary:
	var s := {id = StringName(id), type = type, nation = nation, pos = Vector3(p.x, h_at(p.x, p.y), p.y), yaw = yaw,
		radius = radius, road_node = -1, group = group, known_at_start = []}
	sites.append(s)
	return s


## Standorte einer Nation; Rückgabe: Knotenpunkte {depot, air, fac, wood, inst}.
func _make_sites(n: int) -> Dictionary:
	var pre := "blue_" if n == Nations.BLUE else "red_"
	var ai := -1
	for i in td.airfields.size():
		if int(td.airfields[i].nation) == n:
			ai = i
	var ac: Vector3 = td.airfields[ai].center
	var a2 := Vector2(ac.x, ac.z)
	var lay := _layout(ai)
	var L := func(v: Vector3) -> Vector2: return a2 + Vector2(v.x, v.z)
	var ind: Vector3 = _target("raffinerie", n).pos
	var i2 := Vector2(ind.x, ind.z)
	var wood: Vector3 = _target("erzmine", n).pos
	var w2 := Vector2(wood.x, wood.z)
	var fab: Vector3 = _target("fabrik", n).pos
	var f2 := Vector2(fab.x, fab.z)
	# Kette (8 Gebäude)
	_site(pre + "lumber_camp", &"lumber_camp", n, w2 + Vector2(-70, 0), &"forest", 0.0, 50.0)
	_site(pre + "sawmill", &"sawmill", n, w2 + Vector2(70, 0), &"forest", 0.0, 40.0)
	_site(pre + "oil_field", &"oil_field", n, i2 + Vector2(-120, 120), &"industry", 0.0, 60.0)
	_site(pre + "refinery", &"refinery", n, i2 + Vector2(-90, -80), &"industry", 0.0, 50.0)
	var depot := _site(pre + "depot", &"depot", n, i2 + Vector2(90, -80), &"industry", 0.0, 40.0)
	_site(pre + "ammo_factory", &"ammo_factory", n, i2 + Vector2(90, 100), &"industry", 0.0, 50.0)
	_site(pre + "aircraft_factory", &"aircraft_factory", n, f2, &"factory", 0.0, 60.0)
	var inst := _site(pre + "institute", &"institute", n, L.call(Vector3(-650, 0, 0)), &"airfield", 0.0, 30.0)
	# Platz-Lager an den M3-Stellen (AirfieldLayout), Unterstände an den Wagen-Stellplätzen (§9)
	_site(pre + "fuel_store", &"fuel_store", n, L.call(lay.fuel_depot), &"airfield", 0.0, 20.0)
	_site(pre + "ammo_bunker", &"ammo_bunker", n, L.call(lay.ammo_bunker), &"airfield", 0.0, 15.0)
	_site(pre + "hangar", &"hangar", n, L.call(lay.hangar), &"airfield", 0.0, 40.0)
	_site(pre + "flak_store", &"flak_store", n, L.call(lay.hangar + Vector3(-80, 0, -60)), &"airfield", 0.0, 12.0)
	_site(pre + "timber_yard", &"timber_yard", n, L.call(lay.hangar + Vector3(-80, 0, 40)), &"airfield", 0.0, 20.0)
	for k in mini(2, lay.vehicle_spawns.size()):
		_site(pre + "revetment_%d" % (k + 1), &"revetment", n, L.call(lay.vehicle_spawns[k]), &"airfield", PI * 0.5, 10.0)
	# Flak (2 Platz, 2 Industrie; 2 weitere über Bauplätze)
	_site(pre + "flak_air_1", &"flak_position", n, L.call(Vector3(160, 0, 300)), &"airfield", 0.0, 8.0)
	_site(pre + "flak_air_2", &"flak_position", n, L.call(Vector3(160, 0, -300)), &"airfield", 0.0, 8.0)
	_site(pre + "flak_ind_1", &"flak_position", n, i2 + Vector2(230, 230), &"industry", 0.0, 8.0)
	_site(pre + "flak_ind_2", &"flak_position", n, i2 + Vector2(-230, -230), &"industry", 0.0, 8.0)
	# Bauplätze (Antwort 7): je 3 am Flugplatz und an der Industrie
	for k in 3:
		_site(pre + "build_air_%d" % (k + 1), &"build_slot", n, L.call(Vector3(-330, 0, 250 - k * 250)), &"airfield", 0.0, 25.0)
	var ind_slots := [Vector2(0, -260), Vector2(280, 0), Vector2(-280, 0)]
	for k in 3:
		_site(pre + "build_ind_%d" % (k + 1), &"build_slot", n, i2 + ind_slots[k], &"industry", 0.0, 25.0)
	# Beobachtungsposten: 5 entlang des Flusses, 2,5 km auf der eigenen Seite
	var rp := td.river
	var picks := 0
	for q in [0.3, 0.4, 0.5, 0.6, 0.7]:
		var idx := clampi(int(q * (rp.size() - 1)), 1, rp.size() - 2)
		var c := rp[idx]
		var t := (rp[idx + 1] - rp[idx - 1]).normalized()
		var nrm := Vector2(-t.y, t.x)
		if side_nation(c + nrm * 2500.0) != n:
			nrm = -nrm
		var p := c + nrm * 2500.0
		for tries in 10:
			if water_at(p.x, p.y) == 0:
				break
			p += nrm * 100.0
		picks += 1
		_site(pre + "post_%d" % picks, &"post_slot", n, p, &"front", 0.0, 10.0)
	return {depot = Vector2(depot.pos.x, depot.pos.z), air = L.call(Vector3(-260, 0, 450)),
		fac = f2, wood = w2, inst = Vector2(inst.pos.x, inst.pos.z), ind = i2}


# --- Straßen -------------------------------------------------------------------------------

func _build_nation_roads(n: int, hub: Dictionary) -> void:
	var pre := "blue_" if n == Nations.BLUE else "red_"
	var R := RoadNet.EdgeKind.ROAD
	var s := cell_of(hub.depot)
	var t := cell_of(hub.air)
	var main := astar(s, t, true)
	if main.is_empty():
		report.append("FEHLER: keine Hauptroute %s" % pre)
		return
	var bridge_id := StringName(pre + "creek_bridge")
	var ford_id := StringName(pre + "ford")
	var cr := add_path(main, n, R, RoadNet.EdgeKind.BRIDGE, {bridge_site = bridge_id})
	if cr.is_empty():
		report.append("WARNUNG: Hauptroute %s kreuzt keinen Bach" % pre)
		return
	var ba: Vector3 = nodes[cr[0]]
	var bb: Vector3 = nodes[cr[1]]
	var bc := (ba + bb) * 0.5
	var yaw := atan2(bb.x - ba.x, bb.z - ba.z)
	var bsite := _site(String(bridge_id), &"creek_bridge", n, Vector2(bc.x, bc.z), &"road", yaw, 20.0)
	bsite.pos.y = (ba.y + bb.y) * 0.5
	var main_len := path_len(main)
	# Furt bachabwärts suchen: Umweg 60–100 % länger (Fahrzeit, Furt 6 km/h).
	var q := water_net.query(bc.x, bc.z)
	if q.is_empty():
		report.append("WARNUNG: Bach an der Brücke %s nicht gefunden" % pre)
		return
	var course: Dictionary = water_net.courses[int(q.course)]
	var pts: PackedVector2Array = course.pts
	var hw: PackedFloat32Array = course.hw
	var seg := int(q.seg)
	var tb: Vector2 = (pts[mini(seg + 1, pts.size() - 1)] - pts[seg]).normalized()
	var side := signf(tb.cross(Vector2(ba.x, ba.z) - Vector2(bc.x, bc.z)))
	var t_main := main_len / (30.0 / 3.6)
	var best := {}
	var best_err := INF
	for dd in range(30, 330, 10):     # 600 m … 6,6 km bachabwärts (20-m-Schritte)
		var k := seg + dd
		if k >= pts.size() - 25:
			break
		var f := pts[k]
		var tf := (pts[k + 1] - pts[k - 1]).normalized()
		var nf := Vector2(-tf.y, tf.x)
		var off := float(hw[k]) + 25.0
		var b_ind := f + nf * side * off
		var b_air := f - nf * side * off
		if water_at(b_ind.x, b_ind.y) != 0 or water_at(b_air.x, b_air.y) != 0:
			continue
		var l1 := astar(s, cell_of(b_ind), false)
		if l1.is_empty():
			continue
		var l2 := astar(cell_of(b_air), t, false)
		if l2.is_empty():
			continue
		var tt := (path_len(l1) + path_len(l2)) / (30.0 / 3.6) + 2.0 * off / (6.0 / 3.6)
		var ratio := tt / t_main
		var err := 0.0 if ratio >= FORD_RATIO_MIN + 0.05 and ratio <= FORD_RATIO_MAX - 0.05 else \
			minf(absf(ratio - FORD_RATIO_MIN - 0.05), absf(ratio - FORD_RATIO_MAX + 0.05))
		if err < best_err:
			best_err = err
			best = {l1 = l1, l2 = l2, f = f, ratio = ratio, yaw = atan2(nf.x, nf.y)}
		if err == 0.0:
			break
	if best.is_empty():
		report.append("WARNUNG: keine Furt für %s" % pre)
		return
	add_path(best.l1, n, R)
	add_path(best.l2, n, R)
	var na := _node_at_cell((best.l1 as PackedInt32Array)[(best.l1 as PackedInt32Array).size() - 1], n)
	var nbn := _node_at_cell((best.l2 as PackedInt32Array)[0], n)
	_add_edge(na, nbn, RoadNet.EdgeKind.FORD, {ford_site = ford_id})
	var fpos: Vector2 = best.f
	var fs := _site(String(ford_id), &"ford", n, fpos, &"road", best.yaw, 20.0)
	fs.pos.y = (nodes[na].y + nodes[nbn].y) * 0.5
	report.append("%s: Hauptroute %.1f km, Bachbrücke bei %s, Furt bei %s, Umweg ×%.2f (Schätzung)" % [
		pre, main_len / 1000.0, Vector2(bc.x, bc.z).round(), fpos.round(), best.ratio])
	# Flugzeugwerk und Holzfäller/Sägewerk anbinden (ohne Bachquerung, an das eigene Netz)
	for key in ["fac", "wood"]:
		_connect(hub[key], n, R)


## Weg von p zum nächsten Knoten des eigenen Netzes (Bach gesperrt); Rückgabe: Erfolg.
func _connect(p: Vector2, n: int, kind: int) -> bool:
	var tg := {}
	for c in _cell_node:
		var ni: int = _cell_node[c]
		if node_nation[ni] == n or node_nation[ni] < 0:
			tg[c] = true
	var sc := cell_of(p)
	if tg.has(sc):
		return true
	var path := astar(sc, sc, false, {}, tg)
	if path.is_empty():
		report.append("WARNUNG: %s (Nation %d) nicht anbindbar" % [p.round(), n])
		return false
	path.reverse()
	add_path(path, n, kind)
	return true


## Flussbrücken: Brückenkante über den Fluss, beide Enden ans Netz der jeweiligen Seite.
func _river_bridges() -> void:
	var k := 0
	for t in td.targets:
		if t.type != "bruecke":
			continue
		k += 1
		var p: Vector3 = t.pos
		var q := water_net.query(p.x, p.z, 0)
		var dir: Vector2 = q.get("dir", Vector2(1, 0)) if not q.is_empty() else Vector2(1, 0)
		var nrm := Vector2(-dir.y, dir.x)
		var ends := []
		for sgn in [1.0, -1.0]:
			var e := Vector2(p.x, p.z)
			for i in 60:
				e += nrm * sgn * 10.0
				if water_at(e.x, e.y) == 0 and water_at(e.x + nrm.x * sgn * 30.0, e.y + nrm.y * sgn * 30.0) == 0:
					break
			ends.append(e + nrm * sgn * 30.0)
		# Seite je Ende: Flussseite des jeweiligen Flugplatzes
		var owner := []
		for e in ends:
			owner.append(side_nation(e))
		var bname := "river_bridge_north" if k == 1 else "river_bridge_south"
		var mid := Vector2(p.x, p.z)
		# Besitz: die Nation, deren Flugplatz näher an der Brückenmitte liegt (Kriegskraft-Gewicht)
		var own := Nations.NONE
		var bd2 := INF
		for af in td.airfields:
			var d2 := Vector2(af.center.x, af.center.z).distance_to(mid)
			if d2 < bd2:
				bd2 = d2
				own = int(af.nation)
		var s := _site(bname, &"river_bridge", own, mid, &"road", atan2(nrm.x, nrm.y), 60.0)
		s.pos.y = p.y + 6.0
		# erst anbinden (sonst gälte das neue Brückenende schon als Netz), dann die Brückenkante
		for i in 2:
			_connect(ends[i], owner[i], RoadNet.EdgeKind.ROAD)
		var n0 := _node_at_cell(cell_of(ends[0]), owner[0])
		var n1 := _node_at_cell(cell_of(ends[1]), owner[1])
		_add_edge(n0, n1, RoadNet.EdgeKind.BRIDGE, {bridge_site = StringName(bname)})


## Stichwege (Feldweg) zu allen übrigen Standorten, die weiter als 120 m vom Netz liegen.
func _spurs(n: int) -> void:
	for s in sites:
		if int(s.nation) != n:
			continue
		var p := Vector2(s.pos.x, s.pos.z)
		var ni := _nearest_node(s.pos, n)
		if ni >= 0 and Vector2(nodes[ni].x, nodes[ni].z).distance_to(p) <= 120.0:
			continue
		# Posten werden zu Fuß versorgt (keine Straße zur Front); Brücken/Furt liegen am Netz.
		if s.type == &"creek_bridge" or s.type == &"ford" or s.type == &"river_bridge" or s.type == &"post_slot":
			continue
		_connect(p, n, RoadNet.EdgeKind.TRACK)


## Knoten mit genau zwei gleichartigen Kanten zusammenlegen, wenn sie fast in einer Linie liegen.
func _simplify() -> void:
	var adj: Array = []
	adj.resize(nodes.size())
	for i in nodes.size():
		adj[i] = []
	for ei in edges.size():
		adj[int(edges[ei].a)].append(ei)
		adj[int(edges[ei].b)].append(ei)
	var dead := {}
	var keep := PackedByteArray()
	keep.resize(nodes.size())
	keep.fill(1)
	var site_nodes := {}
	for v in nodes.size():
		var es: Array = adj[v].filter(func(x): return not dead.has(x))
		if es.size() != 2:
			continue
		var e1: Dictionary = edges[es[0]]
		var e2: Dictionary = edges[es[1]]
		if int(e1.kind) != int(e2.kind) or int(e1.kind) == RoadNet.EdgeKind.BRIDGE or int(e1.kind) == RoadNet.EdgeKind.FORD:
			continue
		var u := int(e1.b) if int(e1.a) == v else int(e1.a)
		var w := int(e2.b) if int(e2.a) == v else int(e2.a)
		if u == w:
			continue
		var pu := Vector2(nodes[u].x, nodes[u].z)
		var pw := Vector2(nodes[w].x, nodes[w].z)
		var pv := Vector2(nodes[v].x, nodes[v].z)
		var l := pu.distance_to(pw)
		if l > 200.0 or l < 1.0:
			continue
		var t := clampf((pv - pu).dot(pw - pu) / (l * l), 0.0, 1.0)
		if pv.distance_to(pu.lerp(pw, t)) > 3.0:
			continue
		if absf(nodes[w].y - nodes[u].y) / l > MAX_SLOPE:
			continue
		if absf(lerpf(nodes[u].y, nodes[w].y, t) - nodes[v].y) > 1.5:
			continue
		# v entfernen: e1 auf u–w umbiegen, e2 tot
		e1.a = u
		e1.b = w
		dead[es[1]] = true
		adj[w].erase(es[1])
		adj[w].append(es[0])
		keep[v] = 0
	# kompaktieren
	var remap := PackedInt32Array()
	remap.resize(nodes.size())
	var nn := PackedVector3Array()
	var nnat := PackedInt32Array()
	for i in nodes.size():
		if keep[i] == 1:
			remap[i] = nn.size()
			nn.append(nodes[i])
			nnat.append(node_nation[i])
		else:
			remap[i] = -1
	var ne: Array[Dictionary] = []
	for ei in edges.size():
		if dead.has(ei):
			continue
		var e: Dictionary = edges[ei]
		e.a = remap[int(e.a)]
		e.b = remap[int(e.b)]
		ne.append(e)
	nodes = nn
	node_nation = nnat
	edges = ne


func _verify() -> void:
	var net := RoadNet.from_dict(td.roads)
	var km := 0.0
	for e in net.edges:
		km += float(e.length) / 1000.0
	report.append("Straßennetz: %d Knoten, %d Kanten, %.1f km, %d Standorte" % [nodes.size(), edges.size(), km, sites.size()])
	for n in [Nations.BLUE, Nations.RED]:
		var pre := "blue_" if n == Nations.BLUE else "red_"
		var dep := -1
		var air := -1
		for s in sites:
			if s.id == StringName(pre + "depot"):
				dep = s.road_node
			if s.id == StringName(pre + "fuel_store"):
				air = s.road_node
		var r := net.route(dep, air)
		var t0 := net.eta(r)
		net.block_bridge(StringName(pre + "creek_bridge"))
		var t1 := net.eta(net.route(dep, air))
		net.block_bridge(StringName(pre + "creek_bridge"), false)
		report.append("%s: Depot → Tanklager %.1f km, %.1f min, ohne Bachbrücke %.1f min (×%.2f)" % [
			pre, r.length_m / 1000.0, t0 / 60.0, t1 / 60.0, t1 / maxf(t0, 1.0)])
