class_name WorkplacePanel
extends Control
## Gefechtsstand: Oberfläche eines offenen Arbeitsplatzes im Zeitstil (PeriodTheme, wie die Aktenmappe am Lagetisch):
## links die Kreidetafel mit den Daten des Ortes (nur seine Kategorien), rechts die Aktenmappe mit Rollenkarte,
## Eingangskorb (Laufzettel), Vordrucken der Tagesarbeit und „Laufzettel schreiben“. Befehl = Stempel. Esc / B schließt.

signal close_requested

const DESIGN_H := 800.0
const FOLDER_W := 430.0
const BOARD_W := 520.0

var workplace: Workplace
var peer := 1
var ui_scale := 1.0
var root_ui: Control
var _board_box: VBoxContainer
var _folder_box: VBoxContainer
var _stamp: Label
var _stamp_t := -1.0
var _sig := ""
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var font := PeriodTheme.head_font()
	root_ui = Control.new()
	root_ui.name = "Pult"
	root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.theme = PeriodTheme.make(font)
	add_child(root_ui)
	var slate := PanelContainer.new()
	slate.name = "Tafel"
	slate.theme_type_variation = &"Slate"
	slate.position = Vector2(18, 18)
	slate.size = Vector2(BOARD_W, 300)
	root_ui.add_child(slate)
	_board_box = VBoxContainer.new()
	_board_box.add_theme_constant_override("separation", 4)
	slate.add_child(_board_box)
	var folder := PanelContainer.new()
	folder.name = "Mappe"
	folder.theme_type_variation = &"Folder"
	root_ui.add_child(folder)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	folder.add_child(sc)
	_folder_box = VBoxContainer.new()
	_folder_box.custom_minimum_size = Vector2(FOLDER_W - 44.0, 0)
	_folder_box.add_theme_constant_override("separation", 5)
	sc.add_child(_folder_box)
	_stamp = Label.new()
	_stamp.theme_type_variation = &"Stamp"
	if font != null:
		_stamp.add_theme_font_override("font", font)
	_stamp.visible = false
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(_stamp)
	_fit()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_fit):
		vp.size_changed.connect(_fit)
	refresh(true)


func _fit() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	position = Vector2.ZERO
	size = vp.get_visible_rect().size
	ui_scale = maxf(1.0, size.y / DESIGN_H)
	root_ui.scale = Vector2(ui_scale, ui_scale)
	var w := size.x / ui_scale
	var h := size.y / ui_scale
	var folder := root_ui.get_node("Mappe") as Control
	folder.position = Vector2(w - FOLDER_W - 14.0, 14.0)
	folder.size = Vector2(FOLDER_W, h - 28.0)


func _shown_signature(c: Dictionary) -> String:
	var parts := PackedStringArray([c.status])
	parts.append_array(c.lines)
	for a in c.actions:
		parts.append(String(a.label))
	for e in c.inbox:
		parts.append("%s%d" % [e.label, int(e.left_s) / 10])
	return "|".join(parts)


## Oberfläche aus content() neu aufbauen (nur wenn sich etwas geändert hat, außer force).
func refresh(force := false) -> void:
	if workplace == null or _board_box == null:
		return
	var c := workplace.content(peer)
	var sig := _shown_signature(c)
	if not force and sig == _sig:
		return
	_sig = sig
	for n in _board_box.get_children():
		n.queue_free()
	for n in _folder_box.get_children():
		n.queue_free()
	var head := Label.new()
	head.theme_type_variation = &"ChalkHead"
	head.text = String(c.title).to_upper()
	_board_box.add_child(head)
	for l in c.lines:
		var x := Label.new()
		x.theme_type_variation = &"Chalk"
		x.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		x.custom_minimum_size = Vector2(BOARD_W - 40.0, 0)
		x.text = "– " + String(l)
		_board_box.add_child(x)
	var t := Label.new()
	t.theme_type_variation = &"RoleTitle"
	t.text = String(c.title).to_upper()
	_folder_box.add_child(t)
	for pair in [[c.status, &"RoleStatus"], ["Was Sie hier tun: " + String(c.hint), &"Hint"]]:
		var l := Label.new()
		l.theme_type_variation = pair[1]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(FOLDER_W - 50.0, 0)
		l.text = pair[0]
		_folder_box.add_child(l)
	_folder_box.add_child(HSeparator.new())
	if not (c.inbox as Array).is_empty():
		_group("Eingangskorb")
		for e in c.inbox:
			var l := Label.new()
			l.theme_type_variation = &"Info"
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(FOLDER_W - 50.0, 0)
			l.text = "%s (Frist %d s)" % [e.label, int(e.left_s)]
			_folder_box.add_child(l)
			for ch in e.choices:
				_button(String(ch.label), ch.cmd, &"SlipButton")
	var group := ""
	for a in c.actions:
		if String(a.group) != group:
			group = String(a.group)
			_group(group)
		_button(String(a.label), a.cmd, &"NoteButton" if group == "Vorschlag" else (&"SlipButton" if group == "Rückgängig" else &""))
	if not (c.slips as Array).is_empty():
		_group("Laufzettel schreiben")
		for s in c.slips:
			_button(String(s.label), s.cmd, &"SlipButton")
	var close := Button.new()
	close.text = "Schließen"
	close.theme_type_variation = &"StampButton"
	close.pressed.connect(func(): close_requested.emit())
	_folder_box.add_child(close)


func _group(text: String) -> void:
	var h := Label.new()
	h.theme_type_variation = &"GroupHead"
	h.text = text.to_upper()
	_folder_box.add_child(h)


func _button(text: String, cmd: Dictionary, variation: StringName) -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if variation != &"":
		b.theme_type_variation = variation
	b.pressed.connect(func(): press(b, cmd))
	_folder_box.add_child(b)


## Vordruck abschicken und stempeln.
func press(b: Control, cmd: Dictionary) -> int:
	var r := workplace.request(peer, cmd)
	var at := b.get_global_rect().get_center() if b != null and b.is_inside_tree() else size * 0.5
	_stamp.text = "ERLEDIGT" if r == RoleService.Result.OK else "ABGELEHNT – %s" % RoleService.result_text(r)
	_stamp.reset_size()
	var sz := _stamp.get_combined_minimum_size()
	_stamp.size = sz
	_stamp.pivot_offset = sz * 0.5
	_stamp.position = Vector2(clampf(at.x / ui_scale - sz.x * 0.5, 4.0, size.x / ui_scale - sz.x - 4.0), at.y / ui_scale - sz.y * 0.5)
	_stamp.rotation = deg_to_rad(-8.0)
	_stamp.visible = true
	_stamp_t = 0.0
	refresh.call_deferred(true)
	return r


func stamp_text() -> String:
	return _stamp.text if _stamp != null and _stamp.visible else ""


func _process(dt: float) -> void:
	_t += dt
	if _t >= 1.0:
		_t = 0.0
		refresh()
	if _stamp_t >= 0.0:
		_stamp_t += dt
		_stamp.modulate.a = clampf(1.0 - (_stamp_t - 1.1) / 0.4, 0.0, 1.0)
		if _stamp_t > 1.5:
			_stamp.visible = false
			_stamp_t = -1.0


func _gui_input(ev: InputEvent) -> void:
	_close_input(ev)


func _unhandled_input(ev: InputEvent) -> void:
	_close_input(ev)


func _close_input(ev: InputEvent) -> void:
	if (ev is InputEventKey and ev.pressed and (ev as InputEventKey).keycode == KEY_ESCAPE) \
			or (ev is InputEventJoypadButton and ev.pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		close_requested.emit()
