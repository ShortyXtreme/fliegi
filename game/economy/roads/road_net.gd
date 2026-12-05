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


static func from_terrain(td: TerrainData) -> RoadNet:
	return from_dict(td.roads if td != null else {})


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
## TODO Paket 2a: A* (Heuristik Luftlinie / Höchsttempo), deterministische Gleichstände.
func route(_from: int, _to: int, _avoid: PackedInt32Array = PackedInt32Array(), _speed_mul := 1.0) -> Route:
	push_error("RoadNet.route: TODO M4 Paket 2a")
	return Route.new()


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
