class_name VehiclePlanner
extends RefCounted
## M4.13 Boden-KI (PO 01.01.: „Fahrzeuge sollen selbständig Wege suchen, nirgends hineinfahren – auch der Schlepper“):
## Wegsuche eines Fahrzeugs mit Wendekreis (Hybrid-A*). Zustand = Lage (x, z) und Gierwinkel; Schritte sind Bögen
## (STEP m, Lenkung links voll/halb, gerade, rechts halb/voll), vorwärts und – wenn erlaubt – rückwärts (teurer,
## Richtungswechsel kostet extra). Der Grundriss (Rechteck halbe Breite hw, halbe Länge hl) ist eine Kette von Kreisen;
## frei heißt: Abstand zu festen Hindernissen (NavField) und zu beweglichen (dyn: abgestellte Maschinen, Wagen,
## Schlepper, Schleppspuren – Boxen im GroundNav-Format) mindestens Kreisradius + Saum. Nähe zu Hindernissen kostet
## etwas (Wagen halten natürlichen Abstand). Schätzung: Weglänge auf einem 1-m-Raster vom Ziel aus (Dijkstra um die
## Hindernisse), so findet die Suche schnell um Hallen und Wälle herum. Zielanschluss: Dubins-Bögen (vorwärts, und
## rückwärts mit umgedrehter Fahrtrichtung) vom Knoten genau auf die Ziellage – so kommt der Wagen ausgerichtet an
## (Tankwagen parallel zur Maschine, Stutzenseite).
## Arbeit in Stücken: step(budget) rechnet höchstens budget Arbeitseinheiten (VehicleNav verteilt sie auf die Bilder) –
## nach Einheiten, nicht nach Uhrzeit, damit das Ergebnis und der Zeitpunkt deterministisch sind.
## Ergebnis: path_p (Boden), path_yaw, path_rev (1 = rückwärts) im Abstand SAMPLE, length.

enum State { PENDING, RASTER, HEUR, SEARCH, DONE, FAILED }

const STEP := 2.0
const SAMPLE := 0.5
const BINS := 24
## Zelle der Zustands-Gleichheit (m).
const KEY_CELL := 1.25
## Eimer-Raster der beweglichen Hindernisse (m).
const BK := 4.0
const HCELL := 1.0
const WINDOW_PAD := 24.0
const MAX_SPAN := 420.0
const REV_COST := 2.2
## Rückwärts-Anschluss ans Ziel höchstens so lang (m) – weiter fährt kein Fahrer rückwärts.
const REV_ANALYTIC_MAX := 18.0
const SWITCH_COST := 6.0
const STEER_COST := 0.12
const STEER_CHANGE_COST := 0.25
const PROX_PREF := 1.6
const PROX_COST := 0.7
const H_WEIGHT := 1.5
## Arbeitseinheiten: Rasterzelle 1, Dijkstra-Zelle 1, Ausbau eines Knotens EXPAND_WORK.
const EXPAND_WORK := 14

# --- Auftrag ---
var start_p := Vector3.ZERO
var start_yaw := 0.0
var goal_p := Vector3.ZERO
var goal_yaw := NAN
var hw := 1.12
var hl := 3.2
var radius := 6.0
var reverse := true
var margin := 0.35
var margin_dyn := 0.45
var dyn: Array = []
var max_expand := 5000
var goal_tol := 0.8
var yaw_tol := deg_to_rad(10.0)
var label := ""

# --- Ergebnis ---
var state := State.PENDING
var path_p := PackedVector3Array()
var path_yaw := PackedFloat32Array()
var path_rev := PackedByteArray()
var length := 0.0
var expanded := 0
var work := 0
var fail_reason := ""
## Ziel wurde verschoben (Ziellage war belegt).
var goal_moved := false

# --- intern ---
var _circ_off := PackedFloat32Array()
var _circ_r := 1.0
var _start_clear := INF
var _goal_clear := INF
var _dyn_near: Array = []
var _lo := Vector2.ZERO
var _hw_n := 0
var _hh_n := 0
var _hgrid := PackedInt32Array()      # Weglänge ×10 (Dijkstra), -1 = blockiert, BIG = unbekannt
var _raster_i := 0
var _ent_node := PackedInt32Array()
var _ent_next := PackedInt32Array()
var _head := PackedInt32Array()
var _cur := 0
var _count := 0
var _hblocked := PackedByteArray()
# Knoten
var _nx := PackedFloat32Array()
var _nz := PackedFloat32Array()
var _nyaw := PackedFloat32Array()
var _ng := PackedFloat32Array()
var _npar := PackedInt32Array()
var _nrev := PackedByteArray()
var _nk := PackedFloat32Array()
var _ns := PackedFloat32Array()
var _best := {}
var _closed := {}
var _hf := PackedFloat32Array()
var _hk := PackedInt32Array()
var _hs := 0
var _analytic_tick := 0
var _an_work := 0
var _steers := PackedFloat32Array([-1.0, -0.5, 0.0, 0.5, 1.0])
var _steers_rev := PackedFloat32Array([-1.0, 0.0, 1.0])
var _bk := {}
var _bkw := 0
var _fail_below := -0.05
var _ft_key := Vector2i(1 << 30, 0)
var _ft := PackedFloat32Array()

const BIG := 1 << 28


## Kreise des Grundrisses (Versatz längs, Radius) aus hw/hl.
func _setup_circles() -> void:
	var n := maxi(2, int(ceil(2.0 * hl / (1.5 * hw))))
	_circ_off.resize(n)
	var seg := 2.0 * hl / n
	for i in n:
		_circ_off[i] = -hl + seg * (i + 0.5)
	_circ_r = sqrt(hw * hw + (seg * 0.5) * (seg * 0.5))


func done() -> bool:
	return state == State.DONE or state == State.FAILED


func ok() -> bool:
	return state == State.DONE


## Vorwärts (m) von Gierwinkel yaw (GroundVehicle: 0 = Front nach −Z).
static func fwd(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


## Bogen: ab (x, z, yaw) s m (negativ = rückwärts) mit Krümmung k (> 0 = links). Rückgabe [x, z, yaw].
static func advance(x: float, z: float, yaw: float, s: float, k: float) -> PackedFloat32Array:
	if absf(k) < 1e-6:
		return PackedFloat32Array([x - sin(yaw) * s, z - cos(yaw) * s, yaw])
	var y1 := yaw + k * s
	return PackedFloat32Array([x + (cos(y1) - cos(yaw)) / k, z - (sin(y1) - sin(yaw)) / k, y1])


## Freiraum (m) des Grundrisses in Lage (x, z, yaw): kleinster Abstand Kreis–Hindernis minus Kreisradius; feste
## Hindernisse zählen mit Saum margin, bewegliche mit margin_dyn (Ergebnis bezogen auf den jeweiligen Saum: ≥ 0 frei).
func clearance(x: float, z: float, yaw: float) -> float:
	var fx := -sin(yaw)
	var fz := -cos(yaw)
	var best := INF
	for off in _circ_off:
		var cx := x + fx * off
		var cz := z + fz * off
		var d := _fdist(cx, cz) - NavField.SLACK - _circ_r - margin
		if d < best:
			best = d
		var lst = _bk.get(int(floor((cx - _lo.x) / BK)) + int(floor((cz - _lo.y) / BK)) * _bkw)
		if lst != null:
			for idx: int in lst:
				var dd := GroundNav.dist_to(_dyn_near[idx], cx, cz) - _circ_r - margin_dyn
				if dd < best:
					best = dd
		if best < _fail_below:
			return best
	return best


## NavField.dist mit zwischengespeicherter Kachel (die meisten Abfragen liegen in derselben Kachel).
func _fdist(x: float, z: float) -> float:
	var cx := int(floor(x / NavField.CELL))
	var cz := int(floor(z / NavField.CELL))
	var tx := cx >> 6
	var tz := cz >> 6
	if tx != _ft_key.x or tz != _ft_key.y:
		_ft_key = Vector2i(tx, tz)
		_ft = NavField.tile(tx, tz)
	return _ft[(cz - tz * NavField.TILE) * NavField.TILE + (cx - tx * NavField.TILE)]


func _bucket_build() -> void:
	_bk.clear()
	_bkw = int(ceil(_hw_n * HCELL / BK)) + 2
	var bh := int(ceil(_hh_n * HCELL / BK)) + 2
	var reach := _circ_r + maxf(margin, margin_dyn) + PROX_PREF + 0.5
	for idx in _dyn_near.size():
		var o: PackedFloat32Array = _dyn_near[idx]
		var ex: float = absf(o[2]) * o[4] + absf(o[3]) * o[5] if o[6] <= 0.0 else o[6]
		var ez: float = absf(o[3]) * o[4] + absf(o[2]) * o[5] if o[6] <= 0.0 else o[6]
		var ix0 := maxi(0, int(floor((o[0] - ex - reach - _lo.x) / BK)))
		var ix1 := mini(_bkw - 1, int(floor((o[0] + ex + reach - _lo.x) / BK)))
		var iz0 := maxi(0, int(floor((o[1] - ez - reach - _lo.y) / BK)))
		var iz1 := mini(bh - 1, int(floor((o[1] + ez + reach - _lo.y) / BK)))
		for iz in range(iz0, iz1 + 1):
			for ix in range(ix0, ix1 + 1):
				var key := iz * _bkw + ix
				if not _bk.has(key):
					_bk[key] = []
				(_bk[key] as Array).append(idx)


## Lage frei? Nahe Start bzw. Ziel darf der Wagen so dicht stehen, wie er dort schon steht bzw. stehen soll.
func _free_at(x: float, z: float, yaw: float) -> float:
	var c := clearance(x, z, yaw)
	if c >= 0.0:
		return c
	var ds := Vector2(x - start_p.x, z - start_p.z).length()
	if ds < 5.0 and c >= minf(_start_clear, 0.0) - 0.02:
		return 0.0
	var dg := Vector2(x - goal_p.x, z - goal_p.z).length()
	if dg < 4.0 and c >= minf(_goal_clear, 0.0) - 0.02:
		return 0.0
	return -1.0


## Auftrag vorbereiten (einmal, vor step). Rückgabe false = sofort gescheitert.
func begin() -> bool:
	_setup_circles()
	state = State.RASTER
	# bewegliche Hindernisse in der Nähe von Start/Ziel-Fenster
	var lo := Vector2(minf(start_p.x, goal_p.x), minf(start_p.z, goal_p.z)) - Vector2(WINDOW_PAD, WINDOW_PAD)
	var hi := Vector2(maxf(start_p.x, goal_p.x), maxf(start_p.z, goal_p.z)) + Vector2(WINDOW_PAD, WINDOW_PAD)
	if hi.x - lo.x > MAX_SPAN or hi.y - lo.y > MAX_SPAN:
		return _fail("zu weit (%.0f m)" % Vector2(start_p.x - goal_p.x, start_p.z - goal_p.z).length())
	_lo = lo
	_hw_n = int(ceil((hi.x - lo.x) / HCELL)) + 1
	_hh_n = int(ceil((hi.y - lo.y) / HCELL)) + 1
	var c := (lo + hi) * 0.5
	var rad := (hi - lo).length() * 0.5 + hl + 2.0
	_dyn_near.clear()
	for o: PackedFloat32Array in dyn:
		if GroundNav.dist_to(o, c.x, c.y) < rad:
			_dyn_near.append(o)
	_bucket_build()
	_fail_below = -INF
	_start_clear = clearance(start_p.x, start_p.z, start_yaw)
	var gy := goal_yaw if not is_nan(goal_yaw) else _yaw_to(start_p, goal_p)
	_goal_clear = clearance(goal_p.x, goal_p.z, gy)
	if _goal_clear < -0.15:
		# Ziellage belegt: nächste freie Lage mit gleicher Richtung (Ringe zu 0,5 m bis 6 m)
		var found := false
		var r := 0.5
		while r <= 6.0 and not found:
			for k in 16:
				var a := TAU * k / 16.0
				var x := goal_p.x + cos(a) * r
				var z := goal_p.z + sin(a) * r
				if clearance(x, z, gy) >= 0.0:
					goal_p = Vector3(x, WorldGround.height_at(x, z), z)
					found = true
					goal_moved = true
					break
			r += 0.5
		if not found:
			return _fail("Ziel belegt")
		_goal_clear = 0.0
	_fail_below = minf(minf(_start_clear, _goal_clear), 0.0) - 0.05
	# freier Bogen gleich vom Start? Dann ohne Suche fertig (häufig auf dem offenen Vorfeld)
	_add_node(start_p.x, start_p.z, start_yaw, 0.0, -1, 0, 0.0, 0.0)
	_an_work = 0
	var direct := _analytic(0)
	work += 4 + _an_work
	if not direct.is_empty():
		_finish(0, direct)
		return true
	_nx.clear()
	_nz.clear()
	_nyaw.clear()
	_ng.clear()
	_npar.clear()
	_nrev.clear()
	_nk.clear()
	_ns.clear()
	_hgrid.resize(_hw_n * _hh_n)
	_hblocked.resize(_hw_n * _hh_n)
	_raster_i = 0
	return true


func _fail(why: String) -> bool:
	state = State.FAILED
	fail_reason = why
	return false


static func _yaw_to(a: Vector3, b: Vector3) -> float:
	var d := Vector2(b.x - a.x, b.z - a.z)
	if d.length_squared() < 1e-6:
		return 0.0
	return atan2(-d.x, -d.y)


## Höchstens budget Einheiten rechnen. Rückgabe: verbrauchte Einheiten.
func step(budget: int) -> int:
	var used := 0
	while used < budget and not done():
		match state:
			State.PENDING:
				var w0 := work
				var ok0 := begin()
				used += (work - w0) * 3
				if not ok0 or done():
					break
			State.RASTER:
				used += _raster(budget - used)
			State.HEUR:
				used += _dijkstra(budget - used)
			State.SEARCH:
				used += _search(budget - used)
	work += used
	return used


func _raster(budget: int) -> int:
	var n := _hw_n * _hh_n
	# Mitte des Wagens braucht mindestens halbe Breite + Saum (untere Schranke der Kreiskette) – sonst hält die
	# Schätzung Lücken für befahrbar, durch die der Wagen nicht passt, und die Suche läuft sich davor fest
	var need := hw + minf(margin, margin_dyn)
	var end := mini(n, _raster_i + maxi(budget, 1))
	for i in range(_raster_i, end):
		var x := _lo.x + (i % _hw_n) * HCELL
		var z := _lo.y + (i / _hw_n) * HCELL
		var d := _fdist(x, z) - NavField.SLACK
		if d >= need:
			var lst = _bk.get(int(floor((x - _lo.x) / BK)) + int(floor((z - _lo.y) / BK)) * _bkw)
			if lst != null:
				for idx: int in lst:
					d = minf(d, GroundNav.dist_to(_dyn_near[idx], x, z))
					if d < need:
						break
		_hblocked[i] = 1 if d < need else 0
		_hgrid[i] = BIG
	var used := end - _raster_i
	_raster_i = end
	if _raster_i >= n:
		# Dijkstra vom Ziel (Dial, Kosten 10/14)
		var g := _hcell(goal_p.x, goal_p.z)
		_head.resize(15)
		_head.fill(-1)
		_ent_node.clear()
		_ent_next.clear()
		_cur = 0
		_count = 0
		if g >= 0:
			_hblocked[g] = 0
			_hgrid[g] = 0
			_push_b(g, 0)
		state = State.HEUR
	return used


func _hcell(x: float, z: float) -> int:
	var ix := int(round((x - _lo.x) / HCELL))
	var iz := int(round((z - _lo.y) / HCELL))
	if ix < 0 or iz < 0 or ix >= _hw_n or iz >= _hh_n:
		return -1
	return iz * _hw_n + ix


func _push_b(cell: int, cost: int) -> void:
	var b := cost % 15
	_ent_node.append(cell)
	_ent_next.append(_head[b])
	_head[b] = _ent_node.size() - 1
	_count += 1


const _DX := [-1, 0, 1, -1, 1, -1, 0, 1]
const _DZ := [-1, -1, -1, 0, 0, 1, 1, 1]
const _DW := [14, 10, 14, 10, 10, 14, 10, 14]


func _dijkstra(budget: int) -> int:
	var used := 0
	var w := _hw_n
	var h := _hh_n
	while _count > 0 and used < budget:
		var b := _cur % 15
		while _head[b] < 0:
			_cur += 1
			b = _cur % 15
		var e := _head[b]
		_head[b] = _ent_next[e]
		_count -= 1
		var u := _ent_node[e]
		used += 1
		if _hgrid[u] != _cur:
			continue
		var ux := u % w
		var uz := u / w
		for q in 8:
			var vx: int = ux + _DX[q]
			var vz: int = uz + _DZ[q]
			if vx < 0 or vz < 0 or vx >= w or vz >= h:
				continue
			var v := vz * w + vx
			if _hblocked[v] == 1:
				continue
			var nd: int = _cur + _DW[q]
			if nd < _hgrid[v]:
				_hgrid[v] = nd
				_push_b(v, nd)
	if _count <= 0:
		_ent_node = PackedInt32Array()
		_ent_next = PackedInt32Array()
		_start_search()
	return used


func _h(x: float, z: float, yaw := NAN) -> float:
	var e := Vector2(x - goal_p.x, z - goal_p.z).length()
	var h := e * 1.3
	var c := _hcell(x, z)
	if c >= 0:
		var v := _hgrid[c]
		if v < BIG:
			h = maxf(e, v * 0.1 - HCELL)
	# in Zielnähe mit Zielrichtung: Bogenlänge ohne Hindernisse (Dubins vorwärts bzw. ganz rückwärts, teurer) –
	# sonst sucht die Suche lange, wie sie sich am Ziel ausrichtet
	if not is_nan(goal_yaw) and not is_nan(yaw) and e < 160.0:
		var hd := dubins_len(x, z, yaw, goal_p.x, goal_p.z, goal_yaw, radius)
		if reverse:
			hd = minf(hd, dubins_len(x, z, yaw + PI, goal_p.x, goal_p.z, goal_yaw + PI, radius) * REV_COST)
			if e < 15.0:
				hd = minf(hd, e + SWITCH_COST)     # in Zielnähe: rangieren (vor und zurück) geht immer
		if hd < INF:
			h = maxf(h, hd)
	return h


func _key(x: float, z: float, yaw: float, rev: int) -> int:
	var ix := int(floor((x - _lo.x) / KEY_CELL))
	var iz := int(floor((z - _lo.y) / KEY_CELL))
	var ib := int(floor(wrapf(yaw, 0.0, TAU) / TAU * BINS + 0.5)) % BINS
	return ((iz * (_hw_n + 1) + ix) * BINS + ib) * 2 + rev


func _start_search() -> void:
	state = State.SEARCH
	_add_node(start_p.x, start_p.z, start_yaw, 0.0, -1, 0, 0.0, 0.0)
	_best[_key(start_p.x, start_p.z, start_yaw, 0)] = 0.0
	_push(0, _h(start_p.x, start_p.z, start_yaw) * H_WEIGHT)
	# schon am Ziel?
	if _at_goal(0):
		_finish(0, [])


func _add_node(x: float, z: float, yaw: float, g: float, par: int, rev: int, k: float, s: float) -> int:
	_nx.append(x)
	_nz.append(z)
	_nyaw.append(yaw)
	_ng.append(g)
	_npar.append(par)
	_nrev.append(rev)
	_nk.append(k)
	_ns.append(s)
	return _nx.size() - 1


func _push(node: int, f: float) -> void:
	if _hs >= _hf.size():
		_hf.resize(maxi(64, _hf.size() * 2))
		_hk.resize(_hf.size())
	var i := _hs
	_hs += 1
	while i > 0:
		var p := (i - 1) >> 1
		if _hf[p] <= f:
			break
		_hf[i] = _hf[p]
		_hk[i] = _hk[p]
		i = p
	_hf[i] = f
	_hk[i] = node


func _pop() -> int:
	var top := _hk[0]
	_hs -= 1
	if _hs > 0:
		var lf := _hf[_hs]
		var lk := _hk[_hs]
		var i := 0
		while true:
			var c := 2 * i + 1
			if c >= _hs:
				break
			if c + 1 < _hs and _hf[c + 1] < _hf[c]:
				c += 1
			if _hf[c] >= lf:
				break
			_hf[i] = _hf[c]
			_hk[i] = _hk[c]
			i = c
		_hf[i] = lf
		_hk[i] = lk
	return top


func _at_goal(n: int) -> bool:
	if Vector2(_nx[n] - goal_p.x, _nz[n] - goal_p.z).length() > goal_tol:
		return false
	return is_nan(goal_yaw) or absf(wrapf(_nyaw[n] - goal_yaw, -PI, PI)) <= yaw_tol


func _search(budget: int) -> int:
	var used := 0
	var kmax := 1.0 / radius
	while used < budget:
		if _hs <= 0:
			_fail("kein Weg (%d Knoten)" % expanded)
			return used
		if expanded >= max_expand:
			_fail("Suche zu lang (%d Knoten)" % expanded)
			return used
		var n := _pop()
		var key := _key(_nx[n], _nz[n], _nyaw[n], _nrev[n])
		if _closed.has(key):
			used += 1
			continue
		_closed[key] = true
		expanded += 1
		used += EXPAND_WORK
		if _at_goal(n):
			_finish(n, [])
			return used
		# Zielanschluss (Dubins), häufiger in Zielnähe
		_analytic_tick += 1
		var eg := Vector2(_nx[n] - goal_p.x, _nz[n] - goal_p.z).length()
		var every := 2 if eg < 15.0 else (6 if eg < 35.0 else 30)
		if _analytic_tick % every == 0 or n == 0:
			_an_work = 0
			var tail := _analytic(n)
			used += 4 + _an_work * 3
			if not tail.is_empty():
				_finish(n, tail)
				return used
		var x := _nx[n]
		var z := _nz[n]
		var yaw := _nyaw[n]
		var g0 := _ng[n]
		var rev0 := _nrev[n]
		var k0 := _nk[n]
		for dirs in (2 if reverse else 1):
			var rev := dirs
			var s := STEP * (-1.0 if rev == 1 else 1.0)
			for st in (_steers_rev if rev == 1 else _steers):
				var k := st * kmax
				var e := advance(x, z, yaw, s, k)
				var ex: float = e[0]
				var ez: float = e[1]
				if ex < _lo.x or ez < _lo.y or ex > _lo.x + _hw_n * HCELL or ez > _lo.y + _hh_n * HCELL:
					continue
				var nk := _key(ex, ez, e[2], rev)
				if _closed.has(nk):
					continue
				var c2 := _free_at(ex, ez, e[2])
				if c2 < 0.0:
					continue
				var cl := c2
				if c2 < 0.8:
					# dicht am Hindernis: auch die Bogenmitte prüfen
					var m := advance(x, z, yaw, s * 0.5, k)
					var c1 := _free_at(m[0], m[1], m[2])
					if c1 < 0.0:
						continue
					cl = minf(c1, c2)
				var cost := STEP * (REV_COST if rev == 1 else 1.0)
				cost += absf(st) * STEER_COST * STEP + absf(k - k0) / kmax * STEER_CHANGE_COST * STEP
				if n != 0 and rev != rev0:
					cost += SWITCH_COST
				if cl < PROX_PREF:
					cost += (PROX_PREF - cl) * PROX_COST * STEP
				var g := g0 + cost
				if _best.has(nk) and _best[nk] <= g + 1e-4:
					continue
				_best[nk] = g
				var id := _add_node(ex, ez, e[2], g, n, rev, k, s)
				_push(id, g + _h(ex, ez, e[2]) * H_WEIGHT)
	return used


## Dubins-Anschluss von Knoten n auf die Ziellage (vorwärts; rückwärts mit umgedrehter Fahrtrichtung). Rückgabe:
## Abtastpunkte [[x, z, yaw, rev]] oder [] (keiner frei).
func _analytic(n: int) -> Array:
	var x := _nx[n]
	var z := _nz[n]
	var yaw := _nyaw[n]
	var gy := goal_yaw
	if is_nan(gy):
		# ohne Zielrichtung: gerade aufs Ziel, wenn die Front schon ungefähr dorthin zeigt
		gy = _yaw_to(Vector3(x, 0, z), goal_p)
		if absf(wrapf(gy - yaw, -PI, PI)) > deg_to_rad(25.0):
			gy = yaw + clampf(wrapf(gy - yaw, -PI, PI), -0.6, 0.6)
	var best: Array = []
	var best_l := INF
	var tries := [0]
	if reverse:
		tries.append(1)
	for rev in tries:
		var sy := yaw + (PI if rev == 1 else 0.0)
		var ey := gy + (PI if rev == 1 else 0.0)
		var cands := dubins_all(x, z, sy, goal_p.x, goal_p.z, ey, radius)
		var tried := 0
		for d in cands:
			if rev == 1 and d[0] > REV_ANALYTIC_MAX:
				break                    # weit rückwärts fährt keiner
			if tried >= (3 if rev == 0 else 2):
				break
			tried += 1
			var l: float = d[0] * (REV_COST if rev == 1 else 1.0) + (SWITCH_COST if rev != _nrev[n] and n != 0 else 0.0)
			if l >= best_l:
				break
			# erst grob prüfen (früher Abbruch, zählt als Arbeit), dann fein abtasten
			if not _dubins_free(x, z, sy, d, rev == 1, 0.9):
				continue
			var pts := sample_dubins(x, z, sy, d, radius, SAMPLE)
			var ok := true
			for p in pts:
				var vy: float = p[2] - (PI if rev == 1 else 0.0)
				_an_work += 1
				if _free_at(p[0], p[1], vy) < 0.0:
					ok = false
					break
			if ok:
				best_l = l
				best = []
				for p in pts:
					best.append([p[0], p[1], wrapf(p[2] - (PI if rev == 1 else 0.0), -PI, PI), rev])
				break
	return best


## Dubins-Weg d frei? Abtastung im Abstand ds, Abbruch am ersten Treffer; jede Prüfung zählt als Arbeit.
func _dubins_free(x: float, z: float, yaw: float, d: Array, rev: bool, ds: float) -> bool:
	var ty: Array = _DUB_TYPES[d[1]]
	var st := PackedFloat32Array([x, z, yaw])
	var flip := PI if rev else 0.0
	for i in 3:
		var seg: float = d[2 + i] * radius
		if seg < 1e-4:
			continue
		var k := float(ty[i]) / radius
		var m := maxi(1, int(ceil(seg / ds)))
		for j in range(1, m + 1):
			var e := advance(st[0], st[1], st[2], seg * j / m, k)
			_an_work += 1
			if _free_at(e[0], e[1], e[2] - flip) < 0.0:
				return false
		st = advance(st[0], st[1], st[2], seg, k)
	return true


func _finish(n: int, tail: Array) -> void:
	if OS.has_environment("VNAVDBG") and expanded > 800:
		var lo2 := Vector2(INF, INF)
		var hi2 := Vector2(-INF, -INF)
		var revs := 0
		for k in _nx.size():
			lo2 = Vector2(minf(lo2.x, _nx[k]), minf(lo2.y, _nz[k]))
			hi2 = Vector2(maxf(hi2.x, _nx[k]), maxf(hi2.y, _nz[k]))
			revs += _nrev[k]
		print("  PLANER %s: %d Knoten angelegt (%d rückwärts), Bereich %s – %s, Start %s h %.1f, Start-Freiraum %.2f, Ziel-Freiraum %.2f" % [
			label, _nx.size(), revs, lo2.snapped(Vector2.ONE), hi2.snapped(Vector2.ONE), start_p.snapped(Vector3.ONE * 0.1),
			_h(start_p.x, start_p.z, start_yaw), _start_clear, _goal_clear])
	var chain: Array = []
	var c := n
	while c >= 0:
		chain.push_front(c)
		c = _npar[c]
	var out_p := PackedVector3Array()
	var out_y := PackedFloat32Array()
	var out_r := PackedByteArray()
	var x0: float = _nx[chain[0]]
	var z0: float = _nz[chain[0]]
	out_p.append(Vector3(x0, WorldGround.height_at(x0, z0), z0))
	out_y.append(_nyaw[chain[0]])
	out_r.append(_nrev[chain[1]] if chain.size() > 1 else (tail[0][3] if not tail.is_empty() else 0))
	for i in range(1, chain.size()):
		var p: int = chain[i - 1]
		var q: int = chain[i]
		var s := _ns[q]
		var k := _nk[q]
		var nsub := maxi(1, int(ceil(absf(s) / SAMPLE)))
		for j in range(1, nsub + 1):
			var e := advance(_nx[p], _nz[p], _nyaw[p], s * j / nsub, k)
			out_p.append(Vector3(e[0], WorldGround.height_at(e[0], e[1]), e[1]))
			out_y.append(e[2])
			out_r.append(_nrev[q])
	for t in tail:
		out_p.append(Vector3(t[0], WorldGround.height_at(t[0], t[1]), t[1]))
		out_y.append(t[2])
		out_r.append(t[3])
	_an_work = 0
	var sm := _smooth(out_p, out_y, out_r)
	work += _an_work * 3
	out_p = sm[0]
	out_y = sm[1]
	out_r = sm[2]
	path_p = out_p
	path_yaw = out_y
	path_rev = out_r
	length = 0.0
	for i in range(1, out_p.size()):
		length += Vector2(out_p[i].x - out_p[i - 1].x, out_p[i].z - out_p[i - 1].z).length()
	state = State.DONE
	# Speicher frei
	_best.clear()
	_closed.clear()
	_hgrid = PackedInt32Array()
	_hblocked = PackedByteArray()


## Glätten: Stücke gleicher Fahrtrichtung durch kürzere freie Dubins-Bögen ersetzen (das Gitter der Suche erzeugt
## leichte Schlangenlinien). Richtungswechsel und Endlagen bleiben. Rückgabe [p, yaw, rev].
func _smooth(pp: PackedVector3Array, py: PackedFloat32Array, pr: PackedByteArray) -> Array:
	var n := pp.size()
	if n < 8:
		return [pp, py, pr]
	var op := PackedVector3Array([pp[0]])
	var oy := PackedFloat32Array([py[0]])
	var orr := PackedByteArray([pr[0]])
	var i := 0
	var tries := 0
	while i < n - 1:
		# Ende des Stücks gleicher Richtung ab i
		var d := pr[i + 1]
		var e := i + 1
		while e + 1 < n and pr[e + 1] == d:
			e += 1
		var jumped := false
		if e - i >= 6 and tries < 16:
			for j in [e, i + 120, i + 60, i + 30, i + 14]:
				if j > e or j < i + 6:
					continue
				tries += 1
				var flip := PI if d == 1 else 0.0
				var db := dubins(pp[i].x, pp[i].z, py[i] + flip, pp[j].x, pp[j].z, py[j] + flip, radius)
				if db.is_empty():
					continue
				var orig := 0.0
				for k in range(i + 1, j + 1):
					orig += Vector2(pp[k].x - pp[k - 1].x, pp[k].z - pp[k - 1].z).length()
				if db[0] > orig - 0.3:
					continue
				if _an_work > 900:
					break                    # Glätten begrenzt (Leistung)
				if not _dubins_free(pp[i].x, pp[i].z, py[i] + flip, db, d == 1, 0.9):
					continue
				var pts := sample_dubins(pp[i].x, pp[i].z, py[i] + flip, db, radius, SAMPLE)
				var ok := true
				for q in pts:
					if _free_at(q[0], q[1], q[2] - flip) < 0.0:
						ok = false
						break
				if not ok:
					continue
				for q in pts:
					op.append(Vector3(q[0], WorldGround.height_at(q[0], q[1]), q[1]))
					oy.append(wrapf(q[2] - flip, -PI, PI))
					orr.append(d)
				i = j
				jumped = true
				break
		if not jumped:
			op.append(pp[i + 1])
			oy.append(py[i + 1])
			orr.append(pr[i + 1])
			i += 1
	return [op, oy, orr]


# --- Dubins (Vorwärtsbögen mit Radius R) ----------------------------------------------------------------------
## Kürzester Dubins-Weg von (x0, z0, yaw0) nach (x1, z1, yaw1): [Länge (m), Typ (0..5: LSL RSR LSR RSL RLR LRL),
## t, p, q (normiert)] oder [] (keiner). Rechnung in der Ebene u = x, w = −z mit θ = yaw + π/2 (links = θ wächst).
static func dubins(x0: float, z0: float, yaw0: float, x1: float, z1: float, yaw1: float, r: float) -> Array:
	var all := dubins_all(x0, z0, yaw0, x1, z1, yaw1, r)
	return all[0] if not all.is_empty() else []


## Nur die kürzeste Dubins-Länge (m), ohne Probe und ohne Weg – für die Schätzung (schnell). INF = keiner.
static func dubins_len(x0: float, z0: float, yaw0: float, x1: float, z1: float, yaw1: float, r: float) -> float:
	var du := (x1 - x0) / r
	var dw := -(z1 - z0) / r
	var d := sqrt(du * du + dw * dw)
	var th := atan2(dw, du)
	var a := fposmod(yaw0 + PI * 0.5 - th, TAU)
	var b := fposmod(yaw1 + PI * 0.5 - th, TAU)
	var sa := sin(a)
	var sb := sin(b)
	var ca := cos(a)
	var cb := cos(b)
	var cab := cos(a - b)
	var best := INF
	var p2 := 2.0 + d * d - 2.0 * cab + 2.0 * d * (sa - sb)
	if p2 >= 0.0:
		var tmp := atan2(cb - ca, d + sa - sb)
		best = minf(best, fposmod(-a + tmp, TAU) + sqrt(p2) + fposmod(b - tmp, TAU))
	p2 = 2.0 + d * d - 2.0 * cab + 2.0 * d * (sb - sa)
	if p2 >= 0.0:
		var tmp := atan2(ca - cb, d - sa + sb)
		best = minf(best, fposmod(a - tmp, TAU) + sqrt(p2) + fposmod(-b + tmp, TAU))
	p2 = -2.0 + d * d + 2.0 * cab + 2.0 * d * (sa + sb)
	if p2 >= 0.0:
		var p := sqrt(p2)
		var tmp := atan2(-ca - cb, d + sa + sb) - atan2(-2.0, p)
		best = minf(best, fposmod(-a + tmp, TAU) + p + fposmod(-b + tmp, TAU))
	p2 = -2.0 + d * d + 2.0 * cab - 2.0 * d * (sa + sb)
	if p2 >= 0.0:
		var p := sqrt(p2)
		var tmp := atan2(ca + cb, d - sa - sb) - atan2(2.0, p)
		best = minf(best, fposmod(a - tmp, TAU) + p + fposmod(b - tmp, TAU))
	var c6 := (6.0 - d * d + 2.0 * cab + 2.0 * d * (sa - sb)) / 8.0
	if absf(c6) <= 1.0:
		var p := fposmod(TAU - acos(c6), TAU)
		var t := fposmod(a - atan2(ca - cb, d - sa + sb) + p * 0.5, TAU)
		best = minf(best, t + p + fposmod(a - b - t + p, TAU))
	c6 = (6.0 - d * d + 2.0 * cab + 2.0 * d * (-sa + sb)) / 8.0
	if absf(c6) <= 1.0:
		var p := fposmod(TAU - acos(c6), TAU)
		var t := fposmod(-a - atan2(ca - cb, d + sa - sb) + p * 0.5, TAU)
		best = minf(best, t + p + fposmod(fposmod(b, TAU) - a - t + p, TAU))
	return best * r


## Alle gültigen Dubins-Wege, kürzester zuerst: [[Länge, Typ, t, p, q], …].
static func dubins_all(x0: float, z0: float, yaw0: float, x1: float, z1: float, yaw1: float, r: float) -> Array:
	var du := (x1 - x0) / r
	var dw := -(z1 - z0) / r
	var d := sqrt(du * du + dw * dw)
	var th := atan2(dw, du)
	var a := _m2p(yaw0 + PI * 0.5 - th)
	var b := _m2p(yaw1 + PI * 0.5 - th)
	var sa := sin(a)
	var sb := sin(b)
	var ca := cos(a)
	var cb := cos(b)
	var cab := cos(a - b)
	var cands: Array = []
	# LSL
	var p2 := 2.0 + d * d - 2.0 * cab + 2.0 * d * (sa - sb)
	if p2 >= 0.0:
		var tmp := atan2(cb - ca, d + sa - sb)
		var t := _m2p(-a + tmp)
		var p := sqrt(p2)
		var q := _m2p(b - tmp)
		cands.append([0, t, p, q])
	# RSR
	p2 = 2.0 + d * d - 2.0 * cab + 2.0 * d * (sb - sa)
	if p2 >= 0.0:
		var tmp := atan2(ca - cb, d - sa + sb)
		var t := _m2p(a - tmp)
		var p := sqrt(p2)
		var q := _m2p(-b + tmp)
		cands.append([1, t, p, q])
	# LSR
	p2 = -2.0 + d * d + 2.0 * cab + 2.0 * d * (sa + sb)
	if p2 >= 0.0:
		var p := sqrt(p2)
		var tmp := atan2(-ca - cb, d + sa + sb) - atan2(-2.0, p)
		var t := _m2p(-a + tmp)
		var q := _m2p(-_m2p(b) + tmp)
		cands.append([2, t, p, q])
	# RSL
	p2 = -2.0 + d * d + 2.0 * cab - 2.0 * d * (sa + sb)
	if p2 >= 0.0:
		var p := sqrt(p2)
		var tmp := atan2(ca + cb, d - sa - sb) - atan2(2.0, p)
		var t := _m2p(a - tmp)
		var q := _m2p(b - tmp)
		cands.append([3, t, p, q])
	# RLR
	var c6 := (6.0 - d * d + 2.0 * cab + 2.0 * d * (sa - sb)) / 8.0
	if absf(c6) <= 1.0:
		var p := _m2p(TAU - acos(c6))
		var t := _m2p(a - atan2(ca - cb, d - sa + sb) + p * 0.5)
		var q := _m2p(a - b - t + p)
		cands.append([4, t, p, q])
	# LRL
	c6 = (6.0 - d * d + 2.0 * cab + 2.0 * d * (-sa + sb)) / 8.0
	if absf(c6) <= 1.0:
		var p := _m2p(TAU - acos(c6))
		var t := _m2p(-a - atan2(ca - cb, d + sa - sb) + p * 0.5)
		var q := _m2p(_m2p(b) - a - t + p)
		cands.append([5, t, p, q])
	var out: Array = []
	for c in cands:
		# Probe: Endlage muss stimmen (gegen Rechenfehler in Sonderlagen)
		var e := _dubins_end(x0, z0, yaw0, c, r)
		if Vector2(e[0] - x1, e[1] - z1).length() > 0.05 or absf(wrapf(e[2] - yaw1, -PI, PI)) > 0.02:
			continue
		out.append([(float(c[1]) + float(c[2]) + float(c[3])) * r] + c)
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


const _DUB_TYPES := [[1, 0, 1], [-1, 0, -1], [1, 0, -1], [-1, 0, 1], [-1, 1, -1], [1, -1, 1]]


static func _dubins_end(x: float, z: float, yaw: float, d: Array, r: float) -> PackedFloat32Array:
	var ty: Array = _DUB_TYPES[d[0]]
	var st := PackedFloat32Array([x, z, yaw])
	for i in 3:
		var seg: float = d[1 + i] * r
		st = advance(st[0], st[1], st[2], seg, float(ty[i]) / r)
	return st


## Abtastpunkte [[x, z, yaw]] eines Dubins-Wegs d (aus dubins(), ohne Startpunkt) im Abstand ds.
static func sample_dubins(x: float, z: float, yaw: float, d: Array, r: float, ds: float) -> Array:
	var ty: Array = _DUB_TYPES[d[1]]
	var out := []
	var st := PackedFloat32Array([x, z, yaw])
	for i in 3:
		var seg: float = d[2 + i] * r
		if seg < 1e-4:
			continue
		var k := float(ty[i]) / r
		var n := maxi(1, int(ceil(seg / ds)))
		for j in range(1, n + 1):
			var e := advance(st[0], st[1], st[2], seg * j / n, k)
			out.append([e[0], e[1], e[2]])
		st = advance(st[0], st[1], st[2], seg, k)
	return out


static func _m2p(a: float) -> float:
	return fposmod(a, TAU)
