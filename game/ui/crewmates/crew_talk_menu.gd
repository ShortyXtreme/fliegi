class_name CrewTalkMenu
extends CanvasLayer
## KI-Mitspieler (PO F11): Ansprechen-Menü einer Person – „Komm mit“, „Hilf hier“, „Vertritt mich“ (und „Vertretung
## beenden“, wenn diese Person mich vertritt). Kopfzeile: Name, Posten, was die Person gerade tut. Bedienung Maus,
## Tastatur (1–4, Esc) und Controller (Kreuz ↑↓, A, B). Auftrag über ServerRequests.crew_talk (Server prüft).
## KI-Sprache an: zusätzlich Texteingabe „Befehl in eigenen Worten“ → CrewVoice.parse_command bildet auf eine der
## angebotenen Optionen ab (Stichwörter, sonst Modell) und löst sie wie ein Tastendruck aus.

signal closed

static var current: CrewTalkMenu = null

var nation_id: int = Nations.BLUE
var persona_id := 0
var peer := 1
var options: Array = []      # [[kind, label]]
var _box: VBoxContainer
var _buttons: Array[Button] = []
var last_result := -1
var command_edit: LineEdit = null
var command_note: Label = null


func _enter_tree() -> void:
	if current != null and current != self and is_instance_valid(current):
		current.close()
	current = self
	layer = 30


func _exit_tree() -> void:
	if current == self:
		current = null
		CrewPlayerController.input_blocked = false


static func open_for(parent: Node, nation: int, pid: int, p_peer: int) -> CrewTalkMenu:
	var ro := CrewRoster.current
	var p := ro.get_person(nation, pid) if ro != null else null
	if p == null:
		return null
	var m := CrewTalkMenu.new()
	m.nation_id = nation
	m.persona_id = pid
	m.peer = p_peer
	m.options = options_for(ro, p, p_peer)
	parent.add_child(m)
	m._build(p)
	CrewPlayerController.input_blocked = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return m


static func options_for(ro: CrewRoster, p: Persona, p_peer: int) -> Array:
	var out: Array = [[&"follow", "Komm mit"], [&"help", "Hilf hier"]]
	var mine := false
	for r in (ro.human_deputy.get(p.nation_id, {}) as Dictionary):
		var d: Dictionary = ro.human_deputy[p.nation_id][r]
		if int(d.peer) == p_peer and int(d.persona) == p.id:
			mine = true
	out.append([&"deputy_off", "Vertretung beenden"] if mine else [&"deputy", "Vertritt mich (wenn ich fliege)"])
	return out


func _build(p: Persona) -> void:
	var panel := PanelContainer.new()
	panel.theme = PeriodTheme.make()
	panel.add_theme_stylebox_override("panel", PeriodTheme.sb(Color(0.93, 0.89, 0.78), Color(0.35, 0.24, 0.14), 2, 3))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(360, 0)
	panel.position = Vector2(-180, -110)
	add_child(panel)
	_box = VBoxContainer.new()
	panel.add_child(_box)
	var head := Label.new()
	head.add_theme_color_override("font_color", Color(0.15, 0.10, 0.05))
	head.text = "%s – %s" % [p.full_name(), Persona.POST_NAMES[p.post]]
	_box.add_child(head)
	var what := Label.new()
	what.add_theme_color_override("font_color", Color(0.30, 0.22, 0.12))
	what.text = CrewMind.describe(p.activity)
	_box.add_child(what)
	for i in options.size():
		var b := Button.new()
		b.text = "%d  %s" % [i + 1, options[i][1]]
		b.pressed.connect(choose.bind(i))
		_box.add_child(b)
		_buttons.append(b)
	if CrewVoice.enabled:
		command_edit = LineEdit.new()
		command_edit.placeholder_text = "Befehl in eigenen Worten … (Enter)"
		command_edit.text_submitted.connect(submit_text)
		_box.add_child(command_edit)
		command_note = Label.new()
		command_note.add_theme_color_override("font_color", Color(0.45, 0.18, 0.10))
		_box.add_child(command_note)
	var c := Button.new()
	c.text = "Esc  Zurück"
	c.pressed.connect(close)
	_box.add_child(c)
	_buttons.append(c)
	_buttons[0].grab_focus.call_deferred()


func choose(i: int) -> void:
	if i < 0 or i >= options.size():
		return
	last_result = ServerRequests.crew_talk(peer, nation_id, persona_id, options[i][0])
	close()


## KI-Sprache: freien Befehl abbilden und wie eine gewählte Option senden (Server prüft wie immer).
func submit_text(text: String) -> void:
	var voice := CrewVoice.current if CrewVoice.enabled else null
	if voice == null:
		_on_command(CrewVoiceCommands.match_keywords(text, options))
		return
	if command_note != null:
		command_note.text = "…"
	voice.parse_command(text, options, _on_command)


func _on_command(kind: StringName) -> void:
	if not is_inside_tree():
		return
	for i in options.size():
		if StringName(options[i][0]) == kind:
			choose(i)
			return
	if command_note != null:
		command_note.text = "Nicht verstanden – bitte eine Auswahl."


func close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).keycode
		if k == KEY_ESCAPE:
			close()
		elif k >= KEY_1 and k <= KEY_4:
			choose(k - KEY_1)
		get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed and (e as InputEventJoypadButton).button_index == JOY_BUTTON_B:
		close()
		get_viewport().set_input_as_handled()
