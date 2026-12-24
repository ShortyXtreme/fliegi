class_name RoadNet
extends RefCounted
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.2; gehört Strang W, Paket 2a): Straßengraph aus
## TerrainData.roads. route() = A* mit Kantenkosten Länge/Tempo, deterministisch (bei gleichen
## Kosten kleinere Knoten-Id zuerst). Gesperrte Kanten (Brücke zerstört) meidet route();
## ConvoyService plant betroffene Kolonnen binnen 5 s um (EconomyEvents.convoy_event &"rerouted").

enum EdgeKind { ROAD, TRACK, BRIDGE, FORD }
## Tempo je Art (km/h, plan_m4 §6). Kolonne mit Spieler am Steuer +10 %.
const SPEED_KMH := {EdgeKind.ROAD: 30.0, EdgeKind.TRACK: 18.0, EdgeKind.BRIDGE: 15.0, EdgeKind.FORD: 6.0}

var nodes := PackedVector3Array()
## [{a, b, kind, width, speed_kmh, bridge_site, length}]
var edges: Array[Dictionary] = []
## Kante -> gesperrt (Brücke zerstört).
var blocked := {}
## Knoten -> [Kanten-Index …] (aufsteigend).
var _adj: Array = []


static func from_dict(d: Dictionary) -> RoadNet:
	var r := RoadNet.new()
	r.nodes = d.get("nodes", PackedVector3Array())
	for e in d.get("edges", []):
		var ed: Dictionary = (e as Dictionary).duplicate()
		ed["length"] = r.nodes[int(ed.a)].distance_to(r.nodes[int(ed.b)])
		if not ed.has("speed_kmh"):
			ed["speed_kmh"] = SPEED_KMH.get(int(ed.get("kind", EdgeKind.ROAD)), 30.0)
		r.edges.append(ed)
	r._build_adj()
	return r


## M4.7: mit geglättetem Verlauf (RoadShape) – Kolonnen fahren dort, wo die Straße gezeichnet ist.
static func from_terrain(td: TerrainData) -> RoadNet:
	if td == null or td.roads.is_empty():
		return from_dict({})
	var d := td.roads.duplicate()
	d["nodes"] = RoadShape.smooth_nodes(td.roads)
	return from_dict(d)


func _build_adj() -> void:
	_adj.clear()
	_adj.resize(nodes.size())
	for i in nodes.size():
		_adj[i] = PackedInt32Array()
	for ei in edges.size():
		_adj[int(edges[ei].a)].append(ei)
		_adj[int(edges[ei].b)].append(ei)


func neighbors(node: int) -> PackedInt32Array:
	return _adj[node] if node >= 0 and node < _adj.size() else PackedInt32Array()


## Fahrzeit einer Kante (s) bei Kolonnentempo; INF wenn gesperrt.
func edge_time(ei: int, speed_mul := 1.0) -> float:
	if blocked.get(ei, false):
		return INF
	var e := edges[ei]
	return float(e.length) / (float(e.speed_kmh) / 3.6 * speed_mul)


## Kanten mit dieser Brücke sperren bzw. freigeben (Structure-Zustand der Brücke).
## Rückgabe: betroffene Kanten.
func block_bridge(bridge_site: StringName, on := true) -> PackedInt32Array:
	var out := PackedInt32Array()
	for ei in edges.size():
		if edges[ei].get("bridge_site", &"") == bridge_site:
			blocked[ei] = on
			out.append(ei)
	return out


## Nächster Knoten zu einer Weltposition (x/z).
func nearest_node(p: Vector3) -> int:
	var best := -1
	var bd := INF
	for i in nodes.size():
		var d := Vector2(nodes[i].x - p.x, nodes[i].z - p.z).length_squared()
		if d < bd:
			bd = d
			best = i
	return best


## Route von Knoten zu Knoten; avoid = zusätzlich zu meidende Kanten. Leere Route = keine.
## A* mit Kantenkosten = Fahrzeit (Länge / Tempo), Heuristik Luftlinie / Höchsttempo (zulässig).
## Deterministisch: Gleichstände entscheidet die kleinere Knoten-Id, Nachbarn in Kantenreihenfolge.
func route(from: int, to: int, avoid: PackedInt32Array = PackedInt32Array(), speed_mul := 1.0) -> Route:
	var r := Route.new()
	var n := nodes.size()
	if from < 0 or to < 0 or from >= n or to >= n:
		return r
	if from == to:
		r.nodes = PackedInt32Array([from])
		return r
	var vmax := _max_speed() / 3.6 * speed_mul
	var g := PackedFloat64Array()
	g.resize(n)
	g.fill(INF)
	var came := PackedInt32Array()
	came.resize(n)
	came.fill(-1)
	var closed := PackedByteArray()
	closed.resize(n)
	var heap_f := PackedFloat64Array()
	var heap_n := PackedInt32Array()
	g[from] = 0.0
	_push(heap_f, heap_n, _h(from, to, vmax), from)
	while not heap_n.is_empty():
		var cur := heap_n[0]
		_pop(heap_f, heap_n)
		if closed[cur] != 0:
			continue
		if cur == to:
			break
		closed[cur] = 1
		for ei in _adj[cur]:
			if avoid.has(ei):
				continue
			var c := edge_time(ei, speed_mul)
			if c == INF:
				continue
			var e := edges[ei]
			var nb := int(e.b) if int(e.a) == cur else int(e.a)
			if closed[nb] != 0:
				continue
			var ng := g[cur] + c
			if ng < g[nb] - 1e-9 or (absf(ng - g[nb]) <= 1e-9 and came[nb] >= 0 and cur < _other(came[nb], nb)):
				g[nb] = ng
				came[nb] = ei
				_push(heap_f, heap_n, ng + _h(nb, to, vmax), nb)
	if g[to] == INF:
		return r
	var ns := PackedInt32Array([to])
	var es := PackedInt32Array()
	var k := to
	while k != from:
		var ei := came[k]
		es.append(ei)
		k = _other(ei, k)
		ns.append(k)
	ns.reverse()
	es.reverse()
	r.nodes = ns
	r.edges = es
	for ei in es:
		r.length_m += float(edges[ei].length)
	return r


func _other(ei: int, node: int) -> int:
	var e := edges[ei]
	return int(e.b) if int(e.a) == node else int(e.a)


func _h(a: int, b: int, vmax: float) -> float:
	var d := Vector2(nodes[a].x - nodes[b].x, nodes[a].z - nodes[b].z).length()
	return d / maxf(vmax, 0.1)


var _vmax_cache := -1.0


func _max_speed() -> float:
	if _vmax_cache < 0.0:
		_vmax_cache = 1.0
		for e in edges:
			_vmax_cache = maxf(_vmax_cache, float(e.speed_kmh))
	return _vmax_cache


## Binärer Heap (Priorität, dann Knoten-Id) – deterministisch.
static func _less(fa: float, na: int, fb: float, nb: int) -> bool:
	return fa < fb or (fa == fb and na < nb)


static func _push(hf: PackedFloat64Array, hn: PackedInt32Array, f: float, node: int) -> void:
	hf.append(f)
	hn.append(node)
	var i := hf.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if not _less(hf[i], hn[i], hf[p], hn[p]):
			break
		var tf := hf[i]
		hf[i] = hf[p]
		hf[p] = tf
		var tn := hn[i]
		hn[i] = hn[p]
		hn[p] = tn
		i = p


static func _pop(hf: PackedFloat64Array, hn: PackedInt32Array) -> void:
	var last := hf.size() - 1
	hf[0] = hf[last]
	hn[0] = hn[last]
	hf.resize(last)
	hn.resize(last)
	var i := 0
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < last and _less(hf[l], hn[l], hf[m], hn[m]):
			m = l
		if r < last and _less(hf[r], hn[r], hf[m], hn[m]):
			m = r
		if m == i:
			break
		var tf := hf[i]
		hf[i] = hf[m]
		hf[m] = tf
		var tn := hn[i]
		hn[i] = hn[m]
		hn[m] = tn
		i = m


## Kanten einer Route, die gerade gesperrt sind (ab Kante from_edge_index).
func blocked_on(r: Route, from_edge_index := 0) -> bool:
	for i in range(maxi(from_edge_index, 0), r.edges.size()):
		if blocked.get(r.edges[i], false):
			return true
	return false


## Fahrzeit einer Kante (s) für ein Fahrzeug (Länge / Tempo), ohne Sperre.
func edge_speed(ei: int, speed_mul := 1.0) -> float:
	return float(edges[ei].speed_kmh) / 3.6 * speed_mul


func eta(r: Route, speed_mul := 1.0) -> float:
	var t := 0.0
	for ei in r.edges:
		t += edge_time(ei, speed_mul)
	return t


func to_dict() -> Dictionary:
	var es := []
	for e in edges:
		var c := (e as Dictionary).duplicate()
		c.erase("length")
		es.append(c)
	return {nodes = nodes, edges = es}
