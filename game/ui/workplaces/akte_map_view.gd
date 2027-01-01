class_name AkteMapView
extends Control
## M4.13 v2: Kartenfläche des Lageplans auf der Betriebsakte (Flugleitung). Eigenes Control mit Beschnitt, damit
## vergrößerte Karten nicht über das Blatt malen; die bedienbaren Stellen liegen weiter als AkteSpot über der Fläche.
## Zeichnet AkteFieldMap.draw_map mit den Daten des Blattes (sec) und dem, was in der Hand ist (carry).

var sec := {}
var carry := {}
var font_type: Font
var font_head: Font


func _init() -> void:
	name = "Lageplan"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if sec.is_empty():
		return
	AkteFieldMap.draw_map(self, sec, Rect2(Vector2.ZERO, size), carry, font_type, font_head)
