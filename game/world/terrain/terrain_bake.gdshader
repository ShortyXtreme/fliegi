shader_type canvas_item;
// Grafik-Schritt 2 (G3): vorberechnete Geländeschatten für die feste Nachmittagssonne (Azimut 216°, Höhe 48°).
// Läuft EINMAL beim Laden in einem SubViewport (TerrainBake), ein Pixel je Höhenpunkt (samples²):
//   R = Sonnen-Sichtbarkeit (weicher Schlagschatten von Hügeln/Kämmen, Halbschatten ≈ 2°)
//   G = Himmels-Sichtbarkeit (Horizont-AO aus 8 Richtungen bis ≈ 1 km: Täler und Hangfüße dunkler)
//   B, A = Geländenormale x, z (0,5 + 0,5 · n) aus der vollen Höhenkarte (im Gelände bis 1,5–3 km genutzt)
// Kosten zur Laufzeit: eine Texturabfrage im Gelände-Shader.
render_mode unshaded, blend_disabled;

uniform sampler2D heightmap : filter_nearest, repeat_disable;
uniform int samples = 2049;
uniform float spacing = 19.53125;
// Richtung zur Sonne (Welt, normiert)
uniform vec3 sun_dir = vec3(-0.39, 0.74, 0.54);
uniform int sun_steps = 48;
uniform int ao_dirs = 8;
uniform int ao_steps = 14;

float Hf(vec2 g) {
	g = clamp(g, vec2(0.0), vec2(float(samples - 1)));
	vec2 i = floor(g);
	vec2 f = g - i;
	ivec2 p = ivec2(i);
	ivec2 m = ivec2(samples - 1);
	float a = texelFetch(heightmap, min(p, m), 0).r;
	float b = texelFetch(heightmap, min(p + ivec2(1, 0), m), 0).r;
	float c = texelFetch(heightmap, min(p + ivec2(0, 1), m), 0).r;
	float d = texelFetch(heightmap, min(p + ivec2(1, 1), m), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 g = min(floor(UV * float(samples)), vec2(float(samples - 1)));
	float h0 = Hf(g);
	// Normale wie im Gelände-Shader (Zentraldifferenz, 1 Zelle)
	float hl = Hf(g - vec2(1.0, 0.0));
	float hr = Hf(g + vec2(1.0, 0.0));
	float hd = Hf(g - vec2(0.0, 1.0));
	float hu = Hf(g + vec2(0.0, 1.0));
	vec3 n = normalize(vec3(hl - hr, 2.0 * spacing, hd - hu));

	// Sonne: entlang der Sonnenrichtung über das Gelände, Schrittweite wächst (20 m … ≈ 0,9 km; Kamm 600 m höher wirft bei 48° ≈ 540 m)
	vec2 sd = normalize(sun_dir.xz);
	float tan_e = sun_dir.y / max(length(sun_dir.xz), 1e-3);
	float vis = 1.0;
	float s = spacing;
	for (int i = 0; i < sun_steps; i++) {
		float hs = Hf(g + sd * (s / spacing));
		float ray = h0 + 0.5 + s * tan_e;
		// Winkelabstand zum Kamm (≈ rad); Halbschatten ±0,035 (≈ 2°) gegen Treppen im 19,5-m-Raster
		vis = min(vis, smoothstep(-0.035, 0.035, (ray - hs) / s));
		s *= 1.085;
	}

	// Himmel: höchster Horizont je Richtung, relativ zur eigenen Hangebene (die dunkelt schon die Normale)
	float sky = 0.0;
	for (int k = 0; k < ao_dirs; k++) {
		float a = (float(k) + 0.5) * 6.2831853 / float(ao_dirs);
		vec2 dir = vec2(cos(a), sin(a));
		float plane = -dot(n.xz, dir) / max(n.y, 0.2);   // Steigung der Hangebene in diese Richtung
		float best = plane;
		float t = spacing;
		for (int j = 0; j < ao_steps; j++) {
			best = max(best, (Hf(g + dir * (t / spacing)) - h0) / t);
			t *= 1.35;
		}
		float occ = atan(best) - atan(plane);
		sky += 1.0 - sin(clamp(occ, 0.0, 1.5));
	}
	sky /= float(ao_dirs);
	COLOR = vec4(vis, sky, n.x * 0.5 + 0.5, n.z * 0.5 + 0.5);
}
