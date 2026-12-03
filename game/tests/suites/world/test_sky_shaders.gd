extends TestSuite
## M3.16 (Durchsicht S5, S12 und „Shader in keinem Test“): Himmel und Texturen.
## Headless gibt es keinen Shader-Compiler (Dummy-Renderer). Geprüft wird darum alles, was ohne GPU
## geht: jede .gdshader/.gdshaderinc lädt, Includes existieren, Klammern stimmen, jeder Parameter,
## den das Spiel per set_shader_parameter setzt, ist in einem Shader als uniform deklariert, globale
## Uniforms stehen in project.godot. Den echten Übersetzungslauf mit GPU macht tests/gpu_smoke.sh
## (xvfb, Software-OpenGL; meldet SHADER ERROR als Fehlschlag).

const SKY := "res://world/terrain/sky_hdri.gdshader"


static func _shader_files(dir: String, out: PackedStringArray) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".gdshader") or f.ends_with(".gdshaderinc"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		if not sub.begins_with(".") and sub != "tests":
			_shader_files(dir.path_join(sub), out)


static func _strip_comments(code: String) -> String:
	var re := RegEx.create_from_string("(?s)/\\*.*?\\*/|//[^\\n]*")
	return re.sub(code, "", true)


static func _code_of(path: String) -> String:
	var r = load(path)
	if r is Shader:
		return (r as Shader).code
	if r is ShaderInclude:
		return (r as ShaderInclude).code
	return ""


func test_all_shaders_load_and_parameters_exist() -> Array:
	var files := PackedStringArray()
	_shader_files("res://", files)
	var bad := []
	var uniforms := {}
	var re_u := RegEx.create_from_string("uniform\\s+(?:highp\\s+|mediump\\s+|lowp\\s+)?\\w+\\s+(\\w+)")
	var re_inc := RegEx.create_from_string("#include\\s+\"([^\"\\n]+)\"")
	var re_g := RegEx.create_from_string("global\\s+uniform\\s+\\w+\\s+(\\w+)")
	var globals := []
	for f in files:
		var code := _code_of(f)
		if code == "":
			bad.append("%s lädt nicht" % f.get_file())
			continue
		var c := _strip_comments(code)
		if c.count("{") != c.count("}") or c.count("(") != c.count(")"):
			bad.append("%s Klammern" % f.get_file())
		for m in re_inc.search_all(c):
			var p := m.get_string(1)
			if not p.begins_with("res://"):
				p = f.get_base_dir().path_join(p)
			if not ResourceLoader.exists(p):
				bad.append("%s: Include %s fehlt" % [f.get_file(), p])
		for m in re_u.search_all(c):
			uniforms[m.get_string(1)] = true
		for m in re_g.search_all(c):
			globals.append(m.get_string(1))
	for gname in globals:
		if not ProjectSettings.has_setting("shader_globals/" + gname):
			bad.append("globale Uniform %s fehlt in project.godot" % gname)
	# Parameter, die der Spielcode setzt (Literal), müssen als uniform existieren
	var re_set := RegEx.create_from_string("set_shader_parameter\\(\\s*(?:&)?\"(\\w+)\"")
	var used := {}
	var gds := PackedStringArray()
	_gd_files("res://", gds)
	for f in gds:
		var src := FileAccess.get_file_as_string(f)
		for m in re_set.search_all(src):
			used[m.get_string(1)] = f.get_file()
		# Shader im Code (Shader.new(), code = "...") zählen mit
		for m in re_u.search_all(src):
			uniforms[m.get_string(1)] = true
	for u in used:
		if not uniforms.has(u):
			bad.append("Parameter %s (%s) in keinem Shader" % [u, used[u]])
	return [bad.is_empty() and files.size() >= 10, "%d Shader-Dateien, %d Uniforms, %d gesetzte Parameter, %d globale; Fehler: %s" % [
		files.size(), uniforms.size(), used.size(), globals.size(), str(bad)]]


static func _gd_files(dir: String, out: PackedStringArray) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		if not sub.begins_with(".") and sub != "tests" and sub != "addons":
			_gd_files(dir.path_join(sub), out)


## S5: Himmel ohne TIME/POSITION (sonst Radiance jedes Bild neu), Wolken in Teil-Auflösung je Stufe,
## weniger Schritte bei niedriger Stufe, Kamera/Wolkenzug als globale Uniforms.
func test_sky_cheap_and_tiered() -> Array:
	var c := _strip_comments(_code_of(SKY))
	var re_time := RegEx.create_from_string("\\bTIME\\b")
	var re_pos := RegEx.create_from_string("\\bPOSITION\\b")
	var no_time := re_time.search(c) == null and re_pos.search(c) == null
	var half := c.contains("use_half_res_pass") and c.contains("HALF_RES_COLOR") and c.contains("RENDERER_COMPATIBILITY")
	var q := _strip_comments(TerrainWorld.sky_shader(GroundTextures.Level.NIEDRIG).code)
	var quarter := q.contains("use_quarter_res_pass") and q.contains("QUARTER_RES_COLOR") and not q.contains("HALF_RES")
	var steps := [TerrainWorld.sky_steps(0), TerrainWorld.sky_steps(1), TerrainWorld.sky_steps(2)]
	var tiers: bool = steps[0] < steps[1] and steps[1] <= steps[2] and steps[2] <= 64
	var globals := c.contains("global uniform vec4 sky_view") and c.contains("global uniform vec2 sky_cloud_ofs")
	return [no_time and half and quarter and tiers and globals,
		"ohne TIME/POSITION %s, halbe Auflösung %s, Niedrig Viertel %s, Schritte %s, globale Kamera %s" % [
		no_time, half, quarter, str(steps), globals]]


## S5: In der echten Welt ändert sich die Radiance nicht durch Kamera oder Zeit: Material-Parameter
## bleiben über viele Bilder gleich (nur globale Uniforms laufen), Bedeckung fest.
func test_sky_material_static_while_flying() -> Array:
	var tw := TerrainWorld.new()
	tw.env = Environment.new()
	tw.sun = DirectionalLight3D.new()
	tw.add_child(tw.sun)
	tw.sky_mat = tw._make_sky()
	world.add_child(tw)
	TerrainWorld.overcast_override = 0.0
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	tw._update_sky()
	var m := tw.sky_mat as ShaderMaterial
	var keys := ["overcast", "cloud_steps", "ground_haze", "horizon_color"]
	var before := keys.map(func(k): return m.get_shader_parameter(k))
	var p0: Vector3 = tw.sky_view_pos
	for i in 30:
		cam.global_position += Vector3(4, 1, -3)
		await get_tree().process_frame
		tw._update_sky()
	var after := keys.map(func(k): return m.get_shader_parameter(k))
	var p1: Vector3 = tw.sky_view_pos
	TerrainWorld.overcast_override = -1.0
	var same := before == after
	var moved := p1.distance_to(p0) > 10.0
	tw.queue_free()
	cam.queue_free()
	return [same and moved, "Material unverändert %s, Kamera als globale Uniform mitgeführt %s" % [same, moved]]


## S12: Unter dem Horizont die Farbe des vernebelten Geländes: dunkler als der Dunst darüber
## (Horizontfarbe), grünlich statt Graublau (Grün über Rot und Blau).
func test_ground_haze_darker_than_old_band() -> Array:
	var fog: Color = TerrainWorld.FOG_COLOR[0]
	var fl := fog.srgb_to_linear()
	var gh := TerrainWorld.ground_haze_color(TerrainWorld.ground_fog_color(0.0), TerrainWorld.FOG_DENSITY[0], TerrainWorld.SUN_ENERGY[0], 8000.0)
	var old := fl * 0.8
	var lum := func(c: Color) -> float: return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	# dunkler als der Himmelsdunst darüber (Horizontfarbe), grünlich wie Gelände statt Graublau
	var darker: bool = lum.call(gh) < lum.call(fl) * 0.9
	var less_blue: bool = gh.b < gh.g and gh.r < gh.g
	var code := _code_of(SKY)
	var used := code.contains("ground_haze")
	return [darker and less_blue and used, "Gelände-Dunst %s (Helligkeit %.3f) gegen alt %s (%.3f); weniger blau %s" % [
		gh, lum.call(gh), old, lum.call(old), less_blue]]


## S5: Messung im F8-Bericht – Himmelsanteil aus der Kamera, GPU-Zeit getrennt nach viel/wenig Himmel.
func test_sky_stats_report() -> Array:
	SkyStats.reset()
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 10, 0), Vector3(0, 60, -5))
	await _step(1)
	var up := SkyStats.sky_fraction(cam)
	cam.look_at_from_position(Vector3(0, 10, 0), Vector3(0, -40, -5))
	var down := SkyStats.sky_fraction(cam)
	cam.queue_free()
	for i in 600:
		SkyStats.add_sample(9.0, 3.0, 0.9, 1.0 / 60.0)
		SkyStats.add_sample(6.0, 3.0, 0.1, 1.0 / 60.0)
	var lines := "\n".join(SkyStats.report_lines())
	var ok: bool = up > 0.9 and down < 0.1 and lines.contains("Differenz") and lines.contains("+3.00 ms") \
		and lines.contains("Schritte")
	SkyStats.reset()
	var none := "\n".join(SkyStats.report_lines()).contains("nicht messbar")
	return [ok and none, "Himmel oben %.2f, unten %.2f; Bericht: %s" % [up, down, lines.replace("\n", " | ")]]


## M3.16 (Durchsicht S11/K6): Feldfarben ohne Rosa/Lila – jede Grundfarbe der Schläge, auch mit dem
## stärksten Farbstich je Schlag, hat Grün nicht unter Rot UND Blau zugleich (Magenta) und Blau
## nie über Grün; der Farbstich verschiebt Rot und Blau gegenläufig.
func test_field_palette_plausible() -> Array:
	var code := FileAccess.get_file_as_string("res://world/terrain/terrain.gdshader")
	var i0 := code.find("if (cell < 0.14)")
	var i1 := code.find("fcol *= 0.86", i0)
	if i0 < 0 or i1 < 0:
		return [false, "Feldblock nicht gefunden"]
	var block := code.substr(i0, i1 - i0)
	var re := RegEx.create_from_string("fcol = (?:mix\\()?vec3\\(([\\d.]+), ([\\d.]+), ([\\d.]+)\\)")
	var re_t := RegEx.create_from_string("vec3\\(1\\.0 \\+ ([\\d.]+) \\* tint, 1\\.0 \\+ ([\\d.]+) \\* tint, 1\\.0 - ([\\d.]+) \\* tint\\)")
	var mt := re_t.search(code)
	if mt == null:
		return [false, "Farbstich nicht gefunden"]
	var tr := float(mt.get_string(1))
	var tg := float(mt.get_string(2))
	var tb := float(mt.get_string(3))
	var bad := []
	var n := 0
	for m in re.search_all(block):
		var c := Vector3(float(m.get_string(1)), float(m.get_string(2)), float(m.get_string(3)))
		n += 1
		for t in [-0.5, 0.5]:
			var k := Vector3(c.x * (1.0 + tr * t), c.y * (1.0 + tg * t), c.z * (1.0 - tb * t))
			if (k.y < k.x and k.y < k.z) or k.z > k.y * 1.02:
				bad.append("%s (Stich %.1f)" % [c, t])
	return [bad.is_empty() and n >= 6, "%d Feldfarben, Stich R +%.2f / B -%.2f; Magenta/Lila: %s" % [n, tr, tb, str(bad)]]


## M3.16 (S11/K7): Pistengrund mit weichem, ausgefranstem Rand statt harter Kante.
func test_runway_edge_soft() -> Array:
	var l := AirfieldLayout.make_default(0, TerrainWorld.RUNWAY_LENGTH, TerrainWorld.RUNWAY_WIDTH, Nations.BLUE)
	var node := Node3D.new()
	world.add_child(node)
	AirfieldDressing._runway(node, l)
	var rw: MeshInstance3D = node.get_node_or_null("Runway")
	var ok := false
	var txt := "keine Piste"
	if rw != null:
		var m := rw.material_override as ShaderMaterial
		var e: float = m.get_shader_parameter("edge_m") if m != null else 0.0
		var w: float = (rw.mesh as PlaneMesh).size.x
		ok = m != null and m.shader.resource_path.ends_with("ground_decal.gdshader") and e >= 3.0 \
			and w >= l.runway_width + e
		txt = "Randverlauf %.1f m, Fläche %.0f m breit (Piste %.0f m)" % [e, w, l.runway_width]
	node.queue_free()
	return [ok, txt]


## M3.16 (S11/K8): Hallenboden grau (Betonplatte über dem bläulichen Atlas-Boden), auf allen Stufen.
func test_hangar_floor_grey() -> Array:
	var h: Node3D = AirfieldOps.load_model("hangar")
	if h == null:
		return [false, "kein Hallenmodell"]
	world.add_child(h)
	AirfieldOps.dress_hangar(h)
	var f: MeshInstance3D = h.get_node_or_null("concrete_floor")
	var ok := false
	var txt := "keine Bodenplatte"
	if f != null:
		var bb := GroundNav.model_aabb(h)
		var inside := bb.grow(0.1).has_point(h.global_transform * f.position)
		var c: Color = AirfieldOps.HANGAR_FLOOR_COLOR[0]
		var grey := absf(c.r - c.b) < 0.05 and c.b <= c.r
		ok = inside and grey and (f.mesh as PlaneMesh).size.x > 5.0
		txt = "Platte %s, innen %s, grau %s" % [(f.mesh as PlaneMesh).size, inside, grey]
	h.queue_free()
	return [ok, txt]
