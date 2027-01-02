class_name BueroDraw
extends RefCounted
## M4.13: gemeinsame Zeichenhilfen der Pult-Oberfläche (Kopfleiste, Reiter, Detailkarte, Tastenleiste): Farben des
## Zeitstils, Umbruch und Kürzen nach echter Schriftbreite, Trendpfeile als Dreiecke (keine Sonderzeichen nötig).

const INK := Color(0.114, 0.137, 0.188)
const INK_SOFT := Color(0.114, 0.137, 0.188, 0.68)
const PAPER := Color(0.965, 0.945, 0.885)
const MANILA := Color(0.80, 0.69, 0.48)
const MANILA_DARK := Color(0.62, 0.51, 0.33)
const WOOD := Color(0.30, 0.21, 0.13)
const RED := Color(0.64, 0.15, 0.11)
const GREEN := Color(0.16, 0.42, 0.18)
const BLUE := Color(0.29, 0.235, 0.56)
const AMBER := Color(0.80, 0.52, 0.06)
const WARN_COLORS := [Color(0.16, 0.42, 0.18), Color(0.80, 0.52, 0.06), Color(0.66, 0.12, 0.08)]

static var _wrap_cache := {}


## Text in Zeilen der Breite max_w (Wortumbruch nach Schriftbreite), gecacht.
static func wrap(font: Font, text: String, size: int, max_w: float) -> PackedStringArray:
	var key := "%d|%s|%d|%d" % [font.get_instance_id() if font != null else 0, text, size, int(max_w)]
	if _wrap_cache.has(key):
		return _wrap_cache[key]
	var out := PackedStringArray()
	if font == null:
		out.append(text)
		return out
	var space := font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	for para in text.split("\n"):
		var line := ""
		var w := 0.0
		for word in para.split(" ", false):
			var ww := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			if line != "" and w + space + ww > max_w:
				out.append(line)
				line = word
				w = ww
			else:
				line = word if line == "" else line + " " + word
				w = ww if w == 0.0 else w + space + ww
		out.append(line)
	if _wrap_cache.size() > 800:
		_wrap_cache.clear()
	_wrap_cache[key] = out
	return out


## Text auf die Breite kürzen („…“ am Ende), wenn nötig.
static func fit(font: Font, text: String, size: int, max_w: float) -> String:
	if font == null or max_w <= 0.0 or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
		return text
	var t := text
	while t.length() > 1 and font.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
		t = t.substr(0, t.length() - 1)
	return t.strip_edges() + "…"


## Trendpfeil: dir 1 = ▲, −1 = ▼, 0 = ►, Mitte p, Größe s.
static func arrow(ci: CanvasItem, p: Vector2, dir: int, col: Color, s := 7.0) -> void:
	var pts: PackedVector2Array
	if dir > 0:
		pts = PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, s * 0.7), p + Vector2(-s, s * 0.7)])
	elif dir < 0:
		pts = PackedVector2Array([p + Vector2(0, s), p + Vector2(s, -s * 0.7), p + Vector2(-s, -s * 0.7)])
	else:
		pts = PackedVector2Array([p + Vector2(s, 0), p + Vector2(-s * 0.7, s * 0.8), p + Vector2(-s * 0.7, -s * 0.8)])
	ci.draw_colored_polygon(pts, col)


## Farbe eines Trends: steigt und das ist gut → grün, steigt und das ist schlecht → rot, gleich → Tinte weich.
static func trend_color(dir: int, up_good: bool) -> Color:
	if dir == 0:
		return INK_SOFT
	return GREEN if (dir > 0) == up_good else RED


## Kleiner Stempel-Kasten mit Text (Tastenleiste, Zustände).
static func chip(ci: CanvasItem, font: Font, pos: Vector2, text: String, size: int, fg: Color, bg: Color, edge: Color) -> float:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 12.0
	var r := Rect2(pos, Vector2(w, size + 10.0))
	ci.draw_rect(r, bg)
	ci.draw_rect(r, edge, false, 1.5)
	ci.draw_string(font, pos + Vector2(6, size + 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, fg)
	return w


## Kennzeichen eines Forschungszustands: Farbe und Kurztext.
static func state_style(state: String) -> Array:
	match state:
		"done":
			return [GREEN, "ERFORSCHT"]
		"running":
			return [BLUE, "LÄUFT"]
		"open":
			return [INK, "VERFÜGBAR"]
	return [Color(0.42, 0.40, 0.37), "GESPERRT"]
