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
## M4.13 „Büro übersichtlicher“ (PO 01.01.2027, docs/recherche_buero_ui.md): ein Schema an jedem Pult –
##   oben Kopfleiste (BueroHeader: Platz, wer führt, 3–5 Kennzahlen mit Trend), links Reiter (BueroTabs: Blätter der Akte),
##   Mitte die Akte, rechts oben Detail/Vergleich zum markierten Feld (BueroDetail), darunter die Mappe mit Vordrucken,
##   unten Tastenleiste mit Erklärzeile (BueroKeybar). Gleiche Bedienung überall; V / X heftet eine Forschungskarte zum
##   Vergleich an. Oberflächen-Zustand (offener Ordner, Vergleich, Kolonnen-Vorlage …) liegt nur hier (`ui`), nie im Server.

signal close_requested

const DESIGN_H := 800.0
const FOLDER_W := 430.0
const BOARD_W := 520.0
const TABS_W := 112.0
const RIGHT_MIN := 380.0
const HEAD_H := 62.0
const KEYBAR_H := 34.0

var workplace: Workplace
var peer := 1
## M4.13 Büro 3D: Panel liegt als Doppelseite im SubViewport der Mappe (DeskView) – links die Akte, rechts Lage,
## Detailkarte und Vordrucke; Reiter sind 3D-Registerlaschen, die Tastenleiste steht als eine Zeile am Bildschirm.
var desk3d := false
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
## M4.13: Rahmen des Pults und Zustand der Oberfläche.
var header: BueroHeader
var tabs: BueroTabs
var detail: BueroDetail
var keybar: BueroKeybar
var ui := {}
var _content := {}
var _last_focus: Control = null
var _kpis: Array = []
## M4.13 v2: rechter Stick verschiebt den Lageplan (stetig), Schultertasten LT/RT zoomen (Flanke).
var _pan_stick := Vector2.ZERO
var _trig_armed := [true, true]
const PAN_SPEED := 420.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var font := PeriodTheme.head_font()
	root_ui = Control.new()
	root_ui.name = "Pult"
	root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.theme = PeriodTheme.make(font)
	if desk3d:
		DeskStyle.apply(root_ui.theme)
	add_child(root_ui)
	header = BueroHeader.new()
	root_ui.add_child(header)
	tabs = BueroTabs.new()
	tabs.page_selected.connect(select_page)
	root_ui.add_child(tabs)
	akte = OperationsFile.new()
	akte.place = workplace.place_id if workplace != null else Workplaces.WORKSHOP
	akte.frame = true
	akte.flat = desk3d
	if desk3d:
		akte.font_type = DeskStyle.body_font()
	akte.position = Vector2(18, 44)
	root_ui.add_child(akte)
	akte.spot_activated.connect(_on_spot)
	akte.spot_dropped.connect(_on_spot_drop)
	akte.spot_adjusted.connect(_on_spot_adjust)
	akte.spot_map.connect(func(_sp, k, v): map_input(k, v))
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
	detail = BueroDetail.new()
	detail.flat = desk3d
	header.flat = desk3d
	root_ui.add_child(detail)
	keybar = BueroKeybar.new()
	root_ui.add_child(keybar)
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
	var L := layout_3d(w, h) if desk3d else layout(w, h)
	tabs.visible = not desk3d
	keybar.visible = not desk3d
	header.position = L.header.position
	header.size = L.header.size
	tabs.position = L.tabs.position
	tabs.size = L.tabs.size
	akte.position = L.akte.position
	akte.size = L.akte.size
	detail.position = L.detail.position
	detail.size = L.detail.size
	var folder := root_ui.get_node("Mappe") as Control
	folder.position = L.mappe.position
	folder.size = L.mappe.size
	if _folder_box != null:
		_folder_box.custom_minimum_size = Vector2(L.mappe.size.x - 44.0, 0)
	keybar.position = L.keybar.position
	keybar.size = L.keybar.size


## Aufteilung des Pults in Entwurfskoordinaten (w × h): Kopfleiste, Reiter, Akte, Detail, Mappe, Tastenleiste.
## Nichts überlappt (Test), alles liegt im Bild; die Akte ist höchstens PAGE_W breit, rechts bleibt ≥ RIGHT_MIN.
static func layout(w: float, h: float) -> Dictionary:
	var top := 8.0 + HEAD_H + 8.0
	var bottom := h - KEYBAR_H - 12.0
	var ax := 14.0 + TABS_W + 4.0
	var aw := clampf(w - ax - 12.0 - RIGHT_MIN - 14.0, 360.0, OperationsFile.PAGE_W)
	var rx := ax + aw + 12.0
	var rw := maxf(w - rx - 14.0, 200.0)
	var dh := clampf((bottom - top) * 0.62, 220.0, 470.0)
	return {header = Rect2(14.0, 8.0, w - 28.0, HEAD_H), tabs = Rect2(14.0, top, TABS_W, bottom - top),
		akte = Rect2(ax, top, aw, bottom - top), detail = Rect2(rx, top, rw, dh),
		mappe = Rect2(rx, top + dh + 10.0, rw, bottom - top - dh - 10.0), keybar = Rect2(14.0, h - KEYBAR_H - 6.0, w - 28.0, KEYBAR_H)}


## M4.13 Büro 3D: Doppelseite (w × h in Entwurfskoordinaten). Links die Akte über die ganze Seite; rechts oben die
## Lage (Kennzahlen als Ziffern), darunter die Detailkarte der markierten Stelle, unten die Vordrucke. Reiter und
## Tastenleiste liegen außerhalb (3D-Laschen, Bildschirmzeile), bleiben aber als Daten bestehen.
static func layout_3d(w: float, h: float) -> Dictionary:
	var half := w * 0.5
	var x0 := half + 24.0
	var rw := half - 46.0
	var dt := 126.0
	var dh := (h - dt - 24.0) * 0.62
	return {header = Rect2(x0, 20.0, rw, 94.0), tabs = Rect2(-400.0, 0.0, TABS_W, 10.0),
		akte = Rect2(22.0, 18.0, half - 42.0, h - 36.0), detail = Rect2(x0, dt, rw, dh),
		mappe = Rect2(x0, dt + dh + 12.0, rw, h - 24.0 - (dt + dh + 12.0)), keybar = Rect2(-400.0, h + 40.0, 10.0, KEYBAR_H)}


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
	_content = c
	var view := NationView.new(workplace.nation_id)
	var now := SimClock.now_s()
	if akte != null:
		var opts := workplace.akte_opts(peer)
		opts.ui = ui
		akte.set_sheet(OperationsFile.data(workplace.place_id, view, now, opts))
		var pages: Array = akte.sheet.get("pages", [])
		tabs.set_pages(pages if not pages.is_empty() else [String(c.title)], akte.page)
		# M4.13: Kennzahlen mit Trend (Verlauf hält der Arbeitsplatz, nur Anzeige)
		_kpis = BueroKpis.for_place(workplace.place_id, akte.sheet, view, opts)
		workplace.kpi_trend.sample(_kpis, now)
		for k in _kpis:
			k.trend = workplace.kpi_trend.of(String(k.key), float(k.get("num", 0.0)))
		header.set_data(String(c.title), short_status(), workplace.is_holder(peer), _kpis)
	_update_focus_info(true)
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
		x.text = "– " + String(l)
		_board_box.add_child(x)
	# M4.13: Titel, Status und „Was Sie hier tun“ stehen in Kopfleiste, Detailkarte und Tastenleiste – die Mappe
	# enthält nur noch die Vordrucke (Wichtigstes zuerst: Eingangskorb, dann Tagesarbeit).
	# M4.13 v2: Eingangskorb und Laufzettel stehen auf dem Blatt „Laufzettel“ der Akte
	if not (c.inbox as Array).is_empty():
		var jump := Button.new()
		jump.text = "Eingangskorb: %d Zettel – Blatt „Laufzettel“" % (c.inbox as Array).size()
		jump.theme_type_variation = &"SlipButton"
		jump.alignment = HORIZONTAL_ALIGNMENT_LEFT
		jump.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		jump.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		jump.set_meta("group", "Eingangskorb")
		jump.set_meta("hint", "Zettel anderer Rollen warten – Enter / A schlägt das Blatt auf")
		jump.pressed.connect(func(): select_page((akte.sheet.get("pages", []) as Array).size() - 1))
		_folder_box.add_child(jump)
	var group := ""
	for a in c.actions:
		if String(a.group) != group:
			group = String(a.group)
			_group(group)
		_button(String(a.label), a.cmd, &"NoteButton" if group == "Vorschlag" else (&"SlipButton" if group == "Rückgängig" else &""), group,
			String(a.get("hint", "")))
	var close := Button.new()
	close.text = "Schließen"
	close.theme_type_variation = &"StampButton"
	close.set_meta("hint", "Pult verlassen – Esc / B schließt auch (vorher wird zurückgelegt, was in der Hand ist).")
	close.pressed.connect(func(): close_requested.emit())
	_folder_box.add_child(close)
	_restore_focus(keep_i, keep_text)


## Kurzer Status für die Kopfleiste.
func short_status() -> String:
	if workplace.place_id == Workplaces.PILOTS:
		return "Einsatztafel – jeder Flugzeugführer kann hier Aufträge annehmen"
	var rs := RoleService.current
	var o := rs.occupant(workplace.nation_id, workplace.role()) if rs != null else 0
	if o == peer and peer > 0:
		return "Ihr Arbeitsplatz – Sie führen die Rolle"
	if o == 0:
		return "Die KI führt %s – Namensschild holen, um selbst zu arbeiten" % PegBoard.role_title(workplace.role())
	return "%s führt %s" % [ServerRequests.name_of(o), PegBoard.role_title(workplace.role())]


## Blatt der Akte aufschlagen (Reiter links, Bild↑/↓, LB/RB).
func select_page(i: int) -> void:
	if akte == null:
		return
	var n := (akte.sheet.get("pages", []) as Array).size()
	if n <= 0:
		return
	akte.page = clampi(i, 0, n - 1)
	akte.carry = {}
	akte.queue_redraw()
	tabs.set_pages(akte.sheet.get("pages", []), akte.page)
	_update_focus_info(true)


## Lageplan auf dem aufgeschlagenen Blatt? (Flugleitung, Blatt „Lageplan“)
func has_map() -> bool:
	return akte != null and not akte.map_sec.is_empty()


## Lageplan zoomen (kind "zoom", value ±1) bzw. verschieben ("pan", Vector2 in Pixeln). Nur Oberfläche: ui.zoom/pan;
## das Blatt wird sofort neu gezeichnet, ohne die Daten neu aufzubauen.
func map_input(kind: String, value: Variant) -> void:
	if not has_map():
		return
	var z := float(ui.get("zoom", 1.0))
	var pan := Vector2(float(ui.get("pan_x", 0.0)), float(ui.get("pan_y", 0.0)))
	if kind == "zoom":
		var i := AkteFieldMap.ZOOMS.find(z)
		i = clampi((i if i >= 0 else 0) + int(value), 0, AkteFieldMap.ZOOMS.size() - 1)
		var nz: float = AkteFieldMap.ZOOMS[i]
		pan = pan * (nz / z) if i > 0 else Vector2.ZERO
		z = nz
	elif kind == "pan":
		pan += value as Vector2
	var lim := akte.map_rect.size * 0.5 * (z - 1.0) + akte.map_rect.size * 0.15
	pan = pan.clamp(-lim, lim)
	ui.zoom = z
	ui.pan_x = pan.x
	ui.pan_y = pan.y
	for sec in akte.sheet.get("sections", []):
		if sec.get("kind", &"") == &"plan":
			sec.zoom = z
			sec.pan = pan
	akte.queue_redraw()


## Forschungskarte zum Vergleich anheften (gleiche Id nochmal: lösen). Nur Oberfläche.
func compare_with(id: String) -> void:
	ui.compare = "" if String(ui.get("compare", "")) == id else id
	refresh(true)


## Detailkarte und Erklärzeile zum markierten Feld nachführen.
func _update_focus_info(force := false) -> void:
	if detail == null or not is_inside_tree():
		return
	var fo := get_viewport().gui_get_focus_owner()
	if not force and fo == _last_focus:
		return
	_last_focus = fo
	var d := {}
	var hint := ""
	var can_compare := false
	if fo is AkteSpot and akte.is_ancestor_of(fo):
		var it: Dictionary = (fo as AkteSpot).item
		d = it.get("detail", {})
		if d.is_empty():
			d = {kind = &"lines", title = String(it.get("label", "")), lines = it.get("lines", [])}
		hint = String(it.get("hint", ""))
		if hint == "":
			hint = _action_hint(it)
		can_compare = it.has("compare_id")
	elif fo is Button and _folder_box.is_ancestor_of(fo):
		var b := fo as Button
		var g := String(b.get_meta("group", ""))
		var extra := String(b.get_meta("hint", ""))
		d = {kind = &"lines", title = b.text if b.text.length() < 48 else g, sub = g if b.text.length() < 48 else "",
			lines = ([b.text] if b.text.length() >= 48 else []) + ([extra] if extra != "" else []) + ["Enter / A: Vordruck abschicken – das Ergebnis kommt als Stempel."]}
		hint = extra if extra != "" else "Enter / A: „%s“ abschicken" % b.text
	else:
		var lines: Array = (_content.get("lines", []) as Array).slice(0, 10)
		d = {kind = &"lines", title = "Lagemeldung", sub = String(_content.get("hint", "")), lines = lines}
		hint = "Was Sie hier tun: %s" % String(_content.get("hint", ""))
	detail.set_detail(d)
	keybar.set_hint(hint, can_compare, has_map())


static func _action_hint(it: Dictionary) -> String:
	var l := String(it.get("label", ""))
	if it.has("slider"):
		return "%s – ←/→ bzw. Mausrad ändern, Klick in die Säule setzt den Wert" % l
	if it.has("carry"):
		return "%s – Enter / A nimmt in die Hand, dann das gelb markierte Ziel wählen" % l
	if it.has("on_drop"):
		return "%s – hier ablegen, was in der Hand ist" % l
	if it.has("cmd"):
		return "%s – Enter / A führt aus" % l
	if it.has("ui"):
		return "%s – Enter / A öffnet" % l
	return l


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
		select_page(int(it.page))
		return
	if it.has("compare_toggle"):               # M4.13: Büroklammer an der Forschungskarte (Maus)
		compare_with(String(it.compare_toggle))
		return
	if it.has("ui") and not it.has("cmd"):      # M4.13: nur Oberfläche (Ordner öffnen, Vorlage/Ziel wählen …)
		ui.merge(it.ui, true)
		refresh(true)
		if it.has("goto_page"):
			select_page(int(it.goto_page))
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
	if sp.item.has("ui_key"):                  # M4.13: Regler nur für die Oberfläche (Ladung der neuen Kolonne)
		ui[String(sp.item.ui_key)] = value
		refresh(true)
		return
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
	h.text = text if desk3d else text.to_upper()
	_folder_box.add_child(h)


func _button(text: String, cmd: Dictionary, variation: StringName, group := "", hint := "") -> void:
	var b := Button.new()
	b.text = text
	b.set_meta("group", group)
	b.set_meta("hint", hint)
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
	_update_focus_info()
	if _pan_stick != Vector2.ZERO and has_map():
		map_input("pan", -_pan_stick * PAN_SPEED * dt)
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
	var cmp := false
	if has_map():
		var used := false
		if ev is InputEventKey and (ev as InputEventKey).pressed:
			var ke := ev as InputEventKey
			match ke.keycode:
				KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
					map_input("zoom", 1)
					used = true
				KEY_MINUS, KEY_KP_SUBTRACT:
					map_input("zoom", -1)
					used = true
				KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
					if ke.shift_pressed:
						var dv := {KEY_LEFT: Vector2(40, 0), KEY_RIGHT: Vector2(-40, 0), KEY_UP: Vector2(0, 40), KEY_DOWN: Vector2(0, -40)}
						map_input("pan", dv[ke.keycode])
						used = true
		elif ev is InputEventJoypadMotion:
			var jm := ev as InputEventJoypadMotion
			if jm.axis == JOY_AXIS_RIGHT_X or jm.axis == JOY_AXIS_RIGHT_Y:
				var v := jm.axis_value if absf(jm.axis_value) > 0.2 else 0.0
				if jm.axis == JOY_AXIS_RIGHT_X:
					_pan_stick.x = v
				else:
					_pan_stick.y = v
				used = true
			elif jm.axis == JOY_AXIS_TRIGGER_LEFT or jm.axis == JOY_AXIS_TRIGGER_RIGHT:
				var ti := 0 if jm.axis == JOY_AXIS_TRIGGER_LEFT else 1
				if _trig_armed[ti] and jm.axis_value > 0.6:
					_trig_armed[ti] = false
					map_input("zoom", -1 if ti == 0 else 1)
				elif jm.axis_value < 0.3:
					_trig_armed[ti] = true
				used = true
		if used:
			get_viewport().set_input_as_handled()
			return
	if ev is InputEventKey and (ev as InputEventKey).pressed:
		match (ev as InputEventKey).keycode:
			KEY_V: cmp = not (ev as InputEventKey).echo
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
			JOY_BUTTON_X: cmp = true
			JOY_BUTTON_DPAD_LEFT: lr = -1
			JOY_BUTTON_DPAD_RIGHT: lr = 1
			JOY_BUTTON_LEFT_SHOULDER: pg = -1
			JOY_BUTTON_RIGHT_SHOULDER: pg = 1
	if pg != 0 and akte != null and akte.turn_page(pg):
		tabs.set_pages(akte.sheet.get("pages", []), akte.page)
		_update_focus_info(true)
		get_viewport().set_input_as_handled()
		return
	if cmp:
		var fo2 := get_viewport().gui_get_focus_owner()
		if fo2 is AkteSpot and (fo2 as AkteSpot).item.has("compare_id"):
			compare_with(String((fo2 as AkteSpot).item.compare_id))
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
