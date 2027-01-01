shader_type spatial;
// M3.7: Bäume und Büsche (MultiMesh). Grafik G8: Modelle mit Blattkarten (VegetationMeshes), Stamm mit
// Rinde; fern zeichnet tree_far.gdshader Bildkarten. Detailstufe je Instanz: mode 0 = nah (LOD0, von der
// CPU ausgewählt), 1 = mittel (LOD1, ohne die Nah-Instanzen und ohne alles hinter lod_r).
// Wind: Wiegen nach Höhe, Blattkarten flattern, Phase und Farbton je Instanz aus der Lage.
// M3.18 (G4 „Bäume springen“): keine harten Wechsel. Jede Instanz bekommt aus ihrer Lage die
// Gewichte w0 (LOD0, fällt über fade_near innen an near_r um die Kamera; nur Instanzen der
// CPU-Auswahl bis near_sel_r um near_center), w1/w2 (LOD1/Fern, Übergang über fade_lod
// um lod_r). Jede Stufe zeichnet nur die Pixel, deren Bildschirm-Dither in ihrem Anteil
// [lo, hi) liegt – die Stufen ergänzen sich pixelgenau, der Baum wird nie leer oder doppelt.
// UV2.x = 1 Laub (Atlas, ausgeschnitten), 0 Rinde.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://world/sky/atmosphere.gdshaderinc"
#include "res://world/sky/cloud_shadow.gdshaderinc"

uniform int mode = 0;
uniform vec3 near_center = vec3(0.0);
uniform float near_r = 0.0;
uniform float near_sel_r = 0.0;        // Auswahlradius der CPU um near_center (LOD0-Instanzen)
uniform float near_follow_cam = 1.0;   // 1 = Nahring um die Kamera (M3.18), 0 = um near_center (M3.17, Vergleich)
uniform float lod_r = 330.0;
uniform float fade_lod = 70.0;
uniform float fade_near = 25.0;
uniform float wind = 1.0;
global uniform vec4 wind_state;   // M3.8: x, z Richtung „wohin“, y Stärke m/s, w Böe 0..1
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Abgestimmt auf die Waldfarbe des Geländes (gedeckt, IL-2): kein Sprung am Rand der Sichtweite
uniform float leaf_gain = 0.74;
uniform float bark_gain = 1.6;
// M3.13: Rinde bark_platanus (Poly Haven, CC0) an den Stämmen – Farbe RGB, Normale RG + Rauheit B + AO A.
// Triplanar im Objektraum, wirkt als Verhältnis zur Mittelfarbe auf die Vertexfarbe; nur bis ~120 m
// (GroundTextures, Stufe Niedrig: aus).
uniform sampler2D bark_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 bark_mean = vec3(0.1, 0.07, 0.05);
uniform float tex_on = 0.0;
uniform float bark_size = 1.1;
// Grafik „AO“: Stammfuß im Schatten (0 = aus)
uniform float cavity = 0.0;

varying vec3 tint;
varying vec3 lpos;
varying vec3 lnrm;
varying flat vec2 band;   // Dither-Anteil [lo, hi) dieser Stufe

void vertex() {
	vec3 io = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// M3.18: Hauptkamera auch im Schattenpass (dort ist INV_VIEW_MATRIX das Licht)
	vec3 cam = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	float d = distance(io, cam);
	float keep = 1.0;
	float w0 = 0.0;
	if (near_r > 0.0 && distance(io.xz, near_center.xz) < near_sel_r) {
		vec2 rc = mix(near_center.xz, cam.xz, near_follow_cam);
		w0 = 1.0 - smoothstep(near_r - fade_near, near_r, distance(io.xz, rc));
	}
	float wl = 1.0 - smoothstep(lod_r - 0.5 * fade_lod, lod_r + 0.5 * fade_lod, d);
	float w1 = (1.0 - w0) * wl;
	band = mode == 0 ? vec2(0.0, w0) : vec2(w0, w0 + w1);
	if (band.y - band.x < 0.004) keep = 0.0;
	// Farbton und Wind-Phase je Instanz aus der Lage (keine Instanzdaten nötig)
	vec3 hv = fract(sin(vec3(dot(io.xz, vec2(12.9898, 78.233)), dot(io.xz, vec2(39.346, 11.135)),
		dot(io.xz, vec2(73.156, 52.235)))) * 43758.5453);
	float ph = hv.x * 6.2832;
	lpos = VERTEX;
	lnrm = NORMAL;
	float h = max(VERTEX.y - 2.5, 0.0);
	// M3.8: Wind aus dem Wetter – Neigung in Windrichtung (Lokalraum der Instanz), Wiegen mit
	// Böen, die in Windrichtung durch den Wald laufen; bei Flaute kaum Bewegung
	vec2 wd = (inverse(mat3(MODEL_MATRIX)) * vec3(wind_state.x, 0.0, wind_state.z)).xz;
	wd = normalize(wd + vec2(1e-5));
	float ws = clamp(wind_state.y / 8.0, 0.0, 1.0);
	float along = dot(io.xz, wind_state.xz);
	float g = sin(TIME * (0.9 + 0.5 * ws) - along * 0.045 + ph * 0.3) * 0.5 + 0.5;
	vec2 sway = wd * h * h * 0.0018 * ws * (0.6 + 0.6 * g + 0.3 * wind_state.w) * wind;
	sway += vec2(sin(TIME * 1.1 + ph), cos(TIME * 0.83 + ph * 1.3)) * h * (0.0015 + 0.006 * ws) * wind;
	VERTEX.xz += sway;
	// G8: Blattwerk flattert – Phase aus der Lage am Baum, Gewicht UV2.y (Kern-Karten ruhig)
	float fl = UV2.y * (0.012 + 0.09 * ws) * wind;
	VERTEX += vec3(sin(TIME * (2.9 + 2.0 * ws) + lpos.y * 1.9 + lpos.z * 2.3 + ph),
		sin(TIME * (3.7 + 2.0 * ws) + lpos.x * 2.1 + ph) * 0.6,
		cos(TIME * 3.3 + lpos.x * 1.7 + lpos.y * 1.3 + ph)) * fl;
	VERTEX *= keep;
	// Farbton je Baum: meist leicht, einzelne deutlich gelblicher oder dunkler
	tint = vec3(0.86 + 0.28 * hv.y, 0.9 + 0.2 * hv.z, 0.85 + 0.25 * hv.x);
	tint *= mix(vec3(1.0), vec3(1.18, 1.06, 0.78), step(0.95, hv.x) * step(0.5, UV2.x));
}

void fragment() {
	if (band.x > 0.002 || band.y < 0.998) {
		// Interleaved Gradient Noise (gleich in allen Stufen -> komplementär)
		float h = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (h < band.x || h >= band.y) discard;
	}
	if (UV2.x > 0.5) {
		vec4 t = texture(leaf_tex, UV);
		// Deckung in den kleinen Mip-Stufen erhalten (sonst lichten ferne Kronen aus)
		vec2 tc = UV * vec2(textureSize(leaf_tex, 0));
		float mip = max(0.5 * log2(max(dot(dFdx(tc), dFdx(tc)), dot(dFdy(tc), dFdy(tc)))), 0.0);
		if (t.a * (1.0 + mip * 0.22) < 0.5) discard;
		ALBEDO = t.rgb * COLOR.rgb * tint * leaf_gain;
		// Kugel-Normale auf beiden Seiten gleich (Godot dreht sie für Rückseiten um)
		NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
		NORMAL = normalize(NORMAL);
		// Durchscheinendes Laub im Gegenlicht
		BACKLIGHT = ALBEDO * 0.14;
		ROUGHNESS = 0.85;
		SPECULAR = 0.12;
	} else {
		ALBEDO = COLOR.rgb * bark_gain;
		float foot = (1.0 - smoothstep(0.0, 1.8, lpos.y)) * cavity;
		ALBEDO *= 1.0 - 0.25 * foot;
		AO = 1.0 - 0.6 * foot;
		AO_LIGHT_AFFECT = 0.35 * foot;
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
		float fade = 1.0 - smoothstep(30.0, 120.0, length(VERTEX));
		if (tex_on > 0.5 && fade > 0.01) {
			vec3 n = normalize(lnrm);
			vec3 bw = pow(abs(n), vec3(4.0));
			bw /= bw.x + bw.y + bw.z;
			vec3 q = lpos / bark_size;
			// Seiten: Bild aufrecht (v nach unten = -y); Deckel/Boden von oben
			vec2 ux = vec2(q.z, -q.y);
			vec2 uz = vec2(q.x, -q.y);
			vec2 uy = q.xz;
			vec3 c = texture(bark_col, ux).rgb * bw.x + texture(bark_col, uy).rgb * bw.y + texture(bark_col, uz).rgb * bw.z;
			vec4 nx = texture(bark_nrm, ux);
			vec4 ny = texture(bark_nrm, uy);
			vec4 nz = texture(bark_nrm, uz);
			vec4 nn = nx * bw.x + ny * bw.y + nz * bw.z;
			vec2 tx = nx.xy * 2.0 - 1.0;
			vec2 ty = ny.xy * 2.0 - 1.0;
			vec2 tz = nz.xy * 2.0 - 1.0;
			// u = z bzw. x, Bild-oben = +y (v = -y), Grün nach oben
			vec3 g = vec3(0.0, tx.y, tx.x) * bw.x + vec3(ty.x, 0.0, -ty.y) * bw.y + vec3(tz.x, tz.y, 0.0) * bw.z;
			// Mittel aus der kleinsten Mip-Stufe (gleicher Farbraum wie die Abtastung)
			vec3 r = clamp(c / max(textureLod(bark_col, vec2(0.5), 12.0).rgb, vec3(0.004)), vec3(0.15), vec3(3.0));
			ALBEDO *= mix(vec3(1.0), r, fade);
			ROUGHNESS = mix(0.9, nn.b, fade);
			g *= fade;
			vec3 nobj = normalize(n + g - n * dot(g, n));
			NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nobj, 0.0)).xyz);
		}
	}
	// G6: Wolkenschatten (ohne eigenes light(): Albedo ≈ Anteil Himmelslicht + Sonne · Sichtbarkeit)
	{
		vec3 cwp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float cv = 0.32 + 0.68 * cloud_sun_vis(cloud_abs_pos(cwp, CAMERA_POSITION_WORLD));
		ALBEDO *= cv;
		BACKLIGHT *= cv;
	}
	// Grafik-Schritt 2 (G5): Luftperspektive aus dem gemeinsamen Atmosphärenmodell
	FOG = atmo_fog((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
}
