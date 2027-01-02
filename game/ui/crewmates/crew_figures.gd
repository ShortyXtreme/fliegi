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
const MID_EVERY := 6
const FAR_EVERY := 30
const FAR_POST_M := 250.0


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
	## Noch zu planende Wegstücke draußen: [[&"nav" | &"pt", Punkt lokal]] – „nav“ wird stückweise mit GroundNav
	## geplant (je Bild höchstens NAV_PER_FRAME Stücke für alle Figuren), „pt“ direkt angehängt.
	var legs: Array = []
	## Ruhezustand (angekommen, ausgerichtet): nur Sichtbarkeit/Sprechzettel, bis sich Ort/Tätigkeit ändert.
	var settled := false
	var settle_t := 0.0
	var c_spot: StringName = &""
	var c_act: StringName = &""
	var c_status := -1
	var bench_idx := -1
	## M4.13: Sekunden, die die Figur vor einem Fahrweg gewartet hat.
	var traffic_wait := 0.0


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
	_nav_left = NAV_PER_FRAME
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
		_sync_walker(f)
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


func _exit_tree() -> void:
	for f: Fig in figs.values():
		if is_instance_valid(f.root):
			GroundNav.remove_walker(f.root)
	figs.clear()


## M4.13 Boden-KI: Kameraden draußen zählen für Wagen und Schlepper als Personen (Vorfahrt-Rücksicht, Warten) – vorher
## sah sie der Verkehr nicht (nur Darstellung), Wagen konnten durch sie hindurchfahren.
func _sync_walker(f: Fig) -> void:
	var out := f.root.visible and f.root.is_inside_tree() and not Workplaces.in_area(f.root.position)
	if out:
		GroundNav.add_walker(f.root)
	else:
		GroundNav.remove_walker(f.root)


## M4.13: Fahrweg eines fahrenden Wagens/Schleppers oder Schleppweg einer Maschine am Punkt (Welt)? Dann wartet die
## Figur kurz am Rand statt hineinzulaufen (höchstens TRAFFIC_WAIT_S je Begegnung, die Sim-Uhr holt sie wieder ein).
const TRAFFIC_WAIT_S := 5.0
func _traffic_at(w: Vector3) -> bool:
	var h := Vector2(w.x, w.z)
	for n in GroundTraffic._agents.keys():
		var e := GroundTraffic.info(n)
		if e.is_empty():
			continue
		var r: float = float(e.r) + 0.8
		for c in e.corridor:
			if Vector2(float(c[0]), float(c[1])).distance_to(h) < r:
				return true
	for hs in HangarService.all():
		for a in hs.jobs.keys():
			if is_instance_valid(a) and (a as Node3D).global_position.distance_to(w) < 20.0:
				for ob: PackedFloat32Array in GroundTraffic.tow_boxes_of(a, 10.0):
					if GroundNav.dist_to(ob, w.x, w.z) < 0.8:
						return true
	return false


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
	# Schnellweg (Leistung): ruhig angekommen und nichts geändert – nur Sichtbarkeit und Sprechzettel
	if f.settled and p.spot == f.c_spot and p.activity == f.c_act and p.status == f.c_status:
		f.settle_t += dt
		if f.settle_t < SETTLE_RECHECK_S:
			if f.bench_idx >= 0:
				bench_used[f.bench_idx] = true
			if f.c_status == Persona.Status.ACTIVE and not f.outside or f.root.visible:
				f.root.visible = cam_local == Vector3.INF or cam_local.distance_to(f.root.position) < VIS_RANGE
			_bubble(f, p, cam_local)
			return
	f.settled = false
	f.settle_t = 0.0
	f.c_spot = p.spot
	f.c_act = p.activity
	f.c_status = p.status
	f.bench_idx = -1
	_expand_legs(f)
	var gone := p.status != Persona.Status.ACTIVE
	var inside := CrewSpots.in_annex(p.spot) and not gone
	# Laut Sim-Uhr im Cockpit (fliegt / Sitzbereitschaft): Figur weg, die Maschine nicht verfolgen
	if not inside and not p.is_traveling(now) and (p.activity == CrewMind.ACT_FLYING or p.activity == CrewMind.ACT_COCKPIT):
		f.root.visible = false
		f.outside = true
		f.path = PackedVector3Array()
		f.target_spot = StringName("out:%d:%s" % [p.id, p.activity])
		f.settled = true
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
	if retarget:
		f.target_spot = StringName(key)
		f.seated = false
		if inside:
			f.target = spot_pos(vspot)
			_route_to_annex(f, f.root.position, f.target)
		elif out_target != Vector3.INF:
			f.target = out_target
			if f.outside and not f.root.visible:
				f.root.position = out_target       # steigt aus der Maschine (die woanders gelandet ist)
				f.path = PackedVector3Array()
				f.legs = []
			else:
				_route_outside(f, f.root.position, out_target)
		else:
			f.target = spot_pos(CrewSpots.DOOR)       # keine Maschine gefunden / verloren: zur Tür und weg
			_route_to_annex(f, f.root.position, f.target)
	var hide_at_end := gone or (not inside and (out_target == Vector3.INF or p.activity == CrewMind.ACT_FLYING
		or p.activity == CrewMind.ACT_COCKPIT or (p.activity == CrewMind.ACT_TO_AIRCRAFT and arrived_sim)))
	var near := cam_local == Vector3.INF or cam_local.distance_to(f.root.position) < VIS_RANGE
	if not f.path.is_empty() or not f.legs.is_empty():
		var rest := AnnexPaths.path_length(f.root.position, f.path) + _legs_length(f)
		var left := maxf(p.arrive_s - now, 0.0)
		var v := clampf(rest / maxf(left, 0.4), MIN_SPEED, MAX_SPEED) if left > 0.0 else CrewSpots.HURRY_MPS
		var moved := _walk(f, v * dt, dt)
		f.root.visible = near
		f.outside = false
		if f.model != null:
			f.model.visible = true
		_anim(f, (&"run" if v > RUN_FROM else &"walk") if moved else &"idle")
		_bubble(f, p, cam_local)
		return
	if hide_at_end:
		f.root.visible = false
		f.outside = true
		f.settled = true
		_anim(f, &"idle")
		return
	# angekommen: Blick wie der Ort (draußen: zur Maschine), sitzen oder stehen
	var want_yaw := CrewSpots.transform_of(vspot).basis.get_euler().y if inside else _face_aircraft(p, f)
	f.yaw = rotate_toward(f.yaw, want_yaw, TURN_RATE * dt)
	f.root.rotation.y = f.yaw
	var seat := inside and CrewSpots.is_seated(vspot) and arrived_sim
	if seat and CrewSpots.kind_of(vspot) == CrewSpots.BENCH:
		f.bench_idx = int(CrewSpots.arg_of(vspot))
		bench_used[f.bench_idx] = true
	f.seated = seat
	f.settled = absf(angle_difference(f.yaw, want_yaw)) < 0.02 and (arrived_sim or not inside)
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
func _walk(f: Fig, step: float, dt: float) -> bool:
	if step > 0.0 and not f.path.is_empty() and not Workplaces.in_area(f.root.position) and is_inside_tree():
		var q0 := f.path[0]
		var d0 := Vector3(q0.x - f.root.position.x, 0, q0.z - f.root.position.z)
		var ahead := f.root.position + (d0.normalized() * minf(1.2, d0.length()) if d0.length() > 1e-3 else Vector3.ZERO)
		if _traffic_at(to_global(ahead)) and not _traffic_at(to_global(f.root.position)) and f.traffic_wait < TRAFFIC_WAIT_S:
			f.traffic_wait += dt
			return false
	f.traffic_wait = maxf(f.traffic_wait - dt * 0.5, 0.0)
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
	return true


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
## Vorfeld (stückweise, GroundNav nur wo die gerade Strecke blockiert ist); steht die Maschine in einer Halle, durch
## deren Tor hinein. Setzt f.path (sofort gehbar) und f.legs (wird beim Gehen weitergeplant).
func _route_outside(f: Fig, from: Vector3, to: Vector3) -> void:
	stat_routes += 1
	f.path = PackedVector3Array()
	f.legs = []
	var hall := get_parent().get_parent() as Node3D if get_parent() != null else null
	if hall == null or not is_inside_tree():
		f.path.append(to)
		return
	if Workplaces.in_area(from):
		f.path.append_array(paths.find_path(from, spot_pos(CrewSpots.DOOR)) if paths != null else PackedVector3Array())
		f.path.append(_loc(hall.to_global(Vector3(0, 0, AirfieldOps.HANGAR_BACK_Z - 0.6))))
		# Ziel in derselben Halle: den Gang entlang bis auf Höhe des Ziels, dann hinüber
		if HangarGeometry.origin_in_hall(hall.global_transform, to_global(to)):
			var tl := hall.to_local(to_global(to))
			f.path.append(_loc(hall.to_global(Vector3(0, 0, clampf(tl.z, AirfieldOps.HANGAR_FRONT_Z + 1.0, AirfieldOps.HANGAR_BACK_Z - 1.0)))))
			f.path.append(to)
			return
		f.path.append(_loc(hall.to_global(Vector3(0, 0, AirfieldOps.HANGAR_FRONT_Z - 2.0))))
	var tw := to_global(to)
	var ops := hall.get_parent() as AirfieldOps
	var hs: HangarService = ops.hangars if ops != null else null
	var hi := _hall_index(hs, tw)
	if not Workplaces.in_area(from) and hi >= 0 and hi == _hall_index(hs, to_global(from)):
		f.path.append(to)            # in derselben Halle (z. B. Bereitschaft → Cockpit): gerade hinüber
		return
	if not Workplaces.in_area(from):
		var fi := _hall_index(hs, to_global(from))
		if fi >= 0:                  # aus einer Halle heraus: geradeaus zum Tor
			var fx := hs.hall_xf(fi)
			var fl := fx.affine_inverse() * to_global(from)
			f.path.append(_loc(fx * Vector3(fl.x, 0, AirfieldOps.HANGAR_FRONT_Z + 1.0)))
			f.path.append(_loc(fx * Vector3(fl.x, 0, AirfieldOps.HANGAR_FRONT_Z - 2.0)))
	if hi >= 0 and hs != null:
		var xf := hs.hall_xf(hi)
		var tl := xf.affine_inverse() * tw
		f.legs.append([&"nav", _loc(xf * Vector3(tl.x, 0, AirfieldOps.HANGAR_FRONT_Z - 2.0))])
		f.legs.append([&"pt", _loc(xf * Vector3(tl.x, 0, AirfieldOps.HANGAR_FRONT_Z + 1.0))])
		f.legs.append([&"pt", to])
	else:
		f.legs.append([&"nav", to])


## Weg zu einem Ort im Anbau: von draußen übers Vorfeld zum Tor der Anbau-Halle, Gang, Tür, innen.
func _route_to_annex(f: Fig, from: Vector3, to: Vector3) -> void:
	f.legs = []
	if Workplaces.in_area(from) or not is_inside_tree():
		f.path = paths.find_path(from, to) if paths != null else PackedVector3Array([to])
		return
	stat_routes += 1
	f.path = PackedVector3Array()
	var hall := get_parent().get_parent() as Node3D if get_parent() != null else null
	if hall == null:
		f.path.append(to)
		return
	var ops := hall.get_parent() as AirfieldOps
	var hs: HangarService = ops.hangars if ops != null else null
	var fw := to_global(from)
	var hi := _hall_index(hs, fw)
	if HangarGeometry.origin_in_hall(hall.global_transform, fw):
		# in der Anbau-Halle: zum Gang, dann zur Tür
		var tl := hall.to_local(fw)
		f.legs.append([&"pt", _loc(hall.to_global(Vector3(0, 0, clampf(tl.z, AirfieldOps.HANGAR_FRONT_Z + 1.0, AirfieldOps.HANGAR_BACK_Z - 1.0))))])
	else:
		if hi >= 0:
			# in einer anderen Halle: geradeaus zum Tor dieser Halle hinaus
			var xf := hs.hall_xf(hi)
			var tl := xf.affine_inverse() * fw
			f.legs.append([&"pt", _loc(xf * Vector3(tl.x, 0, AirfieldOps.HANGAR_FRONT_Z + 1.0))])
			f.legs.append([&"pt", _loc(xf * Vector3(tl.x, 0, AirfieldOps.HANGAR_FRONT_Z - 2.0))])
		f.legs.append([&"nav", _loc(hall.to_global(Vector3(0, 0, AirfieldOps.HANGAR_FRONT_Z - 2.0)))])
	f.legs.append([&"pt", _loc(hall.to_global(Vector3(0, 0, AirfieldOps.HANGAR_BACK_Z - 0.6)))])
	f.legs.append([&"pt", spot_pos(CrewSpots.DOOR)])
	for q in (paths.find_path(spot_pos(CrewSpots.DOOR), to) if paths != null else PackedVector3Array([to])):
		f.legs.append([&"pt", q])


## Restlänge der noch nicht geplanten Stücke (Luftlinie) – für das Tempo der Figur.
func _legs_length(f: Fig) -> float:
	var l := 0.0
	var p := f.path[f.path.size() - 1] if not f.path.is_empty() else f.root.position
	for lg in f.legs:
		var q: Vector3 = lg[1]
		l += Vector2(q.x - p.x, q.z - p.z).length()
		p = q
	return l


## Nächste Wegstücke planen, sobald der bekannte Weg kurz wird. „pt“ sofort, „nav“ in Stücken ≤ CHUNK_M: gerade,
## wenn frei (GroundNav.segment_free), sonst GroundNav.find_path auf dem kleinen Stück (Budget NAV_PER_FRAME je Bild).
func _expand_legs(f: Fig) -> void:
	while not f.legs.is_empty():
		var rest := AnnexPaths.path_length(f.root.position, f.path)
		if rest > PLAN_AHEAD_M:
			return
		var lg: Array = f.legs[0]
		var goal: Vector3 = lg[1]
		if lg[0] == &"pt":
			f.path.append(goal)
			f.legs.pop_front()
			continue
		if _nav_left <= 0:
			return
		_nav_left -= 1
		var last := f.path[f.path.size() - 1] if not f.path.is_empty() else f.root.position
		var d := Vector2(goal.x - last.x, goal.z - last.z)
		var piece := goal
		if d.length() > CHUNK_M:
			var u := d.normalized() * CHUNK_M
			piece = Vector3(last.x + u.x, 0, last.z + u.y)
		else:
			f.legs.pop_front()
		var t9 := Time.get_ticks_usec()
		if _obs_cache.is_empty() or _frame - _obs_frame > 60:
			# Hallen zählen nicht: ihr Modell-Hüllkörper reicht übers Vorfeld (Torflügel, Markierungen); hinein und hinaus
			# gehen die Wege ohnehin nur durch die Tore (siehe _route_outside/_route_to_annex).
			var ex: Array = []
			var hall := get_parent().get_parent() if get_parent() != null else null
			var ops := hall.get_parent() as AirfieldOps if hall != null else null
			if ops != null and ops.hangars != null:
				ex.append_array(ops.hangars.halls)
			_obs_cache = GroundNav.obstacles(ex, true)
			_obs_frame = _frame
		stat_obs_us = maxi(stat_obs_us, Time.get_ticks_usec() - t9)
		var aw := to_global(last)
		var bw := to_global(piece)
		var t0 := Time.get_ticks_usec()
		var skip := 3.5 if f.legs.is_empty() else 0.0     # letztes Stück: Einstieg liegt im Saum der Maschine
		var c := GroundNav.CREW_CLEAR * 0.5
		# Startpunkt im Saum eines Hindernisses (vor dem Hallentor, neben der Maschine): Prüfung erst ab dem freien Punkt
		var dir := Vector3(bw.x - aw.x, 0, bw.z - aw.z)
		var dl := dir.length()
		if dl > 0.5:
			var k := 0.0
			while k < minf(6.0, dl - 0.5) and GroundNav.min_dist(_obs_cache, aw.x + dir.x / dl * k, aw.z + dir.z / dl * k) < c:
				k += 0.5
			aw += dir / dl * k
		if not GroundNav.segment_free(_obs_cache, aw, bw, c, skip):
			# billiger Umweg: Zwischenpunkt seitlich der Mitte (±3/6/9 m), beide Hälften frei? Sonst Wegsuche.
			var mid := (aw + bw) * 0.5
			var side := Vector3(-(bw.z - aw.z), 0, bw.x - aw.x).normalized()
			var found := false
			for off in [3.0, -3.0, 6.0, -6.0, 9.0, -9.0]:
				var m: Vector3 = mid + side * float(off)
				if GroundNav.segment_free(_obs_cache, aw, m, c) and GroundNav.segment_free(_obs_cache, m, bw, c, skip):
					f.path.append(_loc(m))
					found = true
					break
			if not found:
				stat_fallbacks += 1
				var t2 := Time.get_ticks_usec()
				for q in GroundNav.find_path(_obs_cache, aw, bw, GroundNav.CREW_CLEAR):
					f.path.append(_loc(q))
				stat_fallback_max_us = maxi(stat_fallback_max_us, Time.get_ticks_usec() - t2)
		stat_route_max_us = maxi(stat_route_max_us, Time.get_ticks_usec() - t0)
		f.path.append(piece)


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


## Diagnose (Leistung): Wege nach draußen – Anzahl und teuerstes Planungsstück (µs); Gesamtzeit je Bild.
static var stat_routes := 0
static var stat_route_max_us := 0
static var stat_frame_max_us := 0
static var stat_fallbacks := 0
static var stat_obs_us := 0

static var stat_fallback_max_us := 0
const CHUNK_M := 16.0
const PLAN_AHEAD_M := 8.0
const NAV_PER_FRAME := 1
const SETTLE_RECHECK_S := 2.0
var _nav_left := 1
var _obs_cache: Array = []
var _obs_frame := -1000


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
	t = CrewVoice.shown(nation_id, p.id, t)   # KI-Sprache: Umformulierung, falls vorhanden (nur Anzeige)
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
func _on_said(nation: int, pid: int, text: String, concept: StringName) -> void:
	if nation != nation_id or not is_inside_tree():
		return
	var f: Fig = figs.get(pid, null)
	if f == null or not f.root.visible:
		return
	var voice := CrewVoice.current if CrewVoice.enabled else null
	var ro := CrewRoster.current
	if voice != null and ro != null and ro.get_person(nation, pid) != null:   # Sprechzettel umformulieren lassen
		voice.rephrase(nation, pid, concept, text, MatchSetup._voice_ctx(ro.get_person(nation, pid)), func(_t): pass)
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


## Bilder/Tests: alle Figuren sofort an ihr Ziel stellen (wie nach dem Gehen), dann ein Schritt zum Hinsetzen.
func snap_all() -> void:
	var ro := CrewRoster.current
	if ro == null:
		return
	var now := SimClock.now_s()
	for p in ro.persons(nation_id):
		var f: Fig = figs.get(p.id, null)
		if f == null:
			f = _make(p)
		f.settled = false
		_update(f, p, now, 0.0, Vector3.INF, {})
		f.legs = []
		if not f.path.is_empty():
			f.root.position = f.path[f.path.size() - 1]
			f.path = PackedVector3Array()
		f.settled = false
		f.yaw = (CrewSpots.transform_of(p.spot).basis.get_euler().y if CrewSpots.in_annex(p.spot) else f.yaw)
		f.root.rotation.y = f.yaw
		var keep: float = p.arrive_s
		p.arrive_s = minf(p.arrive_s, now)
		_update(f, p, now, 0.0, Vector3.INF, {})
		p.arrive_s = keep
	_frame_body(0.0)


func is_seated(pid: int) -> bool:
	var f: Fig = figs.get(pid, null)
	return f != null and f.seated
