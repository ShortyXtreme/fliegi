extends TestSuite
## M3.17 (Tester-Feedback 13-18-40 „strich am boden“): dunkle Striche in der Landschaft.
## Schattenkaskaden überblendet und weich auslaufend; Schlaggrenzen im Gelände-Shader geglättet
## (fwidth) und auf Wiesen nur noch ein Hauch statt dunkler Linie.


func test_sun_shadow_splits_blended() -> Array:
	var l := DirectionalLight3D.new()
	TerrainWorld.setup_sun_shadows(l)
	# Grafik-Schritt 2 (G3): Reichweite je Lage/Stufe (am Boden Mittel 300 m statt fest 800 m)
	var ok := l.shadow_enabled and l.directional_shadow_blend_splits and l.directional_shadow_fade_start <= 0.65 \
		and is_equal_approx(l.directional_shadow_max_distance, GraphicsQuality.shadow_distance(0.0))
	var r := "Überblendung %s, Auslauf ab %.0f %% von %.0f m" % [l.directional_shadow_blend_splits,
		l.directional_shadow_fade_start * 100.0, l.directional_shadow_max_distance]
	l.free()
	return [ok, r]


func test_field_border_lines_soft() -> Array:
	var code := (load("res://world/terrain/terrain.gdshader") as Shader).code
	var aa := code.contains("fwidth(vc.y)") and code.contains("fwidth(reg.y)")
	var meadow_faint := code.contains("mix(0.06, 0.35, fields)") and not code.contains("0.18 * mid * (1.0 - fields)")
	return [aa and meadow_faint, "geglättet (fwidth) %s, Wiesengrenzen schwach %s" % [aa, meadow_faint]]
