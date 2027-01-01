class_name BueroKeybar
extends Control
## M4.13: Tastenleiste unten am Pult – links die Erklärzeile zum markierten Feld („was passiert, wenn …“), rechts die
## Tasten als Stempel (Tastatur / Controller), gleich an jedem Pult (docs/recherche_buero_ui.md Regel 3/4).

const KEYS := [["↑↓←→ / Kreuz", "Feld"], ["Enter / A", "Ausführen"], ["Esc / B", "Zurück"], ["Bild↑↓ / LB RB", "Reiter"]]
const COMPARE_KEY := ["V / X", "Vergleich"]
const MAP_KEYS := [["+ − / LT RT", "Zoom"], ["⇧+Pfeile / R-Stick", "Karte"]]

var hint := ""
var compare := false
var map := false
var font_head: Font


func _init() -> void:
	name = "Tastenleiste"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font_head = PeriodTheme.head_font()


func set_hint(t: String, p_compare := false, p_map := false) -> void:
	if t == hint and p_compare == compare and p_map == map:
		return
	hint = t
	compare = p_compare
	map = p_map
	queue_redraw()


func keys() -> Array:
	var k := KEYS.duplicate()
	if compare:
		k.insert(2, COMPARE_KEY)
	if map:
		k.insert(2, MAP_KEYS[1])
		k.insert(2, MAP_KEYS[0])
	return k


func _draw() -> void:
	var body := get_theme_default_font()
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(BueroDraw.WOOD, 0.92))
	draw_rect(r, Color(0, 0, 0, 0.5), false, 1.0)
	# Tasten rechts (von rechts nach links gesetzt, damit die Erklärzeile den Rest bekommt)
	var x := size.x - 8.0
	var widths: Array = []
	for k in keys():
		var kw := font_head.get_string_size(String(k[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 12.0
		var lw := body.get_string_size(String(k[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		widths.append(kw + lw + 20.0)
	for i in range(keys().size() - 1, -1, -1):
		x -= float(widths[i])
		var k: Array = keys()[i]
		var cw := BueroDraw.chip(self, font_head, Vector2(x, 5), String(k[0]), 14, BueroDraw.INK, BueroDraw.PAPER, BueroDraw.MANILA_DARK)
		draw_string(body, Vector2(x + cw + 6, 23), String(k[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.92))
	var hw := x - 24.0
	if hint != "" and hw > 80.0:
		BueroDraw.arrow(self, Vector2(16, size.y * 0.5), 0, BueroDraw.AMBER, 5.0)
		draw_string(body, Vector2(28, 23), BueroDraw.fit(body, hint, 14, hw - 16.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.97, 0.88))
