extends TestSuite
## Boden-HUD (Paket 13): Smoke-Tests und Datenanbindung mit Fake-Daten (Figur, JobBoard, Lager).

var _g: GroundHud
var _board: JobBoard


class FakeCrew extends Node3D:
	var focus: Interactable = null
	var hold_progress := 0.0
	var carried = null
	var action := {}
	func current_action() -> Dictionary:
		return action


class FakeHud extends Node:
	var aircraft: Aircraft = null


func after_each() -> void:
	for n in [_g, _board]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_g = null
	_board = null


func _make(a: Aircraft = null) -> GroundHud:
	var h := FakeHud.new()
	h.aircraft = a
	world.add_child(h)
	_g = GroundHud.create(h)
	h.add_child(_g)
	return _g


func _make_board() -> JobBoard:
	_board = JobBoard.new()
	world.add_child(_board)
	return _board


func test_smoke_all_contexts() -> Array:
	var a := _spawn(true)
	var g := _make(a)
	var ch := FakeCrew.new()
	world.add_child(ch)
	ch.global_position = a.global_position + Vector3(4, 0, 0)
	g.character = ch
	g.depot = FuelDepot.new()
	g.bunker = AmmoBunker.new()
	var seen := []
	for ctx in [InputBindings.Context.CREW, InputBindings.Context.DRIVE, InputBindings.Context.FLIGHT]:
		g.set_context(ctx)
		g.help.visible = true
		await _step(3)
		seen.append([ctx, g.status.visible, g.stock_bar.visible])
	ch.queue_free()
	g.character = null
	# Zu Fuß 4 m neben der Maschine: Statuspanel; im Flug (Stand am Boden): Statuspanel.
	# M3.5: Lager nie im normalen HUD (nur Rolle Nachschub/Werkstatt bzw. F3), StockView.
	g.player_role = &"supply"
	await _step(2)
	var role_sees: bool = g.stock_bar.visible
	g.player_role = &"pilot"
	var ok: bool = seen[0][1] and not seen[0][2] and seen[2][1] and not seen[2][2] and not g.help.visible \
		and StockView.visible_for(&"supply") and not StockView.visible_for(&"pilot")
	return [ok, "Kontexte [ctx, status, lager]: %s" % str(seen)]


func test_status_data() -> Array:
	var a := _spawn(true)
	a.damage.fuel.set_fraction(0.5, 0.25)
	a.weapons.set_ammo_fraction(0.5)
	var b := _make_board()
	var j := RefuelJob.new()
	j.target = a
	b.add_job(j)
	var me := Node.new()
	me.name = "Ich"
	var r := RearmJob.new()
	r.target = a
	r.gun_index = 1
	b.add_job(r)
	b.claim(1, r.id, me)
	var d := GroundHudData.aircraft_status(a, b, me)
	me.free()
	var guns: Array = d.guns
	var ok: bool = absf(d.fuel_frac - 0.5) < 0.02 and d.grade.begins_with("Gemisch") and guns.size() == 2 \
		and guns[0].label == "L" and guns[1].label == "R" and guns[0].ammo > 0 and d.jobs.size() == 2 \
		and d.zones.size() == DamageModel.Zone.COUNT
	var workers := []
	for e in d.jobs:
		workers.append("%s/%s/%s" % [e.text, e.step, e.worker])
	ok = ok and workers.has("Munition R/Kiste holen/Du")
	return [ok, "Treibstoff %.0f l (%s), MG %s, Jobs %s" % [d.fuel_l, d.grade, str(guns), str(workers)]]


func test_stock_data() -> Array:
	var dep := FuelDepot.new()
	var bun := AmmoBunker.new()
	dep.draw(FuelSystem.GRADE_AVIATION, 500.0)
	bun.request(AmmoBunker.AMMO_792, 1000)
	var d := GroundHudData.stock(dep, bun)
	var ok: bool = absf(d.aviation - 7500.0) < 1.0 and absf(d.ersatz - 3000.0) < 1.0 and d.ammo == AmmoBunker.START_792 - 1000
	return [ok, "Lager %s" % str(d)]


func test_interaction_hint() -> Array:
	var a := _spawn(true)
	var ch := FakeCrew.new()
	world.add_child(ch)
	var it := Interactable.new()
	it.marker = "svc_gun_hatch_L"
	it.target = a
	it.add_action(&"belt", "Gurt einlegen", 2.0, CarryItem.CRATE)
	world.add_child(it)
	ch.focus = it
	# Kiste fehlt: current_action leer, hint_for liefert den Hinweis
	var d1 := GroundHudData.interaction(ch, null, false)
	# mit Aktion, halb gehalten, Pad
	ch.action = it.actions[0]
	ch.hold_progress = 0.5
	var d2 := GroundHudData.interaction(ch, null, true)
	it.queue_free()
	ch.queue_free()
	var ok: bool = d1.visible and d1.missing == "Kiste fehlt" and d1.key == "E" and d2.key == "A" \
		and d2.hold and absf(d2.progress - 0.5) < 1e-3 and d2.missing == "" and d2.label == "Gurt einlegen"
	return [ok, "ohne Kiste: %s / mit: %s" % [d1.missing, str([d2.key, d2.label, d2.progress])]]


func test_blocked_and_pump() -> Array:
	var a := _spawn(true)
	a.damage.fuel.set_fraction(0.3)
	var b := _make_board()
	b.rules = GroundRules.for_realism(MatchRules.GroundRealism.STANDARD)
	var j := RefuelJob.new()
	j.target = a
	b.add_job(j)
	var ch := FakeCrew.new()
	world.add_child(ch)
	var it := Interactable.new()
	it.marker = ServiceMarkers.SVC_FUEL_CAP
	it.target = a
	world.add_child(it)
	ch.focus = it
	# Pumpen läuft: Literanzeige
	j.step_index = j.steps.find(&"pump")
	j.pumped = 120.0
	var dp := GroundHudData.interaction(ch, b, false)
	# Ankoppeln blockiert: Lager leer
	j.step_index = j.steps.find(&"attach")
	j.blocked_reason = &"depot_empty"
	var db := GroundHudData.interaction(ch, b, false)
	it.queue_free()
	ch.queue_free()
	var ok: bool = dp.pump and absf(dp.liters - 120.0) < 0.1 and dp.liters_target > 120.0 and db.blocked == "Lager leer"
	return [ok, "Pumpen %.0f/%.0f l, blockiert „%s“ (Punkt %s)" % [dp.liters, dp.liters_target, db.blocked,
		j.point(&"attach", b.rules)]]


func test_wheel_to_dispatch_crews() -> Array:
	# Ohne command_receiver: Aufruf an dispatch.crews[i].command(cmd, target)
	var g := _make(null)
	var calls := []
	var brain := FakeBrain.new()
	brain.log = calls
	var disp := FakeDispatch.new()
	disp.crews = [brain]
	world.add_child(disp)
	g.dispatch = disp
	var n := g.issue_command(GroundCrewBrain.Command.FUEL_ONLY, null)
	return [n == 1 and calls == [[GroundCrewBrain.Command.FUEL_ONLY, null]], "Empfänger %d, Aufrufe %s" % [n, str(calls)]]


class FakeBrain extends RefCounted:
	var log: Array
	func command(cmd: int, t: Node) -> bool:
		log.append([cmd, t])
		return true


class FakeDispatch extends Node:
	var crews: Array = []
	var aircraft: Array = []


func test_alarm_and_turnaround() -> Array:
	var g := _make(null)
	g.set_context(InputBindings.Context.CREW)
	var ta := Turnaround.new()
	ta.best_path = "user://test_hud_bestzeit.cfg"
	g.turnaround = ta
	GroundEvents.bus().alarm_started.emit(167.0)
	ta.running = true
	ta.elapsed = 83.0
	await _step(2)
	var banner := g.timer.alarm_banner.visible and absf(g.timer.alarm_left - 167.0) < 1.0
	var shown := g.timer.visible
	ta.running = false
	ta.last_stars = 2
	await _step(2)
	var result := g.timer.visible and int(g.timer.timer.stars) == 2
	GroundEvents.bus().alarm_ended.emit(true)
	await _step(2)
	var ok: bool = banner and shown and result and not g.timer.alarm_banner.visible \
		and GroundHudData.clock(167.0) == "2:47"
	return [ok, "Banner %s, Uhr %s, Ergebnis %s, danach Banner %s" % [banner, shown, result, g.timer.alarm_banner.visible]]


func test_flight_hud_hidden_on_ground() -> Array:
	var a := _spawn(true)
	var h := Hud.new()
	h.aircraft = a
	world.add_child(h)
	_g = GroundHud.create(h)
	h.add_child(_g)
	await _step(3)
	var before := h.combat.visible
	_g.set_context(InputBindings.Context.CREW)
	await _step(3)
	var hidden := not h.combat.visible
	_g.set_context(InputBindings.Context.FLIGHT)
	await _step(3)
	var back := h.combat.visible
	h.queue_free()
	return [before and hidden and back, "Kampf-HUD: Flug %s, zu Fuß aus %s, zurück %s" % [before, hidden, back]]


func test_parking_bearing() -> Array:
	var cam := Transform3D(Basis.IDENTITY, Vector3.ZERO)     # Blick nach -Z
	var right := ParkingGuide.relative_bearing(cam, Vector3.ZERO, Vector3(10, 0, 0))
	var ahead := ParkingGuide.relative_bearing(cam, Vector3.ZERO, Vector3(0, 0, -10))
	var ok := absf(right - PI * 0.5) < 0.01 and absf(ahead) < 0.01
	return [ok, "rechts %.2f, voraus %.2f rad" % [right, ahead]]


func test_help_rows() -> Array:
	InputBindings.setup()        # auch einzeln lauffähig (sonst leere InputMap – Reihenfolge-abhängig)
	var crew := GroundHelp.help_rows(InputBindings.Context.CREW)
	var drive := GroundHelp.help_rows(InputBindings.Context.DRIVE)
	var flight := GroundHelp.help_rows(InputBindings.Context.FLIGHT)
	var has := func(rows: Array, act: String, kb: String) -> bool:
		return rows.any(func(r): return String(r[0]).begins_with(act) and r[1] == kb)
	var ok: bool = has.call(crew, "Funkgerät", "Tab") and has.call(crew, "Einsteigen", "F") \
		and has.call(drive, "Handbremse", "Leertaste") and has.call(flight, "Aussteigen", "J")
	return [ok, "Zeilen zu Fuß %d, Fahren %d, Flug %d" % [crew.size(), drive.size(), flight.size()]]


## M3.16 (Durchsicht S2): „Nur auf Funk“ sichtbar – reservierte Jobs heißen „wartet auf Funk“
## (gedimmt), die F1-Tipps zu Fuß nennen Kanal 4 › „Kompletter Ablauf“, die Meldung beim
## ersten Aussteigen kommt genau einmal, die Uhr zeigt „bereit – per Funk anfordern“ (S8).
func test_radio_only_visible() -> Array:
	var a := _spawn(true)
	a.damage.fuel.set_fraction(0.3)
	var b := _make_board()
	var ids := b.plan_service(a, FuelDepot.new(), AmmoBunker.new(), {})
	for id in ids:
		b.get_job(id).reserved = true
	var jobs := GroundHudData.jobs_of(b, a)
	var waits: bool = not jobs.is_empty() and jobs.all(func(j): return j.worker == GroundHudData.RADIO_WAIT and j.reserved)
	b.get_job(ids[0]).reserved = false
	var freed: bool = GroundHudData.jobs_of(b, a)[0].worker == "frei"
	var tips := " ".join(GroundHelp.tips(InputBindings.Context.CREW))
	var tip := tips.contains("Kanal 4") and tips.contains("Kompletter Ablauf")
	var g := _make(a)
	g.set_context(InputBindings.Context.CREW)
	await _step(1)
	GroundHud.radio_hint_shown = false
	var first := g.show_radio_hint_once()
	var second := g.show_radio_hint_once()
	var notice := g.timer.notice.contains("Kanal 4") and g.timer.notice_left > 0.0 and g.timer.notice_visible()
	g.timer.timer = {"running": true, "waiting": true, "elapsed": 0.0}
	var wait_text := g.timer.clock_text() == TurnaroundDisplay.WAIT_TEXT
	g.timer.timer = {"running": true, "waiting": false, "elapsed": 61.0}
	var clock := g.timer.clock_text() == "1:01"
	a.queue_free()
	var ok: bool = waits and freed and tip and first and not second and notice and wait_text and clock
	return [ok, "Liste „wartet auf Funk“ %s, frei %s, F1-Tipp %s, Meldung einmal %s/%s (%s), Uhr wartet %s, läuft %s" % [
		waits, freed, tip, first, second, notice, wait_text, clock]]


## M3.17 (F5): Funk-Hinweis nennt die aktuelle Einstellung („Nur auf Funk“, nicht „Automatik“) und
## bricht um, statt über den rechten Bildrand hinauszulaufen.
func test_radio_hint_text_and_fit() -> Array:
	var t := TurnaroundDisplay.radio_hint_text("Nur auf Funk", "Automatik")
	var names_cur := t.contains("Bodenpersonal“: Nur auf Funk") and not t.contains("Bodenpersonal“: Automatik")
	var hud_text := GroundHud.radio_hint_text()
	var hud_ok := hud_text.contains("Bodenpersonal“: " + GameSettings.label_of("abfertigung"))
	var d := TurnaroundDisplay.new()
	world.add_child(d)
	d.show_notice(t)
	var r := d.notice_rect(92.0)
	var lines := TurnaroundDisplay.wrap_lines(t, 13, TurnaroundDisplay.NOTICE_MAX_W - 28)
	var widest := 0.0
	for l in lines:
		widest = maxf(widest, HudStyle.text_width(l, 13, true))
	# M4.7 (L2): Zettel unten Mitte – waagrecht zentriert, Unterkante am Ankerpunkt; Text passt ins Panel
	var fits := is_equal_approx(r.position.x, -r.size.x * 0.5) and is_equal_approx(r.end.y, 92.0) and widest + 28 <= r.size.x + 0.5 \
			and r.size.x <= TurnaroundDisplay.NOTICE_MAX_W + 40 and lines.size() >= 3
	d.queue_free()
	return [names_cur and hud_ok and fits, "Text nennt Einstellung %s, HUD %s, passt %s (%d Zeilen, %.0f px)" % [
		names_cur, hud_ok, fits, lines.size(), r.size.x]]


## M4.7 (Feedback M4.6 L18, 15-33-58 „unten rechts überlappend“): im Cockpit am Boden liegt rechts unten das
## Statuspanel der Maschine – das Funkgerät steht darüber, nicht darin.
func test_radio_above_status_panel_in_cockpit() -> Array:
	var a := _spawn(true)
	var g := _make(a)
	g.context = InputBindings.Context.FLIGHT
	g.status.visible = true
	g.status.set_data(GroundHudData.aircraft_status(a))
	g._layout()
	var r_radio := Rect2(g.radio.position, Vector2(RadioPanel.W, g.radio.panel_height()) * g.ui_scale)
	var r_status := Rect2(g.status.position, Vector2(AircraftStatusPanel.W, g.status.panel_height()) * g.ui_scale)
	var ok := not r_radio.intersects(r_status)
	return [ok, "Funkgerät %s, Statuspanel %s, Überlappung %s" % [r_radio, r_status, r_radio.intersects(r_status)]]


## M4.7 (Feedback M4.6 L2, 15-17-40 „Feld für Abfertigung soll nur bei Alarm kommen“): Im Wartezustand
## („bereit – per Funk anfordern“) bleibt oben rechts alles leer; das Feld kommt erst bei laufender
## (angeforderter) Abfertigung, danach RESULT_SHOW s für das Ergebnis, dann wieder weg. Der einmalige
## Funk-Hinweis liegt als Zettel unten Mitte über der Tasten-Leiste, nicht im Feld oben rechts.
func test_turnaround_field_only_when_running_m4_7() -> Array:
	var g := _make(null)
	g.set_context(InputBindings.Context.CREW)
	var ta := Turnaround.new()
	ta.best_path = "user://test_hud_bestzeit.cfg"
	g.turnaround = ta
	ta.running = true
	ta.waiting = true
	await _step(2)
	var waiting_hidden := not g.timer.visible
	GroundHud.radio_hint_shown = false
	g.show_radio_hint_once()
	await _step(2)
	var vs := g.get_viewport_rect().size
	var slip_vis := g.timer.notice_slip.visible and not g.timer.visible
	var sp := g.timer.notice_slip.position
	var slip_low := sp.y < g.key_bar.position.y - KeyBar.H * 0.5 * g.ui_scale and sp.y > vs.y - 140.0 * g.ui_scale and absf(sp.x - vs.x * 0.5) < 1.0
	ta.waiting = false
	ta.elapsed = 12.0
	await _step(2)
	var running_shown := g.timer.visible
	ta.running = false
	ta.last_stars = 3
	await _step(2)
	var result_shown := g.timer.visible
	for i in int(TurnaroundDisplay.RESULT_SHOW * 60.0) + 30:
		await get_tree().process_frame
	var gone := not g.timer.visible
	var ok := waiting_hidden and slip_vis and slip_low and running_shown and result_shown and gone
	return [ok, "Warten leer %s, Zettel unten %s/%s (%s in %s), läuft sichtbar %s, Ergebnis %s, danach weg %s" % [
		waiting_hidden, slip_vis, slip_low, sp, vs, running_shown, result_shown, gone]]


## M4.7 (Feedback M4.6 L18 „unten rechts überlappend“, Paket 2): keine Überlappung der Boden-HUD-Felder bei 1920×1080
## und 1280×720 – zu Fuß (Mannschaft, Statuspanel, Funkgerät offen, Tasten-Leiste, Funk-Zettel, Abfertigung, Alarm) und
## im Cockpit im Stand (Statuspanel rechts unten, Funkgerät darüber, Tasten-Leiste).
func test_no_panel_overlap_two_resolutions_m4_7() -> Array:
	var old := get_tree().root.size
	var a := _spawn(true)
	var g := _make(a)
	var ta := Turnaround.new()
	ta.best_path = "user://test_hud_bestzeit.cfg"
	ta.running = true
	ta.elapsed = 20.0
	g.turnaround = ta
	var ok := true
	var out := []
	for res in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		get_tree().root.size = res
		for ctx in [InputBindings.Context.CREW, InputBindings.Context.FLIGHT]:
			g.set_context(ctx)
			g.knee_open = ctx == InputBindings.Context.FLIGHT
			if not g.radio.is_open:
				g.radio.toggle()
			GroundHud.radio_hint_shown = false
			g.show_radio_hint_once()
			GroundEvents.bus().alarm_started.emit(120.0)
			await _step(3)
			g.status.visible = true
			g.status.set_data(GroundHudData.aircraft_status(a))
			g._layout()
			var s := g.ui_scale
			var rects := {}
			rects["Funkgerät"] = Rect2(g.radio.position, Vector2(RadioPanel.W, g.radio.panel_height()) * s)
			rects["Statuspanel"] = Rect2(g.status.position, Vector2(AircraftStatusPanel.W, g.status.panel_height()) * s)
			var kw := g.key_bar.bar_width() * s
			rects["Tasten"] = Rect2(g.key_bar.position - Vector2(kw * 0.5, KeyBar.H * 0.5 * s), Vector2(kw, KeyBar.H * s))
			if ctx == InputBindings.Context.CREW:
				if g.crew_panel.visible:
					rects["Mannschaft"] = Rect2(g.crew_panel.position, Vector2(CrewPanel.W, g.crew_panel.panel_height()) * s)
				var nr := g.timer.notice_rect(0.0)
				rects["Funk-Zettel"] = Rect2(g.timer.notice_slip.position + nr.position * s, nr.size * s)
				rects["Abfertigung"] = Rect2(g.timer.position, Vector2(TurnaroundDisplay.W, 84.0) * s)
			else:
				# M4.7 (L19): Kniekarte mit Lederbändern (ragen seitlich/oben/unten über das Brett)
				var kr := Rect2(-KneeMap.STRAP_OUT, -KneeMap.STRAP_H, KneeMap.W + 2.0 * KneeMap.STRAP_OUT, KneeMap.H + 2.0 * KneeMap.STRAP_H)
				rects["Kniekarte"] = Rect2(g.knee.position + kr.position * s, kr.size * s).grow(4.0 * s)    # + Schräglage
			var vp := Rect2(Vector2.ZERO, Vector2(res))
			var names := rects.keys()
			for i in names.size():
				var ri: Rect2 = rects[names[i]]
				if not vp.encloses(ri.grow(-0.5)):
					ok = false
					out.append("%s %s ragt hinaus (%s)" % [res, names[i], ri])
				for j in range(i + 1, names.size()):
					if ri.grow(-0.5).intersects(rects[names[j]].grow(-0.5)):
						ok = false
						out.append("%s %s: %s ∩ %s" % [res, ["zu Fuß", "Cockpit"][0 if ctx == InputBindings.Context.CREW else 1], names[i], names[j]])
	GroundEvents.bus().alarm_ended.emit(true)
	get_tree().root.size = old
	return [ok, "keine Überlappung" if out.is_empty() else "; ".join(out)]
