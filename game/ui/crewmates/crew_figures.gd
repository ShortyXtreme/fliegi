class_name CrewFigures
extends Node3D
## KI-Mitspieler (docs/ki_mitspieler_plan.md §5, K2/K3/K5): Darstellung der Personen einer Nation im Büro-Anbau –
## Kind des Gefechtsstands (Gefechtsstand-lokale Koordinaten). „Sim-Uhr führt, Körper folgt“: Jede Person hat eine
## Figur (Modell des Bodenpersonals), die auf Wegen des Anbaus (AnnexPaths) zu ihrem Ort geht und dort so ankommt, wie
## die Sim-Uhr es sagt (Tempo = Restweg ÷ Restzeit, gehen/eilen/rennen). Am Pult und auf der Bank sitzt sie (Sitz-Pose
## wie DeskFigure). Wege nach draußen (Maschine, Bereitschaft) führen bis zur Tür; Halle/Vorfeld folgen im Paket K2b.
## Sprechzettel über dem Kopf mit Gemurmel (PO F4/F5), Ansprechen-Menü (PO F11) über ein Interactable je Figur.
## Nur Darstellung – liest CrewRoster, ändert nichts an der Sim (Server-Figuren; Clients folgen mit M5 der Absicht).

const MODEL := "res://characters/crew/anim/crew_model.tscn"
## Sichtweite der Figuren (m) – außerhalb ruhen Modell und Animation.
const VIS_RANGE := 45.0
const BUBBLE_RANGE := 16.0
const MUMBLE_RANGE := 18.0
const ARRIVE_R := 0.12
const MIN_SPEED := 0.7
const MAX_SPEED := 3.4
const RUN_FROM := 2.3
const TURN_RATE := 7.0
const ACT_SPOT_ANIM := {&"desk": &"work", &"deputy": &"work", &"table": &"work", &"briefing": &"idle", &"board": &"idle"}

var nation_id: int = Nations.BLUE
var interactive := true
var local_peer := 1
var paths: AnnexPaths = null
## persona_id -> Fig
var figs := {}
## Sitzfiguren der Bank (Index -> DeskFigure)
var bench_figs := {}
## Gemurmel gespielt (Zähler für Tests)
var mumbles := 0
var _model_scene: PackedScene = null
var _peg_t := 0.0
var _frame := 0
## Leistung (Plan §7): Wege nach draußen (GroundNav) höchstens so viele je Bild; Figuren außerhalb der Sicht nur jedes
## MID_EVERY-te Bild, ein ganzer Anbau fern der Kamera (> FAR_POST_M) nur jedes FAR_EVERY-te.
const ROUTES_PER_FRAME := 1
const MID_EVERY := 6
const FAR_EVERY := 30
const FAR_POST_M := 250.0
var _routes_left := 1


class Fig:
	var root: Node3D
	var model: Node3D
	var tree: AnimationTree
	var bubble: Label3D
	var paper: MeshInstance3D
	var talk: Interactable
	var path := PackedVector3Array()
	var target := Vector3.INF
	var target_spot: StringName = &""
	var yaw := 0.0
	var state: StringName = &""
	var seated := false
	var outside := false
	var last_bubble := ""
	var acc := 0.0
	## Laufende Hintergrund-Wegsuche: Task-Id, Ergebnis, Einfügestelle im Weg (vor dem Vorfeld-Ziel)
	var job := -1
	var job_out: Array = []
	var job_at := 0
	var job_key := ""


func _ready() -> void:
	name = "Kameraden_%d" % nation_id
	if ResourceLoader.exists(MODEL):
		_model_scene = load(MODEL)
	var gs := get_parent() as Gefechtsstand
	paths = AnnexPaths.new(gs.solid_boxes if gs != null else [])
	paths.prepare()          # Sichtgraph beim Laden rechnen, nicht im ersten Spielbild
	CrewSounds.register()
	var ro := CrewRoster.current
	if ro != null and not ro.said.is_connected(_on_said):
		ro.said.connect(_on_said)
	for k in CrewSpots.BENCH_X.size():
		var f := DeskFigure.new()
		f.name = "Bank_%d" % k
		f.nation_id = nation_id
		add_child(f)
		var t := CrewSpots.transform_of(StringName("%s:%d" % [CrewSpots.BENCH, k]))
		f.transform = t
		f.visible = false
		bench_figs[k] = f
	if ro != null:            # Figuren beim Laden anlegen (Modelle instanziieren kostet)
		for p in ro.persons(nation_id):
			if not figs.has(p.id):
				_make(p)


func _physics_process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_frame_body(dt)
	stat_frame_max_us = maxi(stat_frame_max_us, Time.get_ticks_usec() - t0)


func _frame_body(dt: float) -> void:
	var ro := CrewRoster.current
	if ro == null:
		return
	var now := SimClock.now_s()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_local := to_local(cam.global_position) if cam != null else Vector3.INF
	var bench_used := {}
	_frame += 1
	_routes_left = ROUTES_PER_FRAME
	# Ganzer Anbau weit weg von der Kamera (anderer Platz): nur selten rechnen, Figuren sind ohnehin unsichtbar.
	var far_post := cam_local != Vector3.INF and Vector2(cam_local.x, cam_local.z - 14.0).length() > FAR_POST_M
	for p in ro.persons(nation_id):
		var f: Fig = figs.get(p.id, null)
		if f == null:
			f = _make(p)
		f.acc += dt
		var near := cam_local == Vector3.INF or cam_local.distance_to(f.root.position) < VIS_RANGE + 10.0
		var every := FAR_EVERY if far_post else (1 if near else MID_EVERY)
		if (_frame + p.id) % every != 0:
			if f.seated and CrewSpots.kind_of(StringName(f.target_spot)) == CrewSpots.BENCH:
				bench_used[int(CrewSpots.arg_of(StringName(f.target_spot)))] = true
			continue
		_update(f, p, now, f.acc, cam_local, bench_used)
		f.acc = 0.0
	for k in bench_figs:
		(bench_figs[k] as Node3D).visible = bench_used.has(k)
	_peg_t += dt
	if _peg_t >= 2.0:
		_peg_t = 0.0
		var gs := get_parent() as Gefechtsstand
		if gs != null and gs.peg_board != null:
			gs.peg_board.refresh()


## Ort -> Lage (lokal), auch für Orte außerhalb (Tür).
static func spot_pos(spot: StringName) -> Vector3:
	return CrewSpots.transform_of(spot).origin


## Vorfeld-Weg im Hintergrund suchen; bis dahin geht die Figur den Anfang (Anbau, Hallengang) schon.
func _start_job(f: Fig, req: Dictionary) -> void:
	if f.job >= 0:
		WorkerThreadPool.wait_for_task_completion(f.job)
	var to_local_xf := global_transform.affine_inverse()
	var goal_l := to_local_xf * (req.to as Vector3)
	f.job_at = -1
	for i in f.path.size():
		if Vector2(f.path[i].x - goal_l.x, f.path[i].z - goal_l.z).length() < 0.05:
			f.job_at = i
			break
	f.job_out = []
	f.job_key = String(f.target_spot)
	var out: Array = f.job_out
	var obs: Array = req.obs
	var a: Vector3 = req.from
	var b: Vector3 = req.to
	f.job = WorkerThreadPool.add_task(func(): out.append(GroundNav.find_path(obs, a, b, GroundNav.CREW_CLEAR)))


## Ergebnis der Hintergrund-Wegsuche einsetzen (Hauptthread).
func _finish_job(f: Fig) -> void:
	if f.job < 0 or not WorkerThreadPool.is_task_completed(f.job):
		return
	WorkerThreadPool.wait_for_task_completion(f.job)
	f.job = -1
	if f.job_out.is_empty() or f.job_key != String(f.target_spot) or f.job_at < 0 or f.job_at >= f.path.size():
		return
	var ins := PackedVector3Array()
	for q: Vector3 in f.job_out[0]:
		ins.append(_loc(q))
	# vor dem Vorfeld-Ziel einfügen, aber nur Punkte, die noch vor der Figur liegen
	var np := PackedVector3Array()
	for i in f.path.size():
		if i == f.job_at:
			np.append_array(ins)
		np.append(f.path[i])
	f.path = np


func _exit_tree() -> void:
	for f: Fig in figs.values():
		if f.job >= 0:
			WorkerThreadPool.wait_for_task_completion(f.job)
			f.job = -1


## Wohin geht die Figur gerade? Draußen-Orte: Tür (dort verschwindet sie).
static func _visual_spot(p: Persona) -> StringName:
	if CrewSpots.in_annex(p.spot):
		return p.spot
	return CrewSpots.DOOR


func _make(p: Persona) -> Fig:
	var f := Fig.new()
	f.root = Node3D.new()
	f.root.name = "Person_%d" % p.id
	add_child(f.root)
	if _model_scene != null:
		f.model = _model_scene.instantiate() as Node3D
		f.root.add_child(f.model)
		for gi: GeometryInstance3D in f.model.find_children("*", "GeometryInstance3D", true, false):
			gi.visibility_range_end = VIS_RANGE
		f.tree = f.model.find_child("AnimationTree", true, false) as AnimationTree
		if f.tree != null:
			CrewCharacter.ensure_idle_poses(f.tree)
			f.tree.active = true
	f.bubble = Label3D.new()
	f.bubble.name = "Sprechzettel"
	f.bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	f.bubble.pixel_size = 0.0021
	f.bubble.font_size = 40
	f.bubble.outline_size = 0
	f.bubble.modulate = Color(0.12, 0.08, 0.04)
	f.bubble.width = 520.0
	f.bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	f.bubble.position = Vector3(0, 2.15, 0)
	f.bubble.no_depth_test = false
	f.bubble.render_priority = 2
	f.bubble.visible = false
	f.root.add_child(f.bubble)
	f.paper = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 0.3)
	f.paper.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.92, 0.82)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.render_priority = 1
	f.paper.material_override = m
	f.paper.position = Vector3(0, 2.15, 0)
	f.paper.visible = false
	f.paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.root.add_child(f.paper)
	if interactive:
		f.talk = Interactable.new()
		f.talk.name = "Ansprechen"
		f.talk.marker = "crew_talk"
		f.talk.position = Vector3(0, 1.45, 0)
		f.talk.add_action(&"crew_talk", "Ansprechen: %s (%s)" % [p.display_name(), Persona.POST_NAMES[p.post]])
		f.talk.performed.connect(_on_talk.bind(p.id))
		f.root.add_child(f.talk)
	var t := CrewSpots.transform_of(_visual_spot(p))
	f.root.position = t.origin
	f.yaw = t.basis.get_euler().y
	f.root.rotation.y = f.yaw
	f.target = t.origin
	f.target_spot = p.spot if CrewSpots.in_annex(p.spot) else &""
	figs[p.id] = f
	return f


func _update(f: Fig, p: Persona, now: float, dt: float, cam_local: Vector3, bench_used: Dictionary) -> void:
	_finish_job(f)
	var gone := p.status != Persona.Status.ACTIVE
	var inside := CrewSpots.in_annex(p.spot) and not gone
	# Laut Sim-Uhr im Cockpit (fliegt / Sitzbereitschaft): Figur weg, die Maschine nicht verfolgen
	if not inside and not p.is_traveling(now) and (p.activity == CrewMind.ACT_FLYING or p.activity == CrewMind.ACT_COCKPIT):
		f.root.visible = false
		f.outside = true
		f.path = PackedVector3Array()
		f.target_spot = StringName("out:%d:%s" % [p.id, p.activity])
		_anim(f, &"idle")
		return
	var arrived_sim := not p.is_traveling(now)
	# Ziel bestimmen: im Anbau ein Ort, draußen die eigene Maschine (Halle/Vorfeld, K2b)
	var vspot := p.spot if inside else &""
	var out_target := Vector3.INF
	if not inside and not gone:
		out_target = _outside_target(p)
	var key := String(vspot) if inside else ("out:%d:%s" % [p.id, p.activity])
	var retarget := key != String(f.target_spot)
	if not inside and out_target != Vector3.INF and f.target != Vector3.INF and not retarget:
		retarget = Vector2(out_target.x - f.target.x, out_target.z - f.target.z).length() > 2.5 and not f.path.is_empty()
	if retarget and not inside and out_target != Vector3.INF and not (f.outside and not f.root.visible):
		if _routes_left <= 0:
			retarget = false          # Weg übers Vorfeld im nächsten Bild (Budget)
		else:
			_routes_left -= 1
	if retarget:
		f.target_spot = StringName(key)
		f.seated = false
		if inside:
			f.target = spot_pos(vspot)
			f.path = _route_to_annex(f.root.position, f.target)
		elif out_target != Vector3.INF:
			f.target = out_target
			if f.outside and not f.root.visible:
				f.root.position = out_target       # steigt aus der Maschine (die woanders gelandet ist)
				f.path = PackedVector3Array()
			else:
				_pending_outside = {}
				f.path = _route_outside(f.root.position, out_target)
				if not _pending_outside.is_empty():
					_start_job(f, _pending_outside)
					_pending_outside = {}
		else:
			f.target = spot_pos(CrewSpots.DOOR)       # keine Maschine gefunden / verloren: zur Tür und weg
			f.path = _route_to_annex(f.root.position, f.target)
	var hide_at_end := gone or (not inside and (out_target == Vector3.INF or p.activity == CrewMind.ACT_FLYING
		or p.activity == CrewMind.ACT_COCKPIT or (p.activity == CrewMind.ACT_TO_AIRCRAFT and arrived_sim)))
	var near := cam_local == Vector3.INF or cam_local.distance_to(f.root.position) < VIS_RANGE
	if not f.path.is_empty():
		var rest := AnnexPaths.path_length(f.root.position, f.path)
		var left := maxf(p.arrive_s - now, 0.0)
		var v := clampf(rest / maxf(left, 0.4), MIN_SPEED, MAX_SPEED) if left > 0.0 else CrewSpots.HURRY_MPS
		_walk(f, v * dt, dt)
		f.root.visible = near
		f.outside = false
		if f.model != null:
			f.model.visible = true
		_anim(f, &"run" if v > RUN_FROM else &"walk")
		_bubble(f, p, cam_local)
		return
	if hide_at_end:
		f.root.visible = false
		f.outside = true
		_anim(f, &"idle")
		return
	# angekommen: Blick wie der Ort (draußen: zur Maschine), sitzen oder stehen
	var want_yaw := CrewSpots.transform_of(vspot).basis.get_euler().y if inside else _face_aircraft(p, f)
	f.yaw = rotate_toward(f.yaw, want_yaw, TURN_RATE * dt)
	f.root.rotation.y = f.yaw
	var seat := inside and CrewSpots.is_seated(vspot) and arrived_sim
	if seat and CrewSpots.kind_of(vspot) == CrewSpots.BENCH:
		bench_used[int(CrewSpots.arg_of(vspot))] = true
	f.seated = seat
	# Sitzend zeigt die Sitzfigur (Pult: Gefechtsstand.figures, Bank: bench_figs); die Gehfigur ruht, der Sprechzettel bleibt.
	if f.model != null:
		f.model.visible = not seat
	f.root.visible = near
	f.outside = not inside
	if not inside:
		_ground(f)
	_anim(f, ACT_SPOT_ANIM.get(p.activity, &"idle"))
	_bubble(f, p, cam_local)


## Ein Stück des Weges gehen (lokal), Blick in Gehrichtung, draußen auf Geländehöhe.
func _walk(f: Fig, step: float, dt: float) -> void:
	while step > 0.0 and not f.path.is_empty():
		var q := f.path[0]
		var d := Vector3(q.x - f.root.position.x, 0, q.z - f.root.position.z)
		var l := d.length()
		if l <= step + 1e-4:
			f.root.position = Vector3(q.x, f.root.position.y, q.z)
			f.path.remove_at(0)
			step -= l
		else:
			f.root.position += d / l * step
			f.yaw = rotate_toward(f.yaw, atan2(-d.x, -d.z), TURN_RATE * dt)
			step = 0.0
	f.root.rotation.y = f.yaw
	_ground(f)


## Höhe: im Anbau der Dielenboden (y = 0 lokal), draußen das Gelände.
func _ground(f: Fig) -> void:
	var lp := f.root.position
	if Workplaces.in_area(lp) or not is_inside_tree():
		f.root.position.y = 0.0
		return
	var g := to_global(Vector3(lp.x, 0, lp.z))
	var h := WorldGround.height_at(g.x, g.z)
	f.root.position.y = to_local(Vector3(g.x, h, g.z)).y if not is_nan(h) else 0.0


## Maschine der Person (Knoten) oder null.
func _aircraft_of(p: Persona) -> Aircraft:
	var ro := CrewRoster.current
	var aid := p.flying_aircraft if p.flying_aircraft != 0 else p.aircraft_id
	if ro == null or ro.dispatcher == null or aid == 0:
		return null
	for e in ro.dispatcher.entries(nation_id):
		var a: Aircraft = e.aircraft
		if a != null and is_instance_valid(a) and a.is_inside_tree() and a.entity_id == aid:
			return a
	return null


## Ziel draußen (lokal): Einstieg der Maschine; Bereitschaft: 1,6 m neben dem Einstieg; INF = keine Maschine.
func _outside_target(p: Persona) -> Vector3:
	var a := _aircraft_of(p)
	if a == null or a.pilot_seat == null or not is_inside_tree():
		return Vector3.INF
	var e := a.pilot_seat.entry_position()
	if p.activity == CrewMind.ACT_STANDBY or p.activity == CrewMind.ACT_RETURN:
		var side := (e - a.global_position)
		side.y = 0.0
		e += (side.normalized() if side.length() > 0.1 else -a.global_transform.basis.x) * 1.6
	var l := to_local(e)
	return Vector3(l.x, 0.0, l.z)


func _face_aircraft(p: Persona, f: Fig) -> float:
	var a := _aircraft_of(p)
	if a == null:
		return f.yaw
	var d := to_local(a.global_position) - f.root.position
	return atan2(-d.x, -d.z)


## Weg aus dem Anbau (bzw. von draußen) zu einem Punkt draußen (lokal): Tür → Gang der Halle → Tor →
## GroundNav übers Vorfeld; steht die Maschine in einer Halle, durchs Tor dieser Halle hinein.
func _route_outside(from: Vector3, to: Vector3) -> PackedVector3Array:
	var t0 := Time.get_ticks_usec()
	var r := _route_outside_raw(from, to)
	var us := Time.get_ticks_usec() - t0
	stat_route_max_us = maxi(stat_route_max_us, us)
	stat_routes += 1
	return r


## Diagnose (Leistung): Wege nach draußen – Anzahl und teuerster (µs); Gesamtzeit je Bild.
static var stat_routes := 0
static var stat_route_max_us := 0
static var stat_frame_max_us := 0
static var stat_obs_max_us := 0
## GroundNav übers Vorfeld im WorkerThreadPool (Plan §7: keine Spitzen im Bild). Tests ohne Fenster dürfen es auch.
static var _async_ok := false
const NEAR_GOAL_M := 18.0
var _pending_outside := {}
var _obs_cache: Array = []
var _obs_frame := -1000


func _route_outside_raw(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var hall := get_parent().get_parent() as Node3D if get_parent() != null else null
	if hall == null or not is_inside_tree():
		out.append(to)
		return out
	var start := from
	if Workplaces.in_area(from):
		out.append_array(paths.find_path(from, spot_pos(CrewSpots.DOOR)) if paths != null else PackedVector3Array())
		var door := to_local(hall.to_global(Vector3(0, 0, AirfieldOps.HANGAR_BACK_Z - 0.6)))
		out.append(Vector3(door.x, 0, door.z))
		# Ziel in derselben Halle: den Gang entlang bis auf Höhe des Ziels, dann hinüber
		var tl := hall.to_local(to_global(to))
		if HangarGeometry.origin_in_hall(hall.global_transform, to_global(to)):
			var mid := to_local(hall.to_global(Vector3(0, 0, clampf(tl.z, AirfieldOps.HANGAR_FRONT_Z + 1.0, AirfieldOps.HANGAR_BACK_Z - 1.0))))
			out.append(Vector3(mid.x, 0, mid.z))
			out.append(to)
			return out
		var front := to_local(hall.to_global(Vector3(0, 0, AirfieldOps.HANGAR_FRONT_Z - 2.0)))
		out.append(Vector3(front.x, 0, front.z))
		start = Vector3(front.x, 0, front.z)
	var tw := to_global(to)
	var ops := hall.get_parent() as AirfieldOps
	var hs: HangarService = ops.hangars if ops != null else null
	var hi := _hall_index(hs, tw)
	var goal_w := tw
	var inner := PackedVector3Array()
	if hi >= 0 and hs != null:
		var xf := hs.hall_xf(hi)
		var tl := xf.affine_inverse() * tw
		goal_w = xf * Vector3(tl.x, 0, AirfieldOps.HANGAR_FRONT_Z - 2.0)
		inner.append(_loc(xf * Vector3(tl.x, 0, AirfieldOps.HANGAR_FRONT_Z + 1.0)))
		inner.append(to)
	var sw := to_global(start)
	var t1 := Time.get_ticks_usec()
	if _obs_cache.is_empty() or _frame - _obs_frame > 60:
		_obs_cache = GroundNav.obstacles([], true)
		_obs_frame = _frame
	var obs := _obs_cache
	stat_obs_max_us = maxi(stat_obs_max_us, Time.get_ticks_usec() - t1)
	# Leistung: Das Vorfeld ist meist frei – gerade Strecke bis kurz vor das Ziel, wenn frei; die Wegsuche (GroundNav,
	# Kosten wachsen mit der Fläche) nur auf den letzten NEAR_GOAL_M um die Maschine bzw. wenn die Strecke blockiert ist.
	var dvec := Vector2(goal_w.x - sw.x, goal_w.z - sw.z)
	var mid_w := goal_w
	if dvec.length() > NEAR_GOAL_M * 1.5:
		var u := dvec.normalized()
		mid_w = Vector3(goal_w.x - u.x * NEAR_GOAL_M, goal_w.y, goal_w.z - u.y * NEAR_GOAL_M)
	if mid_w != goal_w and GroundNav.segment_free(obs, sw, mid_w, GroundNav.CREW_CLEAR * 0.5):
		out.append(_loc(mid_w))
		sw = mid_w
	for q in GroundNav.find_path(obs, sw, goal_w, GroundNav.CREW_CLEAR):
		out.append(_loc(q))
	out.append(_loc(goal_w))
	out.append_array(inner)
	if inner.is_empty() and (out.is_empty() or out[out.size() - 1].distance_to(to) > 0.05):
		out.append(to)
	return out


func _loc(w: Vector3) -> Vector3:
	var l := to_local(w)
	return Vector3(l.x, 0, l.z)


static func _hall_index(hs: HangarService, w: Vector3) -> int:
	if hs == null:
		return -1
	for i in hs.halls.size():
		if HangarGeometry.origin_in_hall(hs.hall_xf(i), w):
			return i
	return -1


## Weg zu einem Ort im Anbau: von draußen umgekehrt bis zur Tür, dann innen.
func _route_to_annex(from: Vector3, to: Vector3) -> PackedVector3Array:
	if Workplaces.in_area(from) or not is_inside_tree():
		return paths.find_path(from, to) if paths != null else PackedVector3Array([to])
	var back := _route_outside(spot_pos(CrewSpots.DOOR), from)
	var out := PackedVector3Array()
	for i in range(back.size() - 2, -1, -1):
		out.append(back[i])
	out.append_array(paths.find_path(spot_pos(CrewSpots.DOOR), to) if paths != null else PackedVector3Array([to]))
	return out


func _anim(f: Fig, st: StringName) -> void:
	if f.tree == null or st == f.state:
		return
	f.state = st
	var pb = f.tree.get("parameters/playback")
	if pb is AnimationNodeStateMachinePlayback:
		var sm := f.tree.tree_root as AnimationNodeStateMachine
		(pb as AnimationNodeStateMachinePlayback).travel(st if sm == null or sm.has_node(st) else &"idle")


func _bubble(f: Fig, p: Persona, cam_local: Vector3) -> void:
	var ro := CrewRoster.current
	var t := ro.bubble_of(p.id, nation_id) if ro != null else ""
	var near := cam_local == Vector3.INF or cam_local.distance_to(f.root.position) < BUBBLE_RANGE
	var show := t != "" and near
	f.bubble.visible = show
	f.paper.visible = show
	var y := 1.55 if f.seated else 2.15
	f.bubble.position.y = y
	f.paper.position.y = y
	if show and t != f.last_bubble:
		f.bubble.text = t
		var lines := ceili(float(t.length()) / 34.0)
		(f.paper.mesh as QuadMesh).size = Vector2(minf(0.12 + t.length() * 0.028, 1.2), 0.12 + 0.1 * lines)
	f.last_bubble = t if show else ""


## Gemurmel zum Sprechzettel (nur in Hörweite der Kamera).
func _on_said(nation: int, pid: int, _text: String, _concept: StringName) -> void:
	if nation != nation_id or not is_inside_tree():
		return
	var f: Fig = figs.get(pid, null)
	if f == null or not f.root.visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(f.root.global_position) > MUMBLE_RANGE:
		return
	mumbles += 1
	var sd := SoundDirector.instance
	if sd != null and is_instance_valid(sd):
		sd.play_3d("crew_mumble_%d" % (pid % CrewSounds.MUMBLES), f.root.global_position + Vector3(0, 1.6, 0), "Umgebung",
			-8.0, 1.0, 6.0)


func _on_talk(action_id: StringName, _character: Node, pid: int) -> void:
	if action_id != &"crew_talk":
		return
	CrewTalkMenu.open_for(get_tree().root, nation_id, pid, local_peer)


## Für Tests: Figur einer Person (oder null).
func figure_of(pid: int) -> Node3D:
	var f: Fig = figs.get(pid, null)
	return f.root if f != null else null


## Sitzt (sichtbar) eine Person am Pult dieses Platzes? Gefechtsstand.update_figures zeigt dann die Sitzfigur.
func desk_occupied(place: StringName) -> bool:
	var spot := CrewSpots.desk_spot(place)
	var ro := CrewRoster.current
	if ro == null:
		return false
	for p in ro.persons(nation_id):
		var f: Fig = figs.get(p.id, null)
		if f != null and f.seated and f.target_spot == spot:
			return true
	return false


func is_seated(pid: int) -> bool:
	var f: Fig = figs.get(pid, null)
	return f != null and f.seated
