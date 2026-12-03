extends RefCounted
## M3.16 (Durchsicht S11): Referenz = Wegsuche von GroundNav im Stand vor der Beschleunigung
## (wörtlich übernommen). test_ground_nav.gd::test_fast_path_identical vergleicht die schnelle
## Fassung damit auf vielen Zufallslagen bitgenau. Nicht im Spiel verwenden.


static func dist_to(o: PackedFloat32Array, x: float, z: float) -> float:
	var dx := x - o[0]
	var dz := z - o[1]
	if o[6] > 0.0:
		return sqrt(dx * dx + dz * dz) - o[6]
	var lx := absf(dx * o[2] + dz * o[3]) - o[4]
	var lz := absf(-dx * o[3] + dz * o[2]) - o[5]
	if lx < 0.0 and lz < 0.0:
		return maxf(lx, lz)
	return Vector2(maxf(lx, 0.0), maxf(lz, 0.0)).length()


static func min_dist(obs: Array, x: float, z: float) -> float:
	var best := INF
	for o in obs:
		best = minf(best, dist_to(o, x, z))
	return best


static func segment_free(obs: Array, a: Vector3, b: Vector3, clear: float, skip_end := 0.0) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var l := d.length() - skip_end
	if l <= 0.0:
		return true
	var n := int(ceil(l / 0.4))
	for i in n + 1:
		var t := (l * i / maxf(n, 1)) / maxf(d.length(), 1e-6)
		if min_dist(obs, a.x + d.x * t, a.z + d.y * t) < clear:
			return false
	return true


static func _find_path(obs: Array, from: Vector3, to: Vector3, clear: float) -> PackedVector3Array:
	if segment_free(obs, from, to, clear):
		return PackedVector3Array([to])
	var lo := Vector2(minf(from.x, to.x), minf(from.z, to.z)) - Vector2(GroundNav.MARGIN, GroundNav.MARGIN)
	var hi := Vector2(maxf(from.x, to.x), maxf(from.z, to.z)) + Vector2(GroundNav.MARGIN, GroundNav.MARGIN)
	var cell := maxf(GroundNav.MIN_CELL, maxf(hi.x - lo.x, hi.y - lo.y) / GroundNav.MAX_CELLS)
	var nx := int(ceil((hi.x - lo.x) / cell)) + 1
	var nz := int(ceil((hi.y - lo.y) / cell)) + 1
	var cls := PackedByteArray()
	cls.resize(nx * nz)
	cls.fill(0)
	for o: PackedFloat32Array in obs:
		var ext: float = (o[6] if o[6] > 0.0 else absf(o[2]) * o[4] + absf(o[3]) * o[5] + absf(o[3]) * o[4] + absf(o[2]) * o[5]) + clear
		var x0 := maxi(0, int(floor((o[0] - ext - lo.x) / cell)))
		var x1 := mini(nx - 1, int(ceil((o[0] + ext - lo.x) / cell)))
		var z0 := maxi(0, int(floor((o[1] - ext - lo.y) / cell)))
		var z1 := mini(nz - 1, int(ceil((o[1] + ext - lo.y) / cell)))
		for iz in range(z0, z1 + 1):
			for ix in range(x0, x1 + 1):
				var k := iz * nx + ix
				if cls[k] == 2:
					continue
				var dd := dist_to(o, lo.x + ix * cell, lo.y + iz * cell)
				if dd < 0.0:
					cls[k] = 2
				elif dd < clear:
					cls[k] = 1
	var s := _cell_of(from, lo, cell, nx, nz)
	var g := _cell_of(to, lo, cell, nx, nz)
	# Ziel im Saum: nächstgelegene freie Stelle (≤ GroundNav.GOAL_SEARCH m) als Ziel
	var goal_free := cls[g] == 0 and min_dist(obs, to.x, to.z) >= clear * 0.5
	var end_p = null
	if not goal_free:
		end_p = free_near(obs, to, clear, from)
		if end_p != null:
			g = _cell_of(end_p, lo, cell, nx, nz)
	var cells := _astar(cls, nx, nz, s, g)
	if cells.is_empty():
		return PackedVector3Array([to])
	if not goal_free and end_p == null:
		var last := -1
		for i in range(cells.size() - 1, -1, -1):
			if cls[cells[i]] == 0:
				last = i
				break
		if last < 0:
			return PackedVector3Array([to])
		cells = cells.slice(0, last + 1)
	# Glätten: von jedem Anker so weit wie möglich geradeaus (nicht schlechter als der Rasterweg)
	var pts := PackedVector3Array()
	var anchor := Vector2(from.x, from.z)
	var i := 0
	var n := cells.size()
	while i < n - 1:
		var best := i + 1
		var worst := cls[cells[i]]
		for j in range(i + 1, n):
			worst = maxi(worst, cls[cells[j]])
			var cj := _center(cells[j], lo, cell, nx)
			if _los(cls, nx, nz, lo, cell, anchor, cj, worst):
				best = j
		var c := _center(cells[best], lo, cell, nx)
		if best == n - 1:
			break
		pts.append(_ground(c))
		anchor = c
		i = best
	if goal_free:
		pts.append(to)
	elif end_p != null:
		pts.append(end_p)
	else:
		pts.append(_ground(_center(cells[n - 1], lo, cell, nx)))
	return pts


static func free_near(obs: Array, p: Vector3, clear: float, near: Vector3):
	var r := 0.1
	while r <= GroundNav.GOAL_SEARCH:
		var best = null
		var bd := INF
		for k in 32:
			var ang := TAU * k / 32.0
			var x := p.x + cos(ang) * r
			var z := p.z + sin(ang) * r
			if min_dist(obs, x, z) >= clear:
				var dd := Vector2(x - near.x, z - near.z).length_squared()
				if dd < bd - 1e-6:
					bd = dd
					best = Vector3(x, WorldGround.height_at(x, z), z)
		if best != null:
			return best
		r += 0.1
	return null


static func _ground(c: Vector2) -> Vector3:
	return Vector3(c.x, WorldGround.height_at(c.x, c.y), c.y)


static func _cell_of(p: Vector3, lo: Vector2, cell: float, nx: int, nz: int) -> int:
	var ix := clampi(int(round((p.x - lo.x) / cell)), 0, nx - 1)
	var iz := clampi(int(round((p.z - lo.y) / cell)), 0, nz - 1)
	return iz * nx + ix


static func _center(k: int, lo: Vector2, cell: float, nx: int) -> Vector2:
	return Vector2(lo.x + (k % nx) * cell, lo.y + (k / nx) * cell)


static func _los(cls: PackedByteArray, nx: int, nz: int, lo: Vector2, cell: float, a: Vector2, b: Vector2, worst: int) -> bool:
	var l := a.distance_to(b)
	var n := int(ceil(l / (cell * 0.5)))
	for k in n + 1:
		var p := a.lerp(b, float(k) / maxf(n, 1))
		var ix := clampi(int(round((p.x - lo.x) / cell)), 0, nx - 1)
		var iz := clampi(int(round((p.y - lo.y) / cell)), 0, nz - 1)
		if cls[iz * nx + ix] > worst:
			return false
	return true


static func _astar(cls: PackedByteArray, nx: int, nz: int, s: int, g: int) -> PackedInt32Array:
	var n := nx * nz
	var gs := PackedFloat32Array()
	gs.resize(n)
	gs.fill(INF)
	var par := PackedInt32Array()
	par.resize(n)
	par.fill(-1)
	var done := PackedByteArray()
	done.resize(n)
	done.fill(0)
	var hf := PackedFloat32Array()     # Heap: f-Werte
	var hk := PackedInt32Array()       # Heap: Zellen
	var gx := g % nx
	var gz := g / nx
	gs[s] = 0.0
	_push(hf, hk, _h(s % nx, s / nx, gx, gz), s)
	var cost := [1.0, GroundNav.COST_SOFT, GroundNav.COST_HARD]
	while hk.size() > 0:
		var u := _pop(hf, hk)
		if done[u] == 1:
			continue
		done[u] = 1
		if u == g:
			break
		var ux := u % nx
		var uz := u / nx
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dz == 0:
					continue
				var vx: int = ux + dx
				var vz: int = uz + dz
				if vx < 0 or vz < 0 or vx >= nx or vz >= nz:
					continue
				var v := vz * nx + vx
				if done[v] == 1:
					continue
				var step := 1.41421 if dx != 0 and dz != 0 else 1.0
				var ng: float = gs[u] + step * float(cost[cls[v]])
				if ng < gs[v] - 1e-5:
					gs[v] = ng
					par[v] = u
					_push(hf, hk, ng + _h(vx, vz, gx, gz), v)
	if par[g] < 0 and g != s:
		return PackedInt32Array()
	var out := PackedInt32Array()
	var c := g
	while c >= 0:
		out.append(c)
		if c == s:
			break
		c = par[c]
	out.reverse()
	return out


static func _h(x: int, z: int, gx: int, gz: int) -> float:
	var dx := absi(x - gx)
	var dz := absi(z - gz)
	return maxi(dx, dz) + 0.41421 * mini(dx, dz)


static func _push(hf: PackedFloat32Array, hk: PackedInt32Array, f: float, k: int) -> void:
	hf.append(f)
	hk.append(k)
	var i := hf.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if hf[p] <= f:
			break
		hf[i] = hf[p]
		hk[i] = hk[p]
		i = p
	hf[i] = f
	hk[i] = k


static func _pop(hf: PackedFloat32Array, hk: PackedInt32Array) -> int:
	var top := hk[0]
	var lf := hf[hf.size() - 1]
	var lk := hk[hk.size() - 1]
	hf.resize(hf.size() - 1)
	hk.resize(hk.size() - 1)
	var n := hf.size()
	if n == 0:
		return top
	var i := 0
	while true:
		var c := 2 * i + 1
		if c >= n:
			break
		if c + 1 < n and hf[c + 1] < hf[c]:
			c += 1
		if hf[c] >= lf:
			break
		hf[i] = hf[c]
		hk[i] = hk[c]
		i = c
	hf[i] = lf
	hk[i] = lk
	return top
