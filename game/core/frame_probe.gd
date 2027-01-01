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
## M4.11 (Ruckler „Ursache nicht markiert“): Zeitanteile seit dem letzten take() – Abschnitte (add) und die
## groben Blöcke des Bildes aus den Signalen des Baums. Marken daraus entstehen erst ab den Schwellen,
## also nur in langen Bildern (kein Text im ruhigen Bild).
const SECTION_MS := 3.0
const PHYS_MS := 9.0
const SCRIPT_MS := 11.0
const DRAW_MS := 20.0
const GPU_MS := 18.0
const NODES_NEW := 40
static var _sections := {}
static var _hooked_tree: SceneTree = null
static var _phys_us := 0
static var _proc_us := 0
static var _draw_us := 0
static var _phys_n := 0
static var _t_phys := 0
static var _t_proc := 0
static var _t_pre := 0
static var _nodes := -1


## Abschnitt messen: Dauer in µs zum laufenden Bild addieren (name ohne Leerzeichen, z. B. „Takt-Bau“).
static func add(name: String, usec: int) -> void:
	_sections[name] = int(_sections.get(name, 0)) + usec


## Physik-, Skript- und Zeichenzeit über die Signale des Baums erfassen (einmal je Baum).
static func attach(tree: SceneTree) -> void:
	if tree == null or tree == _hooked_tree:
		return
	_hooked_tree = tree
	tree.physics_frame.connect(_on_physics)
	tree.process_frame.connect(_on_process)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)


static func _on_physics() -> void:
	_phys_n += 1
	if _t_phys == 0:
		_t_phys = Time.get_ticks_usec()


static func _on_process() -> void:
	var now := Time.get_ticks_usec()
	if _t_phys > 0:
		_phys_us += now - _t_phys
		_t_phys = 0
	_t_proc = now


static func _on_pre_draw() -> void:
	var now := Time.get_ticks_usec()
	if _t_proc > 0:
		_proc_us += now - _t_proc
		_t_proc = 0
	_t_pre = now


static func _on_post_draw() -> void:
	if _t_pre > 0:
		_draw_us += Time.get_ticks_usec() - _t_pre
		_t_pre = 0


## Marken aus den gemessenen Zeiten (und zurücksetzen).
static func _timing_marks(out: PackedStringArray) -> void:
	for name in _sections:
		if _sections[name] >= SECTION_MS * 1000.0:
			out.append("%s %.1f ms" % [name, _sections[name] * 0.001])
	_sections.clear()
	if _phys_us >= PHYS_MS * 1000.0:
		out.append("Physik %.0f ms (%d Takte)" % [_phys_us * 0.001, _phys_n])
	if _proc_us >= SCRIPT_MS * 1000.0:
		out.append("Skripte %.0f ms" % (_proc_us * 0.001))
	if _draw_us >= DRAW_MS * 1000.0:
		out.append("Zeichnen/Warten %.0f ms" % (_draw_us * 0.001))
	if _hooked_tree != null:
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_hooked_tree.root.get_viewport_rid())
		if gpu >= GPU_MS:
			out.append("GPU %.0f ms" % gpu)
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if _nodes >= 0 and nodes - _nodes >= NODES_NEW:
			out.append("Neue-Knoten +%d" % (nodes - _nodes))
		_nodes = nodes
	_phys_us = 0
	_proc_us = 0
	_draw_us = 0
	_phys_n = 0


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
	_timing_marks(out)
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
	_sections.clear()
	_phys_us = 0
	_proc_us = 0
	_draw_us = 0
	_phys_n = 0
	_nodes = -1
