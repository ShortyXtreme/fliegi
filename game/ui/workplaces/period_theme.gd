class_name PeriodTheme
extends RefCounted
## Zeitstil der späten 1930er für Tisch-/Arbeitsplatz-Oberflächen (aus TableView herausgelöst, Gefechtsstand):
## Vordrucke (Papier), Notiz- und Widerruf-Zettel, Karteireiter, Aktenmappe (Manila), Stempel, Karteikarte,
## Kreidetafel (Slate/Chalk). Text dunkle Tinte auf Papier (Kontrast > 7:1).

const INK := Color(0.15, 0.11, 0.07)
const RED_INK := Color(0.62, 0.12, 0.08)
const PAPER := Color(0.96, 0.93, 0.85)
const MANILA := Color(0.80, 0.69, 0.48)
const MANILA_DARK := Color(0.66, 0.55, 0.36)
const NOTE := Color(0.98, 0.91, 0.52)
const SLIP := Color(0.97, 0.86, 0.84)
const HEAD_FONT := "res://ui/theme/fonts/Oswald-Variable.ttf"


static func head_font() -> Font:
	return load(HEAD_FONT) if ResourceLoader.exists(HEAD_FONT) else null


static func make(_font_head: Font = null) -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	var ink := INK
	t.set_color("font_color", "Label", ink)
	# Vordruck-Knopf (Befehl)
	var form := sb(PAPER, Color(0.45, 0.38, 0.28), 1, 2)
	form.content_margin_left = 34
	form.content_margin_right = 10
	form.content_margin_top = 6
	form.content_margin_bottom = 6
	form.shadow_color = Color(0, 0, 0, 0.18)
	form.shadow_size = 2
	form.shadow_offset = Vector2(1, 2)
	var form_h: StyleBoxFlat = form.duplicate()
	form_h.bg_color = Color(1.0, 0.98, 0.91)
	form_h.border_color = ink
	form_h.set_border_width_all(2)
	var form_p: StyleBoxFlat = form.duplicate()
	form_p.bg_color = Color(0.88, 0.84, 0.74)
	var focus := sb(Color(0, 0, 0, 0), RED_INK, 3, 3)
	focus.draw_center = false
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	for k in ["Button", "OptionButton"]:
		t.set_stylebox("normal", k, form)
		t.set_stylebox("hover", k, form_h)
		t.set_stylebox("pressed", k, form_p)
		t.set_stylebox("hover_pressed", k, form_p)
		t.set_stylebox("focus", k, focus)
		t.set_stylebox("disabled", k, form)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, k, ink)
		t.set_color("font_disabled_color", k, Color(ink, 0.45))
	var opt: StyleBoxFlat = form.duplicate()
	opt.content_margin_left = 10
	t.set_stylebox("normal", "OptionButton", opt)
	# Notizzettel (KI-Vorschlag) und Widerruf-Zettel
	for v in [["NoteButton", NOTE], ["SlipButton", SLIP]]:
		t.set_type_variation(v[0], "Button")
		var n: StyleBoxFlat = form.duplicate()
		n.bg_color = v[1]
		n.border_color = Color(v[1]).darkened(0.35)
		var nh: StyleBoxFlat = n.duplicate()
		nh.bg_color = Color(v[1]).lightened(0.15)
		nh.border_color = ink
		nh.set_border_width_all(2)
		t.set_stylebox("normal", v[0], n)
		t.set_stylebox("hover", v[0], nh)
		t.set_stylebox("pressed", v[0], nh)
	# Karteireiter der Mappe
	t.set_type_variation("FolderTab", "Button")
	var tab := sb(MANILA_DARK, Color(0.42, 0.33, 0.20), 1, 0)
	tab.corner_radius_top_left = 9
	tab.corner_radius_top_right = 9
	tab.border_width_bottom = 0
	tab.content_margin_left = 10
	tab.content_margin_right = 26
	tab.content_margin_top = 5
	tab.content_margin_bottom = 7
	var tab_on: StyleBoxFlat = tab.duplicate()
	tab_on.bg_color = MANILA
	tab_on.border_width_top = 3
	tab_on.border_color = Color(0.42, 0.33, 0.20)
	var tab_h: StyleBoxFlat = tab.duplicate()
	tab_h.bg_color = MANILA_DARK.lightened(0.12)
	t.set_stylebox("normal", "FolderTab", tab)
	t.set_stylebox("hover", "FolderTab", tab_h)
	t.set_stylebox("pressed", "FolderTab", tab_on)
	t.set_stylebox("hover_pressed", "FolderTab", tab_on)
	t.set_font_size("font_size", "FolderTab", 15)
	if _font_head != null:
		t.set_font("font", "FolderTab", _font_head)
	t.set_type_variation("TabWho", "Label")
	t.set_font_size("font_size", "TabWho", 11)
	t.set_color("font_color", "TabWho", RED_INK)
	# Mappe
	t.set_type_variation("Folder", "PanelContainer")
	var folder := sb(MANILA, Color(0.42, 0.33, 0.20), 2, 3)
	folder.content_margin_left = 14
	folder.content_margin_right = 12
	folder.content_margin_top = 12
	folder.content_margin_bottom = 12
	folder.shadow_color = Color(0, 0, 0, 0.45)
	folder.shadow_size = 10
	folder.shadow_offset = Vector2(3, 5)
	t.set_stylebox("panel", "Folder", folder)
	t.set_type_variation("RoleTitle", "Label")
	t.set_font_size("font_size", "RoleTitle", 24)
	t.set_color("font_color", "RoleTitle", ink)
	t.set_type_variation("RoleStatus", "Label")
	t.set_font_size("font_size", "RoleStatus", 15)
	t.set_color("font_color", "RoleStatus", RED_INK)
	t.set_type_variation("Hint", "Label")
	t.set_font_size("font_size", "Hint", 13)
	t.set_color("font_color", "Hint", Color(ink, 0.82))
	t.set_type_variation("GroupHead", "Label")
	t.set_font_size("font_size", "GroupHead", 14)
	t.set_color("font_color", "GroupHead", RED_INK)
	if _font_head != null:
		t.set_font("font", "GroupHead", _font_head)
		t.set_font("font", "StampButton", _font_head)
	t.set_type_variation("Info", "Label")
	t.set_font_size("font_size", "Info", 13)
	t.set_color("font_color", "Info", Color(ink, 0.9))
	# Stempel-Knopf (Übernehmen/Abgeben, Schließen)
	t.set_type_variation("StampButton", "Button")
	var stb := sb(Color(0.93, 0.88, 0.76), RED_INK, 2, 2)
	stb.content_margin_left = 12
	stb.content_margin_right = 12
	stb.content_margin_top = 3
	stb.content_margin_bottom = 3
	var stb_h: StyleBoxFlat = stb.duplicate()
	stb_h.bg_color = Color(1.0, 0.95, 0.85)
	stb_h.set_border_width_all(3)
	t.set_stylebox("normal", "StampButton", stb)
	t.set_stylebox("hover", "StampButton", stb_h)
	t.set_stylebox("pressed", "StampButton", stb_h)
	t.set_font_size("font_size", "StampButton", 16)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "StampButton", RED_INK)
	# Karteikarte
	t.set_type_variation("IndexCard", "PanelContainer")
	var card := sb(Color(0.99, 0.98, 0.94), Color(0.55, 0.5, 0.42), 1, 2)
	card.border_width_top = 4
	card.border_color = Color(0.70, 0.20, 0.18)
	card.content_margin_left = 12
	card.content_margin_right = 12
	card.content_margin_top = 8
	card.content_margin_bottom = 10
	card.shadow_color = Color(0, 0, 0, 0.4)
	card.shadow_size = 6
	card.shadow_offset = Vector2(2, 4)
	t.set_stylebox("panel", "IndexCard", card)
	t.set_type_variation("CardText", "Label")
	t.set_font_size("font_size", "CardText", 14)
	t.set_color("font_color", "CardText", ink)
	# Stempelabdruck
	t.set_type_variation("Stamp", "Label")
	var stamp := sb(Color(0, 0, 0, 0), Color(0.75, 0.1, 0.08, 0.9), 4, 4)
	stamp.draw_center = false
	stamp.content_margin_left = 14
	stamp.content_margin_right = 14
	stamp.content_margin_top = 2
	stamp.content_margin_bottom = 2
	t.set_stylebox("normal", "Stamp", stamp)
	t.set_font_size("font_size", "Stamp", 28)
	t.set_color("font_color", "Stamp", Color(0.75, 0.1, 0.08, 0.92))
	# Bildlauf schmal und braun
	var grab := sb(Color(0.45, 0.33, 0.2, 0.8), Color(0, 0, 0, 0), 0, 3)
	grab.content_margin_left = 4
	grab.content_margin_right = 4
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)
	var track := sb(Color(0.5, 0.4, 0.25, 0.2), Color(0, 0, 0, 0), 0, 3)
	track.content_margin_left = 4
	track.content_margin_right = 4
	t.set_stylebox("scroll", "VScrollBar", track)
	var hs := StyleBoxLine.new()
	hs.color = Color(0.42, 0.33, 0.20, 0.7)
	hs.thickness = 2
	t.set_stylebox("separator", "HSeparator", hs)
	# Gefechtsstand: Kreidetafel (Schiefer im Holzrahmen) und Kreideschrift
	t.set_type_variation("Slate", "PanelContainer")
	var slate := sb(Color(0.16, 0.22, 0.19), Color(0.40, 0.27, 0.14), 8, 3)
	slate.content_margin_left = 18
	slate.content_margin_right = 16
	slate.content_margin_top = 14
	slate.content_margin_bottom = 14
	slate.shadow_color = Color(0, 0, 0, 0.45)
	slate.shadow_size = 8
	slate.shadow_offset = Vector2(3, 4)
	t.set_stylebox("panel", "Slate", slate)
	t.set_type_variation("Chalk", "Label")
	t.set_font_size("font_size", "Chalk", 16)
	t.set_color("font_color", "Chalk", Color(0.93, 0.93, 0.88))
	t.set_type_variation("ChalkHead", "Label")
	t.set_font_size("font_size", "ChalkHead", 24)
	t.set_color("font_color", "ChalkHead", Color(0.98, 0.95, 0.80))
	if _font_head != null:
		t.set_font("font", "ChalkHead", _font_head)
	return t


static func sb(bg: Color, edge: Color, bw: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	return s
