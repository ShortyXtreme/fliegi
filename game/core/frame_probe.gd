class_name FrameProbe
extends RefCounted
## M3.17 (Ruckler: Mittel 140 fps, Minimum 40 fps): Ursachen-Marken je Bild. Systeme, die in einem
## Bild teure Arbeit leisten (Vegetationszellen, Kollisionskörper, Gras-Versatz, Effekte), rufen
## FrameProbe.note("…"). Die Feedback-Aufzeichnung liest am Ende des Bildes take() und hängt die
## Marken an auffällig lange Bilder (Spitzen) an; dazu die Pipeline-Kompilierungen des Bildes.
## Kosten: ein Array-Append je Ereignis, nichts je Bild ohne Ereignis.

static var _marks := PackedStringArray()
static var _pipe_last := -1


static func note(tag: String) -> void:
	if _marks.size() < 16:
		_marks.append(tag)


## Marken des abgelaufenen Bildes (und leeren). Pipeline-Kompilierungen seit dem letzten Aufruf
## werden als „Shader-Kompilierung ×n“ angehängt.
static func take() -> PackedStringArray:
	var out := _marks
	_marks = PackedStringArray()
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
