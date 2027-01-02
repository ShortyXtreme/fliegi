extends SceneTree
## Büro 3D, Phase 1 (docs/buero_3d_konzept.md): Probebilder dreier Stilrichtungen für Werkstatt-Forschung und
## Flugleitung-Baukarte, je Übersicht (Kamera am Tisch) und Nahansicht (aufgeschlagen).
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/screenshot_buero3d.gd -- <out_dir> [a,b,c] [werkstatt,flugleitung]
## Bilder: <out>/<richtung>_<pult>_<1_uebersicht|2_nah>.png. Nur Prototyp – echte Daten (ResearchCatalog,
## AkteFieldMap), aber keine Bedienung; Spiel und Tests bleiben unberührt.

const P3 := preload("res://tools/buero3d/proto3d.gd")
const P2 := preload("res://tools/buero3d/paint2d.gd")
const DESK_Y := 0.78

var out_dir := "user://"
var dirs := PackedStringArray(["a", "b", "c"])
var desks := PackedStringArray(["werkstatt", "flugleitung"])
var B := Nations.BLUE
var S := {}
var stage: Node3D
var cam: Camera3D
var hud: CanvasLayer
var relief_cache: Dictionary = {}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		dirs = a[1].split(",")
	if a.size() > 2:
		desks = a[2].split(",")
	_run.call_deferred()


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	root.add_child(n)
	return n


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(4)
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("%s.png" % name)
	img.save_png(p)
	print("gespeichert: ", p)


## Ein Blatt zeichnen und als Textur mit Mipmaps backen (wie PaperMap: danach kein Laufzeitaufwand).
func bake(px: Vector2i, painter: Callable) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = px
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var c := Control.new()
	c.size = Vector2(px)
	c.draw.connect(func() -> void: painter.call(c, Vector2(px)))
	vp.add_child(c)
	root.add_child(vp)
	await _frames(3)
	var img := vp.get_texture().get_image()
	vp.queue_free()
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# --- Dienste und Lage (wie screenshot_buero) ---------------------------------------------------------------

func _services() -> void:
	var clock := _node(SimClock.new(), "SimClock") as SimClock
	_node(GroundTargetRegistry.new(), "GroundTargets")
	var eco := _node(Economy.new(), "Economy") as Economy
	var convoys := _node(ConvoyService.new(), "Convoys") as ConvoyService
	var build := _node(BuildService.new(), "Build") as BuildService
	var md := _node(MatchDirector.new(), "MatchDirector") as MatchDirector
	var svc := _node(IntelService.new(), "Intel") as IntelService
	var rs := _node(RoleService.new(), "Roles") as RoleService
	var bus := _node(RequestBus.new(), "Requests") as RequestBus
	_node(RadioReports.new(), "Radio")
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	eco.setup(td, clock)
	convoys.setup(eco, RoadNet.from_terrain(td), clock)
	build.setup(eco, convoys, clock)
	md.setup(eco, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	eco.register_handlers(rs)
	convoys.register_handlers(rs)
	build.register_handlers(rs)
	RoleDesk.create(root, clock, rs)
	Gefechtsstand.create_services(root, clock, rs, bus)
	MapRelief.prepare(td, false)
	clock.advance_steps(4)
	S = {clock = clock, eco = eco, rs = rs, td = td}
	# Lage: Flak-Lager beschädigt, eine Flak-Stellung im Bau, Forschung 12,7 mm in Arbeit
	var ne := eco.nation(B)
	var fs2 := ne.first_of(&"flak_store")
	if fs2 != null:
		fs2.state = Structure.State.DAMAGED
	rs.submit(0, B, RoleService.Role.FIELD, RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.NEW_BUILD,
		site_id = &"blue_build_air_2", def_id = &"flak_position"}}))
	clock.advance_steps(120)
	if not ne.research.choose(&"weapon_127"):
		ne.research.current = &"weapon_127"
	ne.research.progress = ne.research.current_cost(&"weapon_127") * 0.36
	clock.advance_steps(2)


func ne() -> NationEconomy:
	return (S.eco as Economy).nation(B)


func cards_in(folder: StringName) -> Array:
	var out: Array = []
	for c in ResearchCatalog.cards(ne()):
		if c.folder == folder:
			out.append(c)
	return out


func card(id: StringName) -> Dictionary:
	return ResearchCatalog.card(ne(), id)


func plan_sec() -> Dictionary:
	return AkteFieldMap.build(NationView.new(B), true, {})


# --- Bühne ----------------------------------------------------------------------------------------------

func _clear() -> void:
	if stage != null:
		stage.queue_free()
	if hud != null:
		hud.queue_free()
	await _frames(2)
	stage = Node3D.new()
	stage.name = "Buehne"
	root.add_child(stage)
	hud = CanvasLayer.new()
	root.add_child(hud)
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.02
	stage.add_child(cam)
	cam.make_current()


## Tischplatte als Knoten (y = 0 = Platte).
func _top() -> Node3D:
	var t := Node3D.new()
	t.name = "Platte"
	t.position = Vector3(0, DESK_Y, 0)
	stage.add_child(t)
	return t


func _look(eye: Vector3, at: Vector3, fov := 50.0) -> void:
	cam.fov = fov
	var e := eye + Vector3(0, DESK_Y, 0)
	var a := at + Vector3(0, DESK_Y, 0)
	cam.transform = Transform3D(Basis.looking_at(a - e, Vector3.UP), e)


## Minimale Einblendung: nur Tastenhinweise, klein, unten links, ohne Kasten.
func _hints(pairs: Array, light := true) -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 26)
	box.position = Vector2(36, 676)
	hud.add_child(box)
	var col := Color(1, 0.97, 0.9, 0.86) if light else Color(0.1, 0.1, 0.1, 0.8)
	for p in pairs:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var k := Label.new()
		k.text = String(p[0])
		k.add_theme_font_override("font", P2.font("bold"))
		k.add_theme_font_size_override("font_size", 14)
		k.add_theme_color_override("font_color", col)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = Color(col, 0.6)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 1
		sb.content_margin_bottom = 1
		k.add_theme_stylebox_override("normal", sb)
		var t := Label.new()
		t.text = String(p[1])
		t.add_theme_font_override("font", P2.font("body"))
		t.add_theme_font_size_override("font_size", 14)
		t.add_theme_color_override("font_color", col)
		t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		h.add_child(k)
		h.add_child(t)
		box.add_child(h)


func _relief(world: Rect2) -> Texture2D:
	var key := str(world)
	if not relief_cache.has(key):
		relief_cache[key] = P2.local_relief(S.td, world, Vector2i(560, int(560 * world.size.y / world.size.x)))
	return relief_cache[key]


# --- Lageplan mit Miniaturen (gemeinsam) -----------------------------------------------------------------

## Lageplan-Blatt (Lagetisch-Stil) auf den Tisch legen und die Anlagen als Miniaturen daraufstellen.
## size = Blattgröße in m, center = Mitte (Platte), k = Farbsatz der Richtung.
func _plan_sheet(top: Node3D, size: Vector2, center: Vector3, k: Dictionary, pencil_slots := true, title := "Lageplan Platz Blau",
		mini_col := Color(0.24, 0.38, 0.66), curl := 0.0) -> Dictionary:
	var sec := plan_sec()
	var px := Vector2i(2600, int(2600 * size.y / size.x))
	var world := P2.plan_world(sec, (px.x - 220.0) / (px.y - 220.0))
	var rel := _relief(world)
	var to_px_ref := [null]
	var tex := await bake(px, func(ci: CanvasItem, sz: Vector2) -> void:
		to_px_ref[0] = P2.plan(ci, sz, sec, S.td, world, rel, k, title, pencil_slots)
		_plan_labels(ci, sec, to_px_ref[0]))
	var m := P3.paper_mat(tex, size.x, curl, 0.0)
	P3.sheet(top, size, m, center + Vector3(0, 0.0008, 0))
	# Miniaturen: Plan-Pixel → Platte
	var inner := Rect2(110, 110, px.x - 220, px.y - 220)
	var o: Vector3 = sec.get("origin", Vector3.ZERO)
	var to_local := func(local: Vector2) -> Vector3:
		var wp := local + Vector2(o.x, o.z)
		var pp := inner.position + (wp - world.position) / world.size * inner.size
		return center + Vector3((pp.x / px.x - 0.5) * size.x, 0.001, (pp.y / px.y - 0.5) * size.y)
	for it in sec.items:
		var kind := P3.kind_of(String(it.def))
		var col := mini_col if int(it.state) == Structure.State.INTACT else mini_col.lerp(Color(0.5, 0.42, 0.36), 0.6)
		P3.miniature(top, kind, to_local.call(Vector2(float(it.x), float(it.z))), col, 0.85, 0.0)
		P3.miniature(top, &"base_sq", to_local.call(Vector2(float(it.x), float(it.z))), Color(0.9, 0.88, 0.82), 0.85)
	return {sec = sec, to_local = to_local, world = world}


func _plan_labels(ci: CanvasItem, sec: Dictionary, to_px: Callable) -> void:
	var ink := Color(0.20, 0.14, 0.09)
	var done := {}
	for it in sec.items:
		var nm := String(it.name)
		var c: Vector2 = to_px.call(Vector2(float(it.x), float(it.z)))
		var key := "%d_%d" % [roundi(c.x / 80.0), roundi(c.y / 50.0)]
		if done.has(key):
			continue
		done[key] = true
		var red := int(it.state) != Structure.State.INTACT
		P2.text(ci, c + Vector2(44, 12), nm + (" (beschädigt)" if red else ""), "bold" if red else "body", 30,
			Color(0.62, 0.15, 0.10) if red else ink)


# ===========================================================================================================

func _run() -> void:
	InputBindings.setup()
	_services()
	for d in dirs:
		for k in desks:
			await call("_%s_%s" % [d, k])
	quit(0)


# --- A „Registratur“ ----------------------------------------------------------------------------------------

func _a_room() -> Node3D:
	await _clear()
	P3.environment(stage, Color(0.06, 0.05, 0.045), Color(0.62, 0.58, 0.52), 0.42)
	P3.room(stage, Color(0.42, 0.40, 0.35), Color(0.55, 0.42, 0.30))
	var top := _top()
	P3.desk(top, P3.wood(Color(0.50, 0.40, 0.32), 1.8), P3.wood(Color(0.36, 0.27, 0.2), 2.0))
	P3.lamp(top, Vector3(-0.62, 0, -0.28), Vector3(0.0, 0, 0.02), Color(0.10, 0.26, 0.17), 0.38)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.22
	fill.light_color = Color(0.75, 0.82, 1.0)
	fill.rotation = Vector3(-1.0, 0.7, 0)
	stage.add_child(fill)
	return top


func _folder(top: Node3D, pos: Vector3, yaw: float, col: Color, title: String, tab_x := 0.0, size := Vector2(0.25, 0.33), h := 0.012) -> Node3D:
	var px := Vector2i(900, int(900 * size.y / size.x))
	var t := await bake(px, func(ci, sz): P2.cover(ci, sz, col, title, "Werkstattbüro" if title == "Forschung" else ""))
	return P3.closed_folder(top, pos, yaw, col, t, tab_x, size, h)


## Aufgeschlagene Mappe: zwei Deckel, Seitenstapel, Registerlaschen rechts. Gibt die Knoten zurück.
func _a_open_folder(top: Node3D, left_tex: Texture2D, tabs: Array, active: int, center := Vector3(0, 0, 0.02)) -> void:
	var k := P2.A
	var cs := Vector2(0.30, 0.42)
	var ct := await bake(Vector2i(900, 1260), func(ci, sz): P2.cover(ci, sz, k.cover, ""))
	var side := P3.mat(Color(k.cover).darkened(0.1), 0.9)
	for sx in [-1.0, 1.0]:
		P3.box(top, Vector3(cs.x, 0.003, cs.y), side, center + Vector3(sx * (cs.x * 0.5 + 0.004), 0.0015, 0))
		P3.sheet(top, cs, P3.paper_mat(ct, cs.x), center + Vector3(sx * (cs.x * 0.5 + 0.004), 0.0031, 0))
	# Seitenstapel rechts (die Register) und links (gelesene Seiten)
	var pages := P3.mat(Color(0.90, 0.86, 0.76), 0.9)
	P3.box(top, Vector3(cs.x - 0.014, 0.008, cs.y - 0.012), pages, center + Vector3(cs.x * 0.5 + 0.004, 0.007, 0))
	P3.box(top, Vector3(cs.x - 0.014, 0.004, cs.y - 0.012), pages, center + Vector3(-cs.x * 0.5 - 0.002, 0.0055, 0))
	P3.sheet(top, Vector2(cs.x - 0.016, cs.y - 0.014), P3.paper_mat(left_tex, cs.x, 0.008, 1.0), center + Vector3(-cs.x * 0.5 - 0.002, 0.0082, 0))
	# Registerlaschen am rechten Rand, gestaffelt
	var n := tabs.size()
	for i in n:
		var z := -cs.y * 0.5 + 0.03 + i * (cs.y - 0.06) / n + (cs.y - 0.06) / n * 0.5
		var on := i == active
		var tex: Texture2D = tabs[i]
		var y := 0.0115 - (0.0 if on else 0.0006 * (n - i))
		P3.sheet(top, Vector2(0.05, (cs.y - 0.07) / n), P3.paper_mat(tex, 0.05, 0.0, 0.0), center + Vector3(cs.x + 0.004 + 0.012, y, z))


func _a_werkstatt() -> void:
	var top := await _a_room()
	var k := P2.A
	var folder := &"bewaffnung"
	var cards := cards_in(folder)
	var sel := card(&"weapon_127")
	var rate := ResearchCatalog.rate_per_min(ne())
	var left := await bake(Vector2i(1120, 1560), func(ci, sz): P2.a_index(ci, sz, ResearchCatalog.folder_name(folder), cards, "weapon_127", rate))
	var right := await bake(Vector2i(1080, 1500), func(ci, sz): P2.a_card(ci, sz, sel))
	var tabs: Array = []
	var short := ["Motor", "Waffen", "Werke", "Flak", "Schule", "Stufe"]
	for i in ResearchCatalog.FOLDERS.size():
		var f: StringName = ResearchCatalog.FOLDERS[i][0]
		var nf := cards_in(f).size()
		tabs.append(await bake(Vector2i(300, 400), func(ci, sz): P2.a_tab(ci, sz, short[i], f == folder, nf)))
	# Übersicht: Mappen geschlossen auf dem Tisch, die Forschungsmappe liegt vorn (markiert: leicht angehoben)
	await _folder(top, Vector3(-0.5, 0, 0.05), 0.18, Color("b99a62"), "Maschinen", 0.0)
	await _folder(top, Vector3(-0.5, 0.012, 0.06), 0.10, Color("a9885a"), "Laufzettel", 0.07)
	await _folder(top, Vector3(0.52, 0, -0.16), -0.12, Color("c2a26b"), "Wünsche", 0.1)
	var f1 := await _folder(top, Vector3(-0.02, 0.006, 0.06), -0.04, k.cover, "Forschung", 0.04, Vector2(0.30, 0.42), 0.016)
	P3.stamp_pad(top, Vector3(0.42, 0, 0.24), Color(0.20, 0.16, 0.34))
	P3.stamp(top, Vector3(0.55, 0, 0.24), Color(0.3, 0.2, 0.5))
	P3.pencil(top, Vector3(0.26, 0, 0.3), 0.5, Color(0.36, 0.28, 0.62))
	P3.mug(top, Vector3(0.62, 0, -0.2))
	P3.phone(top, Vector3(0.66, 0, -0.02), -0.6)
	_look(Vector3(0.0, 0.58, 0.86), Vector3(0.0, 0.0, -0.02), 52.0)
	_hints([["E", "Mappe öffnen"], ["←→", "andere Mappe"], ["Esc", "aufstehen"]])
	await _shot("a_werkstatt_1_uebersicht")
	# Nah: Mappe aufgeschlagen im Register „Waffen“
	f1.queue_free()
	for c in hud.get_children():
		c.queue_free()
	await _a_open_folder(top, left, tabs, 1)
	var card_m := P3.paper_mat(right, 0.27, 0.0, 0.0)
	var cm := P3.sheet(top, Vector2(0.27, 0.375), card_m, Vector3(0.156, 0.0122, 0.025), -0.018)
	P3.pencil(top, Vector3(-0.08, 0.009, 0.2), -0.35, Color(0.36, 0.28, 0.62), 0.16)
	_look(Vector3(0.05, 0.63, 0.17), Vector3(0.05, 0.0, 0.0), 46.0)
	_hints([["↑↓", "Karte wählen"], ["Bild↑↓", "Register"], ["Enter", "vorschlagen"], ["V", "zum Vergleich daneben"], ["Esc", "zuklappen"]])
	await _shot("a_werkstatt_2_nah")


func _a_flugleitung() -> void:
	var top := await _a_room()
	var k := P2.A
	await _folder(top, Vector3(-0.52, 0, 0.08), 0.15, Color("b99a62"), "Bauliste", 0.0)
	await _folder(top, Vector3(-0.52, 0.012, 0.07), 0.05, Color("a9885a"), "Flak und Posten", 0.08)
	P3.phone(top, Vector3(0.6, 0, -0.1), -0.4)
	P3.mug(top, Vector3(-0.66, 0, -0.26))
	# Übersicht: der Lageplan liegt ausgefaltet in der offenen Mappe, Baukarten daneben
	var cs := Vector2(0.62, 0.44)
	var ct := await bake(Vector2i(1320, 940), func(ci, sz): P2.cover(ci, sz, k.cover, ""))
	P3.box(top, Vector3(0.66, 0.003, 0.47), P3.mat(Color(k.cover).darkened(0.1), 0.9), Vector3(0.0, 0.0015, 0.03))
	P3.sheet(top, Vector2(0.66, 0.47), P3.paper_mat(ct, 0.66), Vector3(0.0, 0.0031, 0.03))
	var plan := await _plan_sheet(top, cs, Vector3(0.0, 0.0034, 0.03), k, true, "Lageplan Platz Blau")
	var chips: Array = plan.sec.chips
	var kinds := [&"flak", &"store", &"building"]
	for i in mini(chips.size(), 3):
		var ch: Dictionary = chips[i]
		var held := i == 0
		var t := await bake(Vector2i(700, 500), func(ci, sz): P2.build_card(ci, sz, ch, k, kinds[i], held))
		var pos := Vector3(0.43 + i * 0.012, 0.001 + i * 0.0012, -0.12 + i * 0.1) if not held else Vector3(0.44, 0.004, 0.2)
		P3.sheet(top, Vector2(0.14, 0.10), P3.paper_mat(t, 0.14), pos, -0.08 + i * 0.05)
	_look(Vector3(0.0, 0.60, 0.88), Vector3(0.0, 0.0, -0.02), 52.0)
	_hints([["E", "Lageplan aufziehen"], ["←→", "andere Mappe"], ["Esc", "aufstehen"]])
	await _shot("a_flugleitung_1_uebersicht")
	for c in hud.get_children():
		c.queue_free()
	_look(Vector3(0.05, 0.56, 0.36), Vector3(0.05, 0.0, 0.03), 50.0)
	_hints([["Maus", "Baukarte auf einen Bauplatz legen"], ["Mausrad", "näher"], ["Enter", "Bauauftrag stempeln"], ["Esc", "Karte zurücklegen"]])
	await _shot("a_flugleitung_2_nah")


# --- B „Zeichenbüro“ ------------------------------------------------------------------------------------------

func _b_room() -> Node3D:
	await _clear()
	P3.environment(stage, Color(0.08, 0.085, 0.09), Color(0.66, 0.70, 0.74), 0.48)
	P3.room(stage, Color(0.50, 0.53, 0.52), Color(0.42, 0.36, 0.30))
	var top := _top()
	P3.desk(top, P3.wood(Color(0.70, 0.62, 0.52), 1.6), P3.mat(Color(0.18, 0.19, 0.2), 0.5, 0.6))
	P3.lamp(top, Vector3(0.64, 0, -0.3), Vector3(0.0, 0.1, -0.05), Color(0.16, 0.17, 0.18), 0.38, Color(1.0, 0.88, 0.70))
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.35
	fill.light_color = Color(0.8, 0.86, 1.0)
	fill.rotation = Vector3(-0.9, -0.6, 0)
	stage.add_child(fill)
	return top


func _b_werkstatt() -> void:
	var top := await _b_room()
	var k := P2.B
	var sel := card(&"weapon_127")
	var other := card(&"weapon_20")
	var tex := await bake(Vector2i(2400, 1700), func(ci, sz): P2.b_drawing(ci, sz, sel, "W 3-127"))
	var tr := await bake(Vector2i(1100, 1500), func(ci, sz): P2.b_tracing(ci, sz, sel, other))
	# Reißbrett: Platte geneigt, Blatt mit Klebestreifen, Zeichenschiene, Dreieck
	var board := Node3D.new()
	top.add_child(board)
	board.position = Vector3(-0.05, 0.05, -0.06)
	board.rotation.x = deg_to_rad(16.0)
	P3.box(board, Vector3(0.78, 0.022, 0.56), P3.mat(Color(0.86, 0.84, 0.78), 0.8), Vector3(0, 0, 0))
	P3.box(board, Vector3(0.80, 0.03, 0.03), P3.wood(Color(0.55, 0.42, 0.3), 5), Vector3(0, 0.0, 0.29))
	P3.box(top, Vector3(0.7, 0.05, 0.04), P3.mat(Color(0.2, 0.2, 0.21), 0.5, 0.6), Vector3(-0.05, 0.025, -0.33))
	P3.sheet(board, Vector2(0.594, 0.42), P3.paper_mat(tex, 0.594, 0.0, 0.0, Color.WHITE, 0.03), Vector3(0, 0.0115, 0.0))
	var tape := P3.mat(Color(0.86, 0.80, 0.62), 0.6)
	for c in [Vector2(-0.297, -0.21), Vector2(0.297, -0.21), Vector2(-0.297, 0.21), Vector2(0.297, 0.21)]:
		P3.box(board, Vector3(0.05, 0.0006, 0.018), tape, Vector3(c.x, 0.0122, c.y), Vector3(0, 0.78 if c.x * c.y > 0 else -0.78, 0), false)
	# Zeichenschiene (quer) und Dreieck (Zelluloid)
	P3.box(board, Vector3(0.78, 0.008, 0.035), P3.mat(Color(0.72, 0.60, 0.40), 0.5), Vector3(0, 0.016, 0.245))
	var tri := P3.mat(Color(0.75, 0.85, 0.80, 0.35), 0.2)
	tri.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	P3.box(board, Vector3(0.16, 0.003, 0.12), tri, Vector3(0.20, 0.017, 0.09), Vector3(0, 0.3, 0), false)
	# Zeichnungsablage rechts: die übrigen Blätter des Bereichs als Stapel mit lesbarer Kante
	var rack := Node3D.new()
	top.add_child(rack)
	rack.position = Vector3(0.56, 0, 0.12)
	rack.rotation.y = -0.2
	var i := 0
	for c in ResearchCatalog.cards(ne()):
		if c.folder != &"bewaffnung" and c.folder != &"zelle_motor" and c.folder != &"bodendienst":
			continue
		var nr := "W 3-%03d" % (100 + i * 7)
		var et := await bake(Vector2i(1200, 180), func(ci, sz): P2.b_sheet_edge(ci, sz, nr, c.name, c.state))
		P3.sheet(rack, Vector2(0.26, 0.039), P3.paper_mat(et, 0.26), Vector3(0, 0.002 + i * 0.0025, -i * 0.034), 0.0)
		i += 1
	P3.pencil(top, Vector3(0.36, 0.0, 0.33), 0.3, Color(0.85, 0.66, 0.16))
	P3.pencil(top, Vector3(0.30, 0.0, 0.36), 0.15, Color(0.70, 0.18, 0.14))
	P3.mug(top, Vector3(-0.62, 0, 0.18))
	_look(Vector3(0.0, 0.62, 0.92), Vector3(0.0, 0.05, -0.06), 52.0)
	_hints([["E", "ans Reißbrett"], ["←→", "anderes Blatt"], ["Esc", "aufstehen"]], true)
	await _shot("b_werkstatt_1_uebersicht")
	for c in hud.get_children():
		c.queue_free()
	# Nah: Pauspapier mit der Kanone liegt halb über der MG-Zeichnung (Vergleich)
	var trn := P3.sheet(board, Vector2(0.27, 0.37), P3.tracing_mat(tr, 0.16), Vector3(0.235, 0.0135, -0.005), 0.05, false)
	trn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var n := board.global_transform.basis.y
	var c0 := board.to_global(Vector3(0.0, 0.0, 0.01)) - Vector3(0, DESK_Y, 0)
	_look(c0 + n * 0.62 + Vector3(0, 0, 0.02), c0, 48.0)
	_hints([["↑↓", "Blatt in der Ablage"], ["V", "Pauspapier auflegen"], ["Enter", "zur Freigabe vorlegen"], ["Esc", "zurück"]], false)
	await _shot("b_werkstatt_2_nah")


func _b_flugleitung() -> void:
	var top := await _b_room()
	var k := P2.B
	var size := Vector2(0.64, 0.45)
	var center := Vector3(-0.08, 0.0, 0.03)
	var plan := await _plan_sheet(top, size, center, k, false, "Lageplan Platz Blau", Color(0.24, 0.36, 0.62))
	# Pauspapier über der rechten Kartenhälfte: Bauplätze und Planung in Rotstift
	var sec: Dictionary = plan.sec
	var px := Vector2i(2600, int(2600 * size.y / size.x))
	var world: Rect2 = plan.world
	var o: Vector3 = sec.origin
	var trace := await bake(px, func(ci: CanvasItem, sz: Vector2) -> void:
		ci.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 1, 1))
		var inner := Rect2(110, 110, sz.x - 220, sz.y - 220)
		var nr := 0
		for sl in sec.slots:
			nr += 1
			var wp := Vector2(float(sl.x) + o.x, float(sl.z) + o.z)
			var c: Vector2 = inner.position + (wp - world.position) / world.size * inner.size
			var rr := 60.0
			if bool(sl.free):
				P2.hand_oval(ci, Rect2(c - Vector2(rr, rr), Vector2(rr, rr) * 2), k.red, 5.0, nr)
				P2.text(ci, c + Vector2(-140, rr + 46), "Bauplatz %s" % String(sl.name).trim_prefix("Nr. "), "head", 40, k.red, 280, HORIZONTAL_ALIGNMENT_CENTER)
			else:
				var od: Dictionary = sl.get("order", {})
				if not od.is_empty():
					ci.draw_arc(c, rr, 0, TAU, 32, k.red, 4.0, true)
					P2.hatch(ci, Rect2(c - Vector2(rr, rr) * 0.7, Vector2(rr, rr) * 1.4), Color(k.red, 0.7), 10.0, 2.5)
					P2.text(ci, c + Vector2(-200, rr + 46), "Flak-Stellung, noch %d min" % int(od.get("minutes", 0)), "head", 38, k.red, 400, HORIZONTAL_ALIGNMENT_CENTER)
		P2.text(ci, Vector2(inner.position.x + 40, inner.end.y - 60), "Pause 1, Bauplanung Flugleitung", "head_light", 46, k.red))
	var tm := P3.tracing_mat(trace, 0.30)
	P3.sheet(top, size + Vector2(0.004, 0.004), tm, center + Vector3(0.006, 0.0135, -0.003), 0.012, false)
	# Schablone (Zelluloid) mit den Bauzeichen – Symbol wählen = Baukarte in der Hand
	var sten := await bake(Vector2i(900, 360), func(ci: CanvasItem, sz: Vector2) -> void:
		ci.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.85, 0.80, 0.55))
		var names := ["Flak-Stellung", "Reservelager", "Attrappe"]
		for q in 3:
			var c := Vector2(150 + q * 300, 150)
			ci.draw_circle(c, 92, Color(0.35, 0.3, 0.2)) if q == 0 else ci.draw_rect(Rect2(c - Vector2(90, 60), Vector2(180, 120)), Color(0.35, 0.3, 0.2))
			P2.text(ci, Vector2(c.x - 150, 300), names[q], "head", 40, Color(0.2, 0.18, 0.12), 300, HORIZONTAL_ALIGNMENT_CENTER)
		ci.draw_rect(Rect2(Vector2(4, 4), Vector2(296, sz.y - 8)), Color(0.70, 0.18, 0.14), false, 7.0))
	var sm := P3.paper_mat(sten, 0.3, 0.0, 0.0)
	P3.sheet(top, Vector2(0.27, 0.108), sm, Vector3(0.44, 0.002, 0.26), -0.2)
	P3.pencil(top, Vector3(0.20, 0.016, 0.16), 0.4, Color(0.70, 0.18, 0.14))
	var tri := P3.mat(Color(0.75, 0.85, 0.80, 0.35), 0.2)
	tri.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	P3.box(top, Vector3(0.2, 0.003, 0.14), tri, Vector3(0.34, 0.016, -0.12), Vector3(0, -0.4, 0), false)
	P3.phone(top, Vector3(0.6, 0, -0.12), -0.4)
	_look(Vector3(0.0, 0.60, 0.88), Vector3(0.0, 0.0, -0.02), 52.0)
	_hints([["E", "an den Lageplan"], ["←→", "anderes Blatt"], ["Esc", "aufstehen"]])
	await _shot("b_flugleitung_1_uebersicht")
	for c in hud.get_children():
		c.queue_free()
	_look(Vector3(0.0, 0.56, 0.38), Vector3(0.0, 0.0, 0.03), 50.0)
	_hints([["Maus", "Zeichen aus der Schablone auf einen Bauplatz"], ["Tab", "Pauspapier ab/auf"], ["Enter", "Bauauftrag freigeben"], ["Esc", "zurück"]], true)
	await _shot("b_flugleitung_2_nah")


# --- C „Kartei“ ----------------------------------------------------------------------------------------------

func _c_room() -> Node3D:
	await _clear()
	P3.environment(stage, Color(0.05, 0.06, 0.055), Color(0.58, 0.62, 0.58), 0.42)
	P3.room(stage, Color(0.30, 0.34, 0.31), Color(0.40, 0.32, 0.24))
	var top := _top()
	var lino := P3.paper_mat(null, 1.6, 0.0, 0.0, Color("3a5446"), 0.05)
	lino.set_shader_parameter("rough", 0.55)
	lino.set_shader_parameter("grain", 0.0)
	lino.set_shader_parameter("fibre", 0.0)
	P3.desk(top, lino, P3.mat(Color(0.12, 0.12, 0.12), 0.35, 0.7))
	P3.box(top, Vector3(1.6, 0.006, 0.02), P3.mat(Color(0.75, 0.62, 0.35), 0.3, 0.9), Vector3(0, -0.003, 0.405))
	P3.lamp(top, Vector3(-0.50, 0, -0.30), Vector3(0.0, 0, -0.05), Color(0.08, 0.08, 0.08), 0.38, Color(1.0, 0.84, 0.62))
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.25
	fill.light_color = Color(0.8, 0.86, 1.0)
	fill.rotation = Vector3(-1.0, 0.5, 0)
	stage.add_child(fill)
	return top


## Karteikasten: Holzkasten, darin Karten hochkant mit Leitkarten (Reiter je Bereich) und Signalreitern.
func _c_box(top: Node3D, pos: Vector3, yaw: float, pulled: Array) -> void:
	var box := Node3D.new()
	top.add_child(box)
	box.position = pos
	box.rotation.y = yaw
	var w := P3.wood(Color(0.62, 0.45, 0.30), 5.0)
	var inner := Vector2(0.158, 0.36)
	var h := 0.085
	P3.box(box, Vector3(inner.x + 0.02, 0.01, inner.y + 0.02), w, Vector3(0, 0.005, 0))
	for sx in [-1.0, 1.0]:
		P3.box(box, Vector3(0.01, h, inner.y + 0.02), w, Vector3(sx * (inner.x * 0.5 + 0.005), h * 0.5, 0))
	for sz in [-1.0, 1.0]:
		P3.box(box, Vector3(inner.x + 0.02, h * (0.7 if sz > 0 else 1.0), 0.01), w, Vector3(0, h * (0.35 if sz > 0 else 0.5), sz * (inner.y * 0.5 + 0.005)))
	P3.box(box, Vector3(0.04, 0.012, 0.004), P3.mat(Color(0.72, 0.58, 0.3), 0.3, 0.9), Vector3(0, h * 0.5, inner.y * 0.5 + 0.012))
	var card_m := P3.mat(Color("ebe4d2"), 0.9)
	var guide_m := P3.mat(Color("cdbf9c"), 0.9)
	var z := -inner.y * 0.5 + 0.012
	var hf := P2.font("head_bold")
	for f in ResearchCatalog.FOLDERS:
		var cs := cards_in(f[0])
		# Leitkarte mit Reiter (höher), Reiter wandert von links nach rechts
		var gi := ResearchCatalog.FOLDERS.find(f)
		P3.box(box, Vector3(0.148, 0.108, 0.0012), guide_m, Vector3(0, 0.064, z), Vector3(-0.18, 0, 0))
		var tx := -0.05 + (gi % 3) * 0.05
		P3.box(box, Vector3(0.046, 0.018, 0.0013), guide_m, Vector3(tx, 0.124, z - 0.011), Vector3(-0.18, 0, 0))
		var lb := P3.label(box, String(f[1]).get_slice(" ", 0), Vector3(tx, 0.124, z - 0.0102), 40, 0.00022, Color(0.12, 0.12, 0.1), false, hf)
		lb.rotation = Vector3(-0.18, 0, 0)
		z += 0.007
		for c in cs:
			if pulled.has(String(c.id)):
				z += 0.0045
				continue
			P3.box(box, Vector3(0.148, 0.105, 0.0008), card_m, Vector3(0, 0.063, z), Vector3(-0.18, 0, 0))
			# Signalreiter: farbiger Blechreiter am oberen Rand, Lage = Zustand
			var sc := P2.sig_color(c.state)
			if c.state != &"locked":
				var rx: float = {&"open": -0.045, &"running": 0.0, &"done": 0.045}.get(c.state, 0.0)
				P3.box(box, Vector3(0.016, 0.012, 0.0022), P3.mat(sc, 0.35, 0.5), Vector3(rx, 0.116, z - 0.0095), Vector3(-0.18, 0, 0))
			z += 0.0045
		z += 0.004


func _c_werkstatt() -> void:
	var top := await _c_room()
	var sel := card(&"weapon_127")
	var other := card(&"weapon_20")
	var t1 := await bake(Vector2i(1480, 1050), func(ci, sz): P2.c_card(ci, sz, sel))
	var t2 := await bake(Vector2i(1480, 1050), func(ci, sz): P2.c_card(ci, sz, other))
	_c_box(top, Vector3(-0.02, 0, -0.18), 0.0, [])
	P3.phone(top, Vector3(0.58, 0, -0.14), -0.45)
	P3.mug(top, Vector3(-0.58, 0, 0.16))
	P3.pencil(top, Vector3(0.3, 0, 0.26), 0.2, Color(0.15, 0.15, 0.15))
	# Legende der Signalreiter als Messingschild am Kasten? Nein – auf einer Karte im Deckel (hier: kleine Karte am Rand)
	var leg := await bake(Vector2i(800, 420), func(ci: CanvasItem, sz: Vector2) -> void:
		ci.draw_rect(Rect2(Vector2.ZERO, sz), P2.C.paper)
		var rows := [[P2.C.sig_open, "verfügbar"], [P2.C.sig_run, "in Arbeit"], [P2.C.sig_done, "erforscht"], [P2.C.sig_lock, "ohne Reiter: gesperrt"]]
		for q in rows.size():
			ci.draw_rect(Rect2(50, 50 + q * 88, 70, 44), rows[q][0])
			P2.text(ci, Vector2(150, 88 + q * 88), rows[q][1], "body", 40, P2.C.ink))
	P3.sheet(top, Vector2(0.10, 0.0525), P3.paper_mat(leg, 0.1), Vector3(0.2, 0.001, -0.24), -0.06)
	_look(Vector3(0.0, 0.58, 0.82), Vector3(0.0, 0.0, -0.08), 52.0)
	_hints([["E", "Kartei ziehen"], ["←→", "Leitkarte"], ["Esc", "aufstehen"]])
	await _shot("c_werkstatt_1_uebersicht")
	for c in hud.get_children():
		c.queue_free()
	# Nah: zwei Karten gezogen und nebeneinandergelegt (Vergleich), der Kasten bleibt oben im Bild
	for ch in top.get_children():
		if ch is Node3D and (ch as Node3D).position.distance_to(Vector3(-0.02, 0, -0.18)) < 0.01:
			ch.queue_free()
	_c_box(top, Vector3(-0.02, 0, -0.18), 0.0, ["weapon_127", "weapon_20"])
	P3.sheet(top, Vector2(0.148, 0.105), P3.paper_mat(t1, 0.148), Vector3(-0.078, 0.0012, 0.12), 0.015)
	P3.sheet(top, Vector2(0.148, 0.105), P3.paper_mat(t2, 0.148), Vector3(0.080, 0.0012, 0.125), -0.012)
	# Signalreiter auch auf den gezogenen Karten (oben am Rand)
	P3.box(top, Vector3(0.016, 0.003, 0.012), P3.mat(P2.C.sig_run, 0.35, 0.5), Vector3(-0.078, 0.0028, 0.12 - 0.0525), Vector3.ZERO)
	_look(Vector3(0.0, 0.30, 0.19), Vector3(0.0, 0.0, 0.11), 44.0)
	_hints([["←→", "Karte wählen"], ["Enter", "vorschlagen"], ["X", "Vergleich zurückstecken"], ["Esc", "Kasten schließen"]])
	await _shot("c_werkstatt_2_nah")


func _c_flugleitung() -> void:
	var top := await _c_room()
	var k := P2.C
	var size := Vector2(0.62, 0.44)
	var center := Vector3(-0.06, 0.012, 0.0)
	# Steckbrett: Kork unter der Karte
	P3.box(top, Vector3(0.66, 0.012, 0.48), P3.mat(Color(0.55, 0.40, 0.26), 0.95), Vector3(center.x, 0.006, center.z))
	var plan := await _plan_sheet(top, size, center, k, true, "Lageplan Platz Blau", Color(0.22, 0.36, 0.60))
	# Steckfähnchen in Signalfarben: Bauplätze frei (blau), im Bau (gelb), Schaden (rot)
	var tl: Callable = plan.to_local
	for sl in plan.sec.slots:
		var p: Vector3 = tl.call(Vector2(float(sl.x), float(sl.z)))
		var col: Color = k.sig_open if bool(sl.free) else k.sig_run
		P3.miniature(top, &"flag_pin", p, Color(0.8, 0.8, 0.8), 0.9)
		P3.miniature(top, &"flag", p, col, 0.9)
	for it in plan.sec.items:
		if int(it.state) != Structure.State.INTACT:
			var p2: Vector3 = tl.call(Vector2(float(it.x), float(it.z))) + Vector3(0.012, 0, 0.01)
			P3.miniature(top, &"flag_pin", p2, Color(0.8, 0.8, 0.8), 0.9)
			P3.miniature(top, &"flag", p2, k.red, 0.9)
	# Baukarten im Kartenständer vorn rechts, eine liegt auf dem Plan (in der Hand)
	var chips: Array = plan.sec.chips
	var kinds := [&"flak", &"store", &"building"]
	var stand := Node3D.new()
	top.add_child(stand)
	stand.position = Vector3(0.5, 0, 0.18)
	stand.rotation.y = -0.25
	P3.box(stand, Vector3(0.16, 0.03, 0.08), P3.mat(Color(0.12, 0.12, 0.12), 0.35, 0.7), Vector3(0, 0.015, 0))
	for i in mini(chips.size(), 3):
		var ch: Dictionary = chips[i]
		var t := await bake(Vector2i(700, 500), func(ci, sz): P2.build_card(ci, sz, ch, k, kinds[i], i == 0))
		if i == 0:
			P3.sheet(top, Vector2(0.12, 0.086), P3.paper_mat(t, 0.12), Vector3(0.34, 0.004, 0.24), 0.1)
		else:
			var s := P3.sheet(stand, Vector2(0.12, 0.086), P3.paper_mat(t, 0.12), Vector3(0, 0.07, -0.02 + i * 0.02), 0.0)
			s.rotation = Vector3(PI * 0.5 - 0.35, 0, 0)
	P3.phone(top, Vector3(0.58, 0, -0.16), -0.45)
	_look(Vector3(0.0, 0.60, 0.88), Vector3(0.0, 0.0, -0.02), 52.0)
	_hints([["E", "ans Steckbrett"], ["←→", "anderer Plan"], ["Esc", "aufstehen"]])
	await _shot("c_flugleitung_1_uebersicht")
	for c in hud.get_children():
		c.queue_free()
	_look(Vector3(0.02, 0.50, 0.40), Vector3(0.02, 0.0, 0.02), 50.0)
	_hints([["Maus", "Baukarte an einen blauen Fähnchenplatz"], ["Mausrad", "näher"], ["Enter", "Bauauftrag"], ["Esc", "zurück"]])
	await _shot("c_flugleitung_2_nah")
