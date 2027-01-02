class_name DeskStyle
extends RefCounted
## M4.13 Büro 3D (Richtung A „Registratur“): Feinschliff des Pult-Themes für die Doppelseite auf dem echten Papier.
## Keine gezeichneten Mappen/Kästen mehr – Vordrucke sind dünn umrandete Formularzeilen, Gruppen kleine Oswald-Köpfe
## in Satzschreibung, Markierung (Fokus) mit dem Kopierstift (Violett), Stempel in Rot. Schrift: Inter für Text.

const BODY := "res://ui/combat/fonts/Inter-Medium.otf"
const BOLD := "res://ui/combat/fonts/Inter-SemiBold.otf"

static var _body: Font = null
static var _bold: Font = null


static func body_font() -> Font:
	if _body == null and ResourceLoader.exists(BODY):
		_body = load(BODY)
	return _body


static func bold_font() -> Font:
	if _bold == null and ResourceLoader.exists(BOLD):
		_bold = load(BOLD)
	return _bold


static func _sb(bg: Color, border: Color, bw := 1, pad := Vector4(12, 7, 10, 7)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	return s


static func apply(t: Theme) -> void:
	var ink := DeskPaper.INK
	t.default_font = body_font()
	t.default_font_size = 15
	t.set_stylebox("panel", "Folder", StyleBoxEmpty.new())
	# Vordruck: Formularzeile, nur feine Linie; Maus darüber leicht heller; Fokus = Kopierstift-Rahmen
	var form := _sb(Color(1, 1, 1, 0.18), Color(ink, 0.45))
	var form_h := _sb(Color(1, 1, 1, 0.42), Color(ink, 0.8))
	var focus := _sb(Color(0, 0, 0, 0), DeskPaper.MARK, 2)
	focus.draw_center = false
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	for k in ["Button", "NoteButton", "SlipButton"]:
		t.set_stylebox("normal", k, form)
		t.set_stylebox("hover", k, form_h)
		t.set_stylebox("pressed", k, form_h)
		t.set_stylebox("hover_pressed", k, form_h)
		t.set_stylebox("disabled", k, form)
		t.set_stylebox("focus", k, focus)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, k, ink)
	var note := _sb(Color(0.98, 0.93, 0.62, 0.85), Color(ink, 0.35))
	t.set_stylebox("normal", "NoteButton", note)
	var stamp := _sb(Color(0, 0, 0, 0), Color(DeskPaper.RED, 0.8), 2)
	t.set_stylebox("normal", "StampButton", stamp)
	t.set_stylebox("hover", "StampButton", _sb(Color(DeskPaper.RED, 0.08), DeskPaper.RED, 2))
	t.set_stylebox("focus", "StampButton", focus)
	t.set_font_size("font_size", "GroupHead", 15)
	t.set_color("font_color", "GroupHead", Color(ink, 0.7))
	t.set_color("font_color", "Stamp", Color(DeskPaper.RED, 0.9))
