class_name RoadShape
extends RefCounted
## M4.7 (Feedback M4.6 „Straße zu eckig“): Die Straßen kommen als A*-Weg auf einem 50-m-Raster aus der
## Kartenplanung (Zickzack, 45°-Knicke). Hier wird der Verlauf geglättet – an genau einer Stelle für Sim
## (RoadNet.from_terrain: Kolonnen fahren den geglätteten Weg) und Darstellung (RoadsVisual: Spline durch
## dieselben Punkte). Verschoben werden nur Zwischenpunkte (zwei Straßen-/Feldwegkanten); Kreuzungen,
## Enden, Brücken und Furten bleiben liegen. Rein rechnerisch und deterministisch.

const ITERATIONS := 14
const HEIGHT_ITERATIONS := 40
## Größte Verschiebung eines Punktes gegenüber dem geplanten Weg (m) – bleibt trocken (Uferabstand).
const MAX_SHIFT := 22.0


static func _open_kind(kind: int) -> bool:
	return kind == RoadNet.EdgeKind.ROAD or kind == RoadNet.EdgeKind.TRACK


## Geglättete Knotenlagen (gleiche Reihenfolge wie roads.nodes).
static func smooth_nodes(roads: Dictionary) -> PackedVector3Array:
	var nodes: PackedVector3Array = roads.get("nodes", PackedVector3Array())
	var adj := adjacency(roads)
	var edges: Array = roads.get("edges", [])
	var inner := []   # [Knoten, Nachbar a, Nachbar b]
	for v in nodes.size():
		var es: Array = adj[v]
		if es.size() != 2:
			continue
		var e1: Dictionary = edges[es[0]]
		var e2: Dictionary = edges[es[1]]
		if not _open_kind(int(e1.get("kind", 0))) or not _open_kind(int(e2.get("kind", 0))):
			continue
		inner.append([v, other(e1, v), other(e2, v)])
	var cur := nodes.duplicate()
	for it in ITERATIONS:
		var nxt := cur.duplicate()
		for t in inner:
			var v: int = t[0]
			var p: Vector3 = cur[v].lerp((cur[t[1]] + cur[t[2]]) * 0.5, 0.5)
			var da := Vector2(p.x - cur[t[1]].x, p.z - cur[t[1]].z).length()
			var db := Vector2(p.x - cur[t[2]].x, p.z - cur[t[2]].z).length()
			p.y = lerpf(cur[v].y, lerpf(cur[t[1]].y, cur[t[2]].y, da / maxf(da + db, 0.01)), 0.5)
			var d := Vector2(p.x - nodes[v].x, p.z - nodes[v].z)
			if d.length() > MAX_SHIFT:
				d = d.normalized() * MAX_SHIFT
				p.x = nodes[v].x + d.x
				p.z = nodes[v].z + d.y
			nxt[v] = p
		cur = nxt
	# Höhen (nur Sim: Lkw-Ziele, Steigung) getrennt ausgleichen: gleichmäßige Steigung zwischen den Festpunkten
	for it in HEIGHT_ITERATIONS:
		for t in inner:
			var p: Vector3 = cur[t[0]]
			var a: Vector3 = cur[t[1]]
			var b: Vector3 = cur[t[2]]
			var da := Vector2(p.x - a.x, p.z - a.z).length()
			var db := Vector2(p.x - b.x, p.z - b.z).length()
			p.y = lerpf(p.y, lerpf(a.y, b.y, da / maxf(da + db, 0.01)), 0.5)
			cur[t[0]] = p
	return cur


static func adjacency(roads: Dictionary) -> Array:
	var n := (roads.get("nodes", PackedVector3Array()) as PackedVector3Array).size()
	var adj: Array = []
	adj.resize(n)
	for i in n:
		adj[i] = []
	var edges: Array = roads.get("edges", [])
	for ei in edges.size():
		adj[int(edges[ei].a)].append(ei)
		adj[int(edges[ei].b)].append(ei)
	return adj


static func other(e: Dictionary, v: int) -> int:
	return int(e.b) if int(e.a) == v else int(e.a)


## Straßenzüge für die Darstellung: zusammenhängende Kanten gleicher Art und Breite (ohne Brücken und
## Furten). Je Zug {pts: PackedVector3Array (geglättet, mit je einem Führungspunkt vorn und hinten für
## die Spline-Tangente), kind, width}.
static func chains(roads: Dictionary) -> Array[Dictionary]:
	var nodes := smooth_nodes(roads)
	var adj := adjacency(roads)
	var edges: Array = roads.get("edges", [])
	var used := {}
	var out: Array[Dictionary] = []
	# zuerst von Enden/Kreuzungen aus, dann übrige Ringe
	for pass_i in 2:
		for start in edges.size():
			var e: Dictionary = edges[start]
			if used.has(start) or not _open_kind(int(e.get("kind", 0))):
				continue
			var from := -1
			for v in [int(e.a), int(e.b)]:
				if pass_i == 1 or not _continues(edges, adj, v, start):
					from = v
					break
			if from < 0:
				continue
			var ids := PackedInt32Array([from])
			var ei := start
			var v := from
			while ei >= 0:
				used[ei] = true
				v = other(edges[ei], v)
				ids.append(v)
				var nxt := -1
				if _continues(edges, adj, v, ei):
					var es: Array = adj[v]
					nxt = es[1] if es[0] == ei else es[0]
					if used.has(nxt):
						nxt = -1
				ei = nxt
			var pts := PackedVector3Array([_guide(nodes, edges, adj, ids[0], ids[1])])
			for id in ids:
				pts.append(nodes[id])
			pts.append(_guide(nodes, edges, adj, ids[ids.size() - 1], ids[ids.size() - 2]))
			out.append({pts = pts, kind = int(e.get("kind", 0)), width = float(e.get("width", 4.0))})
	return out


static func _continues(edges: Array, adj: Array, v: int, ei: int) -> bool:
	var es: Array = adj[v]
	if es.size() != 2:
		return false
	var o: Dictionary = edges[es[1] if es[0] == ei else es[0]]
	return int(o.get("kind", 0)) == int(edges[ei].get("kind", 0)) \
		and is_equal_approx(float(o.get("width", 4.0)), float(edges[ei].get("width", 4.0)))


## Führungspunkt jenseits des Zug-Endes: in Richtung einer anschließenden Brücke, sonst gespiegelt.
static func _guide(nodes: PackedVector3Array, edges: Array, adj: Array, end: int, inward: int) -> Vector3:
	for ei in adj[end]:
		var k := int(edges[ei].get("kind", 0))
		if k == RoadNet.EdgeKind.BRIDGE or k == RoadNet.EdgeKind.FORD:
			return nodes[other(edges[ei], end)]
	return nodes[end] * 2.0 - nodes[inward]


## Abtastung eines Zugs als zentripetaler Catmull-Rom-Spline, Punktabstand etwa step (m).
static func spline(pts: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(1, pts.size() - 2):
		var p0 := pts[i - 1]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[i + 2]
		var len := Vector2(p2.x - p1.x, p2.z - p1.z).length()
		if len < 0.1:
			continue
		var t1 := maxf(sqrt(p0.distance_to(p1)), 0.1)
		var t2 := t1 + maxf(sqrt(p1.distance_to(p2)), 0.1)
		var t3 := t2 + maxf(sqrt(p2.distance_to(p3)), 0.1)
		var n := maxi(int(ceil(len / step)), 1)
		for k in n:
			var t := lerpf(t1, t2, float(k) / n)
			var a1 := p0.lerp(p1, t / t1)
			var a2 := p1.lerp(p2, (t - t1) / (t2 - t1))
			var a3 := p2.lerp(p3, (t - t2) / (t3 - t2))
			var b1 := a1.lerp(a2, t / t2)
			var b2 := a2.lerp(a3, (t - t1) / (t3 - t1))
			out.append(b1.lerp(b2, (t - t1) / (t2 - t1)))
	if pts.size() >= 3:
		out.append(pts[pts.size() - 2])
	return out
