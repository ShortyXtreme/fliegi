class_name HangarService
extends Node3D
## M4.9 (PO-Entscheidung 25.12.2026): Flugzeuge stehen beim Partiestart und nach jedem Neubau (Neustart nach Verlust)
## in den Hallen des Platzes, auf die Hallen verteilt (je Halle zwei Stellplätze: vorn links, hinten rechts). Hinaus
## kommen sie nur geschleppt:
##  (a) Bodenmannschaft auf Befehl (Funk Kanal 4 „Hinausschleppen“, Interaktion an der Maschine, ServerRequests.tow):
##      ein Schlepper fährt vor, zieht die Maschine am Seil auf dem berechneten Weg (Halle → Tor → Fahrspur →
##      freier Abstellplatz) und fährt zurück; KI-Piloten lassen ihre Maschine so schleppen, sobald sie starten sollen.
##  (b) der Spieler selbst zu Fuß: „Am Spornrad anfassen“ (TowHandle, Tragen-Muster wie der Tankschlauch): Gehen
##      schiebt/zieht die Maschine wie einen Anhänger um das Hauptfahrwerk; Wände und andere Maschinen halten auf.
## Nach der Landung lässt sich eine Maschine am Abstellplatz wieder hineinschleppen (rückwärts, Nase zum Tor).
## Motor in der Halle nicht anlassbar (EngineControl fragt engine_block). Kollision: Weg-Prüfung mit HangarGeometry,
## die Maschine fährt dabei kinematisch (freeze) und schiebt nichts durch Wände. Halb betankt bleibt (ServiceState).
## Nur Server; Clients fragen über ServerRequests.tow. Ein Dienst je Platz (Kind von AirfieldOps).

signal tow_started(aircraft: Node3D, into_hall: bool)
signal tow_finished(aircraft: Node3D, into_hall: bool)
signal message(text: String, aircraft: Node3D)

## Testläufer schaltet ab (Tests erwarten Maschinen am Abstellplatz), eigene Tests schalten ein.
static var start_in_hall := true
static var _all: Array = []

## Stellplätze je Halle (Hallen-lokal: x, z des Hauptfahrwerks; Nase zum Tor −Z): vorn links, hinten rechts.
## Geprüft mit HangarGeometry: beide passen nebeneinander, die vordere kommt mit der hinteren drin hinaus.
## M4.9b (größere Halle, Tor 22,4 m): beide fahren geradeaus hinaus, ohne sich zu berühren (Spannweiten getrennt).
const BERTHS := [Vector2(-5.6, -5.0), Vector2(5.6, 4.6)]
const FRONT := 0
const BACK := 1
## Weg: vor dem Tor (Hallen-lokal z) bis die Maschine ganz draußen ist, Hermite-Tangenten je Stellplatz.
const EXIT_Z := -21.5
const BERTH_T := [6.0, 6.0]
## Fahrspur: so weit neben den Abstellplätzen (m, zur Halle hin), Einfädeln (m längs).
const LANE_OFFSET := 11.0
const LANE_IN := 10.0
const S_LEN := 11.0
const TOW_SPEED := 2.6
const TUG_SPEED := 4.0
const TUG_LEAD := 7.6
const SAMPLE := 0.25
## Schieben von Hand: Abstand Figur ↔ Spornrad bleibt; Gehtempo-Faktor.
const PUSH_SPEED_MUL := 0.35

var enabled := false
var layout: AirfieldLayout = null
var ops: Node3D = null
## Hallenmodelle des Platzes (hangar, hangar_1, hangar_2).
var halls: Array[Node3D] = []
## Laufende Aufträge: aircraft -> Job.
var jobs := {}
## Warteschlange (Kette: vordere Maschine zuerst hinaus): [{aircraft, into}].
var queue: Array = []
var tug: TowTug = null
## Abstellplätze, die ein Auftrag gerade ansteuert.
var reserved := {}
var _handles := {}
var _retry_t := 0.0


class Job:
	var aircraft: Aircraft
	var into := false
	var spot := -1
	var hall := -1
	var berth := -1
	var pos: PackedVector3Array = []
	var dir: PackedVector3Array = []
	var s := 0.0
	var length := 0.0
	## Phase: 0 Schlepper fährt vor, 1 schleppen, 2 Schlepper zurück, 3 fertig.
	var phase := 0
	var by_peer := 0
	## M4.11 (S4): Schritte, in denen die Maschine wegen eines Wagens/einer Maschine im Weg gewartet hat.
	var blocked := 0


func _enter_tree() -> void:
	if not _all.has(self):
		_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


static func all() -> Array:
	return _all.filter(func(h): return is_instance_valid(h))


## Für einen Platz einrichten. hall_nodes: Hallenmodelle in Reihenfolge (erste = Halle mit Gefechtsstand).
func setup(l: AirfieldLayout, hall_nodes: Array, on: bool) -> void:
	name = "Hallen%d" % l.airfield_index
	layout = l
	halls.clear()
	for h in hall_nodes:
		if h is Node3D:
			halls.append(h)
	enabled = on and not halls.is_empty()
	if enabled:
		for h in halls:
			open_doors(h)
		tug = TowTug.new()
		tug.name = "Schlepper%d" % l.airfield_index
		add_child(tug)
		tug.home = _tug_home()
		tug.halls_xf = hall_xforms()
		tug.park()


static func for_layout(l: AirfieldLayout) -> HangarService:
	for h in all():
		if h.layout == l:
			return h
	return null


static func for_aircraft(a: Node3D) -> HangarService:
	for h in all():
		if h.enabled and (h.jobs.has(a) or h.hall_of(a) >= 0):
			return h
	var n = a.get("nation_id") if a != null else null
	var best: HangarService = null
	var bd := INF
	for h in all():
		if not h.enabled or h.layout == null or (n is int and h.layout.nation_id != n):
			continue
		var d: float = (h.layout.center - (a as Node3D).global_position).length()
		if d < bd:
			bd = d
			best = h
	return best if bd < 3000.0 else null


# --- Hallen, Stellplätze ---------------------------------------------------------------------------------------

func hall_xf(i: int) -> Transform3D:
	return halls[i].global_transform if i >= 0 and i < halls.size() and is_instance_valid(halls[i]) else Transform3D()


func hall_xforms() -> Array:
	var out := []
	for i in halls.size():
		out.append(hall_xf(i))
	return out


## Index der Halle, in der der Ursprung von a liegt (-1 = keine).
func hall_of(a: Node3D) -> int:
	if a == null or not is_instance_valid(a) or not a.is_inside_tree():
		return -1
	for i in halls.size():
		if HangarGeometry.origin_in_hall(hall_xf(i), a.global_position):
			return i
	return -1


## Welt-Lage eines Stellplatzes: [Position (Boden), Nasenrichtung].
func berth_pose(hall: int, berth: int) -> Array:
	var xf := hall_xf(hall)
	var b: Vector2 = BERTHS[berth]
	var p := xf * Vector3(b.x, 0, b.y)
	var nose := (xf.basis * Vector3(0, 0, -1))
	nose.y = 0.0
	return [Vector3(p.x, WorldGround.height_at(p.x, p.z), p.z), nose.normalized()]


## Maschine auf dem Stellplatz (oder ein Auftrag fährt ihn an)?
func berth_taken(hall: int, berth: int, exclude: Node = null) -> Node3D:
	var bp: Vector3 = berth_pose(hall, berth)[0]
	for a in _aircraft():
		if a == exclude:
			continue
		if Vector2(a.global_position.x - bp.x, a.global_position.z - bp.z).length() < 4.0:
			return a
	for j: Job in jobs.values():
		if j.into and j.hall == hall and j.berth == berth and j.aircraft != exclude:
			return j.aircraft
	return null


## Freier Stellplatz: erst alle vorderen (verteilt über die Hallen), dann die hinteren (hinten nur, wenn vorn frei –
## sonst versperrt die vordere den Weg). Rückgabe [Halle, Stellplatz] oder [].
func free_berth(exclude: Node = null) -> Array:
	for berth in [FRONT, BACK]:
		for h in halls.size():
			if berth_taken(h, berth, exclude) == null:
				return [h, berth]
	return []


## Beim Partiestart/Neustart (SpawnManager): Maschine auf einen freien Hallenplatz stellen. Rückgabe true = in der Halle.
func place_in_hall(a: Aircraft, service: ServiceState) -> bool:
	if not enabled or not Authority.is_server():
		return false
	var fb := free_berth(a)
	if fb.is_empty():
		return false
	var pose := berth_pose(fb[0], fb[1])
	a.place_on_ground(pose[0], pose[1], false, service)
	return true


func _aircraft() -> Array:
	var out := []
	for m in GroundNav.movers:
		if m is Aircraft and is_instance_valid(m) and m.is_inside_tree() and not m.damage.is_destroyed:
			out.append(m)
	return out


# --- Motor-Sperre ---------------------------------------------------------------------------------------------

## Grund, warum der Motor nicht angelassen werden darf ("" = darf): Maschine in der Halle oder am Seil.
static func engine_block(a: Node) -> String:
	if not (a is Aircraft):
		return ""
	for h in all():
		if not h.enabled:
			continue
		if h.jobs.has(a):
			return "wird geschleppt"
		if h.hall_of(a) >= 0:
			return "Maschine steht in der Halle – erst hinausschleppen"
		if h._handles.has(a) and (h._handles[a] as TowHandle).held():
			return "jemand hält das Spornrad"
	return ""


static func in_hall(a: Node3D) -> bool:
	for h in all():
		if h.enabled and h.hall_of(a) >= 0:
			return true
	return false


## Auftrag läuft oder wartet in der Schlange.
static func is_pending(a: Node3D) -> bool:
	for h in all():
		if h.jobs.has(a) or h.queue.any(func(q): return q.aircraft == a):
			return true
	return false


static func is_towing(a: Node3D) -> bool:
	for h in all():
		if h.jobs.has(a):
			return true
	return false


# --- Aufträge ---------------------------------------------------------------------------------------------------

## Schleppen über die Maschinen-Kennung (ServerRequests.tow). Rückgabe RoleService.Result.
static func request_tow_id(aircraft_id: int, into_hall: bool, peer := 0) -> int:
	var a := find(aircraft_id)
	if a == null:
		return RoleService.Result.INVALID
	var h := for_aircraft(a)
	if h == null:
		return RoleService.Result.NOT_ALLOWED
	return RoleService.Result.OK if h.request_tow(a, into_hall, peer) else RoleService.Result.NOT_ALLOWED


## M4.11 (Prüfung 31.12. M1): Darf peer (echter Absender eines RPCs) die Maschine schleppen lassen? Nur die eigene
## Nation (Figur, Sitz oder Rolle des Peers), und nicht, wenn ein anderer Mensch im Pilotensitz sitzt.
## Rückgabe RoleService.Result (OK, INVALID, BAD_NATION, OCCUPIED).
static func tow_permission(peer: int, a: Aircraft) -> int:
	if a == null or not is_instance_valid(a):
		return RoleService.Result.INVALID
	var n := peer_nation(peer)
	if n == Nations.NONE or n != a.nation_id:
		return RoleService.Result.BAD_NATION
	var c := a.pilot_seat.controller
	if c != null and not c.is_ai() and c.peer_id != peer:
		return RoleService.Result.OCCUPIED
	return RoleService.Result.OK


## Nation eines Peers (Server): Figur zu Fuß, Sitz in Flugzeug/Wagen oder gehaltene Rolle. Nations.NONE = unbekannt.
static func peer_nation(peer: int) -> int:
	if peer <= 0:
		return Nations.NONE
	for w in GroundNav.walkers:
		if is_instance_valid(w) and _seat_peer(w.get("crew_seat")) == peer and w.get("nation_id") is int:
			return int(w.get("nation_id"))
	for m in GroundNav.movers:
		if not is_instance_valid(m) or not (m.get("nation_id") is int):
			continue
		for sn in ["pilot_seat", "driver_seat", "passenger_seat"]:
			if _seat_peer(m.get(sn)) == peer:
				return int(m.get("nation_id"))
	var rs := RoleService.current
	if rs != null:
		for n in [Nations.BLUE, Nations.RED]:
			for r in RoleService.Role.values():
				if rs.occupant(n, r) == peer:
					return n
	return Nations.NONE


static func _seat_peer(seat) -> int:
	if seat is Seat and (seat as Seat).controller != null and not (seat as Seat).controller.is_ai():
		return (seat as Seat).controller.peer_id
	return -1


## Maschine nach Kennung (alle Bewegten der Wegsuche – unabhängig von Trefferzonen).
static func find(entity_id: int) -> Aircraft:
	for m in GroundNav.movers:
		if m is Aircraft and is_instance_valid(m) and (m as Aircraft).entity_id == entity_id:
			return m
	return OrdnancePlanner.find_aircraft(entity_id)


## Auftrag annehmen (Server). into_hall = false: hinaus zum freien Abstellplatz. Rückgabe true = angenommen/vorgemerkt.
func request_tow(a: Aircraft, into_hall := false, peer := 0) -> bool:
	if not enabled or not Authority.is_server() or a == null or not is_instance_valid(a):
		return false
	if jobs.has(a) or queue.any(func(q): return q.aircraft == a):
		return true
	if EngineControl.find(a) != null and EngineControl.find(a).is_running():
		_say("Bodenpersonal: erst den Motor abstellen, dann schleppen wir.", a)
		return false
	if a.pilot_seat.is_human_occupied() and a.seat_speed() > 1.0:
		return false
	var hi := hall_of(a)
	if not into_hall and hi < 0:
		_say("Bodenpersonal: %s steht schon draußen." % _name(a), a)
		return false
	if into_hall and hi >= 0:
		_say("Bodenpersonal: %s steht schon in der Halle." % _name(a), a)
		return false
	# Kette: hinterer Platz will hinaus, vorn steht eine Maschine – erst die vordere hinaus, dann diese
	if not into_hall:
		var front: Node3D = null
		for o in _aircraft():
			if o != a and hall_of(o) == hi and not jobs.has(o) and _blocks(a, hi, o):
				front = o
				break
		if front is Aircraft:
			if not is_pending(front):
				_say("Bodenpersonal: %s steht davor – wird zuerst hinausgeschleppt." % _name(front as Aircraft), a)
				if not request_tow(front, false, 0):
					return false
			queue.append({aircraft = a, into = false, peer = peer})
			return true
	var j := _plan(a, into_hall, hi)
	if j == null:
		return false
	j.by_peer = peer
	if tug != null and tug.busy():
		queue.append({aircraft = a, into = into_hall, peer = peer})
		_say("Bodenpersonal: Schlepper ist unterwegs – %s kommt danach dran." % _name(a), a)
		return true
	_start(j)
	return true


## Stünde other auf dem Weg von a hinaus (Grundriss)?
func _blocks(a: Aircraft, hi: int, other: Node3D) -> bool:
	var j := Job.new()
	j.aircraft = a
	j.hall = hi
	j.berth = _berth_of(a, hi)
	j.spot = _target_spot(a, hi)
	if j.spot < 0:
		return false
	_path_out(j, a.global_position, _nose(a))
	var s := 0.0
	while s <= j.length:
		var pd := pose_at(j, s)
		if HangarGeometry.aircraft_overlap(pd[0], pd[1], other.global_position, _nose(other)):
			return true
		s += 1.0
	return false


func _plan(a: Aircraft, into_hall: bool, hi: int) -> Job:
	var j := Job.new()
	j.aircraft = a
	j.into = into_hall
	if not into_hall:
		var berth := _berth_of(a, hi)
		var spot := _target_spot(a, hi)
		if spot < 0:
			_say("Bodenpersonal: kein Abstellplatz frei – %s bleibt in der Halle." % _name(a), a)
			return null
		j.hall = hi
		j.berth = berth
		j.spot = spot
		_path_out(j, a.global_position, _nose(a))
	else:
		var spot := _near_spot(a)
		if spot < 0:
			_say("Bodenpersonal: zum Hineinschleppen erst am Abstellplatz abstellen.", a)
			return null
		var fb := _berth_for_in()
		if fb.is_empty():
			_say("Bodenpersonal: alle Hallen voll.", a)
			return null
		j.hall = fb[0]
		j.berth = fb[1]
		j.spot = spot
		_path_in(j, a)
	return j


func _start(j: Job) -> void:
	jobs[j.aircraft] = j
	reserved[j.spot] = j.aircraft
	j.phase = 0
	if tug != null:
		tug.go_to(_tug_hook(j), tug_hold_pose(j, 0.0)[1], j.aircraft)
	tow_started.emit(j.aircraft, j.into)
	_say("Bodenpersonal: %s wird %s." % [_name(j.aircraft), "in die Halle geschleppt" if j.into else "hinausgeschleppt"], j.aircraft)


func _berth_of(a: Node3D, hi: int) -> int:
	if hi < 0:
		return FRONT
	var best := FRONT
	var bd := INF
	for b in BERTHS.size():
		var p: Vector3 = berth_pose(hi, b)[0]
		var d := Vector2(p.x - a.global_position.x, p.z - a.global_position.z).length()
		if d < bd:
			bd = d
			best = b
	return best


## Halle zum Hineinschleppen: hinterer Platz, wenn vorn und hinten frei; sonst vorderer.
func _berth_for_in() -> Array:
	for h in halls.size():
		if berth_taken(h, FRONT) == null and berth_taken(h, BACK) == null:
			return [h, BACK]
	for h in halls.size():
		if berth_taken(h, FRONT) == null:
			return [h, FRONT]
	return []


## Freier Abstellplatz „stromab“ der Halle (genug Weg für Kurve und Einfädeln), der nächste zuerst.
func _target_spot(a: Node3D, hi: int) -> int:
	var e0 := _exit_point(hi, _berth_of(a, hi))
	var best := -1
	var bd := INF
	var sm := SpawnManager.current
	for s in layout.parking_count():
		if reserved.has(s) and reserved[s] != a:
			continue
		var xf := layout.parking_transform(s)
		var h := -xf.basis.z
		h.y = 0.0
		h = h.normalized()
		var along := h.dot(e0 - xf.origin)
		if along > -(LANE_IN + S_LEN + 1.0):
			continue
		if sm != null and not sm.spot_free(layout, s, a):
			continue
		var d := -along
		if d < bd:
			bd = d
			best = s
	return best


func _near_spot(a: Node3D) -> int:
	for s in layout.parking_count():
		var p := layout.parking_transform(s).origin
		if Vector2(p.x - a.global_position.x, p.z - a.global_position.z).length() < 6.0:
			return s
	return -1


## Punkt vor dem Tor in der Flucht des Stellplatzes (M4.9b: geradeaus hinaus).
func _exit_point(hi: int, berth := FRONT) -> Vector3:
	var p := hall_xf(hi) * Vector3((BERTHS[berth] as Vector2).x, 0, EXIT_Z)
	p.y = 0.0
	return p


static func _nose(a: Node3D) -> Vector3:
	var f := -a.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


# --- Wege ---------------------------------------------------------------------------------------------------

## Weg hinaus: Stellplatz → vor das Tor (Hermite), Kurve auf die Fahrspur, längs, S-Kurve in den Abstellplatz.
func _path_out(j: Job, from: Vector3, nose: Vector3) -> void:
	var pts := []
	var xf := hall_xf(j.hall)
	var door_dir := xf.basis * Vector3(0, 0, -1)
	door_dir.y = 0.0
	door_dir = door_dir.normalized()
	var e0 := _exit_point(j.hall, maxi(j.berth, 0))
	_hermite(pts, Vector3(from.x, 0, from.z), nose, e0, door_dir, float(BERTH_T[j.berth]))
	var sxf := layout.parking_transform(j.spot)
	var sp := Vector3(sxf.origin.x, 0, sxf.origin.z)
	var h := -sxf.basis.z
	h.y = 0.0
	h = h.normalized()
	var perp := Vector3(h.z, 0, -h.x)
	if perp.dot(e0 - sp) < 0.0:
		perp = -perp
	var lane0 := sp + perp * LANE_OFFSET
	var t1 := h.dot(e0 - sp) + LANE_IN
	var e1 := lane0 + h * t1
	_hermite(pts, e0, door_dir, e1, h, 9.0)
	var s0 := lane0 + h * (-S_LEN)
	_line(pts, e1, s0, h)
	_hermite(pts, s0, h, sp, h, S_LEN)
	_resample(j, pts)


## Weg hinein: vom Abstellplatz rückwärts auf dem Weg hinaus (Nase bleibt zum Tor) – vorher ein kurzes Stück von der
## aktuellen Lage auf die Abstellplatz-Lage.
func _path_in(j: Job, a: Node3D) -> void:
	var bp := berth_pose(j.hall, j.berth)
	var tmp := Job.new()
	tmp.hall = j.hall
	tmp.berth = j.berth
	tmp.spot = j.spot
	_path_out(tmp, bp[0], bp[1])
	var pts := []
	var cur := Vector3(a.global_position.x, 0, a.global_position.z)
	var spot_p := tmp.pos[tmp.pos.size() - 1]
	var spot_d := tmp.dir[tmp.dir.size() - 1]
	var nose := _nose(a)
	var n := maxi(2, int(cur.distance_to(spot_p) / SAMPLE) + 1)
	for i in n:
		var t := float(i) / (n - 1)
		pts.append([cur.lerp(spot_p, t), nose.slerp(spot_d, t).normalized() if nose.dot(spot_d) > -0.95 else spot_d])
	for i in range(tmp.pos.size() - 1, -1, -1):
		pts.append([tmp.pos[i], tmp.dir[i]])
	_resample(j, pts)


func _hermite(out: Array, p0: Vector3, d0: Vector3, p1: Vector3, d1: Vector3, tl: float) -> void:
	var m0 := d0 * tl
	var m1 := d1 * tl
	var n := maxi(8, int(p0.distance_to(p1) / 0.1))
	for i in n + 1:
		var t := float(i) / n
		var t2 := t * t
		var t3 := t2 * t
		var p := (2 * t3 - 3 * t2 + 1) * p0 + (t3 - 2 * t2 + t) * m0 + (-2 * t3 + 3 * t2) * p1 + (t3 - t2) * m1
		var d := (6 * t2 - 6 * t) * p0 + (3 * t2 - 4 * t + 1) * m0 + (-6 * t2 + 6 * t) * p1 + (3 * t2 - 2 * t) * m1
		d.y = 0.0
		out.append([p, d.normalized() if d.length() > 1e-4 else d0])


func _line(out: Array, a: Vector3, b: Vector3, d: Vector3) -> void:
	var n := maxi(2, int(a.distance_to(b) / 0.5))
	for i in n + 1:
		out.append([a.lerp(b, float(i) / n), d])


## Gleichmäßig nach Weglänge (SAMPLE) – pos/dir des Auftrags.
func _resample(j: Job, pts: Array) -> void:
	j.pos = PackedVector3Array()
	j.dir = PackedVector3Array()
	if pts.is_empty():
		return
	j.pos.append(pts[0][0])
	j.dir.append(pts[0][1])
	var acc := 0.0
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1][0]
		var b: Vector3 = pts[i][0]
		acc += a.distance_to(b)
		if acc >= SAMPLE or i == pts.size() - 1:
			j.pos.append(b)
			j.dir.append(pts[i][1])
			acc = 0.0
	j.length = (j.pos.size() - 1) * SAMPLE
	j.s = 0.0


## Lage auf dem Weg bei Weglänge s: [Position, Nase].
static func pose_at(j: Job, s: float) -> Array:
	var n := j.pos.size()
	if n == 0:
		return [Vector3.ZERO, Vector3.FORWARD]
	var f := clampf(s / SAMPLE, 0.0, n - 1.0)
	var i := int(f)
	var k := mini(i + 1, n - 1)
	var t := f - i
	var d := j.dir[i].lerp(j.dir[k], t)
	return [j.pos[i].lerp(j.pos[k], t), d.normalized() if d.length() > 1e-4 else j.dir[i]]


## Weg-Prüfung (Tests): Grundriss-Punkte in Hallenwänden über den ganzen Weg, Überlappung mit anderen Maschinen.
func path_wall_hits(j: Job, step := 1.0) -> int:
	var n := 0
	var halls_xf := hall_xforms()
	var s := 0.0
	while s <= j.length:
		var pd := pose_at(j, s)
		n += HangarGeometry.wall_hits(pd[0], pd[1], halls_xf, 0.5)
		s += step
	return n


func path_aircraft_hits(j: Job, step := 1.0) -> int:
	var n := 0
	var s := 0.0
	while s <= j.length:
		var pd := pose_at(j, s)
		for o in _aircraft():
			if o != j.aircraft and HangarGeometry.aircraft_overlap(pd[0], pd[1], o.global_position, _nose(o)):
				n += 1
		s += step
	return n


## M4.11 (S4): Weg-Punkte, an denen die Maschine einen Tank-/Munitionswagen oder den Schlepper berührt (Tests).
func path_vehicle_hits(j: Job, step := 1.0, margin := 0.3) -> int:
	var n := 0
	var rects := HangarGeometry.vehicle_rects([tug])
	var s := 0.0
	while s <= j.length:
		var pd := pose_at(j, s)
		if HangarGeometry.aircraft_vehicle_hit(pd[0], pd[1], rects, margin):
			n += 1
		s += step
	return n


## M4.11 (S4): Lage frei von Wagen (ohne Schlepper) und anderen Maschinen? Prüft die geschleppte Maschine vor jedem
## Schritt – sie fährt kinematisch und würde sonst durch einen Wagen geschoben.
func tow_pose_free(a: Aircraft, pos: Vector3, nose: Vector3) -> bool:
	if HangarGeometry.aircraft_vehicle_hit(pos, nose, HangarGeometry.vehicle_rects([tug]), 0.3):
		return false
	for o in _aircraft():
		if o != a and HangarGeometry.aircraft_overlap(pos, nose, o.global_position, _nose(o)):
			return false
	return true


# --- Ablauf (Server) ----------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not enabled or not Authority.is_server():
		return
	for a in jobs.keys():
		var j: Job = jobs[a]
		if not is_instance_valid(a) or (a as Aircraft).damage.is_destroyed:
			_finish(j, false)
			continue
		_tick_job(j, dt)
	if tug != null and not tug.busy() and jobs.is_empty() and not queue.is_empty():
		_retry_t += dt
		if _retry_t >= 0.5:
			_retry_t = 0.0
			var q: Dictionary = queue.pop_front()
			if is_instance_valid(q.aircraft):
				request_tow(q.aircraft, q.into, int(q.peer))
	if tug != null:
		tug.tick(dt)
	_attach_t -= dt
	if _attach_t <= 0.0:
		_attach_t = 2.0
		_attach_handles()


var _attach_t := 0.0


## Griffe (Spornrad, Schlepp-Befehle) an allen Maschinen der eigenen Nation am Platz.
func _attach_handles() -> void:
	for a in _aircraft():
		if layout != null and (a as Aircraft).nation_id == layout.nation_id \
				and (a as Node3D).global_position.distance_to(layout.center) < 1200.0:
			attach_handle(a)


## Schlepp-Schritt (öffentlich für Tests mit großem dt).
func _tick_job(j: Job, dt: float) -> void:
	var a := j.aircraft
	match j.phase:
		0:
			_hold(a, true)
			if tug == null or tug.arrived():
				j.phase = 1
		1:
			var v := TOW_SPEED * dt
			# M4.9b: Schlepper hält, wenn vor ihm jemand steht oder eine fremde Maschine im Weg ist
			if tug != null:
				tug.towed = a
				# M4.13: genau die Lage prüfen, in die der Schlepper gesetzt wird (tug_hold_pose) – am Wegende lief er
				# sonst bis TUG_LEAD über die geprüfte Stelle hinaus (in einen dort wartenden Wagen)
				var nxt := tug_hold_pose(j, minf(j.s + v, j.length))
				var tp: Vector3 = nxt[0]
				var td: Vector3 = nxt[1]
				if not tug.path_clear(tp, td, []):
					tug.waited += 1
					tug.speed = 0.0
					_publish_tow(j, tug.last_blocker)
					return
			# M4.11 (S4): Maschine selbst nicht in einen Wagen oder eine andere Maschine schieben
			var nx := pose_at(j, minf(j.s + v, j.length))
			if not tow_pose_free(a, nx[0], nx[1]):
				j.blocked += 1
				if tug != null:
					tug.waited += 1
					tug.speed = 0.0
					_publish_tow(j, _nearest_vehicle(nx[0]))
				if j.blocked == 1:
					_say("Bodenpersonal: Weg für %s versperrt – wir warten, bis er frei ist." % _name(a), a)
				return
			j.s = minf(j.s + v, j.length)
			if tug != null:
				tug.speed = TOW_SPEED
				_publish_tow(j, null)
			var pd := pose_at(j, j.s)
			_set_pose(a, pd[0], pd[1])
			if tug != null:
				var hp := tug_hold_pose(j, j.s)
				tug.hold_at(hp[0], hp[1], a)
			if j.s >= j.length - 1e-3:
				_finish(j, true)


## M4.13: Schlepper beim Schleppen im Verkehr melden – Fahrweg (die nächsten Meter vor dem Schlepper), Restweg (der
## Schleppweg der Maschine) und wer ihn gerade aufhält; so erkennt ein Wagen, der ihm im Weg steht, die Verklemmung und
## macht Platz (GroundCrewBrain).
func _publish_tow(j: Job, blocker: Node) -> void:
	if tug == null:
		return
	var cor := []
	var hp0 := tug_hold_pose(j, j.s)
	var k := 0.0
	while k <= 10.0:
		var hp := tug_hold_pose(j, j.s + k)
		var f: Vector3 = hp[1]
		cor.append([(hp[0] as Vector3).x, (hp[0] as Vector3).z, atan2(-f.x, -f.z), k])
		k += 1.0
	var route := PackedVector2Array()
	var s := j.s
	while s <= j.length:
		var pd := pose_at(j, s)
		route.append(Vector2((pd[0] as Vector3).x, (pd[0] as Vector3).z))
		s += 2.0
	route.append(Vector2((hp0[0] as Vector3).x, (hp0[0] as Vector3).z))
	var offs := PackedFloat32Array([-TowTug.SIZE.z * 0.25, TowTug.SIZE.z * 0.25])
	GroundTraffic.publish(tug, GroundTraffic.Cls.TUG, cor, offs, 1.2, blocker, route)


func _nearest_vehicle(p: Vector3) -> Node:
	var best: Node = null
	var bd := 12.0
	for m in GroundNav.movers:
		if m is GroundVehicle and is_instance_valid(m):
			var d := Vector2((m as Node3D).global_position.x - p.x, (m as Node3D).global_position.z - p.z).length()
			if d < bd:
				bd = d
				best = m
	return best


## Maschine kinematisch auf eine Lage setzen (Boden + Fahrwerkshöhe, Heck unten).
func _set_pose(a: Aircraft, p: Vector3, nose: Vector3) -> void:
	_hold(a, true)
	var g := Vector3(p.x, WorldGround.height_at(p.x, p.z), p.z)
	var b := Basis.looking_at(nose, Vector3.UP) * Basis(Vector3.RIGHT, deg_to_rad(a.data.ground_pitch_deg))
	a.global_transform = Transform3D(b, g + Vector3.UP * a.data.ground_height)


func _hold(a: Aircraft, on: bool) -> void:
	if on:
		if not a.freeze or a.freeze_mode != RigidBody3D.FREEZE_MODE_KINEMATIC:
			a.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			a.freeze = true
	else:
		a.freeze = false
		a.linear_velocity = Vector3.ZERO
		a.angular_velocity = Vector3.ZERO


func _finish(j: Job, ok: bool) -> void:
	jobs.erase(j.aircraft)
	reserved.erase(j.spot)
	if tug != null:
		tug.release_rope()
		tug.go_home(_home_route(j))
	if not is_instance_valid(j.aircraft):
		return
	var a := j.aircraft
	_hold(a, false)
	if ok:
		var ph = a.get_meta("airfield_phases") if a.has_meta("airfield_phases") else null
		if ph is AirfieldPhases and not j.into:
			(ph as AirfieldPhases).parking_index = j.spot
		_say("Bodenpersonal: %s %s." % [_name(a), "steht in der Halle" if j.into else "steht am Abstellplatz %d – startklar machen (Funk Kanal 4)" % (j.spot + 1)], a)
	tow_finished.emit(a, j.into)


## Sofort zu Ende schleppen (Tests, Selbsttest).
func finish_now(a: Aircraft) -> void:
	var j: Job = jobs.get(a, null)
	if j == null:
		return
	j.phase = 1
	j.s = j.length
	var pd := pose_at(j, j.s)
	_set_pose(a, pd[0], pd[1])
	_finish(j, true)


func _tug_home() -> Vector3:
	var p := hall_xf(0) * Vector3(AirfieldOps.HANGAR_HALF_W - 2.5, 0, AirfieldOps.HANGAR_FRONT_Z - 4.5)
	return Vector3(p.x, 0, p.z)


## Haken-Punkt des Schleppers: vor der Nase (hinaus) bzw. vor der Nase am Abstellplatz (hinein).
## M4.11 (S3): Hinein – über die Schleppspur bis vor den Abstellplatz, dann schräg vor die Nase (vorher Luftlinie quer
## über das Vorfeld, an abgestellten Maschinen und Wagen vorbei).
## M4.13: Lage des Schleppers am Haken bei Weglänge s: [Position, Blickrichtung] – hinaus zieht er TUG_LEAD m voraus auf
## dem Weg, hinein schiebt er von vorn (Blick zur Maschine). Dieselbe Lage gilt fürs Anfahren (kein Sprung beim Ankoppeln).
func tug_hold_pose(j: Job, s: float) -> Array:
	if not j.into:
		var ahead := pose_at(j, s + TUG_LEAD)
		var extra := maxf(s + TUG_LEAD - j.length, 0.0)
		return [(ahead[0] as Vector3) + (ahead[1] as Vector3) * extra, ahead[1]]
	var pd := pose_at(j, s)
	return [(pd[0] as Vector3) + (pd[1] as Vector3) * TUG_LEAD, -(pd[1] as Vector3)]


func _tug_hook(j: Job) -> Array:
	var pd := pose_at(j, 0.0)
	var front: Vector3 = tug_hold_pose(j, 0.0)[0]
	front.y = 0.0
	if j.hall >= 0 and not j.into:
		var via := hall_xf(j.hall) * Vector3((hall_xf(j.hall).affine_inverse() * front).x, 0, AirfieldOps.HANGAR_FRONT_Z - 4.5)
		return [Vector3(via.x, 0, via.z), front]
	var ln := _lane(j)
	if ln.is_empty():
		return [front]
	var sp: Vector3 = ln[0]
	var h: Vector3 = ln[1]
	var lane0: Vector3 = ln[3]
	var out := []
	if tug != null:
		var tp := Vector3(tug.global_position.x, 0, tug.global_position.z)
		out.append(lane0 + h * clampf(h.dot(tp - sp), -60.0, TUG_LEAD + 4.0))      # auf die Spur
	out.append(lane0 + h * (TUG_LEAD + 4.0))
	out.append(front)
	return out


## Schleppspur am Abstellplatz eines Auftrags: [Platz (Boden, y 0), Nasenrichtung h, Seite zur Halle, Spur-Ursprung,
## Spur-Länge bis vor das Tor (t1)] oder [] ohne Platz.
func _lane(j: Job) -> Array:
	if j.spot < 0 or layout == null:
		return []
	var sxf := layout.parking_transform(j.spot)
	var sp := Vector3(sxf.origin.x, 0, sxf.origin.z)
	var h := -sxf.basis.z
	h.y = 0.0
	h = h.normalized()
	var hall := maxi(j.hall, 0)
	var e0 := _exit_point(hall, maxi(j.berth, 0))
	var perp := Vector3(h.z, 0, -h.x)
	if perp.dot(e0 - sp) < 0.0:
		perp = -perp
	return [sp, h, perp, sp + perp * LANE_OFFSET, h.dot(e0 - sp) + LANE_IN]


## M4.11 (S3): Heimweg des Schleppers nach dem Auftrag – nicht per Luftlinie durch die eben abgestellte Maschine.
## Hinaus (Schlepper vor der Nase am Abstellplatz): ein Stück geradeaus, schräg auf die Schleppspur, die Spur zurück bis
## vor die Halle, dann zum Stellplatz. Hinein (Schlepper vor der Nase in der Halle): geradeaus aus dem Tor (Flucht des
## Stellplatzes), dann zum Stellplatz.
func _home_route(j: Job) -> Array:
	if tug == null:
		return []
	var tp := Vector3(tug.global_position.x, 0, tug.global_position.z)
	var out := []
	if j.into:
		if j.hall >= 0 and j.berth >= 0:
			out.append(_exit_point(j.hall, j.berth))
		return out
	var ln := _lane(j)
	if ln.is_empty():
		return out
	var sp: Vector3 = ln[0]
	var h: Vector3 = ln[1]
	var lane0: Vector3 = ln[3]
	var t1: float = ln[4]
	var along := h.dot(tp - sp)
	out.append(tp + h * 3.0)
	out.append(lane0 + h * (along + 6.0))
	out.append(lane0 + h * t1)
	return out


func _say(t: String, a: Node3D) -> void:
	message.emit(t, a)
	if layout != null and a != null:
		GroundCrewDispatch.report_near(a.global_position, layout.nation_id, t.trim_prefix("Bodenpersonal: "), &"crew")


static func _name(a: Aircraft) -> String:
	return String(a.get_meta("display_name")) if a.has_meta("display_name") else "Maschine %d" % a.entity_id


# --- Hallentor ------------------------------------------------------------------------------------------------

## Torflügel in der Öffnung hinter den rechten Pfeiler schieben (Tor ganz offen) und ihre Kollision entfernen.
static func open_doors(h: Node3D) -> int:
	var moved := 0
	for leaf: Node3D in h.find_children("door_leaf_*", "Node3D", true, false):
		if leaf.has_meta("opened"):
			continue
		var mi := leaf as MeshInstance3D
		var c := h.to_local(leaf.global_position) if leaf.is_inside_tree() else leaf.position
		if mi != null and mi.mesh != null:
			var bb := OfficeAnnex._rel(h, leaf) * mi.mesh.get_aabb()
			c = bb.get_center()
		if absf(c.x) + AirfieldOps.HANGAR_LEAF_HALF > AirfieldOps.HANGAR_DOOR_HALF_W + 0.5:
			continue
		var dx := (AirfieldOps.HANGAR_HALF_W - AirfieldOps.HANGAR_LEAF_HALF) - c.x       # Mitte hinter dem rechten Pfeiler
		leaf.position.x += dx
		leaf.set_meta("opened", true)
		moved += 1
	# M4.11 (S1): nur die als Torflügel markierten Formen – die Torpfeiler sind genauso breit (5,6 m) und lagen vorher
	# mit im Filter (je ein 5,6-m-Loch neben dem Tor).
	var body := h.get_node_or_null("HangarCollision") as StaticBody3D
	if body != null:
		for cs in body.get_children():
			if cs.has_meta("door_leaf"):
				body.remove_child(cs)
				cs.queue_free()
	return moved


# --- Schieben von Hand (TowHandle) ---------------------------------------------------------------------------

## Griff am Spornrad einer Maschine anlegen (einmal je Maschine, Kind der Maschine).
func attach_handle(a: Aircraft) -> TowHandle:
	if _handles.has(a) and is_instance_valid(_handles[a]):
		return _handles[a]
	var th := TowHandle.new()
	th.service = self
	th.aircraft = a
	a.add_child(th)
	_handles[a] = th
	return th


## Neue Lage für das Schieben prüfen: keine Wand, keine andere Maschine, kein Wagen/Schlepper (M4.11 S4). true = erlaubt.
func pose_free(a: Aircraft, pos: Vector3, nose: Vector3) -> bool:
	if HangarGeometry.wall_hits(pos, nose, hall_xforms(), 0.35) > 0:
		return false
	if HangarGeometry.aircraft_vehicle_hit(pos, nose, HangarGeometry.vehicle_rects(), 0.2, 0.35):
		return false
	for o in _aircraft():
		if o != a and HangarGeometry.aircraft_overlap(pos, nose, o.global_position, _nose(o)):
			return false
	return true
