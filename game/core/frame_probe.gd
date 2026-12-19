class_name FrameProbe
extends RefCounted
## M3.17 (Ruckler: Mittel 140 fps, Minimum 40 fps): Ursachen-Marken je Bild. Systeme, die in einem
## Bild teure Arbeit leisten (Vegetationszellen, Kollisionskörper, Gras-Versatz, Effekte), rufen
## FrameProbe.note("…"). Die Feedback-Aufzeichnung liest am Ende des Bildes take() und hängt die
## Marken an auffällig lange Bilder (Spitzen) an; dazu die Pipeline-Kompilierungen des Bildes.
## Kosten: ein Array-Append je Ereignis, nichts je Bild ohne Ereignis.

static var _marks := PackedStringArray()
static var _pipe_last := -1
## M4.2: Marken, die mehrere Bilder lang gelten (Sitzwechsel, F8-Bericht): Tag -> verbleibende Bilder.
## Die teure Arbeit eines Wechsels fällt oft erst ins nächste gezeichnete Bild (Kamera, HUD, Figur).
static var _sticky := {}


static func note(tag: String) -> void:
	if _marks.size() < 16:
		_marks.append(tag)


## Marke für dieses und die nächsten frames-1 Bilder.
static func note_for(tag: String, frames: int) -> void:
	_sticky[tag] = maxi(int(_sticky.get(tag, 0)), frames)


## Marken des abgelaufenen Bildes (und leeren). Pipeline-Kompilierungen seit dem letzten Aufruf
## werden als „Shader-Kompilierung ×n“ angehängt.
static func take() -> PackedStringArray:
	var out := _marks
	_marks = PackedStringArray()
	for tag in _sticky.keys():
		out.append(tag)
		_sticky[tag] = int(_sticky[tag]) - 1
		if int(_sticky[tag]) <= 0:
			_sticky.erase(tag)
	var p := pipelines()
	if _pipe_last >= 0 and p > _pipe_last:
		out.append("Shader-Kompilierung ×%d" % (p - _pipe_last))
	_pipe_last = p
	return out


## Summe der Pipeline-Kompilierungen (Godot ≥ 4.4; Draw = blockierend, übrige im Hintergrund).
static func pipelines() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) \
		+ RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION) \
		+ RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE)


static func clear() -> void:
	_marks.clear()
	_sticky.clear()
