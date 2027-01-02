class_name BueroHeader
extends Control
## M4.13: Kopfleiste des Pults – Name des Arbeitsplatzes, wer ihn führt, und 3–5 Kennzahlen als Karteikärtchen mit
## Trendpfeil (▲ steigt / ▼ fällt / ► gleich; grün = in die gute Richtung) und Warnstreifen (gelb Achtung, rot kritisch).
## Daten: BueroKpis.for_place (nur Anzeige). Maus über einer Kennzahl zeigt ihren Erklärsatz als Tooltip.

var title := ""
var status := ""
var own := false
## [{label, value, trend, up_good, warn, hint}]
var kpis: Array = []
var font_head: Font
var _tiles: Array = []
## M4.13 Büro 3D: auf dem Papier der Mappe – keine Kacheln, nur Titel und Kennzahlen als Ziffern.
var flat := false


func _init() -> void:
	name = "Kopfleiste"
	mouse_filter = Control.MOUSE_FILTER_PASS
	font_head = PeriodTheme.head_font()


func set_data(p_title: String, p_status: String, p_own: bool, p_kpis: Array) -> void:
	title = p_title
	status = p_status
	own = p_own
	kpis = p_kpis
	queue_redraw()


func _get_tooltip(at: Vector2) -> String:
	for t in _tiles:
		if (t[0] as Rect2).has_point(at):
			return String(t[1])
	return ""


func _draw() -> void:
	_tiles.clear()
	var body := get_theme_default_font()
	if flat:
		_draw_flat(body)
		return
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.30))
	draw_rect(r, BueroDraw.MANILA)
	draw_rect(r, BueroDraw.MANILA_DARK, false, 2.0)
	var tw := clampf(size.x * 0.27, 230.0, 330.0)
	draw_string(font_head, Vector2(14, 27), BueroDraw.fit(font_head, title.to_upper(), 24, tw - 20), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, BueroDraw.INK)
	draw_string(body, Vector2(14, 47), BueroDraw.fit(body, status, 13, tw - 20), HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		BueroDraw.RED if own else BueroDraw.INK_SOFT)
	if kpis.is_empty():
		return
	var x0 := tw
	var n := kpis.size()
	var gap := 8.0
	var w := minf((size.x - x0 - 10.0 - gap * (n - 1)) / n, 240.0)
	var x := size.x - 10.0 - n * w - (n - 1) * gap
	for k in kpis:
		var tr := Rect2(Vector2(x, 6), Vector2(w, size.y - 12))
		_tile(tr, k, body)
		_tiles.append([tr, String(k.get("hint", ""))])
		x += w + gap


func _tile(r: Rect2, k: Dictionary, body: Font) -> void:
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.14))
	draw_rect(r, BueroDraw.PAPER)
	var warn := clampi(int(k.get("warn", 0)), 0, 2)
	if warn > 0:
		draw_rect(Rect2(r.position, Vector2(6, r.size.y)), BueroDraw.WARN_COLORS[warn])
	draw_rect(r, Color(BueroDraw.INK, 0.35), false, 1.0)
	draw_string(body, r.position + Vector2(12, 15), BueroDraw.fit(body, String(k.label).to_upper(), 11, r.size.x - 20), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, BueroDraw.INK_SOFT)
	var vcol := BueroDraw.RED if warn == 2 else BueroDraw.INK
	var val := BueroDraw.fit(font_head, String(k.value), 19, r.size.x - 38)
	draw_string(font_head, r.position + Vector2(12, r.size.y - 8), val, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, vcol)
	var dir := int(k.get("trend", 0))
	BueroDraw.arrow(self, Vector2(r.end.x - 14, r.position.y + r.size.y * 0.62), dir, BueroDraw.trend_color(dir, bool(k.get("up_good", true))), 6.0)


## Richtung A: links Platz (Oswald) und wer führt, rechts die Kennzahlen als große Ziffer mit kleinem Wort darunter,
## Warnung färbt nur die Ziffer (Rot kritisch, Bernstein Achtung), Trend als kleines Dreieck.
func _draw_flat(body: Font) -> void:
	var ink := DeskPaper.INK
	draw_string(font_head, Vector2(0, 26), BueroDraw.fit(font_head, title, 26, size.x * 0.5), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
	draw_string(body, Vector2(0, 26), BueroDraw.fit(body, status, 13, size.x * 0.48), HORIZONTAL_ALIGNMENT_RIGHT, size.x, 13,
		DeskPaper.MARK if own else DeskPaper.INK_SOFT)
	draw_line(Vector2(0, 36), Vector2(size.x, 36), ink, 1.5)
	var n := kpis.size()
	if n == 0:
		return
	var kw := size.x / n
	var x := 0.0
	for k in kpis:
		var warn := clampi(int(k.get("warn", 0)), 0, 2)
		var col: Color = [ink, BueroDraw.AMBER, DeskPaper.RED][warn]
		var fs := 24
		while fs > 14 and font_head.get_string_size(String(k.value), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > kw - 22:
			fs -= 1
		var v := BueroDraw.fit(font_head, String(k.value), fs, kw - 18)
		draw_string(font_head, Vector2(x, 68), v, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		var dir := int(k.get("trend", 0))
		if dir != 0:
			var vw := font_head.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			BueroDraw.arrow(self, Vector2(x + vw + 9, 60), dir, BueroDraw.trend_color(dir, bool(k.get("up_good", true))), 4.5)
		draw_string(body, Vector2(x, 86), BueroDraw.fit(body, String(k.label), 12, kw - 8), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DeskPaper.INK_SOFT)
		_tiles.append([Rect2(x, 40, kw, size.y - 40), String(k.get("hint", ""))])
		x += kw
