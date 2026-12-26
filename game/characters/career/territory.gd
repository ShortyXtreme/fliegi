class_name Territory
extends RefCounted
## Piloten-Karriere: Wem gehört ein Ort, und wie weit liegt er hinter der Front? Deterministisch aus den Sim-Positionen
## der Gebäude beider Nationen (Economy): Die Front ist die Mittelsenkrechte zwischen den nächsten eigenen und
## fremden Anlagen (Voronoi-Grenze). behind_m = (Abstand zur nächsten eigenen − Abstand zur nächsten fremden) / 2 aus
## Sicht des Besitzers – positiv = so weit im Gebiet der anderen Nation.


## Nation, deren Anlagen am nächsten liegen (Nations.NONE ohne Wirtschaft).
static func owner_at(pos: Vector3) -> int:
	var best := Nations.NONE
	var bd := INF
	for n in Nations.COUNT:
		var d := nearest(n, pos)
		if d < bd:
			bd = d
			best = n
	return best


static func nearest(nation: int, pos: Vector3) -> float:
	var eco := Economy.current
	if eco == null or eco.nation(nation) == null:
		return INF
	var best := INF
	for s: Structure in eco.nation(nation).structures:
		best = minf(best, Vector2(s.position.x - pos.x, s.position.z - pos.z).length())
	return best


## Wie weit (m) liegt pos für Nation n hinter der Front im Feindgebiet? ≤ 0 = eigenes Gebiet.
static func behind_m(nation: int, pos: Vector3) -> float:
	var own := nearest(nation, pos)
	var other := INF
	for k in Nations.COUNT:
		if k != nation:
			other = minf(other, nearest(k, pos))
	if own == INF or other == INF:
		return -1.0
	return (own - other) * 0.5
