// Grafik „Ambient Occlusion“: weiche Kontakt- und Eckenschatten als durchsichtige, unbeleuchtete Flächen
// (kein Tiefenpuffer nötig, läuft in Forward+ und Compatibility). shape 0 = abgerundetes Rechteck (Kisten,
// Wagen), 1 = Ellipse (Räder, Figuren, Rumpf), 2 = Streifen an einer Kante (UV.y 0 = in der Ecke, 1 = frei).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform int shape = 0;
// 0 = aus (Einstellung „Umgebungsverdeckung“): die Fläche fällt auf einen Punkt zusammen
uniform float strength = 0.5;

void vertex() {
	if (strength <= 0.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float a;
	if (shape == 2) {
		a = 1.0 - clamp(UV.y, 0.0, 1.0);
		a *= a;
	} else {
		vec2 q = abs(UV - 0.5) * 2.0;
		float d = shape == 1 ? length(q) : length(max(q - 0.4, vec2(0.0))) / 0.6 ;
		a = 1.0 - smoothstep(shape == 1 ? 0.15 : 0.0, 1.0, d);
	}
	// ab 60 m ausblenden (aus der Luft keine Höfe, kein Flimmern)
	a *= 1.0 - smoothstep(60.0, 150.0, length(VERTEX));
	ALBEDO = vec3(0.0);
	ALPHA = a * strength;
}
