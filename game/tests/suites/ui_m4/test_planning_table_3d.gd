extends TestSuite
## Planungstisch 3D (docs/planungstisch_konzept.md): Tisch öffnet/schließt (Kamera schwenkt und kehrt zurück),
## Figuren zeigen nur das Wissen der eigenen Nation (keine unentdeckten Feindobjekte), Bedienkette mit Controller
## und Maus, ein Befehl über den Vordruck kommt im RoleDesk an, Rückfall „Einfach“ = alte 2D-Karte, Epochen-Stufen.

const SUITE := "fast"
const B := Nations.BLUE

var clock: SimClock
var eco: Economy
var rs: RoleService
var svc: IntelService
var table: PlanningTable
var player_cam: Camera3D
var _old_size := Vector2i.ZERO


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func before_each() -> void:
	_old_size = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)


func after_each() -> void:
	get_tree().root.size = _old_size
	TableEpoch.override_tier = 0


func _setup(mode := 1) -> void:
	clock = _node(SimClock.new(), "SimClock")
	_node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	_node(RequestBus.new(), "Requests")
	_node(RadioReports.new(), "Radio")
	svc = _node(IntelService.new(), "Intel")
	eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	RoleDesk.create(world, clock, rs)
	eco.nation(B).aircraft.ready = 2
	eco.nation(B).aircraft.claim(11, 1)
	player_cam = Camera3D.new()
	player_cam.name = "PlayerCam"
	world.add_child(player_cam)
	player_cam.position = Vector3(0.5, 1.7, 2.5)
	player_cam.make_current()
	table = PlanningTable.new()
	table.nation_id = B
	table.mode_3d = mode
	world.add_child(table)


func _frames(n := 3) -> void:
	for i in n:
		await get_tree().process_frame


func _pad(button: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


func _btn_prefix(parent: Node, prefix: String) -> Button:
	for c in parent.find_children("*", "Button", true, false):
		if (c as Button).text.begins_with(prefix) and (c as Button).is_visible_in_tree():
			return c
	return null


func _click(vp: Viewport, pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	vp.push_input(ev)
	await _frames(1)
	ev = ev.duplicate()
	ev.pressed = false
	vp.push_input(ev)
	await _frames(1)


func _refinery() -> Structure:
	return eco.nation(Nations.RED).first_of(&"refinery")


func _open() -> TableView:
	table.open_for(1, null)
	var tv := table.map as TableView
	if tv != null:
		tv.update_figures()
		table.desk3d.snap_camera()
	return tv


func test_table3d_opens_and_closes() -> Array:
	_setup()
	var ch := Node3D.new()
	world.add_child(ch)
	table.open_for(1, ch)
	await _frames(2)
	var tv := table.map as TableView
	var vp := world.get_viewport()
	var cam_on := vp.get_camera_3d() == table.desk3d.camera
	var hidden := not ch.visible
	var layer_ok: bool = tv != null and tv.get_parent() is CanvasLayer and tv.size.is_equal_approx(vp.get_visible_rect().size)
	var swing := table.desk3d.is_animating()
	var had_tv := tv != null
	table.close()
	await _frames(1)
	var back := vp.get_camera_3d() == player_cam
	var ok: bool = had_tv and cam_on and hidden and layer_ok and swing and back and ch.visible and table.map == null \
		and not table.desk3d.is_open
	return [ok, "3D-Bedienung %s, Tischkamera %s, Schwenk läuft %s, Figur versteckt %s, Ebene %s; zu: Spielerkamera %s, Figur sichtbar %s" % [
		had_tv, cam_on, swing, hidden, layer_ok, back, ch.visible]]


func test_table3d_figures_only_known() -> Array:
	_setup()
	var tv := _open()
	var ref := _refinery()
	var red_n := eco.nation(Nations.RED).structures.size()
	var before := TableFigures.enemy_ids(tv.figures())
	var own_n: int = tv.figures().filter(func(f): return f.own and String(f.key).begins_with("s")).size()
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	var known: Array = Array(svc.intel(B).known_ids(Nations.NONE, -1))
	tv.update_figures()
	var after := TableFigures.enemy_ids(tv.figures())
	# Feindverband (Plot) erscheint als Block mit Zahl-Täfelchen
	var p := Plot.new()
	p.position = ref.position + Vector3(-3000, 0, 0)
	p.count_min = 4
	p.count_max = 6
	p.owner_nation = Nations.RED
	svc.intel(B).add_plot(p)
	tv.update_figures()
	var raids: Array = tv.figures().filter(func(f): return f.kind == &"raid")
	table.desk3d.figures._process(5.0)
	table.desk3d.figures._process(5.0)
	var counts := table.desk3d.figures.instance_counts()
	var enemies: int = tv.figures().filter(func(f): return not f.own).size()
	var ok: bool = before.is_empty() and after.has(ref.id) and after.size() == known.filter(func(i): return svc.intel(B).record(i).owner_nation != B).size() \
		and after.size() < red_n and own_n == eco.nation(B).structures.size() and raids.size() == 1 \
		and String(raids[0].count_text) == p.count_text() and int(counts[&"base_rd"]) == enemies and int(counts[&"base_sq"]) >= own_n
	var res := "vorher Feind %s, nach Überflug %s (Rot hat %d Anlagen), eigene %d, Verband %s, Instanzen rund %d = Feindfiguren %d" % [
		before, after, red_n, own_n, raids.map(func(f): return f.count_text), int(counts[&"base_rd"]), enemies]
	table.close()
	return [ok, res]


func test_table3d_controller_chain_reaches_role_desk() -> Array:
	_setup()
	var tv := _open()
	var ref := _refinery()
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	tv.update_figures()
	await _frames(2)
	var notes := []
	tv.handle_pad(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	tv.handle_pad(_pad(JOY_BUTTON_LEFT_SHOULDER))
	var tab_ok := tv.tab == RoleService.Role.COMMAND
	tv.handle_pad(_pad(JOY_BUTTON_Y))     # Einsatzleiter übernehmen
	var occ := tv.is_occupant()
	# Kreuz → bis zur Raffinerie (Feindziele kommen nach den Verbänden zuerst)
	for i in 8:
		if tv.selected_key == "e%d" % ref.id:
			break
		tv.handle_pad(_pad(JOY_BUTTON_DPAD_RIGHT))
	var picked := tv.selected_key == "e%d" % ref.id and tv.selected_id == ref.id
	var card := tv.card_text()
	await _frames(2)
	# Kreuz ↓ bis „Schwerpunkt 1 auf Auswahl“, A stempelt
	var target := "Schwerpunkt 1 auf Auswahl"
	for i in 12:
		tv.handle_pad(_pad(JOY_BUTTON_DPAD_DOWN))
		var fo := tv.get_viewport().gui_get_focus_owner()
		if fo is Button and (fo as Button).text == target:
			break
	var fo := tv.get_viewport().gui_get_focus_owner()
	var focus_text: String = (fo as Button).text if fo is Button else "-"
	tv.handle_pad(_pad(JOY_BUTTON_A))
	var stamp := tv.stamp_text()
	clock.advance_steps(2)
	var f0: Dictionary = RoleDesk.current.desk(B).focus[0]
	var arrived: bool = not f0.is_empty() and int(f0.get("target_id", 0)) == ref.id
	tv.update_figures()
	var flag := tv.figures().any(func(f): return f.kind == &"flag")
	var closed := []
	tv.close_requested.connect(func(): closed.append(1))
	tv.handle_pad(_pad(JOY_BUTTON_B))
	var ok: bool = tab_ok and occ and picked and card.contains("Planquadrat") and focus_text == target and stamp == "BEFEHL ERTEILT" \
		and arrived and flag and closed.size() == 1
	var res := "Reiter %s, übernommen %s, Figur gewählt %s (Kärtchen „%s“), Fokus „%s“, Stempel „%s“, RoleDesk Schwerpunkt 1 → %s, Fähnchen %s, B %d" % [
		tab_ok, occ, picked, card.replace("\n", " / "), focus_text, stamp, f0.get("target_id", "-"), flag, closed.size()]
	table.close()
	return [ok, res]


func test_table3d_mouse_chain() -> Array:
	_setup()
	var tv := _open()
	var ref := _refinery()
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	tv.update_figures()
	tv.toggle_take()
	tv.select_figure("e%d" % ref.id)       # Kamera fährt hin
	table.desk3d.snap_camera()
	await _frames(2)
	var vp := tv.get_viewport()
	tv.selected_key = ""
	tv.selected_id = 0
	var at := tv.world_to_screen(ref.position)
	await _click(vp, at)
	var picked := tv.selected_id == ref.id
	var b := _btn_prefix(tv, "Kopfgeld +25")
	var hit := b != null
	if b != null:
		await _click(vp, b.get_global_rect().get_center())
	var stamp := tv.stamp_text()
	clock.advance_steps(2)
	var bounty_ok: bool = int(RoleDesk.current.desk(B).bounties.get(ref.id, 0)) == 25
	# Mausrad senkt die Kamera, rechte Taste zieht die Karte
	var d0 := tv.dist
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(400, 360)
	tv._gui_input(wheel)
	var c0 := tv.center
	var rb := InputEventMouseButton.new()
	rb.button_index = MOUSE_BUTTON_RIGHT
	rb.pressed = true
	tv._gui_input(rb)
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(-60, 0)
	tv._gui_input(mm)
	rb = rb.duplicate()
	rb.pressed = false
	tv._gui_input(rb)
	var ok: bool = picked and hit and stamp == "BEFEHL ERTEILT" and bounty_ok and tv.dist < d0 and tv.center.x > c0.x
	var res := "Klick auf Figur %s → Auswahl %s, Vordruck Kopfgeld %s, Stempel „%s“, im RoleDesk %s, Rad %.2f→%.2f m, Ziehen %.0f m" % [
		at, picked, hit, stamp, bounty_ok, d0, tv.dist, tv.center.x - c0.x]
	table.close()
	return [ok, res]


func test_table3d_projection_roundtrip() -> Array:
	_setup()
	var tv := _open()
	var bad := []
	for s in [Vector2(300, 300), Vector2(500, 420), Vector2(700, 200)]:
		var w := tv.screen_to_world(s)
		var back := tv.world_to_screen(w)
		if back.distance_to(s) > 0.5:
			bad.append("%s→%s" % [s, back])
	table.close()
	return [bad.is_empty(), "Bildschirm → Karte → Bildschirm: Abweichungen %s" % [bad]]


func test_table_simple_fallback() -> Array:
	_setup(0)
	table.open_for(1, null)
	var m := table.map
	var simple: bool = m != null and not (m is TableView) and table.desk3d == null
	var cam_kept := world.get_viewport().get_camera_3d() == player_cam
	table.close()
	var opt := GameSettings.option("planungstisch")
	var ok: bool = simple and cam_kept and not opt.is_empty() and (opt[3] as Array).has("einfach") and (opt[3] as Array).has("3d")
	return [ok, "Einfach: 2D-Karte %s, Spielerkamera bleibt %s, Einstellung %s" % [simple, cam_kept, opt[3] if not opt.is_empty() else "-"]]


func test_table_epoch_tiers() -> Array:
	_setup()
	var ne := eco.nation(B)
	ne.research.load_nodes()
	var t1 := TableEpoch.tier_for(ne)
	ne.research.done.append(&"tier2")
	var t2 := TableEpoch.tier_for(ne)
	var none := TableEpoch.tier_for(null)
	table.open_for(1, null)
	var glass := table.desk3d.find_child("Glass", true, false) != null
	table.close()
	ne.research.done.erase(&"tier2")
	table.open_for(1, null)
	var glass1 := table.desk3d.find_child("Glass", true, false) != null
	table.close()
	var s1 := TableEpoch.style(1)
	var s2 := TableEpoch.style(2)
	var ok: bool = t1 == 1 and t2 == 2 and none == 1 and glass and not glass1 and not bool(s1.glass) and bool(s2.phone) \
		and TableEpoch.UPGRADE_NODES[2].has(&"planning_table_2")
	return [ok, "Stufe ohne/mit tier2: %d/%d (ohne Wirtschaft %d), Plexiglas Tier II %s / Tier I %s" % [t1, t2, none, glass, glass1]]


func test_key_bar_table3d_figures() -> Array:
	var e := KeyBar.entries_for({"ctx": InputBindings.Context.PLAN, "plan": true, "figures": true}).map(func(x): return String(x[1]))
	var e2 := KeyBar.entries_for({"ctx": InputBindings.Context.PLAN, "plan": true}).map(func(x): return String(x[1]))
	return [e.has("Figur wählen") and not e2.has("Figur wählen") and e.has("Schließen"), "3D: %s" % [e]]


## M4.7 (Feedback M4.6 L22 „warum springen die Figuren für die Raffinerie“): Anlagen stehen fest – eine Kolonne, die
## über die Raffinerie fährt, verschiebt sie nicht (Platz unabhängig von Kolonnen/Verbänden); die Kolonne weicht aus.
## Ausweichen hebt nicht an (kein Hüpfer), nur ein echter Ortswechsel.
func test_table_figures_buildings_stay_put_m4_7() -> Array:
	var mk := func(key: String, kind: StringName, x: float) -> Dictionary:
		return {key = key, kind = kind, pos = Vector3(x, 0, 0)}
	var ref: Dictionary = mk.call("s1", &"factory", 0.0)
	var mine: Dictionary = mk.call("s2", &"factory", 0.01)      # zwei Anlagen dicht beieinander: rücken einmal auseinander
	var still := true
	var dodge := true
	var base := []
	for cx in [-0.05, -0.02, 0.0, 0.005, 0.02, 0.05]:
		var conv: Dictionary = mk.call("c1", &"convoy", cx)
		var raid: Dictionary = mk.call("p1", &"raid", cx + 0.003)
		var figs := [ref, mine, conv, raid]
		var pts := figs.map(func(f): return f.pos)
		var out := TableFigures.declutter(pts, figs)
		if base.is_empty():
			base = [out[0], out[1]]
		still = still and (out[0] as Vector3).is_equal_approx(base[0]) and (out[1] as Vector3).is_equal_approx(base[1])
		for st in [out[0], out[1]]:
			dodge = dodge and Vector2(out[2].x - st.x, out[2].z - st.z).length() >= TableFigures.MIN_GAP * 0.99
	var apart: bool = (base[0] as Vector3).distance_to(base[1]) >= TableFigures.MIN_GAP * 0.95
	# Animation: Ausweichen ohne Hüpfer, echter Ortswechsel mit Hüpfer
	var tf := TableFigures.new()
	world.add_child(tf)
	tf.set_figures([ref, mk.call("c1", &"convoy", 0.2)])
	tf.set_figures([ref, mk.call("c1", &"convoy", 0.2)])
	var s_ref: Dictionary = tf._state["s1"]
	tf.set_figures([ref, mk.call("c1", &"convoy", 0.0)])          # Kolonne fährt auf die Raffinerie
	var ref_untouched: bool = (tf._state["s1"].to as Vector3).is_equal_approx(s_ref.to)
	var conv_lift: bool = tf._state["c1"].lift
	tf.queue_free()
	var ok := still and dodge and apart and ref_untouched and conv_lift
	return [ok, "Anlagen fest %s, Kolonne/Verband weichen aus %s, Anlagen auseinander %s, Raffinerie unberührt %s, Ortswechsel hebt an %s" % [
		still, dodge, apart, ref_untouched, conv_lift]]


## M4.11 M14: Neuaufbau der Mappe (Abstimmung alle 5 s, Befehl gestempelt) behält den Controller-Fokus auf dem Vordruck.
func test_table3d_focus_survives_refresh_m4_11() -> Array:
	_setup()
	var tv := _open()
	await _frames(2)
	tv.handle_pad(_pad(JOY_BUTTON_Y))     # Rolle übernehmen: Vordrucke erscheinen
	await _frames(1)
	for i in 3:
		tv.handle_pad(_pad(JOY_BUTTON_DPAD_DOWN))
	var fo := tv.get_viewport().gui_get_focus_owner()
	var before: String = (fo as Button).text if fo is Button else "-"
	tv.refresh()
	await _frames(1)
	var fo2 := tv.get_viewport().gui_get_focus_owner()
	var after: String = (fo2 as Button).text if fo2 is Button and is_instance_valid(fo2) else "-"
	var ok: bool = before != "-" and after == before and tv.is_ancestor_of(fo2)
	return [ok, "Fokus vorher „%s“, nach Neuaufbau „%s“" % [before, after]]
