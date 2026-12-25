class_name RiverNet
extends RefCounted
## M3.8: Gewässernetz (Hauptfluss + Bäche) als Mittellinien mit Wasserspiegel und halber
## Wasserbreite je Punkt. Erzeugt von TerrainGenerator, gespeichert in TerrainData.waters,
## zur Laufzeit von TerrainWorld (Wasserflächen, Abfragen über WorldGround), VegetationGen
## (nichts im Wasser, Ufergehölz) und den Tests genutzt.
## Koordinaten: Gelände (Kartenmitte 0). Punkte laufen flussabwärts.
##
## Ein Lauf: {name, kind (KIND_RIVER | KIND_STREAM), pts: PackedVector2Array,
##   level: PackedFloat32Array (Wasserspiegel m), hw: PackedFloat32Array (halbe Wasserbreite m),
##   flow: float (Strömung m/s), into: int (Index des Laufs, in den er mündet, -1 = keiner)}
## Die Wasserkante liegt dort, wo das Gelände den Wasserspiegel schneidet; das Profil im
## Generator ist so gebaut, dass das bei Abstand hw zur Mittellinie geschieht.

enum { KIND_RIVER, KIND_STREAM }
const BUCKET := 200.0
## Abfrageradius: weiter als das von einem Segment entfernt gilt „kein Gewässer in der Nähe“.
const REACH := 160.0

var courses: Array[Dictionary] = []
var _half := 20000.0
var _nb := 0
var _buckets: Array = []   # je Zelle PackedInt32Array [kurs, segment, kurs, segment, …]


static func from_data(waters: Array, size_m: float) -> RiverNet:
	var n := RiverNet.new()
	for w in waters:
		n.courses.append(w)
	n.build_index(size_m)
	return n


func build_index(size_m: float) -> void:
	_half = size_m * 0.5
	_nb = int(ceil(size_m / BUCKET))
	_buckets.clear()
	_buckets.resize(_nb * _nb)
	for ci in courses.size():
		var pts: PackedVector2Array = courses[ci].pts
		var cum := PackedFloat32Array([0.0])
		for si in pts.size() - 1:
			cum.append(cum[si] + pts[si].distance_to(pts[si + 1]))
		courses[ci]["cum"] = cum
		for si in pts.size() - 1:
			var a := pts[si]
			var b := pts[si + 1]
			var i0 := _bi(minf(a.x, b.x) - REACH)
			var i1 := _bi(maxf(a.x, b.x) + REACH)
			var j0 := _bi(minf(a.y, b.y) - REACH)
			var j1 := _bi(maxf(a.y, b.y) + REACH)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					var k := j * _nb + i
					if _buckets[k] == null:
						_buckets[k] = PackedInt32Array()
					var arr: PackedInt32Array = _buckets[k]
					arr.append(ci)
					arr.append(si)
					_buckets[k] = arr


func _bi(v: float) -> int:
	return clampi(int(floor((v + _half) / BUCKET)), 0, _nb - 1)


## Nächster Lauf an (x, z) (Gelände-Koordinaten), nur innerhalb REACH.
## Ergebnis leer oder {course, seg, t, dist (zur Mittellinie), edge (dist − hw, < 0 = im
## Wasser), level, hw, dir (Vector2 flussabwärts), s (Laufmeter ab Quelle, genähert)}.
func query(x: float, z: float, only_course := -1) -> Dictionary:
	if _nb == 0:
		return {}
	var arr = _buckets[_bi(z) * _nb + _bi(x)]
	if arr == null:
		return {}
	var p := Vector2(x, z)
	var best := INF
	var bc := -1
	var bs := -1
	var bt := 0.0
	var list: PackedInt32Array = arr
	for k in range(0, list.size(), 2):
		var ci := list[k]
		if only_course >= 0 and ci != only_course:
			continue
		var si := list[k + 1]
		var pts: PackedVector2Array = courses[ci].pts
		var a := pts[si]
		var ab := pts[si + 1] - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0) if l2 > 1e-6 else 0.0
		var hw: float = lerpf(courses[ci].hw[si], courses[ci].hw[si + 1], t)
		# nach Wasserkante vergleichen (breiter Fluss gewinnt an der Mündung)
		var e := p.distance_to(a + ab * t) - hw
		if e < best:
			best = e
			bc = ci
			bs = si
			bt = t
	if bc < 0:
		return {}
	var c: Dictionary = courses[bc]
	var cp: PackedVector2Array = c.pts
	var a2 := cp[bs]
	var b2 := cp[bs + 1]
	var hw2: float = lerpf(c.hw[bs], c.hw[bs + 1], bt)
	var d := p.distance_to(a2.lerp(b2, bt))
	if d > REACH:
		return {}
	return {"course": bc, "seg": bs, "t": bt, "dist": d, "edge": d - hw2,
		"level": lerpf(c.level[bs], c.level[bs + 1], bt), "hw": hw2,
		"dir": (b2 - a2).normalized(), "s": lerpf(c.cum[bs], c.cum[bs + 1], bt)}


## Wasserspiegel an (x, z), wenn der Punkt im Wasserlauf liegt (Abstand < hw), sonst NAN.
## Ob dort wirklich Wasser steht, entscheidet zusätzlich die Bodenhöhe (water_depth).
func level_at(x: float, z: float) -> float:
	var q := query(x, z)
	if q.is_empty() or float(q.edge) >= 0.0:
		return NAN
	return q.level


## Wasserkanten-Abstand (m, < 0 im Wasser), INF wenn kein Gewässer in der Nähe.
func edge_dist(x: float, z: float) -> float:
	var q := query(x, z)
	return INF if q.is_empty() else float(q.edge)


func course_count(kind := -1) -> int:
	var n := 0
	for c in courses:
		if kind < 0 or int(c.kind) == kind:
			n += 1
	return n


## Gesamtlänge eines Laufs (m).
func course_length(ci: int) -> float:
	var cum: PackedFloat32Array = courses[ci].cum
	return cum[cum.size() - 1]


## Grafik-Reste: Mittellinie eines Laufs für Karten – Bäche als Spline wie die Wasserfläche (RiverWater).
static func map_line(c: Dictionary, step := 10.0) -> PackedVector2Array:
	var pts: PackedVector2Array = c.pts
	if int(c.get("kind", 0)) != KIND_STREAM or pts.size() < 3:
		return pts
	var out := PackedVector2Array()
	var last := pts.size() - 1
	for i in last:
		var p0 := pts[maxi(i - 1, 0)]
		var p3 := pts[mini(i + 2, last)]
		var n := maxi(int(ceil(pts[i].distance_to(pts[i + 1]) / step)), 1)
		for k in n:
			out.append(pts[i].cubic_interpolate(pts[i + 1], p0, p3, float(k) / n))
	out.append(pts[last])
	return out


## Grafik-Reste (Rautenmuster am Bachufer): Nachschlage-Texturen für den Gelände-Shader, damit er den
## Abstand zur Bach-Kante je Bildpunkt exakt rechnet, statt ihn aus dem 19,5-m-Raster zu interpolieren.
## Liefert {idx: Image (RG8, je Höhenpunkt: Nummer des nächsten Bach-Segments, 0 = keins), seg: Image (RGBAF,
## je Segment 2 Texel: ax, az, bx, bz | halbe Breite bei a, bei b; 1024 Segmente je Zeile), count}.
## Aufeinanderfolgende Nummern sind Nachbarn; zwischen zwei Läufen liegt eine leere Nummer.
func creek_lookup(samples: int, size_m: float, margin := 30.0) -> Dictionary:
	var sp := size_m / float(samples - 1)
	var half := size_m * 0.5
	var segs := PackedFloat32Array()
	segs.resize(8)   # Nummer 0: leer
	segs.fill(-1.0)
	var idx := PackedByteArray()
	idx.resize(samples * samples * 2)
	var best := PackedFloat32Array()
	best.resize(samples * samples)
	best.fill(INF)
	var count := 1
	for c in courses:
		if int(c.kind) != KIND_STREAM:
			continue
		var pts: PackedVector2Array = c.pts
		var hws: PackedFloat32Array = c.hw
		var line := map_line(c, 10.0)
		var hw_line := PackedFloat32Array()
		for i in pts.size() - 1:
			var n := maxi(int(ceil(pts[i].distance_to(pts[i + 1]) / 10.0)), 1)
			for k in n:
				hw_line.append(lerpf(hws[i], hws[i + 1], float(k) / n))
		hw_line.append(hws[pts.size() - 1])
		for i in line.size() - 1:
			if count >= 65534:
				break
			var a := line[i]
			var b := line[i + 1]
			var ha := hw_line[i]
			var hb := hw_line[i + 1]
			segs.append_array([a.x, a.y, b.x, b.y, ha, hb, 0.0, 0.0])
			var r := maxf(ha, hb) + margin
			var x0 := maxi(int(ceil((minf(a.x, b.x) - r + half) / sp)), 0)
			var x1 := mini(int(floor((maxf(a.x, b.x) + r + half) / sp)), samples - 1)
			var z0 := maxi(int(ceil((minf(a.y, b.y) - r + half) / sp)), 0)
			var z1 := mini(int(floor((maxf(a.y, b.y) + r + half) / sp)), samples - 1)
			var ab := b - a
			var l2 := maxf(ab.length_squared(), 0.0001)
			for z in range(z0, z1 + 1):
				for x in range(x0, x1 + 1):
					var p := Vector2(x * sp - half, z * sp - half)
					var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
					var d := p.distance_to(a + ab * t) - lerpf(ha, hb, t)
					var k := z * samples + x
					if d < margin and d < best[k]:
						best[k] = d
						idx[k * 2] = count & 255
						idx[k * 2 + 1] = count >> 8
			count += 1
		segs.append_array([-1.0, -1.0, -1.0, -1.0, -1.0, -1.0, 0.0, 0.0])
		count += 1
	var rows := (count + 1023) / 1024
	segs.resize(rows * 1024 * 8)
	return {idx = Image.create_from_data(samples, samples, false, Image.FORMAT_RG8, idx),
		seg = Image.create_from_data(2048, rows, false, Image.FORMAT_RGBAF, segs.to_byte_array()), count = count}
