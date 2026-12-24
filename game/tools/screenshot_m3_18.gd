extends SceneTree
## M3.18 (G4 „Bäume springen“): Messung der Stufenwechsel ohne Parallaxe. Kamera 30 m über Grund,
## Blick auf einen Waldrand in ~380 m (Wechsel LOD1↔LOD2). Gerendert wird zweimal mit fester Kamera,
## nur der Wechselradius rückt um SHIFT m (so viel ändert sich der Abstand bei 300 km/h in 2–3
## Bildern) – jeder Unterschied ist also ein Stufenwechsel. Gemessen: größter Anteil geänderter Pixel
## in einem 8×8-Block (ein ganzer Baum, der umspringt, füllt einen Block; das Dither ändert nur
## vereinzelte Pixel) und die Summe der geänderten Pixel. Erst hart (Blendbreite 0,01 m, Verhalten
## M3.17), dann mit Überblendung (FADE_LOD). Nahring LOD0↔LOD1: Kamera fest, die CPU-Auswahl der
## Nah-Bäume einmal um die Kamera, einmal 20 m versetzt (Zustand kurz vor der Neuauswahl alle 25 m) –
## M3.17 (Ring am Bezugspunkt, hart) gegen M3.18 (Ring folgt der Kamera, Blende).
## Bilder: <out>/m3_18_<lod12|nah>_<art>.png (+ _diff).
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 640x360 --script res://tools/screenshot_m3_18.gd -- <out_dir>

const SHIFT := 1.5
const JUMP := 0.12
const BLOCK := 8

var out_dir := "user://"
var tw: TerrainWorld
var cam: Camera3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	_run.call_deferred()


func _run() -> void:
	Vegetation.override_level = 3
	tw = TerrainWorld.new()
	root.add_child(tw)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 30000.0
	root.add_child(cam)
	cam.make_current()
	await process_frame
	var veg := tw.vegetation
	var o := tw.origin()
	# Waldstück nahe dem Testbericht-Ort suchen, Kamera 380 m davor (Richtung Kurs 116°)
	var dir := Vector3(sin(deg_to_rad(116.0)), 0, -cos(deg_to_rad(116.0)))
	var start := Vector3(-8113.0, 0.0, 10273.5) - o
	var target := start
	for k in range(0, 400):
		var ring := 300.0 + k * 40.0
		var found := false
		for s in 24:
			var q := start + Vector3(cos(TAU * s / 24.0), 0, sin(TAU * s / 24.0)) * ring
			if veg.gen.mask_at(q.x, q.z).r > 0.8 and veg.gen.mask_at(q.x - dir.x * 30.0, q.z - dir.z * 30.0).r > 0.8:
				target = q
				found = true
				break
		if found:
			break
	var cp := target - dir * (float(GraphicsQuality.VEG[2].lod_r) + 10.0)
	var tgh := veg.gen.height(target.x, target.z)
	cam.global_position = Vector3(cp.x, veg.gen.height(cp.x, cp.z) + 30.0, cp.z) + o
	cam.look_at(Vector3(target.x, tgh + 6.0, target.z) + o, Vector3.UP)
	print("Kamera %s, Ziel Wald %s (Abstand %.0f m)" % [cam.global_position - o, target, cp.distance_to(target)])
	veg.warm_up()
	for i in 60:
		await process_frame
		if veg.settled() and i > 20:
			break
	var res := []
	for fade in [false, true]:
		for m in veg.mats:
			m.set_shader_parameter("fade_lod", Vegetation.FADE_LOD if fade else 0.01)
			m.set_shader_parameter("fade_near", Vegetation.FADE_NEAR if fade else 0.01)
			m.set_shader_parameter("near_follow_cam", 1.0 if fade else 0.0)
		var tag := "blende" if fade else "hart"
		# LOD1 ↔ LOD2: Wechselradius rückt um SHIFT
		for m in veg.mats:
			m.set_shader_parameter("lod_r", float(GraphicsQuality.VEG[2].lod_r))
		var a := await _grab()
		for m in veg.mats:
			m.set_shader_parameter("lod_r", float(GraphicsQuality.VEG[2].lod_r) + SHIFT)
		var b := await _grab()
		res.append(_compare(a, b, "lod12_" + tag))
		for m in veg.mats:
			m.set_shader_parameter("lod_r", float(GraphicsQuality.VEG[2].lod_r))
	# Nahring LOD0 ↔ LOD1: Kamera 25 m über dem Wald, Blick 25° abwärts; die CPU-Auswahl wird einmal um
	# die Kamera und einmal 20 m versetzt gerechnet (wie kurz vor der nächsten Neuauswahl im Flug).
	var np := cp   # dort steht Wald rundum (das Ziel selbst kann eine Lichtung sein)
	cam.global_position = Vector3(np.x, veg.gen.height(np.x, np.z) + 25.0, np.z) + o
	cam.look_at(cam.global_position + dir * 100.0 - Vector3.UP * 30.0, Vector3.UP)
	veg.warm_up()
	for i in 30:
		await process_frame
	for fade in [false, true]:
		for m in veg.mats:
			m.set_shader_parameter("fade_lod", Vegetation.FADE_LOD if fade else 0.01)
			m.set_shader_parameter("fade_near", Vegetation.FADE_NEAR if fade else 0.01)
			m.set_shader_parameter("near_follow_cam", 1.0 if fade else 0.0)
		var tag := "blende" if fade else "hart"
		var pc := cam.global_position - o
		await _select_near(veg, pc)
		var a := await _grab()
		await _select_near(veg, pc + dir * 20.0)
		var b := await _grab()
		res.append(_compare(a, b, "nah_" + tag))
	for r in res:
		print(r)
	quit(0)


## Nah-Auswahl um p (Gelände) erzwingen und warten, bis sie übernommen ist.
func _select_near(veg: Vegetation, p: Vector3) -> void:
	veg.near_center = Vector3(INF, 0, INF)
	veg._update_near(p, 25.0)
	for i in 30:
		await process_frame
		if veg._near_task < 0 and veg.near_center.x != INF:
			break


func _grab() -> Image:
	for i in 3:
		await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _compare(a: Image, b: Image, tag: String) -> String:
	var w := a.get_width()
	var h := a.get_height()
	var da := a.get_data()
	var db := b.get_data()
	var lim := int(JUMP * 255.0 * 3.0)
	var diff := Image.create(w, h, false, Image.FORMAT_RGB8)
	var bw := w / BLOCK
	var bh := h / BLOCK
	var blocks := PackedInt32Array()
	blocks.resize(bw * bh)
	var total := 0
	for y in h:
		for x in w:
			var i := (y * w + x) * 3
			var d := absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2])
			if d > lim:
				total += 1
				diff.set_pixel(x, y, Color(1, 0.2, 0.1))
				var bi := mini(y / BLOCK, bh - 1) * bw + mini(x / BLOCK, bw - 1)
				blocks[bi] += 1
	var mx := 0
	var hot := 0
	for v in blocks:
		mx = maxi(mx, v)
		if v > BLOCK * BLOCK / 4:
			hot += 1
	a.save_png(out_dir.path_join("m3_18_%s.png" % tag))
	diff.save_png(out_dir.path_join("m3_18_%s_diff.png" % tag))
	return "%s: geänderte Pixel %d, größter 8×8-Block %d %% , Blöcke > 25 %%: %d" % [tag, total,
		mx * 100 / (BLOCK * BLOCK), hot]
