shader_type spatial;
// M3.7: Bäume und Büsche (MultiMesh, Vertexfarben aus art/scripts/build_vegetation.py).
// Detailstufe je Instanz: mode 0 = nah (LOD0, von der CPU ausgewählt), 1 = mittel (LOD1,
// ohne die Nah-Instanzen und ohne alles hinter lod_r), 2 = fern (LOD2 ab lod_r, schrumpft am
// Rand der Sichtweite in den Boden statt zu ploppen). Wind: Wiegen nach Höhe, Phase und Farbton je Instanz aus der Lage.
// M3.18 (G4 „Bäume springen“): keine harten Wechsel mehr. Jede Instanz bekommt aus ihrer Lage die
// Gewichte w0 (LOD0, fällt über fade_near innen an near_r um die Kamera; nur Instanzen der
// CPU-Auswahl bis near_sel_r um near_center), w1/w2 (LOD1/LOD2, Übergang über fade_lod
// um lod_r). Jede Stufe zeichnet nur die Pixel, deren Bildschirm-Dither in ihrem Anteil
// [lo, hi) liegt – die Stufen ergänzen sich pixelgenau, der Baum wird nie leer oder doppelt.
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
#include "res://world/sky/atmosphere.gdshaderinc"
#include "res://world/sky/cloud_shadow.gdshaderinc"

uniform int mode = 0;
uniform vec3 near_center = vec3(0.0);
uniform float near_r = 0.0;
uniform float near_sel_r = 0.0;        // Auswahlradius der CPU um near_center (LOD0-Instanzen)
uniform float near_follow_cam = 1.0;   // 1 = Nahring um die Kamera (M3.18), 0 = um near_center (M3.17, Vergleich)
uniform float lod_r = 380.0;
uniform float far_r = 2200.0;
uniform float fade_lod = 70.0;
uniform float fade_near = 25.0;
uniform float wind = 1.0;
global uniform vec4 wind_state;   // M3.8: x, z Richtung „wohin“, y Stärke m/s, w Böe 0..1
uniform float albedo_gain = 3.0;   // Vertexfarben dunkel (Cycles-Palette), Gras ist heller
// M3.13: Rinde bark_platanus (Poly Haven, CC0) an den Stämmen – Farbe RGB, Normale RG + Rauheit B + AO A.
// Triplanar im Objektraum (keine UVs nötig), wirkt als Verhältnis zur Mittelfarbe auf die
// Vertexfarbe; nur bis ~120 m (GroundTextures, Stufe Niedrig: aus). Kronen unverändert.
uniform sampler2D bark_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 bark_mean = vec3(0.1, 0.07, 0.05);
uniform float tex_on = 0.0;
uniform float bark_size = 1.1;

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
	if (mode == 0) {
		band = vec2(0.0, w0);
	} else if (mode == 1) {
		band = vec2(w0, w0 + w1);
	} else {
		band = vec2(w0 + w1, 1.0);
		keep *= smoothstep(far_r, far_r * 0.86, d);
	}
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
	// Laub flattert (Laub = grüner als rot), stärker bei Wind
	float leaf = step(COLOR.r * 1.25, COLOR.g);
	sway += leaf * vec2(sin(TIME * (3.7 + 2.0 * ws) + VERTEX.y * 1.7 + ph), cos(TIME * 4.3 + VERTEX.x * 1.9)) * (0.008 + 0.04 * ws) * wind;
	VERTEX.xz += sway;
	VERTEX *= keep;
	tint = vec3(0.8 + 0.4 * hv.y, 0.85 + 0.3 * hv.z, 0.75 + 0.4 * hv.x);
}

void fragment() {
	if (band.x > 0.002 || band.y < 0.998) {
		// Interleaved Gradient Noise (gleich in allen Stufen -> komplementär)
		float h = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (h < band.x || h >= band.y) discard;
	}
	ALBEDO = COLOR.rgb * tint * albedo_gain;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
	// Rinde: Stamm/Äste (rot >= grün), nah
	float bark = step(COLOR.g, COLOR.r * 1.02);
	float fade = 1.0 - smoothstep(30.0, 120.0, length(VERTEX));
	if (tex_on > 0.5 && bark * fade > 0.01) {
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
		float k = bark * fade;
		// Mittel aus der kleinsten Mip-Stufe (gleicher Farbraum wie die Abtastung)
		vec3 r = clamp(c / max(textureLod(bark_col, vec2(0.5), 12.0).rgb, vec3(0.004)), vec3(0.15), vec3(3.0));
		ALBEDO *= mix(vec3(1.0), r, k);
		ROUGHNESS = mix(0.9, nn.b, k);
		g *= k;
		vec3 nobj = normalize(n + g - n * dot(g, n));
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nobj, 0.0)).xyz);
	}
	// G6: Wolkenschatten (ohne eigenes light(): Albedo ≈ Anteil Himmelslicht + Sonne · Sichtbarkeit)
	{
		vec3 cwp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		ALBEDO *= 0.32 + 0.68 * cloud_sun_vis(cloud_abs_pos(cwp, CAMERA_POSITION_WORLD));
	}
	// Grafik-Schritt 2 (G5): Luftperspektive aus dem gemeinsamen Atmosphärenmodell
	FOG = atmo_fog((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
}
