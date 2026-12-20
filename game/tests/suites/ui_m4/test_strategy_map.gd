extends TestSuite
## Pakete R4/R5 (docs/m4_vertrag.md §3.11): Planungstisch und Strategiekarte – nur Bekanntes, Zahlen
## nur mit Recht, Feindbild verblasst, Maus/Pad-Navigation, Übernehmen am Tisch, je Reiter Befehle
## über RoleService.submit.

const SUITE := "fast"
const B := Nations.BLUE

var clock: SimClock
var reg: GroundTargetRegistry
var eco: Economy
var rs: RoleService
var svc: IntelService
var desk: RoleDesk
var cs: ConvoyService
var bs: BuildService


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup(roads := false) -> void:
	clock = _node(SimClock.new(), "SimClock")
	reg = _node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	_node(RequestBus.new(), "Requests")
	_node(RadioReports.new(), "Radio")
	svc = _node(IntelService.new(), "Intel")
	if roads:
		eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
		eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
		eco.add_structure(Economy.load_def(&"ammo_factory"), B, &"t_ammo", Vector3(-300, 0, 0))
		eco.add_structure(Economy.load_def(&"creek_bridge"), B, &"t_bridge", Vector3(2015, 0, 0))
		eco.add_structure(Economy.load_def(&"refinery"), Nations.RED, &"r_ref", Vector3(9000, 0, 0))
		for ne in eco.nations:
			ne.research.load_nodes()
		eco.register(clock)
		cs = _node(ConvoyService.new(), "Convoys")
		cs.setup(eco, RoadNet.from_dict(load("res://tests/suites/economy/test_convoys.gd").graph()), clock)
		bs = _node(BuildService.new(), "Build")
		bs.setup(eco, cs, clock)
		cs.register_handlers(rs)
		bs.register_handlers(rs)
		Goods.put(eco.nation(B).store(eco.structure_at(&"t_depot").id), Goods.AVGAS, 4000.0)
	else:
		eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	desk = RoleDesk.create(world, clock, rs)


func _map(access := MapAccess.Access.PLAN) -> StrategyMap:
	var m := StrategyMap.new()
	m.setup(NationView.new(B), access, 1)
	m.size = Vector2(1280, 720)
	world.add_child(m)
	return m


func test_map_hides_unknown() -> Array:
	_setup()
	var m := _map(MapAccess.Access.VIEW)
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	var ids := func() -> Array: return m.visible_entries(SimClock.now_s()).map(func(e): return e.id)
	var before: bool = ids.call().has(ref.id)
	var own_n: int = m.visible_entries(0.0).filter(func(e): return e.own).size()
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	var after: bool = ids.call().has(ref.id)
	var none := _map(MapAccess.Access.NONE).visible_entries(0.0).is_empty()
	var ok: bool = not before and after and own_n == eco.nation(B).structures.size() and none
	return [ok, "Raffinerie Rot vorher %s, nach Überflug %s, eigene %d, im Flug leer %s" % [before, after, own_n, none]]


func test_map_hides_stocks_without_role() -> Array:
	_setup()
	var m := _map()
	m.set_tab(RoleService.Role.COMMAND)
	var cmd_lines := m.stock_lines().size()
	m.set_tab(RoleService.Role.SUPPLY)
	var sup_lines := m.stock_lines()
	var v := _map(MapAccess.Access.VIEW)
	v.set_tab(RoleService.Role.SUPPLY)
	var view_lines := v.stock_lines().size()
	clock.advance_steps(2)
	var head_plan := m.header_text(0.0)
	var head_view := v.header_text(0.0)
	var digit := RegEx.create_from_string("[0-9]")
	var ok: bool = cmd_lines == 0 and sup_lines.size() >= 3 and view_lines == 0 and head_plan.contains("Kriegskraft") \
		and head_plan.contains("Feind Rot: unbekannt") and not head_view.contains("Kriegskraft") and digit.search(head_view) == null
	return [ok, "Einsatzleiter %d Zeilen, Nachschub %d, nur Ansicht %d; Kopf Tisch „%s“, Ansicht „%s“" % [cmd_lines,
		sup_lines.size(), view_lines, head_plan, head_view]]


func test_stock_lines_german_names() -> Array:
	_setup()
	var m := _map()
	m.set_tab(RoleService.Role.SUPPLY)
	var all := "\n".join(m.stock_lines())
	var raw := ["timber", "aviation", "ersatz", "7.92mm", "20mm", "bomb50", "bomb250"]
	var leaked := ""
	for r in raw:
		if all.contains(r):
			leaked += r + " "
	var names_ok := true
	for g in Goods.ALL:
		names_ok = names_ok and Goods.NAMES.has(g) and Goods.display_name(g) != String(g)
	var ok: bool = leaked == "" and names_ok and all.contains("Flugbenzin") and all.contains("Bauholz")
	return [ok, "Rohnamen in Lagerzeilen: „%s“; Zeilen: %s" % [leaked, all.replace("\n", " | ")]]


func test_enemy_fades_with_age() -> Array:
	var a := StrategyMap.fade_for(0.0)
	var b := StrategyMap.fade_for(900.0)
	var c := StrategyMap.fade_for(10000.0)
	return [a == 1.0 and b < a and b > c and is_equal_approx(c, StrategyMap.FADE_MIN), "Deckkraft %.2f / %.2f / %.2f" % [a, b, c]]


func test_pad_and_mouse_navigation() -> Array:
	_setup()
	var m := _map()
	var c0 := m.center
	var jm := InputEventJoypadMotion.new()
	jm.axis = JOY_AXIS_LEFT_X
	jm.axis_value = 1.0
	m._unhandled_input(jm)
	m.pad_step(0.5)
	var moved := m.center.x - c0.x
	jm.axis_value = 0.0
	m._unhandled_input(jm)
	var z0 := m.zoom
	var tr := InputEventJoypadMotion.new()
	tr.axis = JOY_AXIS_TRIGGER_RIGHT
	tr.axis_value = 1.0
	m._unhandled_input(tr)
	m.pad_step(0.5)
	var zoomed_in := m.zoom < z0
	tr.axis_value = 0.0
	m._unhandled_input(tr)
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	m._unhandled_input(rb)
	var tab1 := m.tab
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = Vector2(100, 100)
	var anchor := m.screen_to_world(Vector2(100, 100))
	var z1 := m.zoom
	m._gui_input(wheel)
	var anchor2 := m.screen_to_world(Vector2(100, 100))
	var roundtrip := m.world_to_screen(m.screen_to_world(Vector2(300, 200))).distance_to(Vector2(300, 200))
	var ok: bool = moved > 100.0 and zoomed_in and tab1 == RoleService.Role.SUPPLY and m.zoom > z1 \
		and anchor.distance_to(anchor2) < 1.0 and roundtrip < 0.01
	return [ok, "Stick %.0f m, Zoom %.0f->%.0f m/px, RB -> %s, Mausrad hält Punkt %.2f m" % [moved, z0, m.zoom,
		RoleService.ROLE_NAMES[tab1], anchor.distance_to(anchor2)]]


func test_table_opens_map_and_take_over() -> Array:
	_setup()
	var t := PlanningTable.new()
	world.add_child(t)
	t.open_for(1)
	var m := t.map
	var has_map := m != null and m.access == MapAccess.Access.PLAN
	m.set_tab(RoleService.Role.SUPPLY)
	var none_before := RoleTabs.actions(m).is_empty()
	var r := m.toggle_take()
	var occ := rs.occupant(B, RoleService.Role.SUPPLY)
	var acts := RoleTabs.actions(m).size()
	var r2 := m.toggle_take()
	var occ2 := rs.occupant(B, RoleService.Role.SUPPLY)
	t.close()
	var closed := t.map == null and not t.is_open()
	var ok: bool = has_map and none_before and r == RoleService.Result.OK and occ == 1 and acts > 0 \
		and r2 == RoleService.Result.OK and occ2 == 0 and closed
	return [ok, "Karte am Tisch %s, Übernehmen %s (%d Befehle), Abgeben %s, geschlossen %s" % [has_map,
		RoleService.result_text(r), acts, RoleService.result_text(r2), closed]]


func test_view_only_cannot_plan() -> Array:
	_setup()
	rs.request_take(1, B, RoleService.Role.COMMAND)
	var m := _map(MapAccess.Access.VIEW)
	var r := m.request(RoleService.Role.COMMAND, RoleCommand.make(RoleCommand.CLEAR_FOCUS, {slot = 0}))
	var take := m.toggle_take()
	return [r == RoleService.Result.NOT_ALLOWED and take == RoleService.Result.NOT_ALLOWED and RoleTabs.actions(m).is_empty(),
		"Ansicht: Befehl %s, Übernehmen %s" % [RoleService.result_text(r), RoleService.result_text(take)]]


## Je Reiter: jede Befehlsgruppe einmal über die Karte einreichen; der Handler führt sie aus.
func test_each_tab_command_submits() -> Array:
	_setup(true)
	var red_ref := eco.structure_at(&"r_ref")
	svc.observe(B, red_ref.position + Vector3(0, 800, 0), 800.0)
	desk.make_briefing(B, 0.0)
	var dep := eco.structure_at(&"t_depot")
	dep.take_damage(DamageEvent.make(dep.id, DamageEvent.Kind.BLAST, dep.hp_max() * 0.5))
	var p := Plot.new()
	p.position = Vector3(3000, 1500, 0)
	p.seen_s = 0.0
	svc.intel(B).add_plot(p)
	eco.nation(B).aircraft.ready = 2
	eco.nation(B).aircraft.claim(11, 0)
	var report := []
	var all_ok := true
	for t in StrategyMap.TABS:
		rs.request_take(1, B, t)
		var m := _map()
		m.set_tab(t)
		if t == RoleService.Role.COMMAND:
			m.selected_id = red_ref.id
		var seen_groups := {}
		var res := []
		for a in RoleTabs.actions(m):
			if seen_groups.has(a.group) or a.group == "Rückgängig":
				continue
			seen_groups[a.group] = true
			if a.cmd.kind == RoleCommand.SET_LOADOUT:
				var r0 := m.request(t, a.cmd)     # Handler kommt aus Strang A (OrdnancePlanner)
				res.append("%s:%s" % [a.group, RoleService.result_text(r0)])
				all_ok = all_ok and r0 == RoleService.Result.OK
				continue
			var n_log := rs.action_log.size()
			var r := m.request(t, a.cmd)
			clock.advance_steps(1)
			var applied: bool = r == RoleService.Result.OK and rs.action_log.size() > n_log and bool(rs.action_log.back().ok)
			res.append("%s:%s" % [a.group, "ok" if applied else "NEIN(%s)" % a.label])
			all_ok = all_ok and applied
			clock.advance_steps(91)     # Schwerpunkt-Sperre (Lagebesprechung setzte schon einen)
		report.append("%s %s" % [RoleService.ROLE_NAMES[t], res])
		all_ok = all_ok and not res.is_empty()
	return [all_ok, "; ".join(report)]


func test_ai_suggestion_in_tab() -> Array:
	_setup()
	rs.request_take(1, B, RoleService.Role.SUPPLY)
	var m := _map()
	m.set_tab(RoleService.Role.SUPPLY)
	m.nation_ai = NationAI.create(B)
	var fs := eco.nation(B).first_of(&"fuel_store")
	m.nation_ai.brains[RoleService.Role.SUPPLY].suggestion = {cmd = RoleCommand.make(RoleCommand.SET_MIN_STOCK,
		{store_id = fs.id, good = Goods.AVGAS, amount = 3000.0, _reason = "x"}), reason = "Lager knapp"}
	var acts := RoleTabs.actions(m)
	var first: Dictionary = acts[0] if not acts.is_empty() else {}
	var r := m.request(m.tab, first.cmd)
	clock.advance_steps(1)
	var ok: bool = first.group == "Vorschlag" and not first.cmd.has("_reason") and r == RoleService.Result.OK \
		and is_equal_approx(eco.nation(B).min_stock_of(fs.id, Goods.AVGAS), 3000.0)
	return [ok, "„%s“ übernommen: %s" % [first.get("label", ""), RoleService.result_text(r)]]
