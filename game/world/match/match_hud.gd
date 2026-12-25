class_name MatchHud
extends Control
## M4 (Integration): Partie-Teile im HUD (Kind von Hud, alle Kontexte):
##  - Partieuhr oben in der Mitte („Schutzphase · noch 7 min“), ohne Lagerzahlen.
##  - RequestPrompt (Anfragen anderer Rollen, Kurzbefehle request_accept/decline/ai = Y/N/U).
##  - FocusMarker (Schwerpunkt-Ringe und Auftragsziel) nur im Flug.
##  - Karte ansehen am Boden (map_view, M / Pad X): Strategiekarte mit Zugang VIEW (ohne Planen).
##  - MatchEndScreen bei Partieende.

var setup: MatchSetup
var clock_label: Label
var prompt: RequestPrompt
var focus: FocusMarker
var end_screen: MatchEndScreen
var view_map: StrategyMap = null
var _view_layer: CanvasLayer = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_label = Label.new()
	clock_label.name = "MatchClock"
	clock_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	clock_label.position.y = 6
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.add_theme_font_size_override("font_size", 14)
	clock_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.72))
	add_child(clock_label)
	prompt = RequestPrompt.new()
	prompt.name = "RequestPrompt"
	prompt.nation_id = MatchSetup.BLUE
	prompt.peer = setup.peer if setup != null else 1
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	prompt.position = Vector2(-280, 32)
	prompt.size = Vector2(560, 30)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(prompt)
	focus = FocusMarker.new()
	focus.name = "FocusMarker"
	focus.nation_id = MatchSetup.BLUE
	focus.set_anchors_preset(Control.PRESET_FULL_RECT)
	focus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(focus)
	end_screen = MatchEndScreen.new()
	end_screen.name = "MatchEndScreen"
	end_screen.nation_id = MatchSetup.BLUE
	add_child(end_screen)
	end_screen.attach()


func _context() -> int:
	var g := setup.game if setup != null else null
	var s = g.get("session") if g != null else null
	return int(s.context) if s != null else InputBindings.Context.FLIGHT


func _process(_dt: float) -> void:
	clock_label.text = MatchEndScreen.time_text(SimClock.now_s())
	var ctx := _context()
	var flight := ctx == InputBindings.Context.FLIGHT
	_place_clock(flight)
	_link_radio(flight)
	focus.visible = flight
	if flight and setup != null and setup.game != null:
		var pl: Aircraft = setup.game.get("player_aircraft")
		var cam = setup.game.get("cam")
		focus.aircraft_id = pl.entity_id if pl != null else 0
		focus.camera = cam.camera if cam != null else null
	if view_map != null and ctx != InputBindings.Context.CREW and ctx != InputBindings.Context.DRIVE:
		close_view_map()


## M4.9: offene Anfragen stehen auch im Funkmenü (Controller).
func _link_radio(flight: bool) -> void:
	prompt.radio_action = &"radio_flight" if flight else &"crew_wheel"
	var h = setup.game.get("hud") if setup != null and setup.game != null else null
	var gh: GroundHud = h.get("ground_hud") if h != null else null
	if gh != null and gh.radio != null:
		gh.radio.request_prompt = prompt


## M4.7 (Nebenbefund Feedback M4.6): die Uhr stand oben links am Rand (Anker ohne Größe). Jetzt oben Mitte;
## im Flug rechts neben dem Kompassband (das die Mitte belegt), am Boden mittig über dem Bild.
func _place_clock(flight: bool) -> void:
	var vs := get_viewport_rect().size
	var s := HudStyle.ui_scale(vs)
	clock_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	clock_label.scale = Vector2(s, s)
	var w := clock_label.get_combined_minimum_size().x
	clock_label.size = Vector2(w, 20.0)
	if flight:
		clock_label.position = Vector2(vs.x * 0.5 + (CompassBand.W * 0.5 + 14.0) * s, (14.0 + 13.0) * s)
	else:
		clock_label.position = Vector2(vs.x * 0.5 - w * 0.5 * s, 6.0 * s)


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_echo():
		return
	var choice := &""
	if ev.is_action_pressed(&"request_accept"):
		choice = &"accept"
	elif ev.is_action_pressed(&"request_decline"):
		choice = &"decline"
	elif ev.is_action_pressed(&"request_ai"):
		choice = &"ai"
	if choice != &"":
		# auch wenn die Annahme nicht geht (keine Maschine frei), ist die Taste verbraucht
		if prompt.current_request() != null:
			prompt.answer(choice)
			get_viewport().set_input_as_handled()
	elif ev.is_action_pressed(&"map_view"):
		var ctx := _context()
		if view_map != null:
			close_view_map()
			get_viewport().set_input_as_handled()
		elif ctx == InputBindings.Context.CREW or ctx == InputBindings.Context.DRIVE:
			open_view_map()
			get_viewport().set_input_as_handled()


## Karte ansehen (MapAccess.VIEW): Bekanntes sehen, nichts planen; die Figur steht still.
func open_view_map() -> void:
	if view_map != null:
		return
	_view_layer = CanvasLayer.new()
	_view_layer.name = "ViewMap"
	_view_layer.layer = 19
	add_child(_view_layer)
	view_map = StrategyMap.new()
	view_map.name = "StrategyMapView"
	view_map.setup(NationView.new(MatchSetup.BLUE), MapAccess.access_for(_context(), false), setup.peer if setup != null else 1)
	view_map.close_requested.connect(close_view_map)
	_view_layer.add_child(view_map)
	CrewPlayerController.input_blocked = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_view_map() -> void:
	if _view_layer != null:
		_view_layer.queue_free()
	_view_layer = null
	view_map = null
	CrewPlayerController.input_blocked = false
	if DisplayServer.get_name() != "headless" and _context() != InputBindings.Context.FLIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
