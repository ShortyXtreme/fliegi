class_name BueroTabs
extends Control
## M4.13: Reiterleiste links am Pult – je Blatt der Betriebsakte ein Karteireiter (Manila, aufgeschlagenes Blatt in
## Papierfarbe, ragt ins Blatt hinein). Maus: Klick; Tastatur Bild↑/Bild↓, Controller LB/RB (WorkplacePanel).
## Oben/unten stehen die Tasten klein daneben (Tastenhinweis am Ort, CK3-Regel).

signal page_selected(index: int)

const TAB_H := 50.0
const GAP := 6.0

var pages: Array = []
var current := 0
var font_head: Font
var _rects: Array = []


func _init() -> void:
	name = "Reiter"
	mouse_filter = Control.MOUSE_FILTER_STOP
	font_head = PeriodTheme.head_font()


func set_pages(p: Array, cur: int) -> void:
	if p == pages and cur == current:
		return
	pages = p.duplicate()
	current = cur
	queue_redraw()


func tab_rect(i: int) -> Rect2:
	return _rects[i] if i >= 0 and i < _rects.size() else Rect2()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		for i in _rects.size():
			if (_rects[i] as Rect2).has_point((ev as InputEventMouseButton).position):
				page_selected.emit(i)
				accept_event()
				return


func _draw() -> void:
	_rects.clear()
	var body := get_theme_default_font()
	var y := 22.0
	if pages.size() > 1:
		draw_string(body, Vector2(6, 14), "Bild↑ / LB", HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 11, Color(1, 1, 1, 0.75))
	for i in pages.size():
		var sel := i == current
		var r := Rect2(Vector2(0 if sel else 8, y), Vector2(size.x + (6.0 if sel else -8.0), TAB_H))
		_rects.append(r)
		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.28))
		draw_rect(r, BueroDraw.PAPER if sel else BueroDraw.MANILA)
		draw_rect(r, BueroDraw.MANILA_DARK, false, 1.5)
		if sel:
			draw_rect(Rect2(r.position, Vector2(5, r.size.y)), BueroDraw.RED)
		var lines := BueroDraw.wrap(font_head, String(pages[i]), 16, r.size.x - 18)
		var ly := r.position.y + (r.size.y - lines.size() * 18.0) * 0.5 + 15.0
		for l in lines.slice(0, 2):
			draw_string(font_head, Vector2(r.position.x + 12, ly), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, BueroDraw.INK if sel else Color(BueroDraw.INK, 0.8))
			ly += 18.0
		y += TAB_H + GAP
	if pages.size() > 1:
		draw_string(body, Vector2(6, y + 12), "Bild↓ / RB", HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 11, Color(1, 1, 1, 0.75))
