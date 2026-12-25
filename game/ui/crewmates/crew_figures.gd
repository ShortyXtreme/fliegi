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


func _ready() -> void:
	name = "Kameraden_%d" % nation_id
	if ResourceLoader.exists(MODEL):
		_model_scene = load(MODEL)
	var gs := get_parent() as Gefechtsstand
	paths = AnnexPaths.new(gs.solid_boxes if gs != null else [])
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


func _physics_process(dt: float) -> void:
	var ro := CrewRoster.current
	if ro == null:
		return
	var now := SimClock.now_s()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_local := to_local(cam.global_position) if cam != null else Vector3.INF
	var bench_used := {}
	for p in ro.persons(nation_id):
		var f: Fig = figs.get(p.id, null)
		if f == null:
			f = _make(p)
		_update(f, p, now, dt, cam_local, bench_used)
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
	f.target_spot = _visual_spot(p)
	figs[p.id] = f
	return f


func _update(f: Fig, p: Persona, now: float, dt: float, cam_local: Vector3, bench_used: Dictionary) -> void:
	var gone := p.status != Persona.Status.ACTIVE or p.spot == CrewSpots.FLIGHT
	var vspot := _visual_spot(p)
	var arrived_sim := not p.is_traveling(now)
	# Ziel neu?
	if vspot != f.target_spot:
		f.target_spot = vspot
		var tp := spot_pos(vspot)
		f.target = tp
		f.path = paths.find_path(f.root.position, tp) if paths != null else PackedVector3Array([tp])
		if f.seated:
			f.seated = false
	var tpos := f.target
	var dist := Vector2(f.root.position.x - tpos.x, f.root.position.z - tpos.z).length()
	var outside := not CrewSpots.in_annex(p.spot) or gone
	# Draußen und an der Tür angekommen: verschwinden (Halle/Vorfeld: Paket K2b)
	if outside and dist < 0.3:
		f.root.visible = false
		f.outside = true
		_anim(f, &"idle")
		return
	if f.outside and outside:
		return
	if f.outside and not outside:
		# kommt zurück: an der Tür auftauchen
		f.outside = false
		f.root.position = spot_pos(CrewSpots.DOOR)
		f.path = paths.find_path(f.root.position, tpos) if paths != null else PackedVector3Array([tpos])
	var near := cam_local == Vector3.INF or cam_local.distance_to(f.root.position) < VIS_RANGE
	# Gehen entlang des Weges
	if not f.path.is_empty():
		var rest := AnnexPaths.path_length(f.root.position, f.path)
		var left := maxf(p.arrive_s - now, 0.0) if not outside else 0.0
		var v := clampf(rest / maxf(left, 0.4), MIN_SPEED, MAX_SPEED) if left > 0.0 else (CrewSpots.HURRY_MPS if outside else 1.6)
		var step := v * dt
		while step > 0.0 and not f.path.is_empty():
			var q := f.path[0]
			var d := Vector3(q.x - f.root.position.x, 0, q.z - f.root.position.z)
			var l := d.length()
			if l <= step + 1e-4:
				f.root.position = Vector3(q.x, 0, q.z)
				f.path.remove_at(0)
				step -= l
			else:
				f.root.position += d / l * step
				var want := atan2(-d.x, -d.z)
				f.yaw = rotate_toward(f.yaw, want, TURN_RATE * dt)
				step = 0.0
		f.root.rotation.y = f.yaw
		f.root.visible = near
		_anim(f, &"run" if v > RUN_FROM else &"walk")
		_bubble(f, p, cam_local)
		return
	# angekommen: Blick wie der Ort, sitzen oder stehen
	var want_yaw := CrewSpots.transform_of(vspot).basis.get_euler().y
	f.yaw = rotate_toward(f.yaw, want_yaw, TURN_RATE * dt)
	f.root.rotation.y = f.yaw
	var seat := CrewSpots.is_seated(vspot) and arrived_sim
	if seat and CrewSpots.kind_of(vspot) == CrewSpots.BENCH:
		bench_used[int(CrewSpots.arg_of(vspot))] = true
	f.seated = seat
	# Sitzend zeigt die Sitzfigur (Pult: Gefechtsstand.figures, Bank: bench_figs); die Gehfigur ruht, der Sprechzettel bleibt.
	if f.model != null:
		f.model.visible = not seat
	f.root.visible = near
	_anim(f, ACT_SPOT_ANIM.get(p.activity, &"idle"))
	_bubble(f, p, cam_local)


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
