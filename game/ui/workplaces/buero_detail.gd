class_name BueroDetail
extends Control
## M4.13: Detail-/Vergleichskarte rechts oben am Pult (Karteikarte auf der Mappe). Zeigt das markierte Feld:
##  * {kind: &"research", card, compare}: Forschungskarte mit großer Skizze, Zustand, Kosten/Dauer, Voraussetzungen,
##    Fortschritt, „BESSER ▲“ (grün) und „SCHLECHTER ▼“ (rot) mit Zahlen; mit angeheftetem Vergleich zwei Spalten
##    (die bessere Zahl grün unterstrichen).
##  * {kind: &"lines", title, sub, lines}: Überschrift und kurze Zeilen (Lagemeldung, Kolonne, Ziel …).
## Reine Anzeige (die Daten liefert die Betriebsakte bzw. das Panel).

var detail := {}
var font_head: Font
var font_type: Font
## M4.13 Büro 3D: direkt auf dem Papier der Mappe (Richtung A) – große Karteikarte mit Schriftfeld, Vergleich als zwei
## Karten nebeneinander.
var flat := false


func _init() -> void:
	name = "Detail"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	font_head = PeriodTheme.head_font()


func set_detail(d: Dictionary) -> void:
	if d.hash() == detail.hash():
		return
	detail = d
	queue_redraw()


func _draw() -> void:
	var body := get_theme_default_font()
	if flat:
		DeskCard.draw_detail(self, detail, size, font_head, body)
		return
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.28))
	draw_rect(r, Color(0.99, 0.98, 0.94))
	draw_line(Vector2(0, 40), Vector2(size.x, 40), Color(BueroDraw.RED, 0.55), 1.0)
	for k in int((size.y - 60.0) / 22.0):
		draw_line(Vector2(8, 62 + k * 22), Vector2(size.x - 8, 62 + k * 22), Color(BueroDraw.BLUE, 0.08), 1.0)
	draw_rect(r, Color(BueroDraw.INK, 0.35), false, 1.0)
	match StringName(detail.get("kind", &"")):
		&"research":
			if not (detail.get("compare", {}) as Dictionary).is_empty():
				_compare(body)
			else:
				_research(body)
		_:
			_lines(body)


func _head(text: String, sub: String, body: Font) -> float:
	draw_string(font_head, Vector2(12, 29), BueroDraw.fit(font_head, text.to_upper(), 21, size.x - 24), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, BueroDraw.INK)
	var y := 58.0
	if sub != "":
		for l in BueroDraw.wrap(body, sub, 14, size.x - 24).slice(0, 2):
			draw_string(body, Vector2(12, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BueroDraw.INK_SOFT)
			y += 19.0
		y += 4.0
	return y


func _lines(body: Font) -> void:
	var y := _head(String(detail.get("title", "Lage")), String(detail.get("sub", "")), body)
	for l in detail.get("lines", []):
		var col := BueroDraw.INK
		var t := String(l)
		if t.begins_with("!"):
			col = BueroDraw.RED
			t = t.substr(1)
		var parts := BueroDraw.wrap(body, t, 14, size.x - 40)
		for k in parts.size():
			if y > size.y - 8.0:
				return
			if k == 0:
				draw_circle(Vector2(18, y - 5), 2.5, col)
			draw_string(body, Vector2(28, y), parts[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
			y += 19.0
		y += 3.0


func _research(body: Font) -> void:
	var c: Dictionary = detail.get("card", {})
	if c.is_empty():
		return
	draw_string(font_head, Vector2(12, 29), BueroDraw.fit(font_head, String(c.name).to_upper(), 21, size.x - 140), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, BueroDraw.INK)
	var st := BueroDraw.state_style(String(c.state))
	var sw := font_head.get_string_size(String(st[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 14.0
	draw_set_transform(Vector2(size.x - sw - 14, 10), deg_to_rad(-4.0))
	draw_rect(Rect2(Vector2.ZERO, Vector2(sw, 24)), st[0], false, 2.0)
	draw_string(font_head, Vector2(7, 18), String(st[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, st[0])
	draw_set_transform(Vector2.ZERO)
	# Skizze und Kennwerte
	var sk := Rect2(Vector2(12, 50), Vector2(96, 72))
	draw_rect(sk, Color(0.16, 0.27, 0.48))
	draw_rect(sk.grow(-3), Color(0.92, 0.94, 0.98, 0.7), false, 1.0)
	ResearchSketch.draw(self, sk.grow(-8), StringName(c.sketch), Color(0.92, 0.94, 0.98), 1.6)
	var x := 120.0
	var y := 66.0
	var dur := ("≈ %d min" % int(c.minutes)) if int(c.minutes) >= 0 else ("erforscht" if String(c.state) == "done" else "Institut steht")
	draw_string(body, Vector2(x, y), "%d Forschungspunkte · %s" % [int(c.cost), dur], HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 10, 15, BueroDraw.INK)
	y += 20.0
	draw_string(body, Vector2(x, y), "Ordner: %s" % ResearchCatalog.folder_name(StringName(c.folder)), HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 10, 13, BueroDraw.INK_SOFT)
	y += 18.0
	var req := String(c.requires_text) if String(c.requires_text) != "" else "keine Voraussetzung"
	for l in BueroDraw.wrap(body, req, 13, size.x - x - 12).slice(0, 2):
		draw_string(body, Vector2(x, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BueroDraw.RED if String(c.state) == "locked" else BueroDraw.INK_SOFT)
		y += 17.0
	if String(c.state) == "running":
		var bar := Rect2(Vector2(x, y - 6), Vector2(size.x - x - 60, 10))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(c.progress), bar.size.y)), BueroDraw.BLUE)
		draw_rect(bar, BueroDraw.INK, false, 1.0)
		draw_string(body, Vector2(bar.end.x + 6, y + 3), "%d %%" % roundi(float(c.progress) * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BueroDraw.BLUE)
		y += 18.0
	y = maxf(y, 140.0)
	# Waffe alt → neu (Textzeile)
	for row in c.get("rows", []):
		if String(row.get("text", "")) != "":
			draw_string(body, Vector2(12, y), BueroDraw.fit(body, ResearchCatalog.row_text(row), 14, size.x - 24), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BueroDraw.INK)
			y += 20.0
	y = _list(body, "BESSER", c.get("better", []), BueroDraw.GREEN, 1, y)
	y = _list(body, "SCHLECHTER", c.get("worse", []), BueroDraw.RED, -1, y)
	if (c.get("worse", []) as Array).is_empty() and y < size.y - 30:
		draw_string(body, Vector2(30, y), "keine Nachteile in den Werten", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BueroDraw.INK_SOFT)
		y += 20.0
	for l in BueroDraw.wrap(body, String(c.note), 13, size.x - 24):
		if y > size.y - 6:
			break
		draw_string(body, Vector2(12, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BueroDraw.INK_SOFT)
		y += 17.0
	var tip := String(detail.get("tip", ""))
	if tip != "" and y < size.y - 6:
		draw_string(body, Vector2(12, y + 2), BueroDraw.fit(body, tip, 13, size.x - 24), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BueroDraw.BLUE)


func _list(body: Font, head: String, items: Array, col: Color, dir: int, y: float) -> float:
	if y > size.y - 30:
		return y
	draw_string(font_head, Vector2(12, y + 4), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
	y += 22.0
	for t in items:
		var parts := BueroDraw.wrap(body, String(t), 14, size.x - 46)
		for k in parts.size():
			if y > size.y - 8:
				return y
			if k == 0:
				BueroDraw.arrow(self, Vector2(20, y - 5), dir, col, 5.0)
			draw_string(body, Vector2(32, y), parts[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BueroDraw.INK)
			y += 19.0
	return y + 4.0


## Vergleich zweier Karten: Spalten A (markiert) und B (angeheftet), bessere Zahl grün mit Pfeil.
func _compare(body: Font) -> void:
	var a: Dictionary = detail.get("card", {})
	var b: Dictionary = detail.get("compare", {})
	draw_string(font_head, Vector2(12, 29), "VERGLEICH", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, BueroDraw.INK)
	draw_string(body, Vector2(120, 28), "V / X: Vergleich lösen", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 132, 12, BueroDraw.INK_SOFT)
	var lw := size.x * 0.38
	var cw := (size.x - lw - 20.0) * 0.5
	var xa := 12.0 + lw
	var xb := xa + cw
	var y := 60.0
	for pair in [[a, xa], [b, xb]]:
		var c: Dictionary = pair[0]
		var sk := Rect2(Vector2(float(pair[1]), y - 12), Vector2(38, 28))
		draw_rect(sk, Color(0.16, 0.27, 0.48))
		ResearchSketch.draw(self, sk.grow(-3), StringName(c.get("sketch", &"")), Color(0.92, 0.94, 0.98), 1.0)
		var nl := BueroDraw.wrap(font_head, String(c.get("name", "")), 14, cw - 48)
		for k in mini(nl.size(), 2):
			draw_string(font_head, Vector2(float(pair[1]) + 44, y + k * 16), nl[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BueroDraw.INK)
	draw_string(body, Vector2(xb - 8, y + 44), "angeheftet", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, BueroDraw.BLUE)
	draw_string(body, Vector2(xa, y + 44), "markiert", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, BueroDraw.BLUE)
	y += 64.0
	draw_line(Vector2(10, y - 14), Vector2(size.x - 10, y - 14), BueroDraw.INK_SOFT, 1.0)
	for e in ResearchCatalog.compare(a, b):
		if y > size.y - 8:
			break
		draw_string(body, Vector2(12, y), BueroDraw.fit(body, String(e.label), 13, lw - 6), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BueroDraw.INK_SOFT)
		for pair in [["a", xa, e.a], ["b", xb, e.b]]:
			var win := String(e.better) == String(pair[0])
			var t := BueroDraw.fit(body, String(pair[2]), 14, cw - 22)
			draw_string(body, Vector2(float(pair[1]), y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BueroDraw.GREEN if win else BueroDraw.INK)
			if win:
				var tw := body.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				BueroDraw.arrow(self, Vector2(float(pair[1]) + tw + 9, y - 5), 1, BueroDraw.GREEN, 4.5)
		y += 21.0
