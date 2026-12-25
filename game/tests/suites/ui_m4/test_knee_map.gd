extends TestSuite
## M4.3 (K4, PO-Entscheidung): Kniekarte im Flug – eigener Platz, Gelände, bekannte Ziele aus dem Wissen
## der eigenen Nation, Schwerpunkte, OHNE eigene Position (nur Arcade + Lobby-Option zeigt sie zusätzlich).
## Taste O bzw. Pad B halten + Y (Y allein bleibt Kamera).

const SUITE := "fast"
const B := Nations.BLUE

var clock: SimClock
var eco: Economy
var svc: IntelService
var td: TerrainData


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup() -> KneeMap:
	clock = _node(SimClock.new(), "SimClock")
	_node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	var rs: RoleService = _node(RoleService.new(), "Roles")
	_node(RequestBus.new(), "Requests")
	_node(RadioReports.new(), "Radio")
	svc = _node(IntelService.new(), "Intel")
	eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	RoleDesk.create(world, clock, rs)
	td = load(TerrainWorld.DATA_PATH)
	var k := KneeMap.new()
	k.terrain = td
	k.view = NationView.new(B)
	k.nation_id = B
	world.add_child(k)
	MatchRules.knee_map_position = false
	return k


func _kinds(k: KneeMap, kind: StringName) -> Array:
	return k.entries().filter(func(e): return e.kind == kind)


func test_shows_own_airfield_and_only_known_enemy_targets() -> Array:
	var k := _setup()
	var af_name := ""
	for e in _kinds(k, &"airfield"):
		af_name = e.name
	var before := _kinds(k, &"enemy").size()
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	var after := _kinds(k, &"enemy")
	var named := after.size() > 0 and String(after[0].name).contains("Rot")
	var own := _kinds(k, &"own").size()
	var ok: bool = af_name == "Platz Blau" and before == 0 and after.size() >= 1 and named and own >= 3
	return [ok, "Platz „%s“, Feind vorher %d / nach Erkundung %d (%s), eigene Anlagen %d" % [af_name, before, after.size(),
		after[0].name if not after.is_empty() else "-", own]]


func test_terrain_layers_available() -> Array:
	var k := _setup()
	var roads: int = (td.roads.get("edges", []) as Array).size()
	var rivers: int = td.waters.size()
	k._build_roads()
	# Grafik-Reste: gezeichnet werden geglättete Züge statt Einzelkanten – jede Kante muss auf einem liegen
	var sm := RoadShape.smooth_nodes(td.road_data())
	var missing := 0
	for e in td.roads.edges:
		var m := (sm[int(e.a)] + sm[int(e.b)]) * 0.5
		var p := Vector2(m.x, m.z)
		var found := false
		for l in k._roads:
			if not (l.box as Rect2).grow(60.0).has_point(p):
				continue
			var pts: PackedVector2Array = l.pts
			for n in range(1, pts.size()):
				if Geometry2D.get_closest_point_to_segment(p, pts[n - 1], pts[n]).distance_to(p) < 40.0:
					found = true
					break
			if found:
				break
		if not found:
			missing += 1
	var ok: bool = roads > 0 and rivers > 0 and missing == 0 and k._waters.size() == rivers
	return [ok, "Straßenkanten %d (ohne Linie %d, Züge %d), Wasserläufe %d" % [roads, missing, k._roads.size(), k._waters.size()]]


func test_no_own_position_by_default() -> Array:
	var k := _setup()
	var a := _spawn(false)
	k.aircraft = a
	var def := k.shows_own_position()
	MatchRules.knee_map_position = true
	var arcade := k.shows_own_position()
	a.assist_mode = FlightAssist.Mode.REALISTIC
	var realistic := k.shows_own_position()
	k.aircraft = null
	var none := k.shows_own_position()
	MatchRules.knee_map_position = false
	var ok: bool = not def and arcade and not realistic and not none
	return [ok, "Standard %s, Arcade+Option %s, Realistisch+Option %s, ohne Flugzeug %s" % [def, arcade, realistic, none]]


func test_view_rect_covers_airfield_and_known_targets() -> Array:
	var k := _setup()
	var af: Dictionary = KneeMap.airfield_of(td, B)
	var ref := eco.nation(Nations.RED).first_of(&"refinery")
	svc.observe(B, ref.position + Vector3(0, 800, 0), 800.0)
	var r := k.view_rect()
	var world_half := td.size_m * 0.5
	var covers: bool = r.has_point(Vector2(af.center.x, af.center.z)) and r.has_point(Vector2(ref.position.x, ref.position.z))
	var inside: bool = r.position.x >= -world_half - 1.0 and r.end.x <= world_half + 1.0 and r.position.y >= -world_half - 1.0 \
		and r.end.y <= world_half + 1.0
	var ok: bool = covers and inside and r.size.x >= KneeMap.MIN_EXTENT_M - 1.0
	return [ok, "Ausschnitt %s deckt Platz und Raffinerie %s, im Gelände %s" % [r, covers, inside]]


func test_toggle_input_key_and_pad_combo() -> Array:
	InputBindings.setup()
	var gh := GroundHud.new()
	world.add_child(gh)
	gh.set_context(InputBindings.Context.FLIGHT)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_O
	key.keycode = KEY_O
	key.pressed = true
	var open1 := gh.knee_input(key) and gh.knee_open
	var close1 := gh.knee_input(key) and not gh.knee_open
	# Pad: Y allein ändert nichts (Kamera), B gehalten + Y öffnet
	var y := InputEventJoypadButton.new()
	y.button_index = JOY_BUTTON_Y
	y.pressed = true
	y.device = 0
	var y_alone := not gh.knee_input(y) and not gh.knee_open
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	b.pressed = true
	b.device = 0
	Input.parse_input_event(b)
	Input.flush_buffered_events()
	var combo := gh.knee_input(y) and gh.knee_open
	b = b.duplicate()
	b.pressed = false
	Input.parse_input_event(b)
	Input.flush_buffered_events()
	gh.set_context(InputBindings.Context.CREW)
	var ground := not gh.knee_input(key)
	var ok: bool = open1 and close1 and y_alone and combo and ground
	return [ok, "O öffnet %s/schließt %s, Y allein nichts %s, B+Y öffnet %s, zu Fuß keine Kniekarte %s" % [open1, close1, y_alone, combo, ground]]


## M4.7 (Feedback M4.6 L19 „Kniekarte wie in echt, Klarsichthülle mit Lederband“): Kartenbrett mit Hülle über der
## Karte (eigene Zeichenebene über dem Land), zwei Lederbänder, die seitlich über das Brett hinausragen, Messingschnalle
## am unteren Band, leichte Schräglage; Fettstift-Kreis geschlossen und unrund.
func test_knee_map_board_strap_sleeve_m4_7() -> Array:
	var k := KneeMap.new()
	world.add_child(k)
	var sleeve_on_top := k.sleeve != null and k.sleeve.get_index() > k.get_node("Land").get_index()
	var straps := KneeMap.strap_rects()
	var wide := straps.size() == 2 and straps[0].position.x < 0.0 and straps[0].end.x > KneeMap.W \
		and straps[0].position.y < 0.0 and straps[1].end.y > KneeMap.H
	var buckle := straps[1].encloses(KneeMap.buckle_rect().grow(-4.0)) or straps[1].intersects(KneeMap.buckle_rect())
	var tilt := absf(rad_to_deg(k.rotation)) > 0.5 and absf(rad_to_deg(k.rotation)) < 4.0
	var gc := KneeMap.grease_circle(Vector2(50, 50), 14.0, 0)
	var closed := gc[0].distance_to(gc[gc.size() - 1]) < 8.0 or gc.size() > 30
	var radii := Array(gc).map(func(p): return p.distance_to(Vector2(50, 50)))
	var unround: bool = radii.max() - radii.min() > 1.0
	k.queue_free()
	var ok := sleeve_on_top and wide and buckle and tilt and closed and unround
	return [ok, "Hülle über Karte %s, Bänder %s, Schnalle %s, Schräge %.1f°, Fettstift %s/%s" % [
		sleeve_on_top, wide, buckle, rad_to_deg(k.rotation) if is_instance_valid(k) else 0.0, closed, unround]]
