class_name AkteSpot
extends Button
## M4.8 (Teil B, Muster Betriebsakte): bedienbare Stelle auf einem Formblatt der Betriebsakte (OperationsFile) – ein
## unsichtbarer Knopf über dem gezeichneten Feld (Fähnchen, Säule, Karteikarte, Bauplatz …). Damit gelten Maus,
## Pfeiltasten und Controller wie bei den Vordrucken der Mappe (Fokuskette WorkplacePanel):
##  * item.cmd            – Klick / Enter / A führt den Befehl aus (über Workplace.request, Stempel).
##  * item.carry          – „in die Hand nehmen“: Klick/A hebt auf, Klick/A auf ein Ziel legt ab; mit der Maus auch
##                          ziehen und fallen lassen (Godot Drag & Drop). Ziele tragen item.on_drop {carry: cmd}.
##  * item.slider         – Regler {cmd, key, value, lo, hi, step}: ←/→ (Steuerkreuz) ±step, Mausrad, Klick auf die
##                          Höhe der Säule setzt den Wert dort (senkrecht, 0 unten).
##  * item.page           – Reiter eines anderen Blattes der Akte.
## Die Akte zeichnet alles selbst; der Knopf zeigt nur Fokus (Bleistiftrahmen) und Hover.

signal activated(spot: AkteSpot)
signal dropped(spot: AkteSpot, key: String)
signal adjusted(spot: AkteSpot, value: float)
## M4.13 v2: Kartenfläche (item.map_bg): Mausrad = "zoom" (±1), Ziehen mit links = "pan" (Vector2, Pixel).
signal map_event(spot: AkteSpot, kind: String, value: Variant)

var id := ""
var item := {}


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "pressed", "disabled"]:
		add_theme_stylebox_override(s, empty)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.18, 0.30, 0.55, 0.08)
	hover.set_corner_radius_all(3)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("hover_pressed", hover)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.18, 0.30, 0.55, 0.10)
	focus.border_color = Color(0.18, 0.30, 0.55, 0.95)
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(4)
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	add_theme_stylebox_override("focus", focus)
	pressed.connect(func(): activated.emit(self))
	for sig in [focus_entered, focus_exited, mouse_entered, mouse_exited]:     # Lupe/Hervorhebung zeichnet die Akte
		sig.connect(_poke)


func _poke() -> void:
	if get_parent() is CanvasItem:
		(get_parent() as CanvasItem).queue_redraw()


func set_item(p_id: String, p_item: Dictionary) -> void:
	id = p_id
	item = p_item
	tooltip_text = String(item.get("hint", item.get("label", "")))      # M4.13: Erklärsatz als Tooltip


func is_slider() -> bool:
	return item.has("slider")


## Wert des Reglers nach Schritt d (−1/+1) bzw. an der Höhe frac (0 unten … 1 oben).
func slider_value(d := 0, frac := -1.0) -> float:
	var s: Dictionary = item.get("slider", {})
	var lo := float(s.get("lo", 0.0))
	var hi := float(s.get("hi", 1.0))
	var st := maxf(float(s.get("step", 1.0)), 0.0001)
	var v := float(s.get("value", lo))
	if frac >= 0.0:
		v = lo + (hi - lo) * clampf(frac, 0.0, 1.0)
	else:
		v += st * d
	return clampf(snappedf(v, st), lo, hi)


## Befehl des Reglers für einen Wert.
func slider_cmd(value: float) -> Dictionary:
	var s: Dictionary = item.get("slider", {})
	var c: Dictionary = (s.get("cmd", {}) as Dictionary).duplicate(true)
	c[String(s.get("key", "amount"))] = value
	return c


func _gui_input(ev: InputEvent) -> void:
	if bool(item.get("map_bg", false)):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			var mb0 := ev as InputEventMouseButton
			if mb0.button_index == MOUSE_BUTTON_WHEEL_UP or mb0.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				map_event.emit(self, "zoom", 1 if mb0.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
				accept_event()
		elif ev is InputEventMouseMotion and ((ev as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			map_event.emit(self, "pan", (ev as InputEventMouseMotion).relative)
			accept_event()
		return
	if not is_slider():
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			adjusted.emit(self, slider_value(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1))
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and size.y > 1.0:
			grab_focus()
			var frac := mb.position.x / size.x if bool(item.get("horizontal", false)) else 1.0 - mb.position.y / size.y
			adjusted.emit(self, slider_value(0, frac))
			accept_event()


func _get_drag_data(_at: Vector2) -> Variant:
	if not item.has("carry"):
		return null
	var l := Label.new()
	l.text = "✋ " + String(item.get("label", ""))
	l.add_theme_color_override("font_color", Color(0.16, 0.12, 0.08))
	var bg := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.99, 0.97, 0.90, 0.95)
	sb.border_color = Color(0.18, 0.30, 0.55)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(4)
	bg.add_theme_stylebox_override("panel", sb)
	bg.add_child(l)
	set_drag_preview(bg)
	return {akte_carry = String(item.carry), label = String(item.get("label", ""))}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).has("akte_carry") \
		and (item.get("on_drop", {}) as Dictionary).has(String(data.akte_carry))


func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped.emit(self, String(data.akte_carry))
