extends SceneTree
## M3.18 (G4 „Bäume springen“): Tiefflug-Bildfolge über Wald mit Messung der Sprünge.
## Kamera 30 m über Grund am Ort des Testberichts (Kurs 116°), FRAMES Bilder mit 0,58 m Weg je Bild
## (300 km/h bei 144 Hz). Je Bildpaar zählt die Messung „Sprung-Pixel“: Helligkeit ändert sich um
## mehr als JUMP (Parallaxe bei 0,58 m Weg ändert nur Kanten wenig, ein Stufenwechsel ganze Kronen).
## FADE=0 setzt die Blendbreiten fast auf 0 (Verhalten wie M3.17, harter Wechsel) – A/B-Vergleich.
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 480x270 --script res://tools/screenshot_m3_18.gd -- <out_dir> [FADE=1|0]

const FRAMES := 36
const STEP := 0.58
const JUMP := 0.25

var out_dir := "user://"
var fade := true


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		fade = a[1] != "0"
	_run.call_deferred()


func _run() -> void:
	Vegetation.override_level = 3
	var tw := TerrainWorld.new()
	root.add_child(tw)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 30000.0
	root.add_child(cam)
	cam.make_current()
	await process_frame
	var veg := tw.vegetation
	if not fade:
		for m in veg.mats:
			m.set_shader_parameter("fade_lod", 0.01)
			m.set_shader_parameter("fade_near", 0.01)
	var o := tw.origin()
	var p0 := Vector3(-8113.0, 0.0, 10273.5) - o
	var dir := Vector3(sin(deg_to_rad(116.0)), 0, -cos(deg_to_rad(116.0)))
	var place := func(k: float) -> void:
		var p := p0 + dir * STEP * k
		var h := veg.gen.height(p.x, p.z) + 30.0
		cam.global_position = Vector3(p.x, h, p.z) + o
		cam.look_at(cam.global_position + dir * 100.0 - Vector3.UP * 12.0, Vector3.UP)
	place.call(0.0)
	veg.warm_up()
	for i in 40:
		await process_frame
		if veg.settled() and i > 10:
			break
	var prev: Image = null
	var jumps := PackedInt32Array()
	var tag := "blende" if fade else "hart"
	for k in FRAMES:
		place.call(float(k))
		await process_frame
		await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if prev != null:
			jumps.append(_jump_pixels(prev, img))
		if k == 0 or k == FRAMES - 1:
			img.save_png(out_dir.path_join("m3_18_tiefflug_%s_%d.png" % [tag, k]))
		prev = img
	var s := 0
	var mx := 0
	for j in jumps:
		s += j
		mx = maxi(mx, j)
	print("Sprung-Pixel je Bild (%s, %d Paare, %dx%d): Mittel %.1f, max %d, Folge %s" % [tag, jumps.size(),
		prev.get_width(), prev.get_height(), float(s) / maxi(jumps.size(), 1), mx, str(jumps)])
	quit(0)


func _jump_pixels(a: Image, b: Image) -> int:
	var da := a.get_data()
	var db := b.get_data()
	var n := 0
	var lim := int(JUMP * 255.0 * 3.0)
	for i in range(0, mini(da.size(), db.size()) - 2, 3):
		var d := absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2])
		if d > lim:
			n += 1
	return n
