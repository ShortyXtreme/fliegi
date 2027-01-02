extends TestSuite
## M4.13 Büro 3D (docs/buero_3d_konzept.md, PO 02.01.: Richtung A „Registratur“): Pulte als Schreibtisch – drei Ebenen
## (Tisch → Mappe → Stelle), Panel auf dem Papier (SubViewport), Maus per Strahl auf die Papier-UV, Registerlaschen mit
## Signalreitern, Miniaturen auf dem Lageplan, Doppelseiten-Layout ohne Überlappung, Rückfall „Einfach“. Nur Oberfläche:
## Befehle laufen wie bisher über Workplace.request → ServerRequests (geprüft über das Aktionsprotokoll).

const SUITE := "fast"

var clock: SimClock
var eco: Economy
var rs: RoleService
var bus: RequestBus
var cs: ConvoyService
var bs: BuildService
var council: Council

const B := Nations.BLUE


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup() -> void:
	clock = _node(SimClock.new(), "SimClock")
	_node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	bus = _node(RequestBus.new(), "Requests")
	var svc: IntelService = _node(IntelService.new(), "Intel")
	_node(RadioReports.new(), "Radio")
	eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
	eco.add_structure(Economy.load_def(&"hangar"), B, &"t_hangar", Vector3(4000, 0, 300))
	eco.add_structure(Economy.load_def(&"institute"), B, &"t_inst", Vector3(-3000, 0, 0))
	eco.register(clock)
	cs = _node(ConvoyService.new(), "Convoys")
	cs.setup(eco, RoadNet.from_dict(load("res://tests/suites/economy/test_convoys.gd").graph()), clock)
	bs = _node(BuildService.new(), "Build")
	bs.setup(eco, cs, clock)
	cs.register_handlers(rs)
	bs.register_handlers(rs)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	RoleDesk.create(world, clock, rs)
	council = Gefechtsstand.create_services(world, clock, rs, bus).council
	for n in Nations.COUNT:
		eco.nation(n).research.load_nodes()


func _open(place: StringName, mode := 1) -> Workplace:
	var w := Workplace.new()
	w.place_id = place
	w.nation_id = B
	w.mode_3d = mode
	world.add_child(w)
	await _step(2)
	w.open_for(1)
	await _step(4)
	return w


func _key(code: int) -> void:
	for p in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


func _pad(button: int) -> void:
	for p in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


## Bildschirmpunkt eines Papier-Pixels der offenen Mappe (für Mausklicks per Strahl).
func _screen_of(w: Workplace, paper_px: Vector2) -> Vector2:
	var dv := w.desk_view
	var loc := dv.paper_to_local(paper_px)
	return w.camera.unproject_position(dv.spread.to_global(loc))


func _click(at: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	Input.parse_input_event(mv)
	await _step(1)
	for p in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


## Ebenen: Öffnen = Tisch (Mappen liegen, je Blatt eine), ←/→ bzw. Kreuz wählt, Enter/A schlägt das gewählte Blatt auf,
## Esc/B klappt zu (Ebene 1), Esc/B auf dem Tisch steht auf. Panel liegt im SubViewport, Tastenhinweise am Bildschirm.
func test_desk_levels_keys_and_pad() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	rs.request_take(1, B, RoleService.Role.WORKSHOP)
	var w := await _open(Workplaces.WORKSHOP)
	var p: WorkplacePanel = w.panel
	var in_vp: bool = w.desk_view != null and p.get_viewport() == w.desk_view.vp and p.desk3d
	var l1 := w.desk_level() == 1
	var folders := w.desk_view._folders.size()
	await _key(KEY_RIGHT)
	var sel1 := w.desk_view.sel == 1
	await _key(KEY_ENTER)
	await _step(2)
	var opened := w.desk_level() == 2 and p.akte.page == 1
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	var turned := p.akte.page == 2 and w.desk_view.sel == 2
	var hud: bool = String(w.desk_view._keys.text).contains("Esc / B") and w.desk_view._hint.text != ""
	await _pad(JOY_BUTTON_B)
	await _step(1)
	var back := w.desk_level() == 1 and w.is_open()
	await _pad(JOY_BUTTON_DPAD_LEFT)
	await _pad(JOY_BUTTON_A)
	await _step(1)
	var pad_open := w.desk_level() == 2 and p.akte.page == 1
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _step(1)
	var closed := not w.is_open()
	w.queue_free()
	get_tree().root.size = old
	var ok := in_vp and l1 and folders == 4 and sel1 and opened and turned and hud and back and pad_open and closed
	return [ok, "im Papier %s, Tisch %s (%d Mappen), → wählt %s, Enter öffnet %s, RB blättert %s, Hinweise %s, B zurück %s, Kreuz+A %s, Esc Esc zu %s" % [
		in_vp, l1, folders, sel1, opened, turned, hud, back, pad_open, closed]]


## Maus: auf dem Tisch öffnet ein Klick auf die Mappe; aufgeschlagen trifft der Strahl das Papier – ein Klick auf das
## Register „Bewaffnung“ schlägt es auf, ein Klick auf eine Registerlasche wechselt das Blatt, ein Klick neben die Mappe
## klappt zu. Vordruck per Mausklick = Befehl als Peer 1 (Aktionsprotokoll).
func test_desk_mouse_ray_on_paper() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	rs.request_take(1, B, RoleService.Role.WORKSHOP)
	var w := await _open(Workplaces.WORKSHOP)
	var dv := w.desk_view
	dv.snap()
	await _step(2)
	# Ebene 1: Klick auf die zweite Mappe (Forschung)
	var f1: Node3D = dv._folders[1].node
	await _click(w.camera.unproject_position(f1.global_position + Vector3(0, 0.012, 0)))
	dv.snap()
	await _step(3)
	var p: WorkplacePanel = w.panel
	var open_click := w.desk_level() == 2 and p.akte.page == 1
	# Register „Bewaffnung“ auf dem Papier anklicken
	var sp := p.akte.spot_by_id("ordner:bewaffnung")
	var reg_ok := false
	if sp != null:
		var px := (p.akte.position + sp.position + sp.size * 0.5) * p.ui_scale
		await _click(_screen_of(w, px))
		await _step(3)
		reg_ok = String(p.ui.get("folder", "")) == "bewaffnung"
	# Registerlasche „Wünsche“ (3D) anklicken
	var tab: Dictionary = dv._tabs[2]
	var tc := (tab.rect as Rect2).get_center()
	await _click(w.camera.unproject_position(dv.spread.to_global(Vector3(tc.x, 0.0122, tc.y))))
	await _step(2)
	var tab_ok := p.akte.page == 2
	# Vordruck „Namensschild zurück …“ per Maus: Rolle wird abgegeben (Befehl über Workplace.request)
	var rel: Button = null
	for b in p.buttons():
		if b.text == Workplace.RELEASE_LABEL:
			rel = b
	var form_ok := false
	if rel != null:
		var px2 := rel.get_global_rect().get_center()
		await _click(_screen_of(w, px2))
		clock.advance_steps(1)
		await _step(2)
		form_ok = rs.occupant(B, RoleService.Role.WORKSHOP) == 0
	# Klick neben die Mappe: zuklappen
	await _click(Vector2(30, 360))
	await _step(1)
	var beside := w.desk_level() == 1
	w.close()
	w.queue_free()
	get_tree().root.size = old
	var ok := open_click and reg_ok and tab_ok and form_ok and beside
	return [ok, "Mappe per Klick %s, Register per Klick %s, Lasche %s, Vordruck per Klick %s, daneben zu %s" % [open_click, reg_ok, tab_ok, form_ok, beside]]


## Doppelseite: Akte links, Lage/Detail/Vordrucke rechts – nichts überlappt, alles auf dem Papier; die Stellen der Akte
## liegen auf der linken Seite. Signalreiter: Forschung läuft → Gelb an Lasche und Mappe.
func test_desk_layout_and_signals() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	var bad := []
	for place in Workplaces.DESKS:
		var role: int = Workplaces.ROLE_OF[place]
		if role != RoleService.Role.PILOT:
			rs.request_take(1, B, role)
		var w := await _open(place)
		w.open_object(0)
		await _step(3)
		var p: WorkplacePanel = w.panel
		var vs := Vector2(w.desk_view.vp.size) / p.ui_scale
		var L := WorkplacePanel.layout_3d(vs.x, vs.y)
		var parts := [L.header, L.akte, L.detail, L.mappe]
		for i in parts.size():
			if not Rect2(Vector2.ZERO, vs).encloses(parts[i]):
				bad.append("%s Teil %d außerhalb" % [place, i])
			for j in range(i + 1, parts.size()):
				if (parts[i] as Rect2).intersects(parts[j]):
					bad.append("%s %d/%d" % [place, i, j])
		if (L.akte as Rect2).end.x > vs.x * 0.5 or (L.header as Rect2).position.x < vs.x * 0.5:
			bad.append("%s Falz" % place)
		w.close()
		w.queue_free()
		if role != RoleService.Role.PILOT:
			rs.release(1, B, role)
		await _step(1)
	# Signalreiter
	rs.request_take(1, B, RoleService.Role.WORKSHOP)
	eco.nation(B).research.current = &"weapon_127"
	var w2 := await _open(Workplaces.WORKSHOP)
	w2.open_object(1)
	await _step(3)
	var sig: MeshInstance3D = (w2.desk_view._tabs[1].node as Node).get_node("Signalreiter")
	var yellow: bool = sig.visible and (sig.material_override as StandardMaterial3D).albedo_color.is_equal_approx(DeskPaper.SIG_RUN)
	w2.close()
	w2.queue_free()
	eco.nation(B).research.current = &""
	get_tree().root.size = old
	var ok := bad.is_empty() and yellow
	return [ok, "Layout %s, Signalreiter Forschung gelb %s" % [bad, yellow]]


## Lageplan: Miniaturen stehen auf den Anlagen (eine je sichtbarer Anlage) und folgen dem Zoom; mit einer Baukarte
## in der Hand bleiben sie stehen. Lampe: Schatten nur, solange das Pult offen ist.
func test_desk_minis_and_lamp() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	rs.request_take(1, B, RoleService.Role.FIELD)
	var w := await _open(Workplaces.FIELD)
	w.open_object(0)
	await _step(4)
	var p: WorkplacePanel = w.panel
	var minis: DeskMinis = w.desk_view._minis
	var shown := minis.get_children().filter(func(m): return (m as Node3D).visible).size()
	var items: int = (p.akte._map_view.sec.items as Array).size() if p.akte._map_view != null else -1
	var pos0 := {}
	for m in minis.get_children():
		pos0[m.get_instance_id()] = [(m as Node3D).position, (m as Node3D).visible]
	p.map_input("zoom", 1)
	await _step(3)
	var moved := false
	for m in minis.get_children():
		var was: Array = pos0.get(m.get_instance_id(), [])
		if not was.is_empty() and ((m as Node3D).position.distance_to(was[0]) > 0.001 or (m as Node3D).visible != bool(was[1])):
			moved = true          # rückt mit der Karte bzw. verschwindet am Kartenrand
	# Baukarte in die Hand: die Miniaturen bleiben stehen, das Blatt markiert die Ziele (Bauauftrag selbst: test_buero_m4_13)
	var picked := p.activate_spot("baukarte:flak_position")
	await _step(2)
	var built: bool = picked and not p.akte.carry.is_empty() and minis.visible
	var lamp: SpotLight3D = w.desk_view._lamp
	var shadow_open := lamp != null and lamp.shadow_enabled
	w.close()
	var shadow_closed := lamp != null and not lamp.shadow_enabled
	w.queue_free()
	get_tree().root.size = old
	var ok := shown > 0 and shown <= items and moved and built and shadow_open and shadow_closed
	return [ok, "Zoom %s/%s, Miniaturen %d von %d Anlagen, folgen dem Zoom %s, Baukarte in der Hand %s, Lampenschatten offen %s / zu %s" % [
		p.ui.get("zoom", -1), (p.akte._map_view.sec.get("zoom", -1) if p.akte._map_view != null else -2), shown, items, moved, built, shadow_open, shadow_closed]]


## Rückfall „Büro: Einfach“: Panel wie bisher auf dem Bildschirm (CanvasLayer), kein Schreibtisch; Einstellung wirkt.
func test_desk_fallback_simple() -> Array:
	_setup()
	rs.request_take(1, B, RoleService.Role.SUPPLY)
	var w := await _open(Workplaces.SUPPLY, 0)
	var flat: bool = w.desk_view == null and w.panel != null and not (w.panel as WorkplacePanel).desk3d \
		and w.panel.get_viewport() == get_tree().root and w.desk_level() == 2
	w.close()
	w.queue_free()
	var old_v = GameSettings.get_value("buero")
	GameSettings.set_value("buero", "einfach")
	var off := not DeskView.enabled()
	GameSettings.set_value("buero", old_v)
	var on := DeskView.enabled()
	return [flat and off and on, "Rückfall am Bildschirm %s, Einstellung einfach %s / 3d %s" % [flat, off, on]]
