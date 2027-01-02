class_name DeskPaperBg
extends Control
## M4.13 Büro 3D: Papiergrund der Doppelseite im SubViewport (unter dem Panel) – Papierton, Falzschatten in der Mitte,
## leichte Vergilbung am Rand. Die Faser kommt im 3D-Shader dazu (DeskPaper).

func _init() -> void:
	name = "Papiergrund"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, DeskPaper.PAPER)
	var mid := size.x * 0.5
	for k in 14:
		var w := 3.0 + k * 3.0
		draw_rect(Rect2(mid - w, 0, w * 2.0, size.y), Color(0.35, 0.26, 0.14, 0.012))
	for k in 10:
		var g := float(k) * 2.0
		draw_rect(Rect2(g, g, size.x - 2.0 * g, size.y - 2.0 * g), Color(0.45, 0.33, 0.16, 0.012 * (10 - k)), false, 2.0)
