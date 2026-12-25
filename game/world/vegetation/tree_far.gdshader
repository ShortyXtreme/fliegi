shader_type spatial;
// Grafik G8: ferne Bäume als Bildkarten (Impostoren). Ein Quadrat je Baum, zur Kamera gedreht; der Atlas
// (tools/bake_tree_impostors.gd) hat je Art (Zeile) drei Blickhöhen (Spalte 6°, 36°, 72°), dazwischen
// wird gemischt – stimmt auch von oben. Beleuchtung: Kugel-Normale wie bei den Blattkarten der Mittelstufe.
// Übergang LOD1 → Bildkarte um lod_r per Bildschirm-Dither (wie tree.gdshader, komplementär);
// am Rand der Sichtweite schrumpft die Karte statt zu ploppen.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://world/sky/atmosphere.gdshaderinc"
#include "res://world/sky/cloud_shadow.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float lod_r = 330.0;
uniform float far_r = 2200.0;
uniform float fade_lod = 70.0;
uniform float frame_size = 14.0;   // Quadratseite (m) der Art
uniform float frame_mid = 7.0;     // Höhe der Mitte über dem Stammfuß (m)
uniform float row = 0.0;           // Art = Atlaszeile
uniform float rows = 5.0;
uniform float gain = 0.74;   // wie leaf_gain (tree.gdshader)

varying vec3 tint;
varying flat float w_far;
varying flat vec3 elev;   // untere Spalte, Mischanteil, Spiegelung
varying vec2 quv;

void vertex() {
	vec3 io = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	float d = distance(io, cam);
	float wl = 1.0 - smoothstep(lod_r - 0.5 * fade_lod, lod_r + 0.5 * fade_lod, d);
	w_far = wl;   // LOD1 zeichnet [0, wl), die Bildkarte [wl, 1)
	float keep = smoothstep(far_r, far_r * 0.86, d);
	if (w_far > 0.996) keep = 0.0;
	vec3 hv = fract(sin(vec3(dot(io.xz, vec2(12.9898, 78.233)), dot(io.xz, vec2(39.346, 11.135)),
		dot(io.xz, vec2(73.156, 52.235)))) * 43758.5453);
	tint = vec3(0.86 + 0.28 * hv.y, 0.9 + 0.2 * hv.z, 0.85 + 0.25 * hv.x);
	tint *= mix(vec3(1.0), vec3(1.18, 1.06, 0.78), step(0.95, hv.x));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 centre = io + vec3(0.0, frame_mid * sy, 0.0);
	vec3 to_cam = normalize(cam - centre);
	// von oben und in der Ferne auf die Waldfarbe des Geländes abdunkeln (sonst helle Scheibe um die Kamera)
	tint *= mix(1.0, 0.68, max(smoothstep(0.2, 0.75, to_cam.y), smoothstep(600.0, 1700.0, d)));
	float el = degrees(asin(clamp(to_cam.y, -1.0, 1.0)));
	float e = el < 36.0 ? clamp((el - 6.0) / 30.0, 0.0, 1.0) : 1.0 + clamp((el - 36.0) / 36.0, 0.0, 1.0);
	elev = vec3(min(floor(e), 1.0), e - min(floor(e), 1.0), step(0.5, hv.z));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam) + vec3(1e-5, 0.0, 0.0));
	vec3 up = cross(to_cam, right);
	quv = UV;
	// Größe: waagerecht Instanzbreite; senkrecht Höhe (flach) bis Breite (von oben)
	vec3 wpos = centre + (right * (UV.x - 0.5) * sx + up * (0.5 - UV.y) * mix(sy, sx, clamp(to_cam.y, 0.0, 1.0))) * frame_size * keep;
	mat4 inv = inverse(MODEL_MATRIX);
	VERTEX = (inv * vec4(wpos, 1.0)).xyz;
	vec3 wn = normalize(to_cam + vec3(0.0, 0.4, 0.0));
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * wn);
}

void fragment() {
	if (w_far > 0.002) {
		float h = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (h < w_far) discard;
	}
	vec2 u = vec2(elev.z > 0.5 ? 1.0 - quv.x : quv.x, quv.y);
	u = clamp(u, vec2(0.004), vec2(0.996));
	vec4 a = texture(atlas, (u + vec2(elev.x, row)) / vec2(3.0, rows));
	vec4 b = texture(atlas, (u + vec2(elev.x + 1.0, row)) / vec2(3.0, rows));
	float wa = a.a * (1.0 - elev.y);
	float wb = b.a * elev.y;
	float al = wa + wb;
	vec2 tc = quv * 192.0;
	float mip = max(0.5 * log2(max(dot(dFdx(tc), dFdx(tc)), dot(dFdy(tc), dFdy(tc)))), 0.0);
	if (al * (1.0 + mip * 0.25) < 0.45) discard;
	ALBEDO = (a.rgb * wa + b.rgb * wb) / max(al, 0.001) * tint * gain;
	// runde Kronen-Normale im Kartenraum (wie die Blattkarten), Richtung aus der Vertex-Normale
	vec2 p = (quv - 0.5) * 2.0;
	vec3 base_n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	vec3 right = normalize(cross((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, VIEW));
	vec3 up = cross(VIEW, right);
	NORMAL = normalize(base_n * 0.9 + right * p.x * 0.85 - up * p.y * 0.6);
	BACKLIGHT = ALBEDO * 0.12;
	ROUGHNESS = 0.9;
	SPECULAR = 0.08;
	{
		vec3 cwp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float cv = 0.32 + 0.68 * cloud_sun_vis(cloud_abs_pos(cwp, CAMERA_POSITION_WORLD));
		ALBEDO *= cv;
		BACKLIGHT *= cv;
	}
	FOG = atmo_fog((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
}
