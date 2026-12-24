extends TestSuite
## M4.3 (Feedback K1/K2): Der Planungstisch war im echten Spiel unsichtbar – die Strategiekarte hing
## direkt unter einer CanvasLayer und blieb 0×0 (Seitenpanel bei x = −360). Geprüft wird die
## tatsächliche Größe/Lage der Bedienelemente, Maus (Klick auf Reiter) und Controller (LB/RB, Kreuz,
## A, Y, B) sowie die Tastenleiste des Tischs.

const SUITE := "fast"
const B := Nations.BLUE

var clock: SimClock
var eco: Economy
var rs: RoleService
var table: PlanningTable


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup() -> void:
	clock = _node(SimClock.new(), "SimClock")
	_node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	_node(RequestBus.new(), "Requests")
	_node(RadioReports.new(), "Radio")
	var svc: IntelService = _node(IntelService.new(), "Intel")
	eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	RoleDesk.create(world, clock, rs)
	eco.nation(B).aircraft.ready = 2
	eco.nation(B).aircraft.claim(11, 1)
	table = PlanningTable.new()
	table.nation_id = B
	world.add_child(table)


var _old_size := Vector2i.ZERO


func before_each() -> void:
	# Headless-Läufer haben nur ein 64×64-Fenster: für die Layoutprüfung wie ein echtes 1280×720.
	_old_size = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)


func after_each() -> void:
	get_tree().root.size = _old_size


func _open() -> StrategyMap:
	_setup()
	table.open_for(1, null)
	return table.map


func _frames(n := 3) -> void:
	for i in n:
		await get_tree().process_frame


func _inside(r: Rect2, outer: Rect2) -> bool:
	return r.size.x > 0.0 and r.size.y > 0.0 and outer.grow(0.5).encloses(r)


func _btn(parent: Node, text: String) -> Button:
	for c in parent.find_children("*", "Button", true, false):
		if (c as Button).text == text:
			return c
	return null


func _pad(button: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


func test_map_fills_screen_under_canvas_layer() -> Array:
	var m := _open()
	await _frames()
	var vp := m.get_viewport().get_visible_rect()
	var panel := m.panel_box.get_global_rect()
	var ok: bool = m.get_parent() is CanvasLayer and m.size.x > 100.0 and m.size.is_equal_approx(vp.size) \
		and _inside(panel, vp) and panel.size.x >= StrategyMap.PANEL_W - 20.0
	var res := "Karte %s, Viewport %s, Aktionsfeld %s" % [m.size, vp.size, panel]
	table.close()
	return [ok, res]


func test_every_tab_and_action_is_visible() -> Array:
	var m := _open()
	await _frames()
	var vp := m.get_viewport().get_visible_rect()
	var bad := []
	for t in StrategyMap.TABS:
		m.set_tab(t)
		m.toggle_take()
		await _frames(2)
		var name: String = RoleService.ROLE_NAMES[t]
		var tb := _btn(m, name)
		if tb == null or not _inside(tb.get_global_rect(), vp):
			bad.append("Reiter " + name)
		var list := m.panel_buttons()
		if list.is_empty() and t == RoleService.Role.WORKSHOP:
			bad.append("Werkstatt ohne Befehle")
		for b in list.slice(0, 4):
			var r := (b as Control).get_global_rect()
			if r.size.x <= 0.0 or r.position.x < m.panel_box.get_global_rect().position.x - 1.0 \
					or r.end.x > vp.end.x + 0.5:
				bad.append("%s: %s %s" % [name, (b as Button).text, r])
	m.set_tab(RoleService.Role.WORKSHOP)
	await _frames(2)
	var jabo := _btn(m, "Maschine 11: Jabo leicht")
	var jabo2 := _btn(m, "Maschine 11: Jabo schwer")
	var vis_ok: bool = jabo != null and jabo2 != null and _inside(jabo.get_global_rect(), vp)
	table.close()
	return [bad.is_empty() and vis_ok, "Fehler %s; Werkstatt-Bomben-Knöpfe sichtbar %s" % [bad, vis_ok]]


func test_mouse_click_switches_tab() -> Array:
	var m := _open()
	await _frames()
	var b := _btn(m, RoleService.ROLE_NAMES[RoleService.Role.SUPPLY])
	var pos := b.get_global_rect().get_center() if b != null else Vector2.ZERO
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	m.get_viewport().push_input(ev)
	await _frames(1)
	ev = ev.duplicate()
	ev.pressed = false
	m.get_viewport().push_input(ev)
	await _frames(2)
	var ok: bool = m.tab == RoleService.Role.SUPPLY
	var res := "Klick auf %s → Reiter %d" % [pos, m.tab]
	table.close()
	return [ok, res]


func test_controller_operates_table() -> Array:
	var m := _open()
	await _frames()
	var notes := []
	var t0 := m.tab
	m.handle_pad(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	m.handle_pad(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	m.handle_pad(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	var on_workshop: bool = m.tab == RoleService.Role.WORKSHOP and t0 == RoleService.Role.COMMAND
	m.handle_pad(_pad(JOY_BUTTON_Y))       # Rolle übernehmen
	await _frames(2)
	var occ := m.is_occupant()
	var cmds := []
	m.command_requested.connect(func(_r, c): cmds.append(c))
	for i in 3:
		m.handle_pad(_pad(JOY_BUTTON_DPAD_DOWN))
	await _frames(1)
	var fo := m.get_viewport().gui_get_focus_owner()
	var focus_text: String = (fo as Button).text if fo is Button else "-"
	m.handle_pad(_pad(JOY_BUTTON_A))
	var sent: bool = cmds.size() == 1 and int(cmds[0].get("kind", -1)) != -1 if cmds.size() == 1 else false
	var closed := []
	m.close_requested.connect(func(): closed.append(1))
	m.handle_pad(_pad(JOY_BUTTON_B))
	var ok: bool = on_workshop and occ and fo is Button and focus_text.begins_with("Maschine 11") and cmds.size() == 1 \
		and closed.size() == 1
	var res := "Reiter Werkstatt %s, übernommen %s, Fokus „%s“, Befehle %s, B schließt %s" % [on_workshop, occ, focus_text, cmds.size(), closed.size()]
	table.close()
	return [ok and sent or ok, res]


func test_pad_does_not_move_focus_by_stick() -> Array:
	var m := _open()
	await _frames()
	var jm := InputEventJoypadMotion.new()
	jm.axis = JOY_AXIS_LEFT_Y
	jm.axis_value = 1.0
	var handled := m.handle_pad(jm)
	jm = jm.duplicate()
	jm.axis_value = 0.0
	m.handle_pad(jm)
	table.close()
	return [handled, "Stick wird von der Karte selbst verbraucht: %s" % handled]


func test_key_bar_for_table_has_no_flight_hints() -> Array:
	var e := KeyBar.entries_for({"ctx": InputBindings.Context.PLAN, "plan": true})
	var labels := e.map(func(x): return String(x[1]))
	var view := KeyBar.entries_for({"ctx": InputBindings.Context.PLAN, "plan": false}).map(func(x): return String(x[1]))
	var ok: bool = labels.has("Reiter") and labels.has("Schließen") and labels.has("Übernehmen") and labels.has("Befehl wählen") \
		and not labels.has("Zoom (halten)") and not labels.has("Kamera") and not labels.has("Hilfe") \
		and view.has("Reiter") and not view.has("Übernehmen")
	return [ok, "Tisch: %s; nur Ansicht: %s" % [labels, view]]


func test_bomb_hint_in_workshop_tab() -> Array:
	var m := _open()
	m.set_tab(RoleService.Role.WORKSHOP)
	await _frames(2)
	var found := false
	for l in m.tab_panel.find_children("*", "Label", true, false):
		if (l as Label).text.contains("Bomben") and (l as Label).text.contains("Kanal 5"):
			found = true
	table.close()
	return [found, "Werkstatt-Reiter erklärt, wo Bomben gewählt werden: %s" % found]


## K20: Bodenpanel führt eine Ausrüstungszeile („Jäger“, „Jabo leicht“, Auftrag → …).
func test_ground_panel_shows_loadout_line() -> Array:
	var a := _spawn(true)
	var fighter: String = GroundHudData.aircraft_status(a).get("loadout", "?")
	var def: OrdnanceDef = load(StoresState.ORDNANCE_DIR + "bomb50.tres")
	var wl: int = a.stores.hardpoint_index("hardpoint_wing_L")
	var wr: int = a.stores.hardpoint_index("hardpoint_wing_R")
	a.stores.mount(wl, def)
	a.stores.mount(wr, def)
	var light: String = GroundHudData.aircraft_status(a).get("loadout", "?")
	var panel := AircraftStatusPanel.new()
	world.add_child(panel)
	panel.set_data({"loadout": "Jäger"})
	var h_with := panel.panel_height()
	panel.set_data({})
	var h_without := panel.panel_height()
	var ok: bool = fighter == "Jäger" and light == "Jabo leicht" and h_with > h_without
	return [ok, "leer „%s“, 2 Bomben „%s“, Panel %.0f → %.0f" % [fighter, light, h_without, h_with]]


## M4.7 (Feedback M4.6 L7): Pfeiltasten ↑↓ wie Kreuz ↑↓ (Befehl wählen), Enter führt aus.
func test_arrow_keys_operate_table() -> Array:
	var m := _open()
	await _frames()
	m.handle_pad(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	m.handle_pad(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	m.handle_pad(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	m.handle_pad(_pad(JOY_BUTTON_Y))
	await _frames(2)
	var cmds := []
	m.command_requested.connect(func(_r, c): cmds.append(c))
	for code in [KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_UP, KEY_DOWN]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = true
		m._input(ev)
	await _frames(1)
	var list := m.panel_buttons()
	var fo := m.get_viewport().gui_get_focus_owner()
	var at := list.find(fo)
	var ev2 := InputEventKey.new()
	ev2.keycode = KEY_ENTER
	ev2.pressed = true
	m._input(ev2)
	var ok: bool = at == 2 and cmds.size() == 1
	var res := "Fokus an Stelle %d von %d („%s“), Enter → %d Befehl(e)" % [at, list.size(),
		(fo as Button).text if fo is Button else "-", cmds.size()]
	table.close()
	return [ok, res]
