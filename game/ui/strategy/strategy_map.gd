class_name StrategyMap
extends Control
## M4 (Paket 0a-Stub, docs/m4_vertrag.md §3.11; Inhalt Strang R, Pakete R4/R5): Strategiekarte.
## Zeigt NUR, was NationView liefert: eigene Gebäude (Ampel + Engpass), eigene Kolonnen (ETA),
## entdeckte Feindziele mit Alter (verblassen), Plots, Schwerpunkte. Zahlen (Lager, Kriegskraft)
## nur mit MapAccess.PLAN im Reiter der zuständigen Rolle. Aktionen gehen als RoleCommand über
## RoleService.submit(peer, nation, role, cmd) – nie direkt an die Systeme.
##
## R4: Karte zeichnen (eigene Anlagen mit Ampel, Kolonnen mit Ankunft, Feindbild verblassend nach
## Alter, Feindgebiet-Hinweis, Plots mit Kurs und grober Anzahl, Schwerpunkt-Ringe), Zoom/Verschieben
## mit Maus (Rad, Ziehen mit rechter Taste) und Controller (linker Stick, LT/RT Zoom, LB/RB Reiter,
## A wählt), Reiterleiste je Tisch-Rolle mit „Übernehmen/Abgeben“, Kopfzeile mit eigener
## Kriegskraft (Zahl, nur PLAN) und grober Feindschätzung. Reiter-Inhalte: RoleTabs (R5).

signal command_requested(role: int, cmd: Dictionary)
signal close_requested

const TABS: Array[int] = [RoleService.Role.COMMAND, RoleService.Role.SUPPLY, RoleService.Role.FIELD, RoleService.Role.WORKSHOP]
## Kartenausschnitt: Meter je Pixel (Grenzen) und Ausgangsmitte.
const ZOOM_MIN := 10.0
const ZOOM_MAX := 120.0
const PAN_SPEED_PX := 450.0
## Feindbild verblasst über diese Zeit bis auf FADE_MIN.
const FADE_S := 1800.0
const FADE_MIN := 0.3
const PANEL_W := 360.0
## M4.3: Kopfzeile in der zweiten Zeile, damit Partieuhr (oben Mitte/rechts) nichts überdeckt.
const HEADER_Y := 36.0
const TABS_Y := 68.0
const TOP_BAR := 108.0
const STATE_COLORS := [Color(0.35, 0.8, 0.35), Color(0.95, 0.75, 0.2), Color(0.9, 0.25, 0.2)]
const UNKNOWN_COLOR := Color(0.6, 0.6, 0.6)

var view: NationView
var access: int = MapAccess.Access.NONE
## Aktiver Reiter (RoleService.Role).
var tab: int = RoleService.Role.COMMAND
var peer := 1
## Kartenmitte (Welt x/z) und Maßstab (m je Pixel).
var center := Vector2.ZERO
var zoom := 60.0
## Ausgewähltes Ziel (Intel-/Structure-Id) bzw. Plot (Reiter nutzen es für Befehle).
var selected_id := 0
var selected_plot := 0
var selected_pos := Vector3.INF
## Nations-KI der eigenen Nation (Vorschlagsleiste je Reiter; setzt die Integration).
var nation_ai: NationAI = null
## Gefechtsstand: Lagetisch zeigt nur Lagebild + große Entscheidungen (RoleTabs.lagetisch_actions); false = alter
## Planungstisch mit allen Befehlen (Rückfall, alte Tests).
var lagetisch := false
var tab_panel: VBoxContainer
var _tab_bar: HBoxContainer
var _header: Label
var _clock: Label
var keys: KeyBar
var panel_box: PanelContainer
var _dragging := false
var _pad_move := Vector2.ZERO
var _pad_zoom := 0.0


func setup(p_view: NationView, p_access: int, p_peer := 1) -> void:
	view = p_view
	access = p_access
	peer = p_peer
	_center_on_home()


func _ready() -> void:
	var in_layer := not (get_parent() is Control)
	set_anchors_preset(Control.PRESET_TOP_LEFT if in_layer else Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_build_ui()
	# M4.3 (K1): Unter einer CanvasLayer gibt es kein Eltern-Control – die Anker lösen dann nie auf,
	# die Karte blieb 0×0 (Seitenpanel bei x = −360, kein Hintergrund). Größe daher vom Viewport.
	if in_layer:
		fit_to_viewport()
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(fit_to_viewport):
			vp.size_changed.connect(fit_to_viewport)


## Größe = Viewport (nur nötig, wenn die Karte direkt unter einer CanvasLayer hängt).
func fit_to_viewport() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	position = Vector2.ZERO
	size = vp.get_visible_rect().size


func _build_ui() -> void:
	if _header != null:
		return
	_header = Label.new()
	_header.position = Vector2(16, HEADER_Y)
	_header.add_theme_font_size_override("font_size", 18)
	add_child(_header)
	# M4.3 (K2): Partieuhr in der Karte selbst (die Karte deckt das HUD darunter ab)
	_clock = Label.new()
	_clock.name = "Clock"
	_clock.position = Vector2(16, 8)
	_clock.add_theme_font_size_override("font_size", 15)
	_clock.add_theme_color_override("font_color", Color(0.92, 0.88, 0.72))
	add_child(_clock)
	_tab_bar = HBoxContainer.new()
	_tab_bar.position = Vector2(16, TABS_Y)
	add_child(_tab_bar)
	panel_box = PanelContainer.new()
	panel_box.name = "ActionPanel"
	panel_box.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel_box.offset_left = -PANEL_W
	panel_box.offset_right = -8
	panel_box.offset_top = TOP_BAR
	panel_box.offset_bottom = -52
	add_child(panel_box)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_box.add_child(sc)
	tab_panel = VBoxContainer.new()
	tab_panel.custom_minimum_size = Vector2(PANEL_W - 36, 0)
	sc.add_child(tab_panel)
	# M4.3 (K2): Tastenleiste des Tischs (statt der Flug-Hinweise); die Karte liegt über dem HUD
	keys = KeyBar.new()
	add_child(keys)
	refresh()


func _center_on_home() -> void:
	var ne := view.own() if view != null else null
	if ne != null and not ne.structures.is_empty():
		var c := Vector3.ZERO
		for s in ne.structures:
			c += s.position
		c /= ne.structures.size()
		center = Vector2(c.x, c.z)


# --- Daten (headless prüfbar) ---------------------------------------------------------------

## Einträge, die die Karte gerade zeigen darf: [{id, kind, pos, age_s, own}]. Feinde nur aus Intel.
func visible_entries(now_s: float) -> Array:
	var out := []
	if view == null or not MapAccess.can_view_map(access):
		return out
	for r in pinned_enemies():
		out.append({id = r.entity_id, kind = r.kind, pos = r.position, age_s = r.age_s(now_s), own = false,
			type = r.type, state = r.state, state_age_s = r.state_age_s(now_s), name = Knowledge.target_name(r)})
	var ne := view.own()
	if ne != null:
		for s in ne.structures:
			out.append({id = s.id, kind = DamageEvent.TargetKind.STRUCTURE, pos = s.position, age_s = 0.0, own = true,
				type = s.def.id if s.def != null else &"", state = s.state, bottleneck = ne.bottleneck(s.id),
				name = s.def.display_name if s.def != null else ""})
	return out


## Lagebesprechung (Council) als Zeilen: offene Frage mit Stimmen, KI-Vorschlag, letzte Entscheidung.
func council_lines() -> PackedStringArray:
	var out := PackedStringArray()
	var co := Council.current
	if co == null or view == null:
		return out
	var n := view.nation_id
	var s: Council.Session = co.session(n)
	if s != null:
		out.append("LAGEBESPRECHUNG – Abstimmung: %s" % s.title())
		var bits := PackedStringArray()
		for r in Council.VOTERS:
			var who: String = RoleService.ROLE_NAMES[r]
			if s.votes.has(r):
				var v: Dictionary = s.votes[r]
				bits.append("%s %s%s" % [who, String(v.choice), " (KI: %s)" % v.reason if bool(v.ai) and String(v.reason) != "" else (" (KI)" if bool(v.ai) else "")])
			else:
				bits.append("%s: wartet auf Stimme" % who)
		out.append(" · ".join(bits))
		var rec := Council.ai_recommendation(view, s.topic, s.cmd)
		out.append("Vorschlag der KI: %s – %s" % ["dafür" if rec.choice == Council.YES else "dagegen", rec.reason])
		out.append("Frist: noch %d s (fehlende Stimmen vertritt die KI)" % maxi(0, ceili(s.deadline_s - SimClock.now_s())))
	else:
		var last: Council.Session = co.last_decided(n)
		if last != null:
			out.append("Letzte Lagebesprechung: %s – %s (Ja %d, Nein %d%s)" % [last.title(), String(last.result),
				last.count(Council.YES), last.count(Council.NO), ", Einsatzleiter entschied" if last.by_tie else ""])
	return out


## Reiter (Mappen): am Lagetisch zusätzlich die Aufklärung (Stimme in der Lagebesprechung).
func tabs() -> Array[int]:
	var out: Array[int] = TABS.duplicate()
	if lagetisch:
		out.append(RoleService.Role.RECON)
	return out


## Feindziele, die auf dem Tisch stecken (ReconPins; ohne Dienst: alles Wissen der Nation).
func pinned_enemies() -> Array:
	var recs: Array = view.enemy_known() if view != null else []
	return ReconPins.current.filter_records(view.nation_id, recs) if ReconPins.current != null and view != null else recs


## Eigene Kolonnen mit Lage und Ankunft (min): [{id, number, pos, eta_min, state}].
func own_convoys() -> Array:
	var out := []
	var cs := ConvoyService.current
	if view == null or cs == null or not MapAccess.can_view_map(access):
		return out
	for c in cs.convoys(view.nation_id):
		if c.state == Convoy.State.IDLE or c.state == Convoy.State.LOST or c.trucks.is_empty():
			continue
		var p := c.trucks[0].position
		out.append({id = c.id, number = c.number, pos = p, eta_min = cs.eta(c.id) / 60.0, state = c.state, kind = c.kind})
	return out


## Fade eines Feindeintrags nach Alter (1 frisch … FADE_MIN alt).
static func fade_for(age_s: float) -> float:
	return lerpf(1.0, FADE_MIN, clampf(age_s / FADE_S, 0.0, 1.0))


## Kopfzeile: eigene Kriegskraft als Zahl nur am Tisch (PLAN), Feind nur grob aus eigenem Wissen.
func header_text(now_s: float) -> String:
	if view == null:
		return ""
	var parts: PackedStringArray = []
	parts.append("%s – %s" % [Nations.display_name(view.nation_id), RoleService.ROLE_NAMES[tab]])
	var wp := view.war_power(access)
	if wp >= 0.0:
		parts.append("Kriegskraft %d" % roundi(wp))
	if MapAccess.can_see_war_power(access):
		for m in Nations.COUNT:
			if Nations.is_hostile(view.nation_id, m):
				var est := Knowledge.enemy_estimate(view, m, now_s)
				var age := "" if float(est.age_s) == INF else " (vor %d min)" % int(float(est.age_s) / 60.0)
				parts.append("Feind %s: %s%s" % [Nations.display_name(m), est.text, age])
	if RoleDesk.current != null and tab == RoleService.Role.COMMAND and MapAccess.can_plan(access):
		parts.append("Befehlspunkte %d" % RoleDesk.current.desk(view.nation_id).command_points)
	return "   ·   ".join(parts)


## Lagerzahlen für den aktiven Reiter (leer ohne Recht – Realismus-HUD).
func stock_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if view == null or not MapAccess.can_see_stocks(access, tab):
		return out
	var ne := view.own()
	if ne == null:
		return out
	for id in [&"depot", &"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]:
		var s := ne.first_of(id)
		if s == null:
			continue
		var st: Object = ne.store(s.id)
		var bits := PackedStringArray()
		for g in Goods.CARGO:
			var cap := NationEconomy.capacity_of(st, g)
			if cap > 0.0 and cap < INF:
				bits.append("%s %d/%d %s" % [Goods.display_name(g), roundi(Goods.available(st, g)), roundi(cap), Goods.UNITS.get(g, "")])
		out.append("%s: %s" % [s.def.display_name, ", ".join(bits)])
	return out


func is_occupant() -> bool:
	return RoleService.current != null and view != null and RoleService.current.occupant(view.nation_id, tab) == peer


# --- Befehle --------------------------------------------------------------------------------

## Befehl aus einem Reiter. Ohne PLAN-Zugang abgelehnt.
func request(role: int, cmd: Dictionary) -> int:
	if not MapAccess.can_plan(access):
		return RoleService.Result.NOT_ALLOWED
	var k: StringName = StringName(cmd.get("kind", &""))
	if k == Council.PROPOSE or k == Council.VOTE:
		if Council.current == null or view == null:
			return RoleService.Result.INVALID
		if k == Council.PROPOSE:
			return ServerRequests.council_propose(peer, view.nation_id, int(cmd.get("topic", -1)), cmd.get("cmd", {}))
		return ServerRequests.council_vote(peer, view.nation_id, int(cmd.get("role", role)), StringName(cmd.get("choice", &"")))
	command_requested.emit(role, cmd)
	if RoleService.current == null:
		return RoleService.Result.INVALID
	return ServerRequests.submit(peer, view.nation_id, role, cmd)      # M4.8: offline direkt, Client per RPC


## Rolle des aktiven Reiters übernehmen bzw. an die KI abgeben (nur am Tisch).
func toggle_take() -> int:
	var rs := RoleService.current
	if rs == null or view == null or not MapAccess.can_plan(access) or lagetisch:
		return RoleService.Result.NOT_ALLOWED      # Gefechtsstand: Rollen nur am Steckbrett
	var r := rs.release(peer, view.nation_id, tab) if is_occupant() else rs.request_take(peer, view.nation_id, tab)
	refresh()
	return r


func set_tab(t: int) -> void:
	if tabs().has(t):
		tab = t
		refresh()


func next_tab(d: int) -> void:
	var ts := tabs()
	var i := ts.find(tab)
	set_tab(ts[posmod(i + d, ts.size())])


# --- Kartenausschnitt -------------------------------------------------------------------------

func world_to_screen(p: Vector3) -> Vector2:
	return size * 0.5 + (Vector2(p.x, p.z) - center) / zoom


func screen_to_world(s: Vector2) -> Vector3:
	var w := center + (s - size * 0.5) * zoom
	return Vector3(w.x, 0.0, w.y)


func pan_px(d: Vector2) -> void:
	center += d * zoom


func zoom_by(f: float, at := Vector2.INF) -> void:
	var anchor := screen_to_world(at) if at != Vector2.INF else Vector3.INF
	zoom = clampf(zoom * f, ZOOM_MIN, ZOOM_MAX)
	if anchor != Vector3.INF:
		var now := screen_to_world(at)
		center += Vector2(anchor.x - now.x, anchor.z - now.z)


## Auswahl am Bildschirmpunkt: nächstes Ziel/Plot ≤ 16 px, sonst Ort.
func select_at(s: Vector2) -> void:
	selected_id = 0
	selected_plot = 0
	selected_pos = screen_to_world(s)
	var best := 16.0
	for e in visible_entries(SimClock.now_s()):
		var d := world_to_screen(e.pos).distance_to(s)
		if d < best:
			best = d
			selected_id = e.id
	if view != null:
		for p in view.plots():
			var d := world_to_screen(p.position).distance_to(s)
			if d < best:
				best = d
				selected_plot = p.id
				selected_id = 0
	refresh()


# --- Eingabe ----------------------------------------------------------------------------------

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(0.85, mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 0.85, mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			select_at(mb.position)
		accept_event()
	elif ev is InputEventMouseMotion and _dragging:
		pan_px(-(ev as InputEventMouseMotion).relative)
		accept_event()


## M4.3 (K1): Der Controller wird VOR der GUI-Fokus-Navigation abgefangen (sonst schiebt der linke
## Stick – ui_up/down – zugleich den Fokus durch die Knöpfe). Belegung (steht in der Tastenleiste):
##   linker Stick = Karte schieben, LT/RT = Zoom, LB/RB = Reiter, Kreuz ↑↓ = Befehl wählen,
##   Kreuz ← = zurück auf die Karte, A = Befehl ausführen bzw. (auf der Karte) Ziel wählen,
##   Y = Rolle übernehmen/abgeben, B/Esc = schließen.
func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	KeyGlyphs.note_input(ev)
	if ev is InputEventJoypadMotion or ev is InputEventJoypadButton:
		if handle_pad(ev):
			get_viewport().set_input_as_handled()
	elif ev is InputEventKey and (ev as InputEventKey).pressed:
		# M4.7 (Feedback M4.6 L7): Pfeiltasten ↑↓ wie Kreuz ↑↓, Enter wie A
		match (ev as InputEventKey).keycode:
			KEY_UP:
				focus_step(-1)
				get_viewport().set_input_as_handled()
			KEY_DOWN:
				focus_step(1)
				get_viewport().set_input_as_handled()
			KEY_ENTER, KEY_KP_ENTER:
				if not (ev as InputEventKey).echo and _focus_in_panel():
					press_focused()
					get_viewport().set_input_as_handled()


func _focus_in_panel() -> bool:
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	return fo != null and panel_buttons().has(fo)


func _unhandled_input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventJoypadMotion or ev is InputEventJoypadButton:
		if handle_pad(ev):
			get_viewport().set_input_as_handled()
	elif ev is InputEventKey and (ev as InputEventKey).pressed and (ev as InputEventKey).keycode == KEY_ESCAPE:
		close_requested.emit()
		get_viewport().set_input_as_handled()


## Controller-Ereignis verarbeiten; true = verbraucht.
func handle_pad(ev: InputEvent) -> bool:
	if ev is InputEventJoypadMotion:
		var jm := ev as InputEventJoypadMotion
		match jm.axis:
			JOY_AXIS_LEFT_X:
				_pad_move.x = jm.axis_value if absf(jm.axis_value) > 0.2 else 0.0
			JOY_AXIS_LEFT_Y:
				_pad_move.y = jm.axis_value if absf(jm.axis_value) > 0.2 else 0.0
			JOY_AXIS_TRIGGER_LEFT:
				_pad_zoom = jm.axis_value
			JOY_AXIS_TRIGGER_RIGHT:
				_pad_zoom = -jm.axis_value
		return true
	if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed:
		match (ev as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				next_tab(-1)
			JOY_BUTTON_RIGHT_SHOULDER:
				next_tab(1)
			JOY_BUTTON_DPAD_UP:
				focus_step(-1)
			JOY_BUTTON_DPAD_DOWN:
				focus_step(1)
			JOY_BUTTON_DPAD_LEFT:
				grab_focus()
			JOY_BUTTON_A:
				press_focused()
			JOY_BUTTON_B:
				close_requested.emit()
			JOY_BUTTON_Y:
				toggle_take()
		return true
	return false


## Bedienbare Knöpfe der Befehlsliste (Reihenfolge von oben nach unten) für Controller und Tests.
func panel_buttons() -> Array[Control]:
	var out: Array[Control] = []
	if tab_panel == null:
		return out
	var ho := get_node_or_null("Handover")      # Übergabezettel (MatchSetup), erster Eintrag der Liste
	if ho is OptionButton and (ho as OptionButton).visible:
		out.append(ho)
	for n in tab_panel.get_children():
		if n is Button and not n.is_queued_for_deletion() and (n as Button).visible and not (n as Button).disabled:
			out.append(n)
	return out


## Kreuz ↑↓: nächsten/vorherigen Befehl markieren (springt vom Kartenfokus auf den ersten/letzten).
func focus_step(d: int) -> void:
	var list := panel_buttons()
	if list.is_empty():
		return
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var i := list.find(fo)
	if i < 0:
		i = 0 if d > 0 else list.size() - 1
	else:
		i = clampi(i + d, 0, list.size() - 1)
	list[i].grab_focus()
	var sc := tab_panel.get_parent()
	if sc is ScrollContainer:
		(sc as ScrollContainer).ensure_control_visible(list[i])


## A: markierten Befehl ausführen, sonst auf der Karte das Ziel in der Mitte wählen.
func press_focused() -> void:
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if fo is OptionButton and is_ancestor_of(fo):
		(fo as OptionButton).show_popup()
	elif fo is BaseButton and is_ancestor_of(fo):
		(fo as BaseButton).pressed.emit()
	else:
		select_at(size * 0.5)


## Controller-Stick und Trigger (je Bild).
func pad_step(dt: float) -> void:
	if _pad_move != Vector2.ZERO:
		pan_px(_pad_move * PAN_SPEED_PX * dt)
	if absf(_pad_zoom) > 0.1:
		zoom_by(pow(2.0, _pad_zoom * dt))


func _process(dt: float) -> void:
	pad_step(dt)
	if _header != null:
		_header.text = header_text(SimClock.now_s())
	if _clock != null:
		_clock.text = MatchEndScreen.time_text(SimClock.now_s())
	if keys != null:
		keys.position = Vector2(size.x * 0.5, size.y - 28.0)
		keys.set_entries(KeyBar.entries_for({"ctx": InputBindings.Context.PLAN, "plan": MapAccess.can_plan(access)}), KeyGlyphs.pad)
	queue_redraw()


# --- Reiter -------------------------------------------------------------------------------------

func refresh() -> void:
	if _tab_bar == null:
		return
	for c in _tab_bar.get_children():
		c.queue_free()
	for t in tabs():
		var b := Button.new()
		b.text = RoleService.ROLE_NAMES[t]
		b.toggle_mode = true
		b.button_pressed = t == tab
		b.pressed.connect(set_tab.bind(t))
		_tab_bar.add_child(b)
	if MapAccess.can_plan(access):
		var take := Button.new()
		take.text = "Abgeben" if is_occupant() else "Übernehmen"
		take.pressed.connect(func(): toggle_take())
		_tab_bar.add_child(take)
	var close := Button.new()
	close.text = "Schließen"
	close.pressed.connect(func(): close_requested.emit())
	_tab_bar.add_child(close)
	for c in tab_panel.get_children():
		c.queue_free()
	RoleTabs.fill(self, tab_panel)


# --- Zeichnen -----------------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.19, 0.14))
	if view == null or not MapAccess.can_view_map(access):
		return
	var relief := MapRelief.texture()     # M4.2: Gelände-Relief (Schummerung), sobald fertig
	if relief != null:
		var wr := MapRelief.world_rect()
		var a := world_to_screen(Vector3(wr.position.x, 0.0, wr.position.y))
		draw_texture_rect(relief, Rect2(a, wr.size / zoom), false)
	var now := SimClock.now_s()
	var font := get_theme_default_font()
	for h in Knowledge.hints(view):
		var c := world_to_screen(h.center)
		draw_arc(c, float(h.radius) / zoom, 0.0, TAU, 64, Color(1, 0.4, 0.3, 0.5), 2.0)
		draw_string(font, c, String(h.label), HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(1, 0.5, 0.4, 0.8))
	if RoleDesk.current != null:
		for f in RoleDesk.current.desk(view.nation_id).focus:
			if not (f as Dictionary).is_empty():
				draw_arc(world_to_screen(f.pos), 22.0, 0.0, TAU, 32, Color(1, 0.9, 0.3), 3.0)
	for e in visible_entries(now):
		var p := world_to_screen(e.pos)
		var col: Color
		if e.own:
			col = STATE_COLORS[clampi(int(e.state), 0, 2)]
			draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), col)
		else:
			col = UNKNOWN_COLOR if int(e.state) < 0 else STATE_COLORS[clampi(int(e.state), 0, 2)]
			col.a = fade_for(float(e.age_s))
			draw_circle(p, 6.0, col)
			draw_arc(p, 8.0, 0.0, TAU, 16, Color(0.9, 0.2, 0.2, col.a), 1.5)
		if zoom < 40.0 or e.id == selected_id:
			var label: String = e.name
			if not e.own and float(e.age_s) > 60.0:
				label += " (vor %d min)" % int(float(e.age_s) / 60.0)
			draw_string(font, p + Vector2(9, -6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	for c in own_convoys():
		var p := world_to_screen(c.pos)
		draw_rect(Rect2(p - Vector2(4, 3), Vector2(8, 6)), Color(0.6, 0.85, 1.0))
		draw_string(font, p + Vector2(7, 12), "Kolonne %d · %d min" % [c.number, ceili(float(c.eta_min))],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.85, 1.0))
	for pl in view.plots():
		var p := world_to_screen(pl.position)
		var a := deg_to_rad(pl.heading_deg)
		var dir := Vector2(sin(a), -cos(a))
		var col := Color(1, 0.3, 0.3, fade_for(pl.age_s(now) * 8.0))
		draw_line(p, p + dir * 24.0, col, 2.0)
		draw_circle(p, 5.0, col)
		draw_string(font, p + Vector2(8, 4), "%s, %s%s" % [pl.count_text(), Plot.ALT_BAND_NAMES[pl.alt_band],
			", kreist" if pl.circling else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	if selected_pos != Vector3.INF:
		draw_arc(world_to_screen(selected_pos), 10.0, 0.0, TAU, 16, Color.WHITE, 1.0)
	draw_line(size * 0.5 - Vector2(8, 0), size * 0.5 + Vector2(8, 0), Color(1, 1, 1, 0.4))
	draw_line(size * 0.5 - Vector2(0, 8), size * 0.5 + Vector2(0, 8), Color(1, 1, 1, 0.4))
