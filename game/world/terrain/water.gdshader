shader_type spatial;
// M3.8: Fließgewässer (Hauptfluss, Bäche). Band-Meshes entlang der Mittellinie (RiverWater),
// Wasserspiegel eben quer zum Lauf. Die Uferlinie ergibt sich je Pixel aus der echten
// Geländehöhe (dieselbe Höhenkarte und Dreiecksteilung wie Physik/Gelände): Wassertiefe =
// Spiegel − Boden, ≤ 0 = kein Wasser. Fließrichtung je Vertex (UV2 = Richtung · m/s),
// Wellen aus zwei gegeneinander versetzten Phasen (Flowmap-Verfahren, kein Strecken),
// Kräuselung in Windrichtung (globaler Wind), Tiefenfärbung, Uferschaum und weicher Rand.
// Grafik G10: Himmelsspiegelung kommt aus dem Umgebungs-Cubemap (derselbe Himmel mit Atmosphäre und Wolken,
// Fresnel rechnet die Engine); Ufer, Bäume und Brücken spiegeln sich per kurzem Strahlmarsch im Bildschirm
// (ssr_steps je Qualitätsstufe, 0 = aus; Treffer ersetzt das Cubemap über RADIANCE). Flache Ufer
// durchsichtig (dunkler, nasser Grund scheint durch), ferne Flächen ruhig.
// Fern (gröbere Gelände-LODs schneiden das Bett nicht mehr ein) wird die Fläche etwas
// angehoben; die Uferlinie bleibt dank der Höhenkarte trotzdem genau.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://world/sky/atmosphere.gdshaderinc"

global uniform vec4 wind_state;   // x, z Windrichtung (wohin, Einheitsvektor), y Stärke m/s am Boden (10 m), w Böe 0..1

uniform sampler2D heightmap : filter_nearest, repeat_disable;
uniform sampler2D wave_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform float spacing = 19.53125;
uniform float half_size = 20000.0;
uniform int samples = 2049;
uniform vec3 deep_col : source_color = vec3(0.035, 0.085, 0.085);
uniform vec3 shallow_col : source_color = vec3(0.17, 0.15, 0.09);
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform int ssr_steps = 14;

varying vec2 tpos;
varying float level;
varying vec2 flow;
varying float fade;
varying float far_k;
varying float stream;   // 1 = Bach (COLOR.g)
varying float across;   // Lage quer zum Lauf in halben Wasserbreiten (UV.x)

// M4.7 (Feedback M4.6 „Zickzack im Fluss“): die 19,5-m-Höhenkarte kann ein ~25 m breites Bachbett nicht
// abbilden – Tiefe und Uferlinie folgten den Geländedreiecken (dunkle Rauten, gezackte Einschnürungen).
// Beim Bach kommen deshalb Uferlinie und Färbung aus dem Querprofil (Lage quer zum Lauf), der Spiegel
// liegt optisch etwas höher und über Gitterbuckeln (RiverWater). Physik/Abfragen bleiben unverändert.
const float STREAM_DEPTH_VIS = 1.5;
const float STREAM_WIDTH = 0.88;   // sichtbare halbe Breite in halben Wasserbreiten

float H(ivec2 p) {
	p = clamp(p, ivec2(0), ivec2(samples - 1));
	return texelFetch(heightmap, p, 0).r;
}

// wie TerrainWorld.height_at_terrain (Diagonale (i+1, j)–(i, j+1))
float ground(vec2 t) {
	vec2 f = clamp((t + half_size) / spacing, vec2(0.0), vec2(float(samples - 1)));
	ivec2 i = min(ivec2(floor(f)), ivec2(samples - 2));
	vec2 u = f - vec2(i);
	float h10 = H(i + ivec2(1, 0));
	float h01 = H(i + ivec2(0, 1));
	if (u.x + u.y <= 1.0) {
		float h00 = H(i);
		return h00 + (h10 - h00) * u.x + (h01 - h00) * u.y;
	}
	float h11 = H(i + ivec2(1, 1));
	return h11 + (h01 - h11) * (1.0 - u.x) + (h10 - h11) * (1.0 - u.y);
}

void vertex() {
	tpos = VERTEX.xz;
	flow = UV2;
	fade = COLOR.r;
	stream = COLOR.g;
	across = UV.x;
	level = VERTEX.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(wp, INV_VIEW_MATRIX[3].xyz);
	// grobe Gelände-LODs (ab 3,2 km bzw. 9 km) liegen im Tal höher als das Bett
	VERTEX.y += smoothstep(2700.0, 3200.0, d) * 3.5 + smoothstep(8200.0, 9000.0, d) * 8.0;
	far_k = smoothstep(1500.0, 6000.0, d);
}

vec2 nrm2(vec2 uv) {
	return texture(wave_nrm, uv).rg * 2.0 - 1.0;
}

// Blickraum-z der Szene am Bildschirmpunkt (negativ, Kamera blickt nach −z)
float scene_z(vec2 uv, mat4 inv_proj) {
	float d = textureLod(depth_tex, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	d = d * 2.0 - 1.0;
#endif
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.z / v.w;
}

// Strahlmarsch im Blickraum mit wachsender Schrittweite (bis ~350 m). rgb = gespiegelte Szene, a = Verlass.
vec4 trace_reflection(vec3 origin, vec3 dir, mat4 proj, mat4 inv_proj, float jitter) {
	float reach = 350.0;
	float grow = pow(reach / 1.2, 1.0 / float(ssr_steps));
	float t = 1.2 * mix(1.0, grow, jitter * 0.3);   // wenig Streuung: sonst körniges Spiegelbild ohne TAA
	float prev = 0.0;
	for (int i = 0; i < ssr_steps; i++) {
		vec3 p = origin + dir * t;
		vec4 c = proj * vec4(p, 1.0);
		if (c.w <= 0.0) break;
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) break;
		float behind = scene_z(uv, inv_proj) - p.z;   // > 0: Szene liegt vor dem Strahlpunkt
		if (behind > 0.0 && behind < max(3.0, (t - prev) * 1.6)) {
			// Treffer zwischen den letzten beiden Schritten eingrenzen
			float a = prev;
			float b = t;
			for (int k = 0; k < 5; k++) {
				float m = 0.5 * (a + b);
				vec3 q = origin + dir * m;
				vec4 cq = proj * vec4(q, 1.0);
				vec2 uq = cq.xy / cq.w * 0.5 + 0.5;
				if (scene_z(uq, inv_proj) > q.z) { b = m; uv = uq; } else { a = m; }
			}
			vec2 e = smoothstep(vec2(0.0), vec2(0.08), uv) * smoothstep(vec2(0.0), vec2(0.08), 1.0 - uv);
			return vec4(textureLod(screen_tex, uv, 0.0).rgb, e.x * e.y);
		}
		prev = t;
		t *= grow;
	}
	return vec4(0.0);
}

void fragment() {
	float depth = level - ground(tpos);
	// Bach: Uferlinie quer zum Lauf, leicht unregelmäßig
	float shore = STREAM_WIDTH + (texture(foam_tex, tpos / 37.0 + 0.71).r - 0.5) * 0.28;
	float bank = 1.0 - abs(across) / shore;   // > 0 im Wasser
	bool outside = stream > 0.5 ? (bank <= 0.0 || depth <= -0.3) : depth <= 0.0;
	if (outside || fade <= 0.001) {
		discard;
	}
	float spd = length(flow);
	// Flowmap: zwei Phasen, je halbe Periode versetzt, überblendet beim Zurückspringen
	float per = 2.6;
	float ph0 = fract(TIME / per);
	float ph1 = fract(TIME / per + 0.5);
	float bl = abs(1.0 - 2.0 * ph0);
	vec2 o0 = flow * ph0 * per;
	vec2 o1 = flow * ph1 * per;
	vec2 n = mix(nrm2((tpos - o0) / 9.0), nrm2((tpos - o1) / 9.0 + 0.37), bl) * 0.5;
	n += mix(nrm2((tpos - o0 * 0.7) / 27.0 + 0.11), nrm2((tpos - o1 * 0.7) / 27.0 + 0.61), bl) * 0.55;
	// Kräuselung in Windrichtung (Windstärke aus dem Wetter)
	vec2 wd = wind_state.xz;
	float ws = wind_state.y;
	float rip = clamp(ws / 8.0, 0.0, 1.0) * (0.7 + 0.3 * wind_state.w);
	vec2 wuv = tpos / 3.1 - wd * TIME * (0.25 + ws * 0.06);
	n += nrm2(wuv) * rip * 0.6 + nrm2(wuv * 0.43 + 0.29) * rip * 0.4;
	// sanfte Strömung; Ferne fast glatt (ruhig, kein Glitzern)
	float rough_k = (0.09 + 0.06 * clamp(spd, 0.0, 2.0) + 0.16 * rip) * mix(1.0, 0.18, far_k);
	vec3 nw = normalize(vec3(n.x * rough_k, 1.0, n.y * rough_k));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	// Tiefenfarbe: flach lehmig, tief dunkel blaugrün
	float profile = STREAM_DEPTH_VIS * max(1.0 - across * across, 0.0) + 0.12;
	float depth_c = mix(depth, profile + clamp(depth, 0.0, 1.5) * 0.1, stream);
	float dk = 1.0 - exp(-max(depth_c, 0.0) * 1.1);
	dk *= mix(1.0, 0.72, stream);   // Bäche sind flach: Grund und Lehmfarbe bleiben sichtbar
	vec3 body = mix(shallow_col, deep_col, dk);
	// großflächige Tönung (Schwebstoffe, Wasserpflanzen): bricht das gleichmäßige Band auf
	float tone = texture(foam_tex, tpos / 380.0 + 0.13).r;
	body *= vec3(0.8 + 0.45 * tone, 0.85 + 0.35 * tone, 0.9 + 0.2 * tone);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);   // zum Betrachter
	float cosv = clamp(dot(nw, vw), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - cosv, 5.0);
	// Uferschaum: schmaler Saum, wandert mit der Strömung
	float fn = texture(foam_tex, (tpos - o0 * 0.6) / 1.6).r * (1.0 - bl) + texture(foam_tex, (tpos - o1 * 0.6) / 1.6 + 0.5).r * bl;
	float edge_d = mix(depth, bank * 1.2, stream);
	float foam = (1.0 - smoothstep(0.01, 0.06 + 0.1 * fn, edge_d)) * smoothstep(0.45, 0.7, fn) * 0.7 * (1.0 - far_k);
	// Strömungsstreifen in der Mitte (schwach, nur nah)
	// M4.7: zwei Phasen wie die Wellen – mit „Strömung · TIME“ zogen sich die Flecken nach Minuten zu Strichen
	float st_tex = mix(texture(foam_tex, (tpos - o0) / 11.0).r, texture(foam_tex, (tpos - o1) / 11.0 + 0.5).r, bl);
	float streak = smoothstep(0.66, 0.84, st_tex) * 0.12 * (1.0 - far_k) * dk;
	foam = clamp(foam + streak * clamp(spd - 0.6, 0.0, 1.0), 0.0, 1.0);

	ALBEDO = mix(body, vec3(0.75, 0.77, 0.75), foam);
	ROUGHNESS = mix(mix(0.05, 0.2, far_k), 0.6, foam);
	SPECULAR = 0.35;
	METALLIC = 0.0;
	// Rand: weich auslaufen; flach durchsichtig, tief deckend, schräg gesehen spiegelnd
	float edge = smoothstep(0.0, 0.3, edge_d);
	float alpha = mix(mix(0.35, 0.6, stream), 0.95, dk);
	ALPHA = clamp(max(alpha, fres * 1.6) + foam * 0.6, 0.0, 1.0) * edge * fade;
	// Spiegelung von Ufer, Bäumen, Brücken (nah und mittel)
	float dist = length(VERTEX);
	float ssr_k = (1.0 - smoothstep(900.0, 1800.0, dist)) * (1.0 - foam);
	if (ssr_steps > 0 && ssr_k > 0.01) {
		// gedämpfte Wellen-Normale: sonst zerreißt das Spiegelbild
		vec3 ns = normalize((VIEW_MATRIX * vec4(n.x * rough_k * 0.5, 1.0, n.y * rough_k * 0.5, 0.0)).xyz);
		vec3 rd = reflect(-VIEW, ns);
		float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec4 hit = trace_reflection(VERTEX, rd, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, jit);
		RADIANCE = vec4(hit.rgb, hit.a * ssr_k);
	}
	// Grafik-Schritt 2 (G5): Luftperspektive aus dem gemeinsamen Atmosphärenmodell
	FOG = atmo_fog_far((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
}
