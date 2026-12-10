extends SceneTree
## Grafik-Schritt 1: Lichtverhältnis messen (alt = bis M3.18, neu = GraphicsQuality).
## Ein grauer Würfel (Albedo 0,5) am Flugplatz; gemessen werden die Oberseite (Sonne 48° hoch),
## die Sonnenseite (senkrecht, zur Sonne), die Schattenseite (senkrecht, von der Sonne weg) und
## der Boden daneben. Zwei Durchgänge je Fassung:
##  - linear (Tonemapping linear, Belichtung 0,25 → keine Sättigung): Bestrahlungsverhältnis
##    Schattenseite/Oberseite – Ziel G1: ≈ 0,25–0,35 (bis M3.18 nahe 1).
##  - Anzeige (echtes Tonemapping): sRGB-Werte 0..255 der Flächen, Mittelwert des Bildes.
## xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##   --resolution 640x360 --script res://tools/licht_messung.gd -- [bild_ordner]

var tw: TerrainWorld
var cam: Camera3D
var box: MeshInstance3D
var out_dir := ""


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	_run.call_deferred()


func _run() -> void:
	Vegetation.override_level = 0
	TerrainWorld.overcast_override = 0.0
	tw = TerrainWorld.new()
	root.add_child(tw)
	await process_frame
	var o := tw.origin()
	var af: Dictionary = tw.data.airfields[0]
	var c: Vector3 = af.center + Vector3(120, 0, 0)
	c.y = tw.height_at(c.x, c.z)
	box = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6, 6, 6)
	box.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.5, 0.5).linear_to_srgb()   # Albedo 0,5 linear
	m.roughness = 0.9
	box.material_override = m
	root.add_child(box)
	# Würfel nach der Sonne ausrichten: +X-Seite zeigt zur Sonne (horizontal)
	var sd := tw.sun.global_basis.z
	var sh := Vector3(sd.x, 0, sd.z).normalized()
	box.global_basis = Basis(sh, Vector3.UP, sh.cross(Vector3.UP))
	box.global_position = c + Vector3.UP * 3.0
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 30000.0
	root.add_child(cam)
	cam.make_current()
	# Kamera schräg von oben zwischen Sonnenseite und Schattenseite (sieht beide Seiten nicht – darum
	# zwei Blickrichtungen)
	if OS.get_environment("LICHT_SKY") != "":
		tw.env.sky.process_mode = int(OS.get_environment("LICHT_SKY"))
	if OS.get_environment("LICHT_COLOR") != "":
		tw.env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		tw.env.ambient_light_color = Color(0.5, 0.6, 0.8)
	# Radiance des Himmels (Umgebungslicht) entsteht schrittweise (PROCESS_MODE_INCREMENTAL)
	for i in 200:
		await process_frame
	var res := {}
	for mode in ["alt", "neu"]:
		GraphicsQuality.legacy = mode == "alt"
		GraphicsQuality.apply_environment(tw.env, 0.0)
		tw.sun.light_energy = GraphicsQuality.sun_energy(0.0)
		var r := {}
		for pass_ in ["linear", "anzeige"]:
			if pass_ == "linear":
				tw.env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
				tw.env.tonemap_exposure = 0.25
				tw.env.adjustment_enabled = false
				tw.env.glow_enabled = false
			else:
				GraphicsQuality.apply_environment(tw.env)
			# Blick A: von der Sonnenseite (sieht Oberseite + Sonnenseite + Boden in der Sonne)
			var sa := await _look(sh, sd)
			# Blick B: von der Schattenseite (sieht Oberseite + Schattenseite + Boden im Schlagschatten)
			var sb := await _look(-sh, sd)
			var f := _lin if pass_ == "linear" else _id
			r[pass_] = {"oben": f.call(sa.top), "sonnenseite": f.call(sa.side), "schattenseite": f.call(sb.side),
				"boden_sonne": f.call(sa.ground), "boden_schatten": f.call(sb.ground), "bild": sa.mean}
			if out_dir != "" and pass_ == "anzeige":
				sa.img.save_png(out_dir.path_join("licht_%s_sonnenseite.png" % mode))
				sb.img.save_png(out_dir.path_join("licht_%s_schattenseite.png" % mode))
		res[mode] = r
	for mode in res:
		var lin: Dictionary = res[mode].linear
		var dsp: Dictionary = res[mode].anzeige
		print("== %s" % mode)
		print("  linear (×4): oben %.3f  Sonnenseite %.3f  Schattenseite %.3f  Boden Sonne %.3f  Boden Schatten %.3f" % [
			lin.oben * 4, lin.sonnenseite * 4, lin.schattenseite * 4, lin.boden_sonne * 4, lin.boden_schatten * 4])
		print("  Verhältnis Schattenseite/Oberseite %.2f, Schattenseite/Sonnenseite %.2f, Boden Schatten/Sonne %.2f" % [
			lin.schattenseite / maxf(lin.oben, 1e-4), lin.schattenseite / maxf(lin.sonnenseite, 1e-4),
			lin.boden_schatten / maxf(lin.boden_sonne, 1e-4)])
		print("  Anzeige sRGB: oben %d  Sonnenseite %d  Schattenseite %d  Boden Sonne %d  Boden Schatten %d  Bildmittel %d" % [
			_s(dsp.oben), _s(dsp.sonnenseite), _s(dsp.schattenseite), _s(dsp.boden_sonne), _s(dsp.boden_schatten), _s(dsp.bild)])
	quit(0)


func _lin(v: float) -> float:
	return Color(v, v, v).srgb_to_linear().r


func _id(v: float) -> float:
	return v


func _s(v: float) -> int:
	return roundi(v * 255.0)


## Kamera auf der Seite dir (horizontal) des Würfels, 14 m entfernt, 6 m höher; misst Flächenmitten.
func _look(dir: Vector3, sd: Vector3) -> Dictionary:
	var c := box.global_position
	var side := dir.cross(Vector3.UP)
	cam.global_position = c + dir * 14.0 + Vector3.UP * 5.0 + side * 3.0
	cam.look_at(c, Vector3.UP)
	for i in 6:
		await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var top := _sample(img, c + Vector3.UP * 3.0)
	var sidev := _sample(img, c + dir * 3.0 - Vector3.UP * 0.5)
	# Boden: in Blickrichtung der Kamera vor dem Würfel (Sonne) bzw. im Schlagschatten hinter dem Würfel
	var g: Vector3
	if dir.dot(Vector3(sd.x, 0, sd.z)) > 0.0:
		g = c + dir * 7.0 - side * 4.0
	else:
		g = c + dir * 5.0   # Schatten fällt von der Sonne weg (Sonne 48° → Schattenlänge ≈ 5,4 m je 6 m)
	g.y = tw.height_at(g.x, g.z) + 0.05
	var ground := _sample(img, g)
	var mean := 0.0
	var d := img.get_data()
	for i in range(0, d.size(), 3 * 7):
		mean += (d[i] + d[i + 1] + d[i + 2]) / 3.0
	mean /= float(d.size() / (3 * 7)) * 255.0
	return {"top": top, "side": sidev, "ground": ground, "mean": mean, "img": img}


## Mittel 5×5 Pixel um den projizierten Punkt, als linearer Wert 0..1 (Bild ist sRGB).
func _sample(img: Image, p: Vector3) -> float:
	var sp := cam.unproject_position(p)
	var acc := 0.0
	var n := 0
	for y in range(-2, 3):
		for x in range(-2, 3):
			var px := Vector2i(clampi(int(sp.x) + x, 0, img.get_width() - 1), clampi(int(sp.y) + y, 0, img.get_height() - 1))
			var col := img.get_pixelv(px)
			acc += (col.r + col.g + col.b) / 3.0
			n += 1
	return acc / n
