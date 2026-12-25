extends TestSuite
## Grafik-Schritt 2 (docs/grafik_schritt2.md): G5 Atmosphäre/Luftperspektive, G3 Schatten (vorberechnete
## Geländeschatten, Kaskaden je Lage), G6 Wolkenschatten aus der Wetterkarte, G7 Hex-Tiling/Makro-Variation.
## Headless gibt es keinen Renderer: geprüft werden das Modell (CPU-Spiegel der Shader-Formeln), die Werte je
## Stufe und dass die Shader die gemeinsamen Includes nutzen. Bilder: tools/screenshot_grafik.gd.

const SUN := Vector3(-0.39, 0.74, 0.54)


static func _code(path: String) -> String:
	var r = load(path)
	if r is Shader:
		return (r as Shader).code
	if r is ShaderInclude:
		return (r as ShaderInclude).code
	return ""


## G5: Lesbarkeit (Gegner in Kampfentfernung klar), Dunst in der Ferne, klare Luft über der Dunstschicht,
## bläuliche Ferne (Rayleigh), Sonnenhof (Vorwärtsstreuung), Bedeckung dichter.
func test_atmosphere_model() -> Array:
	var sd := SUN.normalized()
	var f_2k_ground := Atmosphere.fog_amount(200.0, Vector3(2000, 0, 0), 0.0)
	var f_2k_air := Atmosphere.fog_amount(1200.0, Vector3(2000, 0, 0), 0.0)
	var f_3k_air := Atmosphere.fog_amount(1200.0, Vector3(3000, 0, 0), 0.0)
	var f_60k := Atmosphere.fog_amount(200.0, Vector3(60000, 0, 0), 0.0)
	var readable := f_2k_ground < 0.15 and f_2k_air < 0.10 and f_3k_air < 0.13
	var far := f_60k > 0.95
	# Extinktion je Meter auf 150 m und auf 1.800 m (über der Dunstschicht ≤ 45 %)
	var e_low := Atmosphere.fog_amount(150.0, Vector3(100, 0, 0), 0.0)
	var e_high := Atmosphere.fog_amount(1800.0, Vector3(100, 0, 0), 0.0)
	var clear_above := e_high < 0.45 * e_low
	var s := Atmosphere.scatter(200.0, Vector3(10000, 0, 0), sd, Color(1.05, 1.0, 0.9), 0.0)
	var tau: Vector3 = s.tau
	var blue := tau.z > tau.x * 1.3
	var hz := Vector3(sd.x, 0, sd.z).normalized() * 10000.0
	var toward: Vector3 = Atmosphere.scatter(200.0, hz, sd, Color(1.05, 1.0, 0.9), 0.0).I
	var away: Vector3 = Atmosphere.scatter(200.0, -hz, sd, Color(1.05, 1.0, 0.9), 0.0).I
	var halo := toward.y > away.y * 1.2
	var oc_denser := Atmosphere.fog_amount(200.0, Vector3(10000, 0, 0), 1.0) > Atmosphere.fog_amount(200.0, Vector3(10000, 0, 0), 0.0)
	return [readable and far and clear_above and blue and halo and oc_denser,
		"2 km am Boden %.0f %%, 2/3 km auf 1.200 m %.0f/%.0f %%, 60 km %.0f %%, Extinktion 1.800/150 m %.2f, τ blau/rot %.1f, Sonnenhof %.2f/%.2f, Bedeckung dichter %s" % [
		f_2k_ground * 100.0, f_2k_air * 100.0, f_3k_air * 100.0, f_60k * 100.0, e_high / e_low, tau.z / tau.x,
		toward.y, away.y, oc_denser]]


## G5: Godots Nebel (Flugzeuge, Hallen) aus demselben Modell; Shader nutzen das gemeinsame Include.
func test_atmosphere_shared_and_godot_fog() -> Array:
	var env := Environment.new()
	Atmosphere.apply_environment_fog(env, 200.0, 0.0, SUN.normalized(), Color(1.05, 1.0, 0.9), 0.0)
	var d_ground := env.fog_density
	var match_model := absf((1.0 - exp(-d_ground * 2000.0)) - Atmosphere.fog_amount(200.0, Vector3(2000, 0, 0), 0.0)) < 0.02
	Atmosphere.apply_environment_fog(env, 3200.0, 3000.0, SUN.normalized(), Color(1.05, 1.0, 0.9), 0.0)
	var thinner := env.fog_density < d_ground and env.fog_density > 0.0
	var no_double := env.fog_aerial_perspective == 0.0 and env.fog_sky_affect == 0.0 and env.fog_sun_scatter > 0.0
	var users := ["res://world/terrain/terrain.gdshader", "res://world/terrain/terrain_far.gdshader",
		"res://world/terrain/water.gdshader", "res://world/terrain/ground_decal.gdshaderinc",
		"res://world/vegetation/tree.gdshader", "res://world/vegetation/grass.gdshader",
		"res://world/structures/berm.gdshader", "res://world/terrain/wood.gdshader"]
	var missing := []
	for p in users:
		var c := _code(p)
		if not (c.contains("atmosphere.gdshaderinc") and (c.contains("FOG = atmo_fog(") or c.contains("FOG = atmo_fog_far("))):
			missing.append(p.get_file())
	var sky := _code("res://world/terrain/sky_hdri.gdshader")
	var sky_ok := sky.contains("atmo_scatter(") and sky.contains("atmosphere.gdshaderinc")
	return [match_model and thinner and no_double and missing.is_empty() and sky_ok,
		"Godot-Nebel am Boden %.2f·10⁻⁵ (passt %s), auf 3.200 m %.2f·10⁻⁵, ohne Doppelung %s, Shader ohne Include %s, Himmel %s" % [
		d_ground * 1e5, match_model, env.fog_density * 1e5, no_double, str(missing), sky_ok]]


## G3: Kaskaden je Lage und Stufe – am Boden kurz, im Tiefflug weit, in der Höhe kurz; stetig; Stufen geordnet.
func test_shadow_cascades_per_situation() -> Array:
	var old := GraphicsQuality.shadows
	GraphicsQuality.shadows = "mittel"
	var g := GraphicsQuality.shadow_distance(1.5)
	var low := GraphicsQuality.shadow_distance(200.0)
	var high := GraphicsQuality.shadow_distance(2500.0)
	var steady := true
	var prev := GraphicsQuality.shadow_distance(0.0)
	for i in range(1, 3000):
		var d := GraphicsQuality.shadow_distance(i * 1.0)
		if absf(d - prev) > 15.0:   # je Meter Höhe höchstens 15 m (kein Sprung; zeitlich glättet TerrainWorld)
			steady = false
		prev = d
	var tiers := GraphicsQuality.shadow_distance(200.0, "niedrig") < low and low < GraphicsQuality.shadow_distance(200.0, "hoch")
	var l := DirectionalLight3D.new()
	GraphicsQuality.shadows = "niedrig"
	GraphicsQuality.apply_sun_shadows(l, 0.0)
	var two := l.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	GraphicsQuality.shadows = "hoch"
	GraphicsQuality.apply_sun_shadows(l, 0.0)
	var four := l.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS and l.directional_shadow_split_1 < 0.1
	l.free()
	GraphicsQuality.shadows = old
	var preset := GraphicsQuality.PRESET_KEYS.has("schatten") and GraphicsQuality.PRESETS.hoch.schatten == "hoch" \
		and GameSettings.option("schatten").size() > 0
	var ok := g <= 320.0 and low >= 1000.0 and high <= 320.0 and steady and tiers and two and four and preset
	return [ok, "Boden %.0f m, Tiefflug %.0f m, Höhe %.0f m, stetig %s, Stufen %s, Niedrig 2 Kaskaden %s, Hoch 4 %s, Voreinstellung %s" % [
		g, low, high, steady, tiers, two, four, preset]]


## G3: vorberechnete Geländeschatten – Viewport in Höhenkarten-Größe, einmal gezeichnet; Gelände-Shader liest
## Sonne/Himmel/Normale und dämpft im eigenen light() nur das direkte Licht.
func test_terrain_bake_wired() -> Array:
	var b := TerrainBake.create(ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RF)), 2049,
		19.53125, SUN.normalized())
	var vp_ok := b.size == Vector2i(2049, 2049) and b.render_target_update_mode == SubViewport.UPDATE_ONCE \
		and b.transparent_bg and b.rect.material is ShaderMaterial
	b.free()
	var bake := _code("res://world/terrain/terrain_bake.gdshader")
	var bake_ok := bake.contains("sun_dir") and bake.contains("ao_dirs") and bake.contains("COLOR = vec4(vis, sky")
	var ter := _code("res://world/terrain/terrain.gdshader")
	var ter_ok := ter.contains("uniform sampler2D bake_tex") and ter.contains("void light()") \
		and ter.contains("LIGHT_IS_DIRECTIONAL ? v_sun") and ter.contains("AO = mix(1.0, bake.g * bake.g")
	var tw_ok := FileAccess.get_file_as_string("res://world/terrain/terrain_world.gd").contains("_build_bake()")
	return [vp_ok and bake_ok and ter_ok and tw_ok, "Viewport %s, Bake-Shader %s, Gelände light()/AO %s, angebunden %s" % [
		vp_ok, bake_ok, ter_ok, tw_ok]]


## G6: Wolkenschatten aus derselben Wetterkarte und Schicht wie der Himmel; Zug deterministisch aus Weather.time.
func test_cloud_shadow_from_weather_map() -> Array:
	var inc := _code("res://world/sky/cloud_shadow.gdshaderinc")
	var inc_ok := inc.contains("cloud_weather_tex") and inc.contains("sky_cloud_ofs") and inc.contains("float cloud_sun_vis(")
	var users := ["res://world/terrain/terrain.gdshader", "res://world/vegetation/tree.gdshader",
		"res://world/vegetation/grass.gdshader", "res://world/terrain/ground_decal.gdshaderinc"]
	var missing := []
	for p in users:
		if not _code(p).contains("cloud_sun_vis("):
			missing.append(p.get_file())
	var sky := _code("res://world/terrain/sky_hdri.gdshader")
	var sky_map := sky.contains("cloud_cov_at(pos.xz")
	# gleiche Abbildung wie CloudWeatherMap.density_at: Bildpunkt-Mitte → Dichte des Bildpunkts
	var m := CloudWeatherMap.new(7)
	var t := 1234.0
	var dr := CloudWeatherMap.drift(t)
	var px := Vector2i(37, 91)
	var x := (px.x + 0.5) / CloudWeatherMap.RES * CloudWeatherMap.WIDTH - CloudWeatherMap.WIDTH * 0.5 + dr.x
	var z := (px.y + 0.5) / CloudWeatherMap.RES * CloudWeatherMap.WIDTH - CloudWeatherMap.WIDTH * 0.5 + dr.y
	var same := absf(m.density_at(x, z, t) - m.image.get_pixel(px.x, px.y).a) < 0.01
	var tw_src := FileAccess.get_file_as_string("res://world/terrain/terrain_world.gd")
	var det := tw_src.contains("_cloud_ofs = CloudWeatherMap.drift(Weather.time)")
	return [inc_ok and missing.is_empty() and sky_map and same and det,
		"Include %s, ohne Schatten %s, Himmel mit Wetterkarte %s, Abbildung wie CPU %s, Zug deterministisch %s" % [
		inc_ok, str(missing), sky_map, same, det]]


## G7: Hex-Tiling je Stufe (Niedrig aus, Mittel Maßstab B, Hoch A + B), Makro-Variation ab Mittel.
func test_hex_tiling_levels() -> Array:
	var old := GroundTextures.level
	var vals := []
	for lv in [GroundTextures.Level.NIEDRIG, GroundTextures.Level.MITTEL, GroundTextures.Level.HOCH]:
		GroundTextures.level = lv
		var mat := ShaderMaterial.new()
		mat.shader = load("res://world/terrain/terrain.gdshader")
		GroundTextures.apply(mat, "terrain")
		vals.append([mat.get_shader_parameter("tex_hex"), mat.get_shader_parameter("tex_macro"), mat.get_shader_parameter("tex_on")])
	GroundTextures.level = old
	# ohne Texturdateien (Paket fehlt) bleibt alles aus – dann nur prüfen, dass Niedrig aus ist
	var has_tex := float(vals[1][2]) > 0.5
	var ok := float(vals[0][0]) == 0.0 and (not has_tex or (float(vals[1][0]) == 1.0 and float(vals[2][0]) == 2.0
		and float(vals[1][1]) == 1.0))
	var code := _code("res://world/terrain/ground_detail.gdshaderinc")
	var shader_ok := code.contains("void gd_hex_grid(") and code.contains("tex_hex > 0.5") and code.contains("tex_hex > 1.5")
	return [ok and shader_ok, "Stufen [hex, makro, tex] %s, Shader %s" % [str(vals), shader_ok]]


## F8-Bericht: Zeile „Atmosphäre/Schatten wirksam“.
func test_report_line() -> Array:
	var src := FileAccess.get_file_as_string("res://core/feedback_report.gd")
	var line := src.contains("Atmosphäre/Schatten wirksam")
	Atmosphere.update(Vector3(0, 300, 0), SUN.normalized(), Color(1, 1, 1), 0.0)
	var d := Atmosphere.describe()
	return [line and d.contains("Dunst") and d.contains("Hügelschatten"), d]
