class_name PaperMap
extends SubViewport
## Planungstisch 3D: die Papierkarte, die auf dem Tisch liegt. Einmal in diesen SubViewport gezeichnet (Zeitstil der
## späten 1930er): Papier mit Faser und Stockflecken, Gelände-Schummerung aus MapRelief (sepia), Flüsse, Straßen,
## Flugplätze, Planquadrate A–H / 1–8 am Rand, Doppelrahmen, Kartusche, Nordpfeil, Maßstab, Faltkanten.
## Danach wird das Bild (4096², Mipmaps, anisotroper Filter am Material) in eine ImageTexture kopiert (scharf auch im flachen Blick) und der Viewport
## abgeschaltet – kein Laufzeitaufwand. Ohne Grafik (headless) bleibt texture() null (Papierfarbe als Rückfall).
## Daten nur aus TerrainData (Gelände, Straßen, Flüsse, Flugplätze) – keine Feindinformation auf dem Papier.

signal ready_texture(tex: Texture2D)

## Zeichenraster (Entwurfskoordinaten, alle Maße darin) und Auflösung der fertigen Textur: 4096² (doppelt so fein,
## damit Schrift, Gitter und Straßen auch im stärksten Zoom scharf bleiben; ca. 85 MB mit Mipmaps, einmal gezeichnet).
const RES := 2048
const TEX_RES := 4096
## Anteil der Papierkante, den die eigentliche Karte einnimmt (Rest = Rand mit Gitterbeschriftung).
const MAP_FRAC := 0.9
const GRID_N := 8
const LETTERS := "ABCDEFGH"
const INK := Color(0.20, 0.14, 0.09)
const WATER := Color(0.20, 0.38, 0.58)
const ROAD := Color(0.45, 0.22, 0.10)

var terrain: TerrainData = null
## Nur eigene (und neutrale) Flugplätze stehen gedruckt auf der Karte – der feindliche Platz muss erst entdeckt werden.
var nation_id: int = Nations.BLUE
var paper := Color(0.88, 0.85, 0.76)
var title := "LAGEKARTE"
var texture: Texture2D = null
var _canvas: Control
var _frames := -1


func _init() -> void:
	name = "PaperMap"
	size = Vector2i(TEX_RES, TEX_RES)
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	transparent_bg = false
	disable_3d = true
	_canvas = Control.new()
	_canvas.size = Vector2(RES, RES)
	_canvas.scale = Vector2.ONE * (float(TEX_RES) / RES)     # Entwurf 2048 → Textur 4096 (Vektoren/Schrift neu gerastert)
	_canvas.draw.connect(_paint)
	add_child(_canvas)


## Zeichnen anstoßen, sobald das Relief fertig ist (MapRelief arbeitet im Hintergrund).
func request() -> void:
	_frames = 0


func _process(_dt: float) -> void:
	if _frames < 0:
		return
	if _frames == 0:
		if MapRelief.texture() == null and MapRelief.terrain() != null:
			return     # Relief noch in Arbeit
		_canvas.queue_redraw()
		render_target_update_mode = SubViewport.UPDATE_ONCE
	_frames += 1
	if _frames >= 3:
		_frames = -1
		var img: Image = get_texture().get_image() if DisplayServer.get_name() != "headless" else null
		if img != null and not img.is_empty():
			img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			texture = ImageTexture.create_from_image(img)
			ready_texture.emit(texture)


## Weltpunkt (Sim x/z) → Pixel auf dem Papier.
static func world_to_px(p: Vector2, wr: Rect2) -> Vector2:
	var m := RES * (1.0 - MAP_FRAC) * 0.5
	return Vector2(m, m) + (p - wr.position) / wr.size * (RES * MAP_FRAC)


func _paint() -> void:
	var c := _canvas
	var wr := MapRelief.world_rect()
	var m := RES * (1.0 - MAP_FRAC) * 0.5
	var inner := Rect2(m, m, RES * MAP_FRAC, RES * MAP_FRAC)
	var font := c.get_theme_default_font()
	c.draw_rect(Rect2(0, 0, RES, RES), paper)
	# Papierfaser: feines Rauschen + große, weiche Flecken (deterministisch)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1938
	for i in 2600:
		var p := Vector2(rng.randf() * RES, rng.randf() * RES)
		var l := rng.randf_range(4.0, 22.0)
		var a := rng.randf() * TAU
		c.draw_line(p, p + Vector2(cos(a), sin(a)) * l, Color(0.45, 0.35, 0.2, rng.randf_range(0.03, 0.08)), 1.0)
	for i in 9:
		var p := Vector2(rng.randf() * RES, rng.randf() * RES)
		var r := rng.randf_range(30.0, 140.0)
		for k in 4:
			c.draw_circle(p, r * (1.0 - k * 0.2), Color(0.55, 0.40, 0.18, 0.025))
	# Gelände: Schummerung (sepia), Wald/Wasser aus dem Relief
	var relief := MapRelief.texture()
	if relief != null:
		c.draw_texture_rect(relief, inner, false, Color(0.96, 0.93, 0.87, 0.55))
	# Planquadrate
	var cell := inner.size.x / GRID_N
	for i in GRID_N + 1:
		var x := inner.position.x + i * cell
		var y := inner.position.y + i * cell
		c.draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(INK, 0.35), 2.0)
		c.draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), Color(INK, 0.35), 2.0)
	# Feinraster (Viertel) sehr zart
	for i in GRID_N * 4:
		if i % 4 == 0:
			continue
		var x := inner.position.x + i * cell / 4.0
		var y := inner.position.y + i * cell / 4.0
		c.draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(INK, 0.08), 1.0)
		c.draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), Color(INK, 0.08), 1.0)
	var td := terrain if terrain != null else MapRelief.terrain()
	if td != null:
		_paint_waters(td, wr)
		_paint_roads(td, wr)
		_paint_airfields(td, wr, font)
	# Rahmen (doppelt) und Gitterbeschriftung
	c.draw_rect(inner, INK, false, 4.0)
	c.draw_rect(inner.grow(14.0), INK, false, 2.0)
	for i in GRID_N:
		var cx := inner.position.x + (i + 0.5) * cell
		var cy := inner.position.y + (i + 0.5) * cell
		var letter := LETTERS[i]
		for yy in [m - 34.0, inner.end.y + 66.0]:
			c.draw_string(font, Vector2(cx - 30, yy), letter, HORIZONTAL_ALIGNMENT_CENTER, 60, 40, INK)
		for xx in [m - 70.0, inner.end.x + 22.0]:
			c.draw_string(font, Vector2(xx, cy + 14), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 50, 40, INK)
	# Kartusche unten rechts
	var cart := Rect2(inner.end.x - 560, inner.end.y - 190, 530, 160)
	c.draw_rect(cart, Color(paper, 0.92))
	c.draw_rect(cart, INK, false, 3.0)
	c.draw_rect(cart.grow(-8), INK, false, 1.0)
	c.draw_string(font, cart.position + Vector2(0, 62), title, HORIZONTAL_ALIGNMENT_CENTER, cart.size.x, 46, INK)
	var km := wr.size.x / 1000.0 / GRID_N
	c.draw_string(font, cart.position + Vector2(0, 104), "Planquadrat %s km · Maßstab 1 : %d" % [String.num(km, 1),
		roundi(wr.size.x / (0.9 * 1.3) / 1000.0) * 1000], HORIZONTAL_ALIGNMENT_CENTER, cart.size.x, 26, INK)
	c.draw_string(font, cart.position + Vector2(0, 140), "Nur für den Dienstgebrauch", HORIZONTAL_ALIGNMENT_CENTER,
		cart.size.x, 22, Color(0.55, 0.12, 0.08))
	# Nordpfeil oben links in der Karte
	var np := inner.position + Vector2(90, 150)
	c.draw_colored_polygon(PackedVector2Array([np + Vector2(0, -100), np + Vector2(-26, 20), np + Vector2(0, 0)]), INK)
	c.draw_polyline(PackedVector2Array([np + Vector2(0, -100), np + Vector2(26, 20), np, np + Vector2(0, -100)]), INK, 3.0)
	c.draw_string(font, np + Vector2(-20, 70), "N", HORIZONTAL_ALIGNMENT_CENTER, 40, 48, INK)
	# Maßstabsleiste unten links: 5 km in Abschnitten
	var px_per_km := inner.size.x / (wr.size.x / 1000.0)
	var sb := Vector2(inner.position.x + 60, inner.end.y - 60)
	for k in 5:
		c.draw_rect(Rect2(sb + Vector2(k * px_per_km, 0), Vector2(px_per_km, 12)), INK if k % 2 == 0 else paper)
	c.draw_rect(Rect2(sb, Vector2(5 * px_per_km, 12)), INK, false, 2.0)
	c.draw_string(font, sb + Vector2(0, -12), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	c.draw_string(font, sb + Vector2(5 * px_per_km - 30, -12), "5 km", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	# Faltkanten (die Karte war gefaltet): hell/dunkel nebeneinander
	for f in [RES / 2.0, RES / 4.0, RES * 0.75]:
		var w := 3.0 if f == RES / 2.0 else 2.0
		c.draw_line(Vector2(f, 0), Vector2(f, RES), Color(1, 1, 1, 0.10), w)
		c.draw_line(Vector2(f + w, 0), Vector2(f + w, RES), Color(0.3, 0.2, 0.1, 0.07), w)
	c.draw_line(Vector2(0, RES / 2.0), Vector2(RES, RES / 2.0), Color(1, 1, 1, 0.10), 3.0)
	c.draw_line(Vector2(0, RES / 2.0 + 3), Vector2(RES, RES / 2.0 + 3), Color(0.3, 0.2, 0.1, 0.07), 3.0)
	# Papierkante leicht dunkler (Gebrauchsspuren)
	for k in 6:
		c.draw_rect(Rect2(k * 3, k * 3, RES - k * 6, RES - k * 6), Color(0.42, 0.30, 0.15, 0.05), false, 3.0)


func _paint_waters(td: TerrainData, wr: Rect2) -> void:
	for ch in td.waters:
		var pts := RiverNet.map_line(ch, 40.0)
		var line := PackedVector2Array()
		for p in pts:
			line.append(world_to_px(p, wr))
		if line.size() > 1:
			var river := int(ch.get("kind", 0)) == RiverNet.KIND_RIVER
			_canvas.draw_polyline(line, Color(WATER, 0.25), 9.0 if river else 4.0, true)
			_canvas.draw_polyline(line, WATER, 4.0 if river else 1.8, true)


func _paint_roads(td: TerrainData, wr: Rect2) -> void:
	var lines: Array = []   # [PackedVector2Array (Pixel), Feldweg]
	for l in RoadShape.map_lines(td.road_data(), 40.0):
		var px := PackedVector2Array()
		for p: Vector2 in l.pts:
			px.append(world_to_px(p, wr))
		lines.append([px, int(l.kind) == RoadNet.EdgeKind.TRACK])
	# erst Feldwege, dann alle Randlinien, dann alle Füllungen (keine Nähte an Kreuzungen)
	for l in lines:
		if l[1]:
			_canvas.draw_polyline(l[0], Color(ROAD, 0.55), 1.5, true)
	for l in lines:
		if not l[1]:
			_canvas.draw_polyline(l[0], Color(INK, 0.8), 5.0, true)
	for l in lines:
		if not l[1]:
			_canvas.draw_polyline(l[0], Color(0.93, 0.80, 0.55), 2.6, true)


func _paint_airfields(td: TerrainData, wr: Rect2, font: Font) -> void:
	for af in td.airfields:
		var n := int(af.get("nation", -1))
		if n >= 0 and n != nation_id:
			continue
		var p := world_to_px(Vector2(af.center.x, af.center.z), wr)
		_canvas.draw_arc(p, 30.0, 0.0, TAU, 40, INK, 3.0, true)
		_canvas.draw_line(p + Vector2(-22, 0), p + Vector2(22, 0), INK, 4.0)
		_canvas.draw_line(p + Vector2(0, -22), p + Vector2(0, 22), INK, 2.0)
		_canvas.draw_string(font, p + Vector2(38, 10), String(af.get("name", "Flugplatz")), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, INK)
