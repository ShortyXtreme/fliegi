class_name AnnexPaths
extends RefCounted
## KI-Mitspieler K2 (docs/ki_mitspieler_plan.md §5.1): Wege im Büro-Anbau (Gefechtsstand-lokal, waagerecht x/z).
## Sichtgraph aus festen Gangpunkten (Ring um den Lagetisch, Gänge vor den Pultreihen, Tür) und den Endpunkten; eine
## Kante gilt, wenn die Strecke keine um CLEAR aufgeblasene Hindernisbox schneidet (Gefechtsstand.solid_boxes + Bank).
## Boxen, in denen ein Endpunkt selbst liegt (Stuhl am Pult, Bank, Tafelplatz), zählen für dessen Kanten nicht.
## Dijkstra über ≤ 30 Knoten, feste Knotenreihenfolge → deterministisch. Nur Darstellung (die Sim-Uhr rechnet mit
## CrewSpots.travel_s).

const CLEAR := 0.33
## Gangpunkte (x, z).
const NODES := [
	Vector2(0.0, 9.7), Vector2(0.0, 11.3), Vector2(-3.0, 11.5), Vector2(3.0, 11.5), Vector2(-3.0, 14.3), Vector2(3.0, 14.3),
	Vector2(-3.0, 16.45), Vector2(3.0, 16.45), Vector2(0.0, 12.55), Vector2(0.0, 16.4), Vector2(-6.6, 11.7),
	Vector2(-6.6, 14.3), Vector2(-6.6, 16.5), Vector2(6.6, 11.7), Vector2(6.6, 14.3), Vector2(6.6, 16.5),
	Vector2(-5.2, 16.5), Vector2(-1.5, 17.55), Vector2(-5.75, 17.4), Vector2(1.8, 10.6), Vector2(-1.5, 12.4),
	Vector2(1.5, 12.4), Vector2(-1.5, 16.2), Vector2(1.5, 16.2),
]

## [Mitte (Vector2), halbe Größe (Vector2)]
var boxes: Array = []
## Sichtbarkeit Gangpunkt i ↔ j (einmal berechnet, Hindernisse sind fest).
var _vis: Array = []
## Diagnose: Strecken-Prüfungen insgesamt.
var checks := 0


## boxes3d: [[Mitte Vector3, Größe Vector3], …] (Gefechtsstand-lokal). Nur Boxen bis Kopfhöhe zählen.
func _init(boxes3d: Array = []) -> void:
	for b in boxes3d:
		var c: Vector3 = b[0]
		var s: Vector3 = b[1]
		if c.y - s.y * 0.5 > 1.9:
			continue
		boxes.append([Vector2(c.x, c.z), Vector2(s.x, s.z) * 0.5])
	# Bank vor der Einsatztafel (ohne eigene Kollision)
	var dp: Vector3 = Workplaces.DESK_POS[Workplaces.PILOTS]
	boxes.append([Vector2(dp.x, dp.z - 1.6), Vector2(1.25, 0.22)])


func _inside(p: Vector2, b: Array, pad: float) -> bool:
	var c: Vector2 = b[0]
	var h: Vector2 = b[1] + Vector2(pad, pad)
	return absf(p.x - c.x) <= h.x and absf(p.y - c.y) <= h.y


## Strecke a→b frei? Boxen, die einen der Endpunkte enthalten, werden übergangen.
func clear(a: Vector2, b: Vector2) -> bool:
	checks += 1
	for bx in boxes:
		if _inside(a, bx, CLEAR) or _inside(b, bx, CLEAR):
			continue
		if _seg_hits(a, b, bx[0], bx[1] + Vector2(CLEAR, CLEAR)):
			return false
	return true


static func _seg_hits(a: Vector2, b: Vector2, c: Vector2, h: Vector2) -> bool:
	# Slab-Test Strecke gegen achsparallele Box
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for ax in 2:
		var p := a[ax] - c[ax]
		var dv := d[ax]
		if absf(dv) < 1e-6:
			if absf(p) > h[ax]:
				return false
			continue
		var ta := (-h[ax] - p) / dv
		var tb := (h[ax] - p) / dv
		if ta > tb:
			var tt := ta
			ta = tb
			tb = tt
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return false
	return true


## Weg (Gefechtsstand-lokal, y = 0) von a nach b. Ohne freien Weg: direkte Linie.
func find_path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var pa := Vector2(a.x, a.z)
	var pb := Vector2(b.x, b.z)
	var out := PackedVector3Array()
	if clear(pa, pb):
		out.append(Vector3(b.x, 0, b.z))
		return out
	var pts: Array = [pa, pb]
	pts.append_array(NODES)
	var n := pts.size()
	prepare()
	# Sichtbarkeit der Endpunkte zu allen Punkten (je einmal)
	var ve := [PackedByteArray(), PackedByteArray()]
	for e in 2:
		ve[e].resize(n)
		for v in n:
			ve[e][v] = 1 if v != e and clear(pts[e], pts[v]) else 0
	return _dijkstra(pts, ve, b)


## Sichtgraph der Gangpunkte (einmal).
func prepare() -> void:
	if _vis.is_empty():
		for i in NODES.size():
			var row := PackedByteArray()
			row.resize(NODES.size())
			for j in NODES.size():
				row[j] = 1 if j < i and _vis[j][i] == 1 else (1 if j != i and j > i and clear(NODES[i], NODES[j]) else 0)
			_vis.append(row)


func _dijkstra(pts: Array, ve: Array, b: Vector3) -> PackedVector3Array:
	var n := pts.size()
	var out := PackedVector3Array()
	var dist := []
	var prev := []
	var done := []
	for i in n:
		dist.append(INF)
		prev.append(-1)
		done.append(false)
	dist[0] = 0.0
	for _k in n:
		var u := -1
		var best := INF
		for i in n:
			if not done[i] and float(dist[i]) < best:
				best = dist[i]
				u = i
		if u < 0 or u == 1:
			break
		done[u] = true
		for v in n:
			if done[v] or v == u:
				continue
			var vis := false
			if u < 2:
				vis = ve[u][v] == 1
			elif v < 2:
				vis = ve[v][u] == 1
			else:
				vis = _vis[u - 2][v - 2] == 1
			if not vis:
				continue
			var nd: float = float(dist[u]) + (pts[u] as Vector2).distance_to(pts[v])
			if nd < float(dist[v]) - 1e-6:
				dist[v] = nd
				prev[v] = u
	if prev[1] < 0:
		out.append(Vector3(b.x, 0, b.z))
		return out
	var chain: Array = []
	var cur := 1
	while cur > 0:
		chain.push_front(cur)
		cur = prev[cur]
	for i in chain:
		var p: Vector2 = pts[i]
		out.append(Vector3(p.x, 0, p.y))
	return out


static func path_length(from: Vector3, path: PackedVector3Array) -> float:
	var l := 0.0
	var p := from
	for q in path:
		l += Vector2(p.x - q.x, p.z - q.z).length()
		p = q
	return l
