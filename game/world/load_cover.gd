class_name LoadCover
extends CanvasLayer
## M3.18 (G5 Startphase, Tester-Berichte: Bild-Spitzen 50–100 ms in den ersten 10 s): Ladebildschirm
## über den ersten Bildern der Partie. Bild 1 zeigt nur die Abdeckung, in Bild 2 baut die Vegetation
## alles in Sichtweite blockierend auf (Vegetation.warm_up: Zellen parallel, MultiMesh und
## Kollision ohne Zeitbudget). Danach zeichnet die Welt hinter der Abdeckung weiter (Pipelines der
## Bäume, des Grases und der Effekte aus ShaderWarmup kompilieren dort), bis die Vegetation fertig
## ist und SETTLE_FRAMES Bilder hintereinander ruhig waren (höchstens MAX_S). Dann blendet sie aus.
## Spitzen in dieser Zeit tragen im F8-Bericht die Marke „Ladebildschirm“.
## Headless: nichts (keine Optik, Tests unverändert).

const MIN_FRAMES := 12
const SETTLE_FRAMES := 10
const CALM_DT := 0.03
const MAX_S := 10.0
const FADE_S := 0.4

var veg: Vegetation
var _frame := 0
var _t := 0.0
var _calm := 0
var _fade := -1.0
var _root: Control
## Diagnose: Dauer des Vegetationsaufbaus (ms) und Zeit bis zum Ausblenden (s).
var warm_ms := 0.0
var font_ms := 0.0
var shown_s := 0.0


static func run(parent: Node, world: Node) -> LoadCover:
	if DisplayServer.get_name() == "headless" or parent == null:
		return null
	var c := LoadCover.new()
	c.name = "LoadCover"
	if world is TerrainWorld:
		c.veg = (world as TerrainWorld).vegetation
	parent.add_child(c)
	return c


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.065, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	var l := Label.new()
	l.text = "Lade Gelände …"
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color(0.86, 0.82, 0.7))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(l)


func _process(dt: float) -> void:
	_frame += 1
	if _fade >= 0.0:
		_fade += dt
		_root.modulate.a = clampf(1.0 - _fade / FADE_S, 0.0, 1.0)
		if _fade >= FADE_S:
			queue_free()
		return
	FrameProbe.note("Ladebildschirm")
	_t += dt
	if _frame == 2 and veg != null and is_instance_valid(veg):
		var t0 := Time.get_ticks_usec()
		veg.warm_up()
		warm_ms = (Time.get_ticks_usec() - t0) * 0.001
		return
	if _frame == 3:
		# M4.2: HUD-Schriften in allen Größen einrichten (sonst 15–20 ms je Größe beim ersten Aussteigen)
		font_ms = HudFontWarmup.run(HudStyle.ui_scale(get_viewport().get_visible_rect().size))
		return
	_calm = _calm + 1 if dt < CALM_DT else 0
	var veg_ok := veg == null or not is_instance_valid(veg) or veg.settled()
	if (_frame > MIN_FRAMES and veg_ok and _calm >= SETTLE_FRAMES) or _t > MAX_S:
		_fade = 0.0
		shown_s = _t
		print("Ladebildschirm: %.1f s (Vegetation %.0f ms, %d Zellen)" % [_t, warm_ms,
			veg.cell_count() if veg != null and is_instance_valid(veg) else 0])
