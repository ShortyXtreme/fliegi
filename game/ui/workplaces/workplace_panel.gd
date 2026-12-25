class_name WorkplacePanel
extends Control
## Gefechtsstand: Oberfläche eines offenen Arbeitsplatzes im Zeitstil (PeriodTheme, wie die Aktenmappe am Lagetisch):
## links die Kreidetafel mit den Daten des Ortes (nur seine Kategorien), rechts die Aktenmappe mit Rollenkarte,
## Eingangskorb (Laufzettel), Vordrucken der Tagesarbeit und „Laufzettel schreiben“. Befehl = Stempel. Esc / B schließt.
## M4.7 (Feedback M4.6 L3): Links liegt statt der Kreidetafel die Betriebsakte (OperationsFile) – Formblätter mit
## Diagrammen und Zahlen; Muster Werkstattbüro, die übrigen Plätze zeigen ihre Meldungen als getipptes Formblatt.
## M4.8 (Teil B): Die Akte ist bedienbar (AkteSpot) – ihre Stellen stehen vorn in der Fokuskette (↑↓/Tab/Kreuz/Stick),
## Enter/A führt aus bzw. nimmt in die Hand und legt ab, ←/→ (Kreuz) stellt Regler, Bild↑/Bild↓ bzw. LB/RB blättert;
## Esc/B legt zuerst zurück, was in der Hand ist. Maus: Klick, Ziehen und Ablegen, Mausrad auf Reglern.

signal close_requested

const DESIGN_H := 800.0
const FOLDER_W := 430.0
const BOARD_W := 520.0

var workplace: Workplace
var peer := 1
var ui_scale := 1.0
var root_ui: Control
var _board_box: VBoxContainer
## M4.7 (L3): Betriebsakte links (ersetzt die Kreidetafel).
var akte: OperationsFile
var _folder_box: VBoxContainer
var _stamp: Label
var _stamp_t := -1.0
var _sig := ""
var _t := 0.0
## M4.7 (Feedback M4.6 L7): Fokuskette wie am Lagetisch – Pfeiltasten ↑↓, Steuerkreuz ↑↓ und linker
## Stick wählen den Vordruck, Enter/Leertaste/A führt aus, Esc/B schließt. Der Fokus bleibt beim
## Neuaufbau (refresh) auf demselben Vordruck (gleiche Beschriftung, sonst gleiche Stelle).
var _scroll: ScrollContainer
var _stick_armed := true
const STICK_ON := 0.6
const STICK_OFF := 0.3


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
	akte = OperationsFile.new()
	akte.place = workplace.place_id if workplace != null else Workplaces.WORKSHOP
	akte.position = Vector2(18, 44)
	root_ui.add_child(akte)
	akte.spot_activated.connect(_on_spot)
	akte.spot_dropped.connect(_on_spot_drop)
	akte.spot_adjusted.connect(_on_spot_adjust)
	_board_box = VBoxContainer.new()          # Zeilen der Tafel (unsichtbar; Text für Tests/Bericht)
	_board_box.visible = false
	root_ui.add_child(_board_box)
	var folder := PanelContainer.new()
	folder.name = "Mappe"
	folder.theme_type_variation = &"Folder"
	root_ui.add_child(folder)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	folder.add_child(sc)
	_scroll = sc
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
	if akte != null:
		akte.size = Vector2(minf(OperationsFile.PAGE_W, folder.position.x - 40.0), h - 44.0 - 14.0)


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
	if akte != null:
		akte.set_sheet(OperationsFile.data(workplace.place_id, NationView.new(workplace.nation_id), SimClock.now_s(),
			workplace.akte_opts(peer)))
	var sig := _shown_signature(c)
	if not force and sig == _sig:
		return
	_sig = sig
	# Fokus merken (Beschriftung und Stelle), nach dem Neuaufbau wiederherstellen
	var old := buttons()
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var keep_i := old.find(fo)
	var keep_text: String = (fo as Button).text if keep_i >= 0 else ""
	for n in _board_box.get_children():
		n.queue_free()
	for n in _folder_box.get_children():
		_folder_box.remove_child(n)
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
	_restore_focus(keep_i, keep_text)


## Ersten Vordruck markieren (beim Öffnen); ohne Knöpfe das Pult selbst (Esc/B). M4.8: Die Stellen der Akte entstehen
## erst mit dem ersten Bild – dann rückt die Markierung einmal auf die erste Stelle des Blattes.
func focus_first() -> void:
	if akte != null and not akte.spots_changed.is_connected(_first_spots):
		akte.spots_changed.connect(_first_spots, CONNECT_ONE_SHOT)
	var list := buttons()
	if list.is_empty():
		grab_focus()
	else:
		_focus(list[0])


## Bedienbare Knöpfe von oben nach unten (Fokuskette, Tests): erst die Stellen der Akte (M4.8), dann die Mappe.
func buttons() -> Array[Button]:
	var out: Array[Button] = []
	if akte != null:
		out.append_array(akte.spot_buttons())
	if _folder_box == null:
		return out
	for n in _folder_box.get_children():
		if n is Button and not n.is_queued_for_deletion() and (n as Button).visible and not (n as Button).disabled:
			out.append(n)
	return out


func _restore_focus(keep_i: int, keep_text: String) -> void:
	var list := buttons()
	if list.is_empty() or not is_inside_tree():
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo != null and fo != self and list.has(fo):
		return
	if keep_i < 0 and fo != null and fo != self and fo.is_inside_tree() and not is_ancestor_of(fo):
		return                                      # Fokus liegt woanders (fremde Oberfläche)
	var pick := 0
	if keep_i >= 0:
		pick = clampi(keep_i, 0, list.size() - 1)
		for i in list.size():
			if list[i].text == keep_text:
				pick = i
				break
	_focus(list[pick])


func _focus(b: Control) -> void:
	b.grab_focus()
	if _scroll != null and _scroll.is_ancestor_of(b):
		_scroll.ensure_control_visible(b)


## ↑↓: nächsten/vorherigen Vordruck markieren (rundum).
func focus_step(d: int) -> void:
	var list := buttons()
	if list.is_empty():
		return
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var i := list.find(fo)
	i = (0 if d > 0 else list.size() - 1) if i < 0 else posmod(i + d, list.size())
	_focus(list[i])


## Enter/A: markierten Vordruck ausführen.
func press_focused() -> bool:
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if fo is BaseButton and is_ancestor_of(fo):
		(fo as BaseButton).pressed.emit()
		return true
	return false


## Name des markierten Vordrucks ("" = keiner), für Tests und Tastenleiste.
func focused_label() -> String:
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	return (fo as Button).text if fo is Button and is_ancestor_of(fo) else ""


func _first_spots() -> void:
	var sp: Array = akte.spot_buttons() if akte != null else []
	var fo := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var folder := buttons().filter(func(b): return not sp.has(b))
	if not sp.is_empty() and (fo == null or fo == self or (not folder.is_empty() and fo == folder[0])):
		_focus(sp[0])


# --- M4.8: Stellen der Akte ----------------------------------------------------------------------------------

## Stelle aktiviert (Klick, Enter, A): Blatt wechseln, ablegen, in die Hand nehmen oder Befehl ausführen.
func _on_spot(sp: AkteSpot) -> void:
	var it := sp.item
	if it.has("page"):
		akte.page = int(it.page)
		akte.carry = {}
		akte.queue_redraw()
		return
	var od: Dictionary = it.get("on_drop", {})
	if not akte.carry.is_empty() and od.has(String(akte.carry.key)):
		var cmd: Dictionary = od[String(akte.carry.key)]
		akte.carry = {}
		press(sp, cmd)
		akte.queue_redraw()
		return
	if it.has("carry"):
		if not akte.carry.is_empty() and String(akte.carry.key) == String(it.carry):
			akte.carry = {}
		else:
			akte.carry = {key = String(it.carry), label = String(it.get("label", ""))}
		akte.queue_redraw()
		return
	if it.has("cmd"):
		press(sp, it.cmd)
	elif sp.is_slider():
		_on_spot_adjust(sp, sp.slider_value(1))


func _on_spot_drop(sp: AkteSpot, key: String) -> void:
	var od: Dictionary = sp.item.get("on_drop", {})
	akte.carry = {}
	if od.has(key):
		press(sp, od[key])
	akte.queue_redraw()


func _on_spot_adjust(sp: AkteSpot, value: float) -> void:
	press(sp, sp.slider_cmd(value))


## Für Tests und Werkzeuge: Stelle der Akte per Id aktivieren (wie Klick/Enter). false = gibt es nicht.
func activate_spot(id: String) -> bool:
	var sp := akte.spot_by_id(id) if akte != null else null
	if sp == null:
		return false
	_on_spot(sp)
	return true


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
	var r := ServerRequests.workplace_request(workplace, peer, cmd)      # M4.8: offline direkt, Client per RPC
	var at := b.get_global_rect().get_center() if b != null and b.is_inside_tree() else size * 0.5
	_stamp.text = "ERLEDIGT" if r == RoleService.Result.OK else ("GESENDET" if r == ServerRequests.PENDING \
		else "ABGELEHNT – %s" % RoleService.result_text(r))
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


## Vor der GUI: eigene Fokuskette (rundum, mit Rollen), damit Pfeiltasten und Steuerkreuz immer
## gehen – auch wenn noch kein Knopf den Fokus hat (vorher lag er auf dem Vollbild-Control).
func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or workplace == null:
		return
	var d := 0
	var press := false
	var lr := 0
	var pg := 0
	if ev is InputEventKey and (ev as InputEventKey).pressed:
		match (ev as InputEventKey).keycode:
			KEY_UP: d = -1
			KEY_DOWN: d = 1
			KEY_TAB: d = -1 if (ev as InputEventKey).shift_pressed else 1
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: press = not (ev as InputEventKey).echo
			KEY_LEFT: lr = -1
			KEY_RIGHT: lr = 1
			KEY_PAGEUP: pg = -1
			KEY_PAGEDOWN: pg = 1
	elif ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed:
		match (ev as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_UP: d = -1
			JOY_BUTTON_DPAD_DOWN: d = 1
			JOY_BUTTON_A: press = true
			JOY_BUTTON_DPAD_LEFT: lr = -1
			JOY_BUTTON_DPAD_RIGHT: lr = 1
			JOY_BUTTON_LEFT_SHOULDER: pg = -1
			JOY_BUTTON_RIGHT_SHOULDER: pg = 1
	if pg != 0 and akte != null and akte.turn_page(pg):
		get_viewport().set_input_as_handled()
		return
	if lr != 0:
		var fo := get_viewport().gui_get_focus_owner()
		if fo is AkteSpot and (fo as AkteSpot).is_slider() and akte.is_ancestor_of(fo):
			_on_spot_adjust(fo, (fo as AkteSpot).slider_value(lr))
			get_viewport().set_input_as_handled()
			return
		d = lr                     # sonst wie ↑↓ (Stellen auf dem Blatt nebeneinander)
	elif ev is InputEventJoypadMotion and (ev as InputEventJoypadMotion).axis == JOY_AXIS_LEFT_Y:
		var v := (ev as InputEventJoypadMotion).axis_value
		if _stick_armed and absf(v) >= STICK_ON:
			d = 1 if v > 0.0 else -1
			_stick_armed = false
		elif absf(v) <= STICK_OFF:
			_stick_armed = true
		if d == 0:
			get_viewport().set_input_as_handled()
			return
	if d != 0:
		focus_step(d)
		get_viewport().set_input_as_handled()
	elif press:
		if press_focused():
			get_viewport().set_input_as_handled()


func _gui_input(ev: InputEvent) -> void:
	_close_input(ev)


func _unhandled_input(ev: InputEvent) -> void:
	_close_input(ev)


func _close_input(ev: InputEvent) -> void:
	if (ev is InputEventKey and ev.pressed and (ev as InputEventKey).keycode == KEY_ESCAPE) \
			or (ev is InputEventJoypadButton and ev.pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		if akte != null and not akte.carry.is_empty():
			akte.carry = {}               # M4.8: erst zurücklegen, was in der Hand ist
			akte.queue_redraw()
			return
		close_requested.emit()
