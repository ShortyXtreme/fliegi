extends TestSuite
## Grafik-Schritt 1 (GraphicsQuality): Voreinstellungen Niedrig/Mittel/Hoch über die bestehende
## Einstellungslogik (gespeichert in user://flugkern.cfg), „Benutzerdefiniert“ bei Einzeländerung,
## Kantenglättung je Stufe (FSR2 77 % bei Mittel, kein MSAA), Licht/Farbe (AgX, Sonne gegen
## Umgebungslicht), Wolken-Einstellung mit Rückfall auf den einfachen Himmel ohne RenderingDevice.

var _backup := ""


func _save_cfg() -> void:
	_backup = FileAccess.get_file_as_string(GameSettings.PATH) if FileAccess.file_exists(GameSettings.PATH) else ""


func _restore_cfg() -> void:
	if _backup == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	else:
		var f := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
		f.store_string(_backup)
		f.close()
	GameSettings.apply_runtime()


func test_presets_saved_and_derived() -> Array:
	_save_cfg()
	GameSettings.set_value("grafik", "hoch")
	var hi: bool = GameSettings.get_value("grafik") == "hoch" and GameSettings.get_value("kantenglaettung") == "fsr2" \
		and GameSettings.get_value("texturen") == "hoch" and GameSettings.get_value("vegetation") == "hoch" \
		and GameSettings.get_value("ssao") == "hoch"
	# Einzelwert ändern → Benutzerdefiniert; ▶ auf der Voreinstellung → wieder eine feste Stufe
	GameSettings.set_value("glow", "aus")
	var custom: bool = GameSettings.get_value("grafik") == "benutzer" and GameSettings.label_of("grafik") == "Benutzerdefiniert"
	GameSettings.cycle("grafik", 1)
	var back_mid: bool = GameSettings.get_value("grafik") == "mittel" and GameSettings.get_value("glow") == "an"
	GameSettings.cycle("grafik", -1)
	var low: bool = GameSettings.get_value("grafik") == "niedrig" and GameSettings.get_value("kantenglaettung") == "smaa" \
		and GameSettings.get_value("ssao") == "aus" and GameSettings.get_value("glow") == "aus"
	# gespeichert: Datei neu lesen
	var c := ConfigFile.new()
	c.load(GameSettings.PATH)
	var saved: bool = c.get_value("grafik", "kantenglaettung", "") == "smaa" and c.get_value("m3_13", "texturen", "") == "niedrig"
	GameSettings.apply_runtime()
	var applied: bool = GraphicsQuality.aa == "smaa" and GraphicsQuality.ao == "aus" and GraphicsQuality.glow == "aus" \
		and GroundTextures.level == GroundTextures.Level.NIEDRIG
	_restore_cfg()
	return [hi and custom and back_mid and low and saved and applied,
		"Hoch %s, Benutzer %s, ▶ Mittel %s, ◀ Niedrig %s, gespeichert %s, angewendet %s" % [hi, custom, back_mid, low, saved, applied]]


func test_defaults_are_medium() -> Array:
	_save_cfg()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	var mid: bool = GameSettings.get_value("grafik") == "mittel" and GameSettings.get_value("kantenglaettung") == "fsr2_77" \
		and GameSettings.get_value("wolken") == "einfach"
	_restore_cfg()
	return [mid, "Standard Mittel/FSR2 77 %%/Wolken einfach: %s" % mid]


func test_viewport_settings_per_level() -> Array:
	var mid := GraphicsQuality.viewport_settings("fsr2_77", true)
	var hi := GraphicsQuality.viewport_settings("fsr2", true)
	var lo := GraphicsQuality.viewport_settings("smaa", true)
	var taa := GraphicsQuality.viewport_settings("taa", true)
	var compat := GraphicsQuality.viewport_settings("fsr2_77", false)
	var ok: bool = mid.mode == Viewport.SCALING_3D_MODE_FSR2 and is_equal_approx(mid.scale, 0.77) \
		and mid.msaa == Viewport.MSAA_DISABLED \
		and hi.mode == Viewport.SCALING_3D_MODE_FSR2 and is_equal_approx(hi.scale, 1.0) and hi.msaa == Viewport.MSAA_DISABLED \
		and lo.ssaa == Viewport.SCREEN_SPACE_AA_SMAA and lo.scale < 1.0 and lo.msaa == Viewport.MSAA_DISABLED \
		and taa.taa and taa.msaa == Viewport.MSAA_DISABLED \
		and compat.msaa == Viewport.MSAA_2X and is_equal_approx(compat.scale, 1.0)
	return [ok, "Mittel %s, Hoch %s, Niedrig %s, TAA %s, Compatibility %s" % [mid, hi, lo, taa, compat]]


func test_light_and_color_style() -> Array:
	var env := Environment.new()
	GraphicsQuality.legacy = false
	GraphicsQuality.glow = "an"
	GraphicsQuality.ao = "niedrig"
	GraphicsQuality.apply_environment(env, 0.0)
	var ok := env.tonemap_mode == Environment.TONE_MAPPER_AGX and env.tonemap_agx_contrast > 1.25 \
		and env.adjustment_enabled and env.adjustment_saturation < 1.0 and env.adjustment_saturation > 0.85 \
		and env.glow_enabled and env.glow_hdr_threshold >= 1.0 and env.glow_bloom == 0.0 \
		and env.ssao_enabled and env.ssao_light_affect == 0.0 and env.ssao_radius <= 1.5
	# Sonne kräftig gegen Umgebungslicht (Verhältnis deutlich größer als bis M3.18: 0,75 : 0,55)
	var ratio := GraphicsQuality.sun_energy(0.0) / GraphicsQuality.ambient_energy(0.0)
	var old_ratio := GraphicsQuality.LEGACY_SUN[0] / GraphicsQuality.LEGACY_AMBIENT
	ok = ok and ratio > old_ratio * 2.0 and GraphicsQuality.sun_energy(1.0) < GraphicsQuality.sun_energy(0.0)
	GraphicsQuality.glow = "aus"
	GraphicsQuality.ao = "aus"
	GraphicsQuality.apply_environment(env)
	ok = ok and not env.glow_enabled and not env.ssao_enabled
	# Vergleichsfassung (Vorher-Bilder) wie bis M3.18
	GraphicsQuality.legacy = true
	GraphicsQuality.apply_environment(env, 0.0)
	var legacy_ok: bool = env.tonemap_mode == Environment.TONE_MAPPER_FILMIC and is_equal_approx(env.ambient_light_energy, 0.55) \
		and is_equal_approx(GraphicsQuality.sun_energy(0.0), 0.75)
	GraphicsQuality.legacy = false
	GraphicsQuality.glow = "an"
	GraphicsQuality.ao = "niedrig"
	return [ok and legacy_ok, "Stil %s (Sonne/Umgebung %.1f statt %.1f), alt %s" % [ok, ratio, old_ratio, legacy_ok]]


## Die Welt übernimmt Licht/Farbe; „Volumetrisch (Test)“ ohne RenderingDevice (headless) lässt den
## einfachen Himmel samt Wolken-Raymarch unverändert.
func test_world_uses_style_and_cloud_fallback() -> Array:
	var tw := TerrainWorld.new()
	tw.build_visuals = true
	get_tree().root.add_child(tw)
	await _step(2)
	var styled: bool = tw.env != null and tw.env.tonemap_mode == Environment.TONE_MAPPER_AGX \
		and is_equal_approx(tw.sun.light_energy, GraphicsQuality.sun_energy(tw.overcast))
	var old := GraphicsQuality.clouds
	GraphicsQuality.configure(GraphicsQuality.aa, GraphicsQuality.ao, GraphicsQuality.glow, "volumetrisch")
	await _step(1)
	var steps: int = (tw.sky_mat as ShaderMaterial).get_shader_parameter("cloud_steps")
	var fallback: bool = not VolumetricClouds.supported() and tw.vol_clouds == null and steps > 0
	GraphicsQuality.configure(GraphicsQuality.aa, GraphicsQuality.ao, GraphicsQuality.glow, old)
	tw.queue_free()
	await _step(2)
	return [styled and fallback, "AgX/Sonne %s, Rückfall einfacher Himmel %s (Schritte %d)" % [styled, fallback, steps]]


## Wetterkarte: deterministisch (gleicher Seed → gleiche Dichte), wandert mit der Wetterzeit,
## CPU-Abfrage passt zur Textur (Mitte = Pixel der Kartenmitte).
func test_cloud_weather_map_deterministic() -> Array:
	var a := CloudWeatherMap.new(42)
	var b := CloudWeatherMap.new(42)
	var c := CloudWeatherMap.new(43)
	var same := true
	var differs := false
	var vals := []
	for i in 16:
		var x := -18000.0 + i * 2400.0
		var z := 9000.0 - i * 1300.0
		var da := a.density_at(x, z, 0.0)
		same = same and is_equal_approx(da, b.density_at(x, z, 0.0))
		differs = differs or absf(da - c.density_at(x, z, 0.0)) > 0.05
		vals.append(da)
	var lo: float = vals.min()
	var hi: float = vals.max()
	# Wanderung: nach t Sekunden liegt das Muster um drift(t) versetzt
	var dr := CloudWeatherMap.drift(600.0)
	var moved := is_equal_approx(a.density_at(1000.0 + dr.x, 2000.0 + dr.y, 600.0), a.density_at(1000.0, 2000.0, 0.0))
	var cov := CloudWeatherMap.coverage_param(0.0) < CloudWeatherMap.coverage_param(1.0)
	var ok := same and differs and hi - lo > 0.2 and moved and cov
	return [ok, "gleich %s, anderer Seed anders %s, Spanne %.2f..%.2f, Wanderung %s" % [same, differs, lo, hi, moved]]


## Addon vorhanden, Lizenz MIT beigelegt, Compute-Shader importiert und ohne Fehler nach SPIR-V übersetzt.
func test_sunshine_clouds_addon() -> Array:
	var lic := FileAccess.get_file_as_string("res://addons/SunshineClouds2/LICENSE")
	var mit := lic.contains("MIT License") and lic.contains("David House")
	var errs := []
	for f in ["SunshineCloudsCompute.glsl", "SunshineCloudsPreCompute.glsl", "SunshineCloudsPostCompute.glsl",
			"SunshineCloudsDisplay.glsl"]:
		var sf: RDShaderFile = load("res://addons/SunshineClouds2/" + f)
		if sf == null:
			errs.append(f + ": nicht geladen")
			continue
		if sf.base_error != "":
			errs.append(f + ": " + sf.base_error)
		var sp := sf.get_spirv()
		for st in ["compute", "vertex", "fragment"]:
			var e: String = sp.get("compile_error_" + st)
			if e != "":
				errs.append("%s/%s: %s" % [f, st, e.left(200)])
		var has_code := sp.bytecode_compute.size() > 0 or sp.bytecode_vertex.size() > 0
		if not has_code:
			errs.append(f + ": kein SPIR-V")
	var script := load(VolumetricClouds.ADDON_EFFECT)
	return [mit and errs.is_empty() and script != null, "MIT %s, Fehler %s" % [mit, str(errs)]]
