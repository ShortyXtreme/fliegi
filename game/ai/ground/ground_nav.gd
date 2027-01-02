class_name GroundNav
extends RefCounted
## M3.1: Wegsuche am Boden für KI-Personal und Wagen. Deterministisches A* auf einem Raster
## um Start und Ziel (ohne Physik, auch für das Sim-LOD: path_length). Hindernisse sind
## waagerechte Rechtecke: Gebäude (register_model/register_static), Flugzeuge am Boden
## (Rumpf-, Flügel- und Leitwerkbox aus AircraftData), Wagen (GroundVehicle) und – für Personal –
## die Zone drehender Propeller (Kreis). Zellen im Saum (Abstand < clearance) sind teuer, Zellen
## im Hindernis sehr teuer statt verboten: Start und Ziel im Saum (Servicepunkt am Rumpf,
## Fahrertür) bleiben erreichbar; liegt das Ziel im Saum, endet der Weg an der letzten freien
## Zelle davor. Hindernis: PackedFloat32Array [cx, cz, ux, uz, hx, hz, r] (r > 0: Kreis um c).

const CREW_CLEAR := 0.7         # Figur: Kapsel 0,3 m + Sicherheitsabstand
const MAX_CELLS := 150
const MIN_CELL := 0.8
const MARGIN := 12.0
const COST_SOFT := 8.0
const COST_HARD := 60.0
## Flugzeuge darüber (m über Grund) zählen nicht (fliegen).
const AIR_ALT := 6.0
const GOAL_SEARCH := 4.0
const PROP_R := 1.5
## Freizuhaltender Fahrweg vor gefahrenen Wagen (m).
const DRIVE_AHEAD := 6.0

## Flugzeuge, Wagen (bewegliche Hindernisse) und Figuren (nur für Wagen: Bremsen).
static var movers: Array = []
static var walkers: Array = []
static var _statics: Array = []        # [{node: Node3D, xf: Transform3D (lokal), h: Vector2}]
## M3.15: Messwerte (Diagnose tests/diag/airfield_perf_diag.gd): Aufrufe und µs von find_path.
static var stat_paths := 0
static var stat_path_us := 0
static var stat_path_max_us := 0
## M3.16 (Durchsicht S11): Wegsuche beschleunigt, Ergebnis bitgleich zur Fassung M3.15 (gleiche
## Raster, Kosten, Nachbarreihenfolge und Gleichstand-Regel; Test test_fast_path_identical gegen
## tests/suites/ai_ground/nav_reference.gd). Gewonnen durch: Hindernisse vorfiltern, die im
## betrachteten Umkreis nachweislich nicht näher als clear kommen (Abstand ist 1-Lipschitz),
## Frei-Prüfung mit frühem Abbruch statt Minimum über alle, Abstand im Rastern inline, A* ohne
## Array-Anlagen je Knoten. Gemessen in tests/diag/airfield_perf_diag.gd (Spitzen, siehe Changelog).
const _NEAR_PAD := 0.5


static func add_mover(n: Node) -> void:
	if not movers.has(n):
		movers.append(n)


static func remove_mover(n: Node) -> void:
	movers.erase(n)


static func add_walker(n: Node) -> void:
	if not walkers.has(n):
		walkers.append(n)


static func remove_walker(n: Node) -> void:
	walkers.erase(n)


## Gebäude-Box (lokal zu owner: Mitte und halbe Größe x/z). Verschwindet mit owner.
## M4.13: dyn = bewegliches Hindernis (Schlepper) – nicht im festen Abstandsfeld (NavField); kind = &"hall": Halle, im
## Abstandsfeld nur mit ihren Wänden (Tor offen). Die Wegsuche hier (obstacles/find_path) ist davon unberührt.
static func register_static(owner: Node3D, center: Vector3, half: Vector2, dyn := false, kind: StringName = &"") -> void:
	_statics.append({node = owner, xf = Transform3D(Basis(), center), h = half, dyn = dyn, kind = kind})


## Gebäude aus dem Modell: Box um alle Meshes (lokal zum Modell), optional verkleinert.
static func register_model(model: Node3D, shrink := 0.0, kind: StringName = &"") -> void:
	var bb := model_aabb(model)
	if bb.size.length_squared() < 0.01:
		return
	register_static(model, bb.get_center(), Vector2(bb.size.x, bb.size.z) * 0.5 - Vector2(shrink, shrink), false, kind)


static func model_aabb(model: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if ContactShadow.is_shadow(mi):   # reine Optik: Wegsuche/Kollision wie ohne Bildschirm
			continue
		var t := Transform3D()
		var n: Node = mi
		while n != model and n is Node3D:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var a: AABB = t * mi.get_aabb()
		bb = a if first else bb.merge(a)
		first = false
	return bb


static func _box(xf: Transform3D, c: Vector3, h: Vector2) -> PackedFloat32Array:
	var p := xf * c
	var u := xf.basis.x
	u.y = 0.0
	u = u.normalized() if u.length_squared() > 1e-6 else Vector3.RIGHT
	var sx := Vector3(xf.basis.x.x, 0.0, xf.basis.x.z).length()
	var sz := Vector3(xf.basis.z.x, 0.0, xf.basis.z.z).length()
	return PackedFloat32Array([p.x, p.z, u.x, u.z, h.x * sx, h.y * sz, 0.0])


static func _circle(p: Vector3, r: float) -> PackedFloat32Array:
	return PackedFloat32Array([p.x, p.z, 1.0, 0.0, 0.0, 0.0, r])


## Hindernisse in der Nähe von (lo, hi) (Szene, waagerecht). exclude: Knoten ohne Hindernis.
## props: Propellerzonen dazunehmen (Personal), walkers: Figuren als Kreise (Wagen).
static func obstacles(exclude: Array = [], props := false, with_walkers := false) -> Array:
	var out := []
	var keep := []
	for s in _statics:
		if not is_instance_valid(s.node):
			continue
		var o: Node3D = s.node
		if not o.is_inside_tree():
			continue
		keep.append(s)
		if exclude.has(o):
			continue
		out.append(_box(o.global_transform * s.xf, Vector3.ZERO, s.h))
	_statics = keep
	for m in movers:
		if not is_instance_valid(m) or exclude.has(m) or not m.is_inside_tree() or not m.visible:
			continue
		if m is Aircraft:
			var a := m as Aircraft
			if a.damage.is_destroyed:
				continue
			var g := a.global_position
			if g.y - WorldGround.height_at(g.x, g.z) > AIR_ALT:
				continue
			out.append_array(aircraft_boxes(a))
			if props and GroundCrewBrain.prop_danger(a):
				out.append(_circle(a.service_point(ServiceMarkers.SVC_ENGINE), GroundCrewBrain.PROP_ZONE))
		elif m is GroundVehicle:
			var v := m as GroundVehicle
			var hw := maxf(v.body_radius, 1.12)
			if v.driver_seat.controller != null:
				# gefahrener Wagen: Fahrweg davor freihalten (Wagen bremsen sonst vor der Figur)
				out.append(_box(v.global_transform, Vector3(0, 0, -DRIVE_AHEAD * 0.5), Vector2(hw + 0.3, v.body_length * 0.5 + DRIVE_AHEAD * 0.5)))
			else:
				out.append(_box(v.global_transform, Vector3.ZERO, Vector2(hw, v.body_length * 0.5)))
	if with_walkers:
		for w in walkers:
			if is_instance_valid(w) and not exclude.has(w) and w.is_inside_tree() and w.visible:
				out.append(_circle((w as Node3D).global_position, 0.3))
	return out


## Rumpf-, Propeller-, Flügel- und Leitwerkbox (Leitwerk geschätzt: Spannweite 1/3, am
## Rumpfende; Propellerkreis PROP_R vor der Rumpfnase).
static func aircraft_boxes(a: Aircraft) -> Array:
	var d := a.data
	var xf := a.global_transform
	var fs := d.fuselage_box_size
	var ws := d.wing_box_size
	var tail_z := d.fuselage_box_center.z + fs.z * 0.5 - 0.8
	var nose_z := d.fuselage_box_center.z - fs.z * 0.5
	return [
		_box(xf, d.fuselage_box_center, Vector2(fs.x, fs.z) * 0.5),
		_box(xf, Vector3(0, d.fuselage_box_center.y, nose_z - 0.25), Vector2(PROP_R, 0.35)),     # Propellerkreis
		_box(xf, d.wing_box_center, Vector2(ws.x, ws.z) * 0.5),
		_box(xf, Vector3(0, d.fuselage_box_center.y, tail_z), Vector2(ws.x / 6.0, 0.7)),
	]


## Abstand (waagerecht) von (x, z) zum Hindernis o; negativ = innen.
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


## min_dist(obs, x, z) >= clear, mit frühem Abbruch (gleiches Ergebnis).
static func clear_at(obs: Array, x: float, z: float, clear: float) -> bool:
	for o: PackedFloat32Array in obs:
		if dist_to(o, x, z) < clear:
			return false
	return true


## Hindernisse, die im Kreis (px, pz, rad) näher als clear kommen können. Die übrigen sind dort
## überall ≥ clear entfernt (Abstand zu Box/Kreis ändert sich höchstens um die Wegstrecke).
static func _near_obs(obs: Array, px: float, pz: float, rad: float, clear: float) -> Array:
	var out := []
	for o: PackedFloat32Array in obs:
		if dist_to(o, px, pz) - rad < clear + 0.05:
			out.append(o)
	return out


static func min_dist(obs: Array, x: float, z: float) -> float:
	var best := INF
	for o in obs:
		best = minf(best, dist_to(o, x, z))
	return best


## Ist die Strecke a -> b frei (Abstand ≥ clear)? Die letzten skip_end Meter zählen nicht.
static func segment_free(obs: Array, a: Vector3, b: Vector3, clear: float, skip_end := 0.0) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var l := d.length() - skip_end
	if l <= 0.0:
		return true
	var near := _near_obs(obs, (a.x + b.x) * 0.5, (a.z + b.z) * 0.5, d.length() * 0.5 + _NEAR_PAD, clear)
	if near.is_empty():
		return true
	var n := int(ceil(l / 0.4))
	for i in n + 1:
		var t := (l * i / maxf(n, 1)) / maxf(d.length(), 1e-6)
		if not clear_at(near, a.x + d.x * t, a.z + d.y * t, clear):
			return false
	return true


## Weg from -> to (Szene) als Wegpunkte ohne Start; letzter Punkt = Ziel oder letzte freie
## Stelle davor. obs = obstacles(...). Deterministisch.
static func find_path(obs: Array, from: Vector3, to: Vector3, clear: float) -> PackedVector3Array:
	var t0 := Time.get_ticks_usec()
	var res := _find_path(obs, from, to, clear)
	var us := Time.get_ticks_usec() - t0
	stat_paths += 1
	stat_path_us += us
	stat_path_max_us = maxi(stat_path_max_us, us)
	FrameProbe.add("Wegsuche", us)
	return res


static func _find_path(obs: Array, from: Vector3, to: Vector3, clear: float) -> PackedVector3Array:
	if segment_free(obs, from, to, clear):
		return PackedVector3Array([to])
	var lo := Vector2(minf(from.x, to.x), minf(from.z, to.z)) - Vector2(MARGIN, MARGIN)
	var hi := Vector2(maxf(from.x, to.x), maxf(from.z, to.z)) + Vector2(MARGIN, MARGIN)
	var cell := maxf(MIN_CELL, maxf(hi.x - lo.x, hi.y - lo.y) / MAX_CELLS)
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
		# dist_to inline (gleiche Rechnung)
		var o0: float = o[0]
		var o1: float = o[1]
		var o2: float = o[2]
		var o3: float = o[3]
		var o4: float = o[4]
		var o5: float = o[5]
		var o6: float = o[6]
		for iz in range(z0, z1 + 1):
			var dz: float = lo.y + iz * cell - o1
			var row := iz * nx
			for ix in range(x0, x1 + 1):
				var k := row + ix
				if cls[k] == 2:
					continue
				var dx: float = lo.x + ix * cell - o0
				var dd: float
				if o6 > 0.0:
					dd = sqrt(dx * dx + dz * dz) - o6
				else:
					var lx := absf(dx * o2 + dz * o3) - o4
					var lz := absf(-dx * o3 + dz * o2) - o5
					if lx < 0.0 and lz < 0.0:
						dd = maxf(lx, lz)
					else:
						dd = Vector2(maxf(lx, 0.0), maxf(lz, 0.0)).length()
				if dd < 0.0:
					cls[k] = 2
				elif dd < clear:
					cls[k] = 1
	var s := _cell_of(from, lo, cell, nx, nz)
	var g := _cell_of(to, lo, cell, nx, nz)
	# Ziel im Saum: nächstgelegene freie Stelle (≤ GOAL_SEARCH m) als Ziel
	var goal_free := cls[g] == 0 and clear_at(obs, to.x, to.z, clear * 0.5)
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


## Nächste Stelle um p mit Abstand ≥ clear zu allen Hindernissen (Ringe zu 0,1 m, 32 Richtungen;
## auf dem ersten Ring mit freien Stellen die zu near nächste), null = keine innerhalb GOAL_SEARCH.
static func free_near(obs: Array, p: Vector3, clear: float, near: Vector3):
	obs = _near_obs(obs, p.x, p.z, GOAL_SEARCH + _NEAR_PAD, clear)
	var r := 0.1
	while r <= GOAL_SEARCH:
		var best = null
		var bd := INF
		for k in 32:
			var ang := TAU * k / 32.0
			var x := p.x + cos(ang) * r
			var z := p.z + sin(ang) * r
			if clear_at(obs, x, z, clear):
				var dd := Vector2(x - near.x, z - near.z).length_squared()
				if dd < bd - 1e-6:
					bd = dd
					best = Vector3(x, WorldGround.height_at(x, z), z)
		if best != null:
			return best
		r += 0.1
	return null


## Weglänge from -> to (Sim-LOD-Gehzeiten).
static func path_length(obs: Array, from: Vector3, to: Vector3, clear: float) -> float:
	var l := 0.0
	var p := from
	for q in find_path(obs, from, to, clear):
		l += Vector2(q.x - p.x, q.z - p.z).length()
		p = q
	return l + Vector2(to.x - p.x, to.z - p.z).length()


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


## M4.11 (Bild-Spitzen 30–50 ms bei Wegen um 100 m): gleiche Suche und gleiche Reihenfolge wie vorher
## (bitgenau, test_fast_path_identical), aber ohne Aufrufe je Zelle: Halde hier ausgeschrieben, Raster mit
## einem Rand aus „fertigen“ Zellen statt vier Randprüfungen je Nachbar.
static func _astar(cls: PackedByteArray, nx: int, nz: int, s: int, g: int) -> PackedInt32Array:
	var w := nx + 2
	var n := w * (nz + 2)
	var gs := PackedFloat32Array()
	gs.resize(n)
	gs.fill(INF)
	var par := PackedInt32Array()
	par.resize(n)
	par.fill(-1)
	var done := PackedByteArray()
	done.resize(n)
	done.fill(1)
	var pc := PackedByteArray()        # Klassen mit Rand
	pc.resize(n)
	for z in nz:
		var src := z * nx
		var dst := (z + 1) * w + 1
		for x in nx:
			pc[dst + x] = cls[src + x]
			done[dst + x] = 0
	var ps := (s / nx + 1) * w + s % nx + 1
	var pg := (g / nx + 1) * w + g % nx + 1
	var cap := n
	var hf := PackedFloat32Array()     # Halde: f-Werte
	var hk := PackedInt32Array()       # Halde: Zellen
	hf.resize(cap)
	hk.resize(cap)
	var gx := g % nx
	var gz := g / nx
	gs[ps] = 0.0
	hf[0] = _h(s % nx, s / nx, gx, gz)
	hk[0] = ps
	var hs := 1
	var cost := PackedFloat64Array([1.0, COST_SOFT, COST_HARD])
	# Nachbarn in derselben Reihenfolge wie vorher (dz außen -1..1, dx innen -1..1)
	var ndx := PackedInt32Array(_NDX)
	var ndz := PackedInt32Array(_NDZ)
	var nst := PackedFloat64Array(_NSTEP)
	var ofs := PackedInt32Array([-w - 1, -w, -w + 1, -1, 1, w - 1, w, w + 1])
	while hs > 0:
		# kleinstes Element entnehmen
		var u := hk[0]
		hs -= 1
		if hs > 0:
			var lf := hf[hs]
			var lk := hk[hs]
			var i := 0
			while true:
				var c := 2 * i + 1
				if c >= hs:
					break
				if c + 1 < hs and hf[c + 1] < hf[c]:
					c += 1
				if hf[c] >= lf:
					break
				hf[i] = hf[c]
				hk[i] = hk[c]
				i = c
			hf[i] = lf
			hk[i] = lk
		if done[u] == 1:
			continue
		done[u] = 1
		if u == pg:
			break
		var ux := u % w - 1
		var uz := u / w - 1
		var gu: float = gs[u]
		if hs + 8 > cap:
			cap *= 2
			hf.resize(cap)
			hk.resize(cap)
		for q in 8:
			var v := u + ofs[q]
			if done[v] == 1:
				continue
			var ng: float = gu + nst[q] * cost[pc[v]]
			if ng < gs[v] - 1e-5:
				gs[v] = ng
				par[v] = u
				var hx := absi(ux + ndx[q] - gx)
				var hz := absi(uz + ndz[q] - gz)
				var fv: float = ng + (maxi(hx, hz) + 0.41421 * mini(hx, hz))
				# einsortieren
				var i := hs
				hs += 1
				while i > 0:
					var p := (i - 1) >> 1
					if hf[p] <= fv:
						break
					hf[i] = hf[p]
					hk[i] = hk[p]
					i = p
				hf[i] = fv
				hk[i] = v
	if par[pg] < 0 and pg != ps:
		return PackedInt32Array()
	var out := PackedInt32Array()
	var c := pg
	while c >= 0:
		out.append((c / w - 1) * nx + c % w - 1)
		if c == ps:
			break
		c = par[c]
	out.reverse()
	return out


const _NDX := [-1, 0, 1, -1, 1, -1, 0, 1]
const _NDZ := [-1, -1, -1, 0, 0, 1, 1, 1]
const _NSTEP := [1.41421, 1.0, 1.41421, 1.0, 1.0, 1.41421, 1.0, 1.41421]


static func _h(x: int, z: int, gx: int, gz: int) -> float:
	var dx := absi(x - gx)
	var dz := absi(z - gz)
	return maxi(dx, dz) + 0.41421 * mini(dx, dz)
