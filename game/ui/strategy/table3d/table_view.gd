class_name TableView
extends StrategyMap
## Planungstisch 3D (docs/planungstisch_konzept.md §2/§4): Bedienung über dem echten 3D-Kartentisch. Erbt die ganze
## Logik der Strategiekarte (Reiter = Rollen, Übernehmen/Abgeben, request() → RoleService.submit, Lagerzahlen nur mit
## Recht, Controller-Kette, Esc/B) und ersetzt nur Zeichnen, Projektion und Aussehen:
##  * Karte = Papierkarte auf dem Tisch (PlanningTable3D), Figuren = TableFigures (nur Wissen der eigenen Nation);
##    Bildschirm ↔ Karte über die Tischkamera (Strahl auf die Tischebene), Zoom = Kamera senkt sich, Schwenk = Kamera fährt.
##  * Rollen-Reiter als Aktenmappe mit Karteireitern (wer führt: KI / Sie), Rollenkarte „Was Sie hier tun können“,
##    Befehle als Vordrucke mit Stempel „BEFEHL ERTEILT“ / „ABGELEHNT“, Widerruf-Zettel (30 s), KI-Vorschlag als
##    Notizzettel, Partieuhr als Sektoruhr, Kriegskraft auf der Kreidetafel, Info-Kärtchen zur gewählten Figur.
##  * Controller zusätzlich: Kreuz ← / → = vorige/nächste Figur (Kamera fährt hin, Kärtchen öffnet).
##  * M4.7 (Feedback M4.6 L6, PO 23.12.): Am Lagetisch startet die Mappe ZUGEKLAPPT – nur die schmalen Karteireiter
##    oben rechts, die Karte nutzt die ganze Breite. Sie klappt auf mit M / Y, einem Klick auf einen Reiter oder LB/RB,
##    und von selbst, sobald eine Abstimmung läuft oder ein KI-Vorschlag neu vorliegt (danach wieder zuklappbar).

const FOLDER_W := 400.0
const TAB_H := 34.0
const DESIGN_H := 800.0
const INK := Color(0.15, 0.11, 0.07)
const RED_INK := Color(0.62, 0.12, 0.08)
const PAPER := Color(0.96, 0.93, 0.85)
const MANILA := Color(0.80, 0.69, 0.48)
const MANILA_DARK := Color(0.66, 0.55, 0.36)
const NOTE := Color(0.98, 0.91, 0.52)
const SLIP := Color(0.97, 0.86, 0.84)
const ROLE_HINTS := {
	RoleService.Role.COMMAND: "Schwerpunkte setzen, Lagebesprechung annehmen, Großangriff und Kopfgeld befehlen, Forschung wählen. Erst eine Figur auf der Karte wählen – Zielbefehle gelten für sie.",
	RoleService.Role.SUPPLY: "Kolonnen losschicken, anhalten oder schützen lassen, Engpässe mit Sonderschicht lösen, Mindestbestände festlegen.",
	RoleService.Role.FIELD: "Bauliste ordnen, Schäden instandsetzen, auf freien Bauplätzen bauen, Alarmstart und Jäger auf Feindverbände lenken.",
	RoleService.Role.WORKSHOP: "Ausrüstung je Maschine wählen (Jäger, Jabo leicht/schwer) und die Forschung bestimmen.",
}
## Kurze Reiter, wenn fünf Mappen auf dem Lagetisch liegen (Aufklärung dazu).
const SHORT_TABS := {RoleService.Role.COMMAND: "Einsatz", RoleService.Role.SUPPLY: "Nachsch.", RoleService.Role.FIELD: "Platz",
	RoleService.Role.WORKSHOP: "Werkst.", RoleService.Role.RECON: "Aufkl."}
## Gefechtsstand: Am Lagetisch nur Lagebild und große Entscheidungen; Tagesarbeit am Arbeitsplatz der Rolle.
const LAGETISCH_HINTS := {
	RoleService.Role.COMMAND: "Lagebesprechung leiten: große Entscheidungen (Großangriff, Schwerpunkt 1, Forschung, Waffenstillstand, Kapitulation) zur Abstimmung stellen. Befehlstafel: Kopfgeld, Notreparatur, Sonderkonvoi, Schwerpunkt 2.",
	RoleService.Role.SUPPLY: "Hier nur Lagebild und Ihre Stimme. Kolonnen und Lager: Schreibstube Nachschub (linke Seite).",
	RoleService.Role.FIELD: "Hier nur Lagebild und Ihre Stimme. Bauen, Flak, Alarmstart: Flugleitung (rechte Seite).",
	RoleService.Role.WORKSHOP: "Hier nur Lagebild und Ihre Stimme. Ausrüstung je Maschine: Werkstattbüro (rechte Seite hinten).",
	RoleService.Role.RECON: "Hier nur Lagebild und Ihre Stimme. Ziele stecken: Auswertung Aufklärung (linke Seite hinten).",
}

var desk: PlanningTable3D = null
var ui_scale := 1.0
var dist := 1.5
var selected_key := ""
var desk_ui: Control
var _tabs_row: HBoxContainer
var _role_title: Label
var _role_status: Label
var _role_hint: Label
var _take_btn: Button
var _close_btn: Button
var _clock_face: Control
var _board: Control
var _card: PanelContainer
var _card_text: Label
var _stamp: Label
var _stamp_t := -1.0
var _fig_accum := 10.0
var _font_head: Font
var _theme: Theme
## M4.7 (L6): Mappe aufgeklappt? (Lagetisch: anfangs zu)
var folder_open := true
var _folder_btn: Button
## Schlüssel der letzten Abstimmung/des letzten Vorschlags, für die die Mappe schon von selbst aufging.
var _auto_key := ""
var _suggest_key := ""


func setup(p_view: NationView, p_access: int, p_peer := 1) -> void:
	super.setup(p_view, p_access, p_peer)


func fit_to_viewport() -> void:
	super.fit_to_viewport()
	ui_scale = maxf(1.0, size.y / DESIGN_H)
	if desk_ui != null:
		desk_ui.scale = Vector2(ui_scale, ui_scale)
		desk_ui.size = size / ui_scale
		_layout()


# --- Aufbau -------------------------------------------------------------------------------------------

func _build_ui() -> void:
	if desk_ui != null:
		return
	_font_head = load("res://ui/theme/fonts/Oswald-Variable.ttf") if ResourceLoader.exists("res://ui/theme/fonts/Oswald-Variable.ttf") else null
	_theme = _make_theme()
	desk_ui = Control.new()
	desk_ui.name = "Desk"
	desk_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk_ui.theme = _theme
	add_child(desk_ui)
	# Partieuhr (Sektoruhr) und Kreidetafel oben links
	_clock_face = ClockFace.new()
	_clock_face.name = "Clock"
	_clock_face.position = Vector2(14, 10)
	_clock_face.size = Vector2(104, 122)
	_clock_face.set("font", _font_head)
	desk_ui.add_child(_clock_face)
	_board = ChalkBoard.new()
	_board.name = "Board"
	_board.position = Vector2(126, 10)
	_board.size = Vector2(500, 98)
	_board.set("font", _font_head)
	_board.set("view", self)
	desk_ui.add_child(_board)
	# Header/Uhr-Labels der Basisklasse (Text für Tests/Bericht; nicht sichtbar – Tafel und Uhr zeigen es)
	_header = Label.new()
	_header.visible = false
	add_child(_header)
	_clock = Label.new()
	_clock.visible = false
	add_child(_clock)
	# Aktenmappe rechts: Reiter oben, Mappe darunter
	_tabs_row = HBoxContainer.new()
	_tabs_row.name = "FolderTabs"
	_tabs_row.add_theme_constant_override("separation", 3)
	desk_ui.add_child(_tabs_row)
	_tab_bar = _tabs_row
	var ts := tabs()
	folder_open = not lagetisch
	for t in ts:
		var b := Button.new()
		b.text = RoleService.ROLE_NAMES[t] if ts.size() <= 4 else String(SHORT_TABS.get(t, RoleService.ROLE_NAMES[t]))
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = &"FolderTab"
		b.pressed.connect(func():
			if not folder_open:
				set_folder_open(true)
			set_tab(t))
		var who := Label.new()
		who.name = "Who"
		who.theme_type_variation = &"TabWho"
		who.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		who.offset_left = -26
		who.offset_top = -17
		who.offset_right = -4
		who.offset_bottom = -2
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(who)
		b.set_meta("role", t)
		_tabs_row.add_child(b)
	panel_box = PanelContainer.new()
	panel_box.name = "ActionPanel"
	panel_box.theme_type_variation = &"Folder"
	desk_ui.add_child(panel_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel_box.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_role_title = Label.new()
	_role_title.theme_type_variation = &"RoleTitle"
	if _font_head != null:
		_role_title.add_theme_font_override("font", _font_head)
	_role_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_role_title)
	_take_btn = Button.new()
	_take_btn.name = "Take"
	_take_btn.theme_type_variation = &"StampButton"
	_take_btn.focus_mode = Control.FOCUS_NONE
	_take_btn.pressed.connect(func(): toggle_take())
	head.add_child(_take_btn)
	_role_status = Label.new()
	_role_status.theme_type_variation = &"RoleStatus"
	_role_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_status.custom_minimum_size = Vector2(FOLDER_W - 32.0, 0)
	v.add_child(_role_status)
	_role_hint = Label.new()
	_role_hint.theme_type_variation = &"Hint"
	_role_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_hint.custom_minimum_size = Vector2(FOLDER_W - 32.0, 0)
	v.add_child(_role_hint)
	var sep := HSeparator.new()
	v.add_child(sep)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	tab_panel = VBoxContainer.new()
	tab_panel.name = "Forms"
	tab_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_panel.custom_minimum_size = Vector2(FOLDER_W - 44.0, 0)
	tab_panel.add_theme_constant_override("separation", 5)
	sc.add_child(tab_panel)
	_close_btn = Button.new()
	_close_btn.text = "Schließen"
	_close_btn.theme_type_variation = &"StampButton"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(func(): close_requested.emit())
	desk_ui.add_child(_close_btn)
	# M4.7 (L6): Mappe auf-/zuklappen (nur Lagetisch)
	_folder_btn = Button.new()
	_folder_btn.name = "FolderToggle"
	_folder_btn.theme_type_variation = &"StampButton"
	_folder_btn.focus_mode = Control.FOCUS_NONE
	_folder_btn.visible = lagetisch
	_folder_btn.pressed.connect(func(): set_folder_open(not folder_open))
	desk_ui.add_child(_folder_btn)
	# Info-Kärtchen (Karteikarte) zur gewählten Figur
	_card = PanelContainer.new()
	_card.name = "InfoCard"
	_card.theme_type_variation = &"IndexCard"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	_card_text = Label.new()
	_card_text.theme_type_variation = &"CardText"
	_card_text.custom_minimum_size = Vector2(230, 0)
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card.add_child(_card_text)
	desk_ui.add_child(_card)
	# Stempel
	_stamp = Label.new()
	_stamp.name = "Stamp"
	_stamp.theme_type_variation = &"Stamp"
	if _font_head != null:
		_stamp.add_theme_font_override("font", _font_head)
	_stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp.visible = false
	desk_ui.add_child(_stamp)
	keys = KeyBar.new()
	add_child(keys)
	_layout()
	refresh()


func _layout() -> void:
	if desk_ui == null:
		return
	var w := size.x / ui_scale if ui_scale > 0.0 else size.x
	var h := size.y / ui_scale if ui_scale > 0.0 else size.y
	var x0 := w - FOLDER_W - 14.0
	_tabs_row.position = Vector2(x0 + 8.0, 64.0)
	_tabs_row.size = Vector2(FOLDER_W - 16.0, TAB_H)
	panel_box.position = Vector2(x0, 64.0 + TAB_H - 2.0)
	panel_box.size = Vector2(FOLDER_W, h - (64.0 + TAB_H) - 58.0)
	panel_box.visible = folder_open
	_close_btn.position = Vector2(w - 14.0 - _close_btn.get_combined_minimum_size().x, 14.0)
	if _folder_btn != null:
		_folder_btn.text = "Mappe zuklappen" if folder_open else "Mappe aufklappen"
		var fb := _folder_btn.get_combined_minimum_size()
		_folder_btn.size = fb
		_folder_btn.position = Vector2(_close_btn.position.x - 10.0 - fb.x, 14.0)


## M4.7 (L6): Mappe auf-/zuklappen (am Lagetisch). Zu: Karte über die ganze Breite, nur die Reiter bleiben.
func set_folder_open(on: bool) -> void:
	if folder_open == on:
		return
	folder_open = on
	if not on:
		var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
		if fo != null and panel_box != null and panel_box.is_ancestor_of(fo):
			grab_focus()
	_layout()
	_push_view()


## Abstimmung läuft oder KI-Vorschlag liegt vor → Mappe geht von selbst auf (je Abstimmung/Vorschlag einmal).
func _auto_open() -> void:
	if not lagetisch:
		return
	var key := ""
	if Council.current != null and view != null:
		var cs: Council.Session = Council.current.session(view.nation_id)
		if cs != null:
			key = "abst%d" % cs.id
	if key == "" and _suggest_key != "":
		key = _suggest_key
	if key != "" and key != _auto_key:
		_auto_key = key
		set_folder_open(true)


func _make_theme() -> Theme:
	return PeriodTheme.make(_font_head)


# --- Reiter (Mappen) und Vordrucke ------------------------------------------------------------------------

func occupant_text(role: int) -> String:
	var rs := RoleService.current
	if rs == null or view == null:
		return ""
	var o := rs.occupant(view.nation_id, role)
	if o == peer:
		return "Sie"
	return "KI" if o == 0 else "S%d" % o


func role_status_text() -> String:
	if not MapAccess.can_plan(access):
		return "Nur Ansicht – planen geht nur am Planungstisch."
	var rs := RoleService.current
	var o := rs.occupant(view.nation_id, tab) if rs != null and view != null else 0
	if o == peer:
		return "Ihre Rolle – Sie führen. Vordruck wählen und stempeln."
	if o == 0:
		return "Die KI führt diese Rolle. Übernehmen: Namensschild am Steckbrett aufhängen oder am Arbeitsplatz der Rolle holen." if lagetisch \
			else "Die KI führt diese Rolle. „Übernehmen“ (Y), um selbst zu planen."
	return "Mitspieler %d führt diese Rolle." % o


func refresh() -> void:
	if desk_ui == null:
		return
	for b in _tabs_row.get_children():
		var r: int = b.get_meta("role", -1)
		(b as Button).set_pressed_no_signal(r == tab)
		(b.get_node("Who") as Label).text = occupant_text(r)
	_role_title.text = String(RoleService.ROLE_NAMES[tab]).to_upper()
	_role_status.text = role_status_text()
	_role_hint.text = "Was Sie hier tun können: " + String((LAGETISCH_HINTS if lagetisch else ROLE_HINTS).get(tab, ""))
	_take_btn.visible = MapAccess.can_plan(access) and not lagetisch
	_take_btn.text = "Abgeben" if is_occupant() else "Übernehmen"
	# M4.11 M14: Controller-Fokus (Vordruck) über den Neuaufbau retten – Abstimmung baut alle 5 s neu auf
	var old := panel_buttons()
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var keep_i := old.find(fo) if fo != null and tab_panel.is_ancestor_of(fo) else -1
	var keep_text: String = (fo as Button).text if keep_i >= 0 and fo is Button else ""
	for c in tab_panel.get_children():
		tab_panel.remove_child(c)
		c.queue_free()
	_fill_forms()
	_auto_open()
	_layout()
	if keep_i >= 0:
		_restore_focus(keep_i, keep_text)


## M4.11 M14 (wie WorkplacePanel._restore_focus): gleiche Beschriftung, sonst gleiche Stelle.
func _restore_focus(keep_i: int, keep_text: String) -> void:
	var list := panel_buttons()
	if list.is_empty() or not is_inside_tree():
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo != null and list.has(fo):
		return
	var pick := clampi(keep_i, 0, list.size() - 1)
	for i in list.size():
		if list[i] is Button and (list[i] as Button).text == keep_text:
			pick = i
			break
	list[pick].grab_focus()
	var sc := tab_panel.get_parent()
	if sc is ScrollContainer:
		(sc as ScrollContainer).ensure_control_visible(list[pick])


func _fill_forms() -> void:
	if view == null:
		return
	var lines := PackedStringArray()
	if MapAccess.can_plan(access) and not is_occupant() and not lagetisch:
		lines.append("Die Vordrucke dieser Mappe liegen bereit, sobald Sie die Rolle übernehmen.")
	if lagetisch:
		# M4.7 (L6, Kürzungen aus Variante C): am Lagetisch nur Abstimmung/Beschluss; Lagerzeilen in der Schreibstube
		lines.append_array(council_lines())
	else:
		lines.append_array(stock_lines())
	if tab == RoleService.Role.WORKSHOP:
		lines.append(RoleTabs.workshop_hint())
	if not lines.is_empty():
		var info := Label.new()
		info.theme_type_variation = &"Info"
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size = Vector2(FOLDER_W - 50.0, 0)
		info.text = "\n".join(lines)
		tab_panel.add_child(info)
	if MapAccess.can_plan(access) and is_occupant() and nation_ai != null and nation_ai.brains.has(tab):
		var rb := Button.new()
		rb.text = "KI-Vorschlag erneuern"
		rb.theme_type_variation = &"NoteButton"
		rb.pressed.connect(func():
			RoleTabs.refresh_suggestion(self)
			refresh())
		tab_panel.add_child(rb)
	var group := ""
	var n := 0
	var sugg := PackedStringArray()
	for a in RoleTabs.actions(self):
		if a.group == "Vorschlag":
			sugg.append(String(a.label))
		if a.group != group:
			group = a.group
			var h := Label.new()
			h.theme_type_variation = &"GroupHead"
			h.text = String(group).to_upper()
			tab_panel.add_child(h)
		n += 1
		var b := Button.new()
		b.text = a.label
		b.tooltip_text = String(a.get("hint", ""))     # M4.13: Forschung – alle Werte besser/schlechter
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if a.group == "Vorschlag":
			b.theme_type_variation = &"NoteButton"
		elif a.group == "Rückgängig":
			b.theme_type_variation = &"SlipButton"
			b.text = String(a.label).replace("Rückgängig:", "Widerruf:")
		var no := Label.new()
		no.text = "%02d" % n
		no.theme_type_variation = &"TabWho"
		no.position = Vector2(8, 8)
		no.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(no)
		var cmd: Dictionary = a.cmd
		b.pressed.connect(func(): _issue(b, cmd))
		tab_panel.add_child(b)
	_suggest_key = ("vorschlag%d:" % tab + "|".join(sugg)) if not sugg.is_empty() else ""


## Vordruck abschicken: über request() (→ RoleService.submit) und stempeln.
func _issue(b: Control, cmd: Dictionary) -> void:
	var at := b.get_global_rect().get_center() if b != null and b.is_inside_tree() else size * 0.5
	var r := request(tab, cmd)
	show_stamp(at, r)
	refresh()


func show_stamp(at_screen: Vector2, result: int) -> void:
	if _stamp == null:
		return
	var ok := result == RoleService.Result.OK
	_stamp.text = "BEFEHL ERTEILT" if ok else "ABGELEHNT – %s" % RoleService.RESULT_TEXT[clampi(result, 0, RoleService.RESULT_TEXT.size() - 1)]
	_stamp.reset_size()
	var sz := _stamp.get_combined_minimum_size()
	_stamp.size = sz
	_stamp.pivot_offset = sz * 0.5
	var p := at_screen / ui_scale - sz * 0.5
	p.x = clampf(p.x, 4.0, size.x / ui_scale - sz.x - 4.0)
	_stamp.position = p
	_stamp.rotation = deg_to_rad(-9.0 if ok else -5.0)
	_stamp.visible = true
	_stamp_t = 0.0


## Text des Stempels (Tests).
func stamp_text() -> String:
	return _stamp.text if _stamp != null and _stamp.visible else ""


# --- Karte ↔ Bildschirm über die Tischkamera ------------------------------------------------------------

func world_to_screen(p: Vector3) -> Vector2:
	return desk.world_to_screen(p) if desk != null else super.world_to_screen(p)


func screen_to_world(s: Vector2) -> Vector3:
	return desk.screen_to_world(s) if desk != null else super.screen_to_world(s)


func _m_per_px() -> float:
	var h := maxf(size.y, 1.0)
	return 2.0 * dist * tan(deg_to_rad(PlanningTable3D.FOV * 0.5)) * PlanningTable3D.world_per_table_m() / h


func pan_px(d: Vector2) -> void:
	center += d * _m_per_px()
	_clamp_center()
	_push_view()


func _clamp_center() -> void:
	var wr := MapRelief.world_rect()
	center.x = clampf(center.x, wr.position.x, wr.end.x)
	center.y = clampf(center.y, wr.position.y, wr.end.y)


## Zoom = Kamera senkt/hebt sich; der Punkt unter dem Mauszeiger bleibt stehen.
func zoom_by(f: float, at := Vector2.INF) -> void:
	if desk == null:
		super.zoom_by(f, at)
		return
	var before := _world_at_want(at) if at != Vector2.INF else Vector3.INF
	dist = clampf(dist * f, PlanningTable3D.DIST_MIN, PlanningTable3D.DIST_MAX)
	_push_view()
	if before != Vector3.INF:
		var now := _world_at_want(at)
		center += Vector2(before.x - now.x, before.z - now.z)
		_clamp_center()
		_push_view()


func _world_at_want(at: Vector2) -> Vector3:
	var keep := desk.camera.transform
	_push_view()
	desk.camera.transform = desk.camera_pose(center, dist)
	var w := desk.screen_to_world(at)
	desk.camera.transform = keep
	return w


func _push_view() -> void:
	if desk != null:
		desk.view_shift = (size.x * 0.5 - focus_point().x) / maxf(size.x, 1.0)
		desk.set_view(center, dist)


## Mitte der freien Kartenfläche (links der Aktenmappe): dort liegt `center`, dort wählt A.
func focus_point() -> Vector2:
	if not folder_open:
		return Vector2(size.x * 0.5, size.y * 0.5)
	return Vector2((size.x - (FOLDER_W + 28.0) * ui_scale) * 0.5, size.y * 0.5)


func press_focused() -> void:
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if fo is BaseButton and is_ancestor_of(fo):
		super.press_focused()
	else:
		select_at(focus_point())


# --- Figuren und Auswahl --------------------------------------------------------------------------------

func figures() -> Array:
	return desk.figures.figures if desk != null and desk.figures != null else []


func update_figures() -> void:
	if desk == null or desk.figures == null:
		return
	desk.figures.set_figures(TableFigures.figures_for(view, SimClock.now_s(), access))
	desk.figures.select(selected_key)


func _figure(key: String) -> Dictionary:
	for f in figures():
		if f.key == key:
			return f
	return {}


func _screen_of(f: Dictionary) -> Vector2:
	if desk != null and desk.figures != null:
		var lp := desk.figures.local_position(f.key)
		if lp != Vector3.INF:
			return desk.camera.unproject_position(desk.to_global(lp))
	return world_to_screen(f.pos)


## Auswahl am Bildschirmpunkt: nächste Figur ≤ 26 px, sonst Ort (wie die Strategiekarte).
func select_at(s: Vector2) -> void:
	if desk == null:
		super.select_at(s)
		return
	if figures().is_empty():
		update_figures()
	var best := 26.0 * ui_scale
	var hit := {}
	for f in figures():
		if f.kind == &"melder":
			continue
		var d := _screen_of(f).distance_to(s)
		if d < best:
			best = d
			hit = f
	if hit.is_empty():
		selected_key = ""
		selected_id = 0
		selected_plot = 0
		selected_pos = screen_to_world(s)
		desk.figures.select("")
		refresh()
	else:
		select_figure(hit.key, false)


## Figur wählen (Maus, Kreuz ←/→): Zielbefehle der Mappe beziehen sich auf sie.
func select_figure(key: String, move_camera := true) -> void:
	var f := _figure(key)
	if f.is_empty():
		return
	selected_key = key
	selected_id = int(f.get("id", 0)) if String(key).begins_with("s") or String(key).begins_with("e") else 0
	selected_plot = int(f.get("plot_id", 0))
	selected_pos = f.pos if selected_id == 0 else Vector3.INF
	if String(key).begins_with("f") and int(f.get("id", 0)) != 0 and view.can_target(int(f.id)):
		selected_id = int(f.id)
		selected_pos = Vector3.INF
	if desk != null:
		desk.figures.select(key)
	if move_camera:
		center = Vector2(f.pos.x, f.pos.z)
		_clamp_center()
		_push_view()
	refresh()


## Reihenfolge für Kreuz ←/→: Feindverbände, Feindziele, Schwerpunkte, Kolonnen, eigene Anlagen, Platz.
func figure_cycle() -> Array:
	var order := {"p": 0, "e": 1, "f": 2, "c": 3, "s": 4, "a": 5}
	var keys := figures().filter(func(f): return f.kind != &"melder").map(func(f): return String(f.key))
	keys.sort_custom(func(a, b):
		var oa: int = order.get(a.left(1), 9)
		var ob: int = order.get(b.left(1), 9)
		return oa < ob if oa != ob else a.naturalnocasecmp_to(b) < 0)
	return keys


func cycle_figure(d: int) -> void:
	if figures().is_empty():
		update_figures()
	var keys := figure_cycle()
	if keys.is_empty():
		return
	var i := keys.find(selected_key)
	i = 0 if i < 0 and d > 0 else (keys.size() - 1 if i < 0 else posmod(i + d, keys.size()))
	select_figure(keys[i])
	grab_focus()      # Fokus zurück auf den Tisch (Kreuz ↑↓ springt dann wieder in die Vordrucke)


func handle_pad(ev: InputEvent) -> bool:
	if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed:
		match (ev as InputEventJoypadButton).button_index:
			JOY_BUTTON_Y:
				if lagetisch:
					set_folder_open(not folder_open)
					return true

			JOY_BUTTON_DPAD_LEFT:
				cycle_figure(-1)
				return true
			JOY_BUTTON_DPAD_RIGHT:
				cycle_figure(1)
				return true
	return super.handle_pad(ev)


## M4.7 (L6): Vordruck wählen (Kreuz/Pfeile ↑↓) und Reiter wechseln (LB/RB) klappen die Mappe auf.
func focus_step(d: int) -> void:
	if not folder_open:
		set_folder_open(true)
	super.focus_step(d)


func next_tab(d: int) -> void:
	if not folder_open:
		set_folder_open(true)
	super.next_tab(d)


func _input(ev: InputEvent) -> void:
	if is_visible_in_tree() and lagetisch and ev is InputEventKey and (ev as InputEventKey).pressed \
			and not (ev as InputEventKey).echo and (ev as InputEventKey).keycode == KEY_M:
		set_folder_open(not folder_open)
		get_viewport().set_input_as_handled()
		return
	super._input(ev)


static func grid_ref(world: Vector3) -> String:
	var wr := MapRelief.world_rect()
	var u := clampf((world.x - wr.position.x) / wr.size.x, 0.0, 0.999)
	var v := clampf((world.z - wr.position.y) / wr.size.y, 0.0, 0.999)
	return "%s%d" % [PaperMap.LETTERS[int(u * PaperMap.GRID_N)], int(v * PaperMap.GRID_N) + 1]


func card_text() -> String:
	var f := _figure(selected_key)
	if f.is_empty():
		return ""
	var lines := PackedStringArray([String(f.name).to_upper(), String(f.get("info", "")), "Planquadrat %s" % grid_ref(f.pos)])
	if bool(f.get("stale", false)):
		lines.append("Achtung: Meldung veraltet – neu aufklären.")
	return "\n".join(lines)


# --- Bild -------------------------------------------------------------------------------------------------

func _draw() -> void:
	# Die Karte liegt in 3D auf dem Tisch. Für den Controller ein zartes Bleistiftkreuz in der Mitte.
	if KeyGlyphs.pad:
		var c := focus_point()
		draw_line(c - Vector2(10, 0), c + Vector2(10, 0), Color(0.2, 0.12, 0.05, 0.6), 1.5)
		draw_line(c - Vector2(0, 10), c + Vector2(0, 10), Color(0.2, 0.12, 0.05, 0.6), 1.5)


var _council_sig := ""


func _process(dt: float) -> void:
	pad_step(dt)
	if lagetisch and Council.current != null and view != null:
		var cs: Council.Session = Council.current.session(view.nation_id)
		var sig := "%d:%d:%d" % [cs.id if cs != null else 0, cs.votes.size() if cs != null else 0,
			int(SimClock.now_s()) / 5 if cs != null else (Council.current.history.size())]
		if sig != _council_sig:
			_council_sig = sig
			refresh()
	_push_view()
	var now := SimClock.now_s()
	if _header != null:
		_header.text = header_text(now)
	if _clock != null:
		_clock.text = MatchEndScreen.time_text(now)
	_fig_accum += dt
	if _fig_accum >= 0.25:
		_fig_accum = 0.0
		update_figures()
		if _board != null:
			_board.queue_redraw()
	if _clock_face != null:
		_clock_face.set("now_s", now)
		_clock_face.set("text", MatchEndScreen.time_text(now))
		_clock_face.queue_redraw()
	if keys != null:
		keys.position = Vector2(size.x * 0.5, size.y - 28.0)
		keys.set_entries(KeyBar.entries_for({"ctx": InputBindings.Context.PLAN, "plan": MapAccess.can_plan(access), "figures": true,
			"take": not lagetisch, "folder": lagetisch, "folder_open": folder_open}), KeyGlyphs.pad)
	var ho := get_node_or_null("Handover")
	if ho is Control:
		(ho as Control).position = Vector2(14, 140) * ui_scale
		if (ho as Control).theme == null:
			(ho as Control).theme = _theme
	_layout()
	_update_card()
	if _stamp_t >= 0.0:
		_stamp_t += dt
		var s := 1.0 + maxf(0.0, 0.12 - _stamp_t) / 0.12 * 0.8
		_stamp.scale = Vector2(s, s)
		_stamp.modulate.a = clampf(1.0 - (_stamp_t - 1.1) / 0.4, 0.0, 1.0)
		if _stamp_t > 1.5:
			_stamp.visible = false
			_stamp_t = -1.0
	queue_redraw()


func _update_card() -> void:
	if _card == null:
		return
	var t := card_text()
	_card.visible = t != ""
	if t == "":
		return
	_card_text.text = t
	_card.reset_size()
	var f := _figure(selected_key)
	var p := _screen_of(f) / ui_scale + Vector2(28, -30)
	var sz := _card.get_combined_minimum_size()
	var max_x := size.x / ui_scale - (FOLDER_W + 24.0 if folder_open else 24.0) - sz.x
	if p.x > max_x:
		p.x = _screen_of(f).x / ui_scale - 28.0 - sz.x
	p.y = clampf(p.y, 120.0, size.y / ui_scale - sz.y - 60.0)
	_card.position = p


# --- Uhr und Tafel ------------------------------------------------------------------------------------------

## Partieuhr als Sektoruhr (RAF-Vorbild): 5-Minuten-Sektoren Rot/Gelb/Blau, Zeiger aus der Partiezeit.
class ClockFace:
	extends Control
	var now_s := 0.0
	var text := ""
	var font: Font = null

	func _draw() -> void:
		var r := 46.0
		var c := Vector2(size.x * 0.5, r + 2.0)
		draw_circle(c + Vector2(2, 3), r + 4.0, Color(0, 0, 0, 0.35))
		draw_circle(c, r + 4.0, Color(0.30, 0.20, 0.11))
		draw_circle(c, r, Color(0.95, 0.92, 0.83))
		var cols := [Color(0.78, 0.18, 0.12), Color(0.92, 0.75, 0.18), Color(0.20, 0.36, 0.70)]
		for i in 12:
			var a0 := -PI * 0.5 + TAU * i / 12.0
			var a1 := a0 + TAU / 12.0
			var pts := PackedVector2Array([c + Vector2(cos(a0), sin(a0)) * (r - 3.0), c + Vector2(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5)) * (r - 14.0),
				c + Vector2(cos(a1), sin(a1)) * (r - 3.0)])
			draw_colored_polygon(pts, Color(cols[i % 3], 0.85))
		for i in 60:
			var a := -PI * 0.5 + TAU * i / 60.0
			var l := 6.0 if i % 5 == 0 else 2.5
			draw_line(c + Vector2(cos(a), sin(a)) * (r - 15.0), c + Vector2(cos(a), sin(a)) * (r - 15.0 - l), Color(0.1, 0.08, 0.06), 1.5 if i % 5 == 0 else 1.0)
		var m := fmod(now_s / 60.0, 60.0)
		var h := fmod(now_s / 3600.0, 12.0)
		var am := -PI * 0.5 + TAU * m / 60.0
		var ah := -PI * 0.5 + TAU * h / 12.0
		draw_line(c, c + Vector2(cos(ah), sin(ah)) * (r * 0.45), Color(0.08, 0.06, 0.05), 3.5)
		draw_line(c, c + Vector2(cos(am), sin(am)) * (r * 0.72), Color(0.08, 0.06, 0.05), 2.0)
		var asec := -PI * 0.5 + TAU * fmod(now_s, 60.0) / 60.0
		draw_line(c, c + Vector2(cos(asec), sin(asec)) * (r * 0.78), Color(0.7, 0.1, 0.08), 1.0)
		draw_circle(c, 3.0, Color(0.1, 0.08, 0.06))
		var f := font if font != null else get_theme_default_font()
		var t := text if text != "" else "Partiezeit %d:%02d" % [int(now_s / 3600.0), int(fmod(now_s / 60.0, 60.0))]
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14.0
		var plate := Rect2(Vector2(size.x * 0.5 - tw * 0.5, c.y + r + 8.0), Vector2(tw, 20.0))
		draw_rect(plate, Color(0.30, 0.20, 0.11))       # Messingschild unter der Uhr
		draw_rect(plate.grow(-2.0), Color(0.72, 0.58, 0.32))
		draw_string(f, Vector2(plate.position.x, plate.position.y + 15.0), t, HORIZONTAL_ALIGNMENT_CENTER, tw, 13, Color(0.12, 0.08, 0.04))


## Kreidetafel: eigene Kriegskraft (nur am Tisch), grobe Feindschätzung, Befehlspunkte als Kreidestriche.
class ChalkBoard:
	extends Control
	var font: Font = null
	var view = null

	func lines() -> PackedStringArray:
		var out := PackedStringArray()
		if view == null or view.view == null:
			return out
		var now := SimClock.now_s()
		var nv: NationView = view.view
		var wp: float = nv.war_power(view.access)
		out.append("LAGE %s%s" % [Nations.display_name(nv.nation_id).to_upper(), ("   ·   KRIEGSKRAFT %d" % roundi(wp)) if wp >= 0.0 else ""])
		if MapAccess.can_see_war_power(view.access):
			for m in Nations.COUNT:
				if Nations.is_hostile(nv.nation_id, m):
					var est := Knowledge.enemy_estimate(nv, m, now)
					var age := "" if float(est.age_s) == INF else "  (vor %d min)" % int(float(est.age_s) / 60.0)
					out.append("Feind %s: %s%s" % [Nations.display_name(m), est.text, age])
		if RoleDesk.current != null and MapAccess.can_plan(view.access):
			var cp: int = RoleDesk.current.desk(nv.nation_id).command_points
			out.append("Befehlspunkte  " + "|".repeat(cp) + ("  (%d)" % cp))
		return out

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.35))
		draw_rect(r, Color(0.36, 0.24, 0.13))
		var inner := r.grow(-6.0)
		draw_rect(inner, Color(0.13, 0.16, 0.13))
		# Kreidewischer-Schlieren
		for i in 7:
			var y := inner.position.y + 8.0 + i * 12.0
			draw_line(Vector2(inner.position.x + 10.0 + i * 13.0, y), Vector2(inner.end.x - 30.0 + i * 3.0, y + 4.0), Color(1, 1, 1, 0.025), 9.0)
		var f := font if font != null else get_theme_default_font()
		var y := inner.position.y + 26.0
		var first := true
		for l in lines():
			draw_string(f, Vector2(inner.position.x + 12.0, y), l, HORIZONTAL_ALIGNMENT_LEFT, inner.size.x - 20.0,
				20 if first else 16, Color(0.93, 0.93, 0.88, 0.92))
			y += 26.0 if first else 22.0
			first = false
