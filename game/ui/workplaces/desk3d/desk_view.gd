class_name DeskView
extends Node3D
## M4.13 Büro 3D (docs/buero_3d_konzept.md, PO 02.01.: Richtung A „Registratur“): der Arbeitstisch als Bedienfläche.
## Drei Ebenen: (1) Tisch – jede Mappe der Akte liegt geschlossen auf dem Pult (←/→ bzw. Maus wählt, die gewählte hebt
## sich ins Lampenlicht), (2) Gegenstand – E/Enter/A schlägt sie auf, die Kamera fährt steil von oben auf die Doppelseite,
## (3) Stelle – auf dem Papier markieren ↑↓/Maus, Enter/A stempelt. Esc/B geht genau eine Ebene zurück.
## Inhalt: das vorhandene WorkplacePanel (Akte mit Stellen, Detailkarte, Vordrucke – alle Befehle unverändert über
## Workplace.request → ServerRequests) lebt in einem SubViewport, dessen Bild als linke/rechte Seite auf der Mappe liegt.
## Tasten/Controller werden in den SubViewport weitergereicht, die Maus per Strahl auf die Papier-UV umgerechnet.
## Nur Darstellung und Bedienung – kein Server-Zustand, Partie-Hash unberührt.

signal level_changed(level: int)

## Doppelseite (beide Deckel) und eine Seite, Meter.
const SPREAD := Vector2(0.62, 0.43)
const PAGE := Vector2(0.30, 0.415)
const FOLDER := Vector2(0.20, 0.275)
const OPEN_S := 0.45
const FLIP_S := 0.35
const CAM_S := 0.45
## Bildhöhe des Papiers in Pixeln: mindestens DESIGN_H des Panels (Schrift nie kleiner als entworfen).
const MIN_VP_H := 900

var wp: Workplace
var panel: WorkplacePanel
var vp: SubViewport
var level := 1
var sel := 0
var top_y := 0.78
var spread: Node3D
var _pivot: Node3D
var _folders: Array = []           # [{node, page, base: Transform3D}]
var _tabs: Array = []              # [{node, page, rect: Rect2 (spread-lokal x/z)}]
var _paper_bg: Control
var _hud: CanvasLayer
var _hint: Label
var _keys: Label
var _open_k := 0.0                 # 0 = zu, 1 = offen (Deckel)
var _open_dir := 0.0
var _cam_from := Transform3D()
var _cam_t := -1.0
var _cam_dur := CAM_S
var _lamp: SpotLight3D = null
var _lamp_energy := 1.0
var _read_light: SpotLight3D = null
var _minis: DeskMinis = null
var _page_sig := ""


static func enabled() -> bool:
	return String(GameSettings.get_value("buero")) != "einfach"


## Aufbauen (Workplace.open_for): Panel kommt in den SubViewport, Gegenstände auf das Pult.
func setup(p_wp: Workplace, p_panel: WorkplacePanel) -> void:
	wp = p_wp
	panel = p_panel
	name = "Schreibtisch3D"
	top_y = 0.84 if wp.place_id == Workplaces.RECON else 0.78      # Auswertung: Mappe liegt auf der Leuchtplatte
	vp = SubViewport.new()
	vp.name = "Papier"
	var sh := MIN_VP_H
	var rv := wp.get_viewport()
	if rv != null:
		sh = maxi(MIN_VP_H, int(rv.get_visible_rect().size.y))
	vp.size = Vector2i(roundi(sh * SPREAD.x / SPREAD.y), sh)
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.handle_input_locally = true
	vp.gui_embed_subwindows = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	_paper_bg = DeskPaperBg.new()
	_paper_bg.size = Vector2(vp.size)
	vp.add_child(_paper_bg)
	panel.desk3d = true
	vp.add_child(panel)
	_build()
	_build_hud()
	_lamp = _find_lamp()
	if _lamp != null:
		_lamp.shadow_enabled = true
		_lamp_energy = _lamp.light_energy
	sel = panel.akte.page if panel.akte != null else 0
	_layout_folders()
	if wp.place_id == Workplaces.FIELD:
		_minis = DeskMinis.new()
		_minis.view = self
		spread.add_child(_minis)


func teardown() -> void:
	if _lamp != null and is_instance_valid(_lamp):
		_lamp.shadow_enabled = false
		_lamp.light_energy = _lamp_energy
	if _hud != null:
		_hud.queue_free()


func _find_lamp() -> SpotLight3D:
	for l in wp.find_children("*", "SpotLight3D", true, false):
		if (l as Node).get_meta("mount", &"") == &"pult":
			return l
	return null


# --- Aufbau ----------------------------------------------------------------------------------------------------

## Lage der Doppelseite (Workplace-lokal): auf dem Pult mittig; Einsatztafel: schräges Lesepult vor der Tafel.
func spread_pose() -> Transform3D:
	if wp.place_id == Workplaces.PILOTS:
		return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(28.0)), Vector3(0, 1.02, -0.16))
	return Transform3D(Basis(), Vector3(0, top_y + 0.004, 0.06))


func _build() -> void:
	spread = Node3D.new()
	spread.name = "Mappe"
	add_child(spread)
	spread.transform = spread_pose()
	var cover_col := DeskPaper.COVER
	var ct := DeskPaper.cover(cover_col)
	var side := HallProps.mat("mappe_kante", cover_col.darkened(0.12), 0.9)
	var tex := vp.get_texture()
	# Rückdeckel rechts mit Seitenstapel
	HallProps.box(spread, Vector3(PAGE.x + 0.01, 0.003, SPREAD.y), side, Vector3(PAGE.x * 0.5 + 0.004, 0.0015, 0))
	DeskPaper.sheet(spread, Vector2(PAGE.x + 0.01, SPREAD.y), DeskPaper.mat(ct, PAGE.x, Rect2(0, 0, 1, 1), 0.0, 0.0, cover_col, 0.02),
		Vector3(PAGE.x * 0.5 + 0.004, 0.0031, 0))
	HallProps.box(spread, Vector3(PAGE.x - 0.006, 0.007, PAGE.y - 0.004), HallProps.mat("mappe_seiten", Color(0.90, 0.86, 0.76), 0.9),
		Vector3(PAGE.x * 0.5 + 0.004, 0.0068, 0))
	var right := DeskPaper.sheet(spread, PAGE, DeskPaper.page_mat(tex, Rect2(0.5, 0, 0.5, 1), 0.006, 0.0), Vector3(PAGE.x * 0.5 + 0.004, 0.0118, 0))
	right.name = "SeiteRechts"
	# Vorderdeckel (klappt um den Falz): innen die linke Seite, außen die Pappe
	_pivot = Node3D.new()
	_pivot.name = "Vorderdeckel"
	spread.add_child(_pivot)
	HallProps.box(_pivot, Vector3(PAGE.x + 0.01, 0.003, SPREAD.y), side, Vector3(-PAGE.x * 0.5 - 0.004, 0.0015, 0))
	var outer := DeskPaper.sheet(_pivot, Vector2(PAGE.x + 0.01, SPREAD.y), DeskPaper.mat(ct, PAGE.x, Rect2(0, 0, 1, 1), 0.0, 0.0, cover_col, 0.02),
		Vector3(-PAGE.x * 0.5 - 0.004, -0.0002, 0))
	outer.rotation.z = PI
	HallProps.box(_pivot, Vector3(PAGE.x - 0.006, 0.004, PAGE.y - 0.004), HallProps.mat("mappe_seiten", Color(0.90, 0.86, 0.76), 0.9),
		Vector3(-PAGE.x * 0.5 - 0.002, 0.005, 0))
	var left := DeskPaper.sheet(_pivot, PAGE, DeskPaper.page_mat(tex, Rect2(0, 0, 0.5, 1), 0.006, 1.0), Vector3(-PAGE.x * 0.5 - 0.002, 0.0092, 0))
	left.name = "SeiteLinks"
	_build_tabs()
	# Leselicht: weiches Licht von oben auf die offene Mappe (ohne Schatten), damit die ganze Doppelseite lesbar ist
	_read_light = SpotLight3D.new()
	_read_light.name = "Leselicht"
	_read_light.light_color = Color(1.0, 0.93, 0.82)
	_read_light.light_energy = 0.75
	_read_light.spot_range = 2.0
	_read_light.spot_angle = 62.0
	_read_light.spot_attenuation = 0.4
	_read_light.shadow_enabled = false
	_read_light.position = Vector3(0.0, 0.9, 0.25)
	spread.add_child(_read_light)
	_read_light.rotation = Vector3(-PI * 0.5 + 0.27, 0, 0)
	_read_light.visible = false
	spread.visible = false
	# geschlossene Mappen (eine je Blatt der Akte)
	var pages: Array = panel.akte.sheet.get("pages", []) if panel.akte != null else []
	if pages.is_empty():
		pages = [Workplaces.title(wp.place_id)]
	var tints := [Color("c6a468"), Color("b99a62"), Color("cdb07a"), Color("a9885a"), Color("bfa06c"), Color("b3925e")]
	for i in pages.size():
		var n := Node3D.new()
		n.name = "Mappe_%d" % i
		add_child(n)
		var col: Color = tints[i % tints.size()]
		var h := 0.012
		HallProps.box(n, Vector3(FOLDER.x, h, FOLDER.y), HallProps.mat("mappe_%d" % i, col.darkened(0.12), 0.9), Vector3(0, h * 0.5, 0))
		DeskPaper.sheet(n, FOLDER, DeskPaper.mat(DeskPaper.cover(col), FOLDER.x, Rect2(0, 0, 1, 1), 0.0, 0.0, col, 0.02), Vector3(0, h + 0.0004, 0))
		# Titelfeld (gedruckt) und Titel
		HallProps.box(n, Vector3(FOLDER.x * 0.74, 0.0006, 0.05), HallProps.mat("titelfeld", Color(0.93, 0.90, 0.82), 0.9), Vector3(0, h + 0.0008, -FOLDER.y * 0.26))
		var lb := _flat_label(n, String(pages[i]), Vector3(0, h + 0.0014, -FOLDER.y * 0.26), 40, 0.00042, DeskPaper.INK)
		lb.width = FOLDER.x * 0.7 / 0.00042
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_flat_label(n, String(panel.akte.sheet.get("form", "")) if panel.akte != null else "", Vector3(0, h + 0.0014, -FOLDER.y * 0.26 + 0.034), 26, 0.00042, DeskPaper.INK_SOFT)
		# Bindfaden-Verschluss
		HallProps.cyl(n, 0.007, 0.007, 0.002, HallProps.mat("knopf", Color(0.62, 0.50, 0.30), 0.4, 0.6), Vector3(FOLDER.x * 0.38, h + 0.001, 0.02))
		HallProps.box(n, Vector3(0.0012, 0.0008, FOLDER.y * 0.5), HallProps.mat("faden", Color(0.85, 0.80, 0.68), 0.9), Vector3(FOLDER.x * 0.38, h + 0.0012, 0.07), Vector3(0, 0.08, 0))
		var sig := HallProps.box(n, Vector3(0.018, 0.004, 0.012), HallProps.mat("reiter_leer", Color(0.6, 0.6, 0.6), 0.35, 0.5), Vector3(-FOLDER.x * 0.3, h + 0.002, -FOLDER.y * 0.5 + 0.004))
		sig.name = "Signalreiter"
		_folders.append({node = n, page = i, base = Transform3D()})


func _flat_label(parent: Node3D, text: String, pos: Vector3, size: int, px: float, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = PeriodTheme.head_font()
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.position = pos
	l.rotation = Vector3(-PI * 0.5, 0, 0)
	parent.add_child(l)
	return l


## Registerlaschen am rechten Rand der offenen Mappe (eine je Blatt) mit Signalreiter.
func _build_tabs() -> void:
	for t in _tabs:
		(t.node as Node).queue_free()
	_tabs.clear()
	var pages: Array = panel.akte.sheet.get("pages", []) if panel.akte != null else []
	var n := pages.size()
	if n <= 1:
		return
	var span := PAGE.y - 0.03
	var th := minf(span / n, 0.075)
	for i in n:
		var node := Node3D.new()
		node.name = "Lasche_%d" % i
		spread.add_child(node)
		var z := -span * 0.5 + th * (i + 0.5)
		var w := 0.034
		var x := PAGE.x + 0.004 + w * 0.5 - 0.004
		node.position = Vector3(x, 0.0122, z)
		var m := HallProps.mat("lasche_%d" % i, Color("d9c596"), 0.9)
		HallProps.box(node, Vector3(w, 0.0008, th - 0.004), m, Vector3.ZERO)
		var lb := _flat_label(node, String(pages[i]), Vector3(0.002, 0.0006, 0), 30, 0.00024, DeskPaper.INK)
		lb.rotation = Vector3(-PI * 0.5, 0, -PI * 0.5)
		lb.width = (th - 0.008) / 0.00024
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var sig := HallProps.box(node, Vector3(0.008, 0.003, 0.012), HallProps.mat("reiter_leer", Color(0.6, 0.6, 0.6), 0.35, 0.5), Vector3(w * 0.5 - 0.002, 0.001, -th * 0.5 + 0.01))
		sig.name = "Signalreiter"
		_tabs.append({node = node, page = i, rect = Rect2(x - w * 0.5, z - th * 0.5, w, th)})


## Geschlossene Mappen fächerförmig vor dem Bediener; die gewählte hebt sich (8 mm) und dreht leicht ins Licht.
func _layout_folders() -> void:
	var n := _folders.size()
	var pilots := wp.place_id == Workplaces.PILOTS
	var step := minf(0.17, 0.78 / maxf(n, 1))
	for i in n:
		var f: Dictionary = _folders[i]
		var x := (i - (n - 1) * 0.5) * step
		var t := Transform3D(Basis(Vector3.UP, 0.05 * (i - (n - 1) * 0.5) * (-1.0 if i % 2 == 0 else 0.6)),
			Vector3(x, (0.9 if pilots else top_y) + i * 0.0002, -0.30 if pilots else 0.11))
		if pilots:
			t.basis = Basis(Vector3.UP, 0.0).rotated(Vector3.UP, 0.0)
		f.base = t
		var hov := i == sel and level == 1
		(f.node as Node3D).transform = t.translated_local(Vector3(0, 0.014 if hov else 0.0, 0.035 if hov else 0.0)) \
			.rotated_local(Vector3.RIGHT, -0.05 if hov else 0.0)
		(f.node as Node3D).visible = level == 1


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 20
	_hud.name = "Tastenhinweise"
	add_child(_hud)
	var box := VBoxContainer.new()
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 32
	box.offset_top = -64
	box.offset_bottom = -14
	box.offset_right = 1200
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(box)
	_hint = Label.new()
	_keys = Label.new()
	var f := load("res://ui/combat/fonts/Inter-Medium.otf") as Font
	for l in [_hint, _keys]:
		l.add_theme_font_override("font", f)
		l.add_theme_color_override("font_color", Color(1, 0.97, 0.9, 0.92))
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
		l.add_theme_constant_override("shadow_offset_x", 1)
		l.add_theme_constant_override("shadow_offset_y", 1)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	_hint.add_theme_font_size_override("font_size", 15)
	_keys.add_theme_font_size_override("font_size", 14)
	_keys.add_theme_color_override("font_color", Color(1, 0.97, 0.9, 0.7))


## Tastenhinweise je Ebene (eine Zeile) und die Erklärzeile der markierten Stelle.
func hud_text() -> Array:
	var pages: Array = panel.akte.sheet.get("pages", []) if panel.akte != null else []
	if level == 1:
		var nm := String(pages[sel]) if sel < pages.size() else ""
		return ["Mappe „%s“" % nm, "E / Enter / A  aufschlagen     ← →  andere Mappe     Esc / B  aufstehen"]
	var k := "↑ ↓  Stelle     Enter / A  ausführen     Bild↑↓ / LB RB  Register     Esc / B  zuklappen"
	if panel.keybar != null and panel.keybar.compare:
		k += "     V / X  zum Vergleich daneben"
	if panel.has_map():
		k += "     + − / LT RT  näher     ⇧ Pfeile / R-Stick  schieben"
	return [panel.keybar.hint if panel.keybar != null else "", k]


# --- Ebenen und Kamera ------------------------------------------------------------------------------------------

## Tischübersicht (Ebene 1): sitzend vor dem Pult.
func overview_pose() -> Transform3D:
	if wp.place_id == Workplaces.PILOTS:
		var e := Vector3(0, 1.42, 0.55)
		return Transform3D(Basis.looking_at(Vector3(0, 0.98, -0.22) - e, Vector3.UP), e)
	var eye := Vector3(0, top_y + 0.60, 0.92)
	return Transform3D(Basis.looking_at(Vector3(0, top_y, -0.02) - eye, Vector3.UP), eye)


## Aufgeschlagen (Ebene 2): steil von oben auf die Doppelseite, Schrift bleibt gerade.
func open_pose() -> Transform3D:
	var st := spread_pose()
	# Doppelseite füllt ≈ 90 % der Bildhöhe (Schrift ≈ 1:1 zum Papierbild); unten bleibt Platz für die Tastenzeile
	var c := st.origin + st.basis * Vector3(0.012, 0, 0.028)
	var up := st.basis.y
	var toward := st.basis.z
	var d := (SPREAD.y * 0.5) / tan(deg_to_rad(46.0 * 0.5)) / 0.9
	var eye := c + up * d + toward * 0.025
	return Transform3D(Basis.looking_at(c - eye, -st.basis.z if absf(up.dot(Vector3.UP)) > 0.99 else Vector3.UP), eye)


func camera_pose() -> Transform3D:
	return open_pose() if level == 2 else overview_pose()


func _move_camera(dur := CAM_S) -> void:
	if wp.camera == null:
		return
	_cam_from = wp.camera.transform
	_cam_t = 0.0
	_cam_dur = dur


## Kamera ab der Übergabe durch den Arbeitsplatz (nach dem Schwenk vom Spielerblick).
func begin(from: Transform3D) -> void:
	if wp.camera != null:
		wp.camera.transform = from
	_move_camera(0.7)


## Mappe aufschlagen (Ebene 2). i = Blatt (-1 = die gewählte).
func open_object(i := -1) -> void:
	if i >= 0:
		sel = clampi(i, 0, maxi(_folders.size() - 1, 0))
	if panel.akte != null and (panel.akte.sheet.get("pages", []) as Array).size() > 0:
		panel.select_page(sel)
	level = 2
	spread.visible = true
	_open_dir = 1.0
	_move_camera()
	panel.focus_first()
	_layout_folders()
	level_changed.emit(level)
	if _read_light != null:
		_read_light.visible = true


## Zurück auf den Tisch (Ebene 1): Mappe klappt zu, Kamera hebt sich.
func back_to_desk() -> void:
	if level != 2:
		return
	if panel.akte != null and not panel.akte.carry.is_empty():
		panel.akte.carry = {}
		panel.akte.queue_redraw()
		return
	level = 1
	_open_dir = -1.0
	if _read_light != null:
		_read_light.visible = false
	_move_camera()
	_layout_folders()
	level_changed.emit(level)


## Sofort in eine Ebene (Tests, Bilder): ohne Animation.
func snap() -> void:
	_open_k = 1.0 if level == 2 else 0.0
	_open_dir = 0.0
	_pivot.rotation.z = (1.0 - _open_k) * PI
	spread.visible = level == 2
	if _read_light != null:
		_read_light.visible = level == 2
	if _lamp != null and is_instance_valid(_lamp):
		_lamp.light_energy = _lamp_energy * (0.07 if level == 2 else 0.6)
	_cam_t = -1.0
	if wp.camera != null:
		wp.camera.transform = camera_pose()
	_layout_folders()


func _process(dt: float) -> void:
	if wp == null or panel == null:
		return
	if _open_dir != 0.0:
		_open_k = clampf(_open_k + _open_dir * dt / OPEN_S, 0.0, 1.0)
		var e := _open_k * _open_k * (3.0 - 2.0 * _open_k)
		_pivot.rotation.z = (1.0 - e) * PI
		if _open_k <= 0.0 or _open_k >= 1.0:
			_open_dir = 0.0
			spread.visible = _open_k > 0.0
			_layout_folders()
	if _cam_t >= 0.0 and wp.camera != null:
		_cam_t = minf(1.0, _cam_t + dt / _cam_dur)
		var k := _cam_t * _cam_t * (3.0 - 2.0 * _cam_t)
		wp.camera.transform = _cam_from.interpolate_with(camera_pose(), k)
		wp.camera.fov = lerpf(wp.camera.fov, 46.0 if level == 2 else 52.0, k)
		if _cam_t >= 1.0:
			_cam_t = -1.0
	# Auf dem offenen Papier ist immer etwas markiert (Fokus kann beim Neuaufbau verloren gehen)
	if level == 2 and vp.gui_get_focus_owner() == null:
		panel.focus_first()
	# Blatt gewechselt (Bild↑↓, Reiter, Laufzettel-Sprung)? Mappe und Laschen nachführen.
	if panel.akte != null and level == 2 and panel.akte.page != sel:
		sel = panel.akte.page
		_layout_folders()
	_update_signals()
	var t := hud_text()
	if _hint.text != String(t[0]):
		_hint.text = String(t[0])
	if _keys.text != String(t[1]):
		_keys.text = String(t[1])
	if _minis != null:
		_minis.sync()
	# Tischlampe: am Tisch volles Licht (Stimmung), über der offenen Mappe gedimmt – sonst brennt der Kegel die
	# Schrift aus; das Leselicht übernimmt (gleichmäßig über die Doppelseite)
	if _lamp != null and is_instance_valid(_lamp):
		var want := _lamp_energy * (0.07 if level == 2 else 0.6)
		_lamp.light_energy = lerpf(_lamp.light_energy, want, clampf(dt * 6.0, 0.0, 1.0))


func _update_signals() -> void:
	if panel.akte == null:
		return
	var sheet := panel.akte.sheet
	var pages: Array = sheet.get("pages", [])
	var sig := "%d|%d" % [pages.size(), sel]
	var cols: Array = []
	for i in pages.size():
		var c := DeskPaper.page_signal(wp.place_id, sheet, i, wp.nation_id)
		cols.append(c)
		sig += "|" + c.to_html()
	if sig == _page_sig:
		return
	if pages.size() != _tabs.size() and pages.size() > 1:
		_build_tabs()
	_page_sig = sig
	for i in _tabs.size():
		var t: Dictionary = _tabs[i]
		var on := i == sel
		var node := t.node as Node3D
		var base := node.get_child(0) as MeshInstance3D
		base.material_override = HallProps.mat("lasche_an" if on else "lasche_%d" % i, Color("f1ead8") if on else Color("d9c596"), 0.9)
		node.position.x = PAGE.x + 0.004 + 0.013 + (0.006 if on else 0.0)
		_color_sig(node.get_node("Signalreiter"), cols[i] if i < cols.size() else Color(0, 0, 0, 0))
	for f in _folders:
		var c2: Color = cols[f.page] if int(f.page) < cols.size() else Color(0, 0, 0, 0)
		_color_sig((f.node as Node).get_node("Signalreiter"), c2)


func _color_sig(n: Node, c: Color) -> void:
	var mi := n as MeshInstance3D
	if mi == null:
		return
	mi.visible = c.a > 0.0
	if c.a > 0.0:
		mi.material_override = HallProps.mat("reiter_" + c.to_html(), c, 0.35, 0.5)


# --- Eingabe ----------------------------------------------------------------------------------------------------

## Vom Arbeitsplatz (Workplace._input, Root-Viewport): true = verbraucht.
func handle_input(ev: InputEvent) -> bool:
	if ev is InputEventMouse:
		return _mouse(ev as InputEventMouse)
	if level == 1:
		return _desk_input(ev)
	if _is_back(ev):
		if panel.akte != null and not panel.akte.carry.is_empty():
			vp.push_input(ev)
		else:
			back_to_desk()
		return true
	vp.push_input(ev)
	return true


static func _is_back(ev: InputEvent) -> bool:
	return (ev is InputEventKey and ev.pressed and not ev.echo and (ev as InputEventKey).keycode == KEY_ESCAPE) \
		or (ev is InputEventJoypadButton and ev.pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_B)


func _desk_input(ev: InputEvent) -> bool:
	var d := 0
	var go := false
	if ev is InputEventKey and ev.pressed:
		match (ev as InputEventKey).keycode:
			KEY_LEFT, KEY_A: d = -1
			KEY_RIGHT, KEY_D: d = 1
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E: go = not ev.echo
			KEY_ESCAPE:
				if not ev.echo:
					wp.close()
				return true
	elif ev is InputEventJoypadButton and ev.pressed:
		match (ev as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER: d = -1
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER: d = 1
			JOY_BUTTON_A: go = true
			JOY_BUTTON_B:
				wp.close()
				return true
	if d != 0 and not _folders.is_empty():
		sel = posmod(sel + d, _folders.size())
		_layout_folders()
	elif go:
		open_object(sel)
	return true


## Maus: Strahl aus der Pultkamera. Ebene 1 → Mappe zeigen/anklicken; Ebene 2 → Registerlasche oder Papier
## (Ereignis mit Papier-Koordinaten in den SubViewport).
func _mouse(ev: InputEventMouse) -> bool:
	var cam := wp.camera
	if cam == null or not cam.is_inside_tree():
		return true
	var o := cam.project_ray_origin(ev.position)
	var dir := cam.project_ray_normal(ev.position)
	var click := ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
		and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if level == 1:
		var hit := _folder_at(o, dir)
		if hit >= 0 and hit != sel:
			sel = hit
			_layout_folders()
		if click and hit >= 0:
			open_object(hit)
		return true
	if _open_k < 1.0:
		return true
	var inv := spread.global_transform.affine_inverse()
	var lo := inv * o
	var ld := (inv.basis * dir).normalized()
	if absf(ld.y) < 1e-5:
		return true
	var t := (0.0118 - lo.y) / ld.y
	var p := lo + ld * t
	if click:
		for tb in _tabs:
			if (tb.rect as Rect2).has_point(Vector2(p.x, p.z)):
				panel.select_page(int(tb.page))
				return true
		var b := ev as InputEventMouseButton
		if absf(p.x) > PAGE.x + 0.06 or absf(p.z) > PAGE.y * 0.5 + 0.06:
			back_to_desk()                # neben die Mappe geklickt: zuklappen
			return true
	var u := clampf((p.x + PAGE.x) / (2.0 * PAGE.x), 0.0, 1.0)
	var v := clampf((p.z + PAGE.y * 0.5) / PAGE.y, 0.0, 1.0)
	var e := ev.duplicate() as InputEventMouse
	var px := Vector2(u * vp.size.x, v * vp.size.y)
	e.position = px
	e.global_position = px
	if e is InputEventMouseMotion:
		var scale := vp.size.y / maxf(cam.get_viewport().get_visible_rect().size.y * 0.8, 1.0)
		(e as InputEventMouseMotion).relative = (ev as InputEventMouseMotion).relative * scale
	vp.push_input(e, true)
	return true


func _folder_at(o: Vector3, dir: Vector3) -> int:
	var best := -1
	var best_t := INF
	for f in _folders:
		var n := f.node as Node3D
		if not n.visible:
			continue
		var inv := n.global_transform.affine_inverse()
		var lo := inv * o
		var ld := inv.basis * dir
		if absf(ld.y) < 1e-6:
			continue
		var t := (0.012 - lo.y) / ld.y
		if t <= 0.0 or t >= best_t:
			continue
		var p := lo + ld * t
		if absf(p.x) <= FOLDER.x * 0.5 and absf(p.z) <= FOLDER.y * 0.5:
			best = int(f.page)
			best_t = t
	return best


## Papier-Pixel (SubViewport) → Punkt der Doppelseite (spread-lokal); für Miniaturen auf dem Lageplan.
func paper_to_local(px: Vector2) -> Vector3:
	var u := px.x / vp.size.x
	var v := px.y / vp.size.y
	return Vector3(-PAGE.x + u * 2.0 * PAGE.x, 0.0118, -PAGE.y * 0.5 + v * PAGE.y)
