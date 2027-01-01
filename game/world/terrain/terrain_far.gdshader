shader_type spatial;
// M3.16 (PO-Wunsch K3): Außenring jenseits des Kartenrands – grobes Gelände ohne Kollision, damit aus
// der Luft keine harte Kante am Ende der Welt zu sehen ist. Großfarbe wie terrain.gdshader aus der
// Ferne (Wiese mit Höhenstufen, Felder aus fields.gdshaderinc, Wald als dunkle Flecken); die Masken
// kommen hier aus Rauschen statt aus der Bodenmaske. Den Übergang in den Dunst macht Godots Tiefennebel
// (Sichtweite 60 km: das Land läuft in die Nebelfarbe, der Himmel unter dem Horizont hat dieselbe).
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://world/sky/atmosphere.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
#include "res://world/terrain/fields.gdshaderinc"
uniform float albedo_gain = 1.85;
uniform float half_size = 20000.0;

varying vec2 tpos;
varying float th;

float nz(vec2 p) {
	return texture(noise_tex, p).r;
}

void vertex() {
	tpos = VERTEX.xz;
	th = VERTEX.y;
}

// wie terrain.gdshader: Wert-Rauschen ohne Periode (−0,5..0,5), Hash wie gd_hash2
float vhash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise_aa(vec2 p, float a, float px) {
	vec2 q = p / a;
	vec2 i = floor(q);
	vec2 f = q - i;
	f = f * f * (3.0 - 2.0 * f);
	float v = mix(mix(vhash(i), vhash(i + vec2(1.0, 0.0)), f.x), mix(vhash(i + vec2(0.0, 1.0)), vhash(i + vec2(1.0, 1.0)), f.x), f.y);
	return (v - 0.5) * (1.0 - smoothstep(0.15, 0.4, px / a));
}

void fragment() {
	float n1 = nz(tpos / 2300.0);
	float n2 = nz(tpos / 610.0 + 0.37);
	vec3 grass = mix(vec3(0.040, 0.085, 0.016), vec3(0.075, 0.110, 0.025), n1);
	grass *= 0.85 + 0.3 * n2;
	float alt = smoothstep(350.0, 750.0, th + (n1 - 0.5) * 160.0);
	grass = mix(grass, grass * vec3(1.35, 1.05, 0.75) + vec3(0.02, 0.008, 0.0), alt);
	vec3 soil = vec3(0.10, 0.075, 0.048);
	vec4 reg;
	vec2 fq;
	vec4 vc = field_cell(tpos, reg, fq);
	float cell = vc.z;
	vec3 fcol;
	if (cell < 0.14) {
		fcol = vec3(0.205, 0.160, 0.068);
	} else if (cell < 0.25) {
		fcol = mix(vec3(0.175, 0.150, 0.090), soil, 0.2);
	} else if (cell < 0.40) {
		fcol = mix(vec3(0.045, 0.090, 0.024), soil, 0.12);
	} else if (cell < 0.50) {
		fcol = vec3(0.040, 0.085, 0.022);
	} else if (cell < 0.57) {
		fcol = mix(vec3(0.03, 0.07, 0.02), soil, 0.10);
	} else if (cell < 0.67) {
		fcol = soil * vec3(1.08, 1.0, 0.80);
	} else if (cell < 0.685) {
		fcol = vec3(0.19, 0.17, 0.06);
	} else {
		fcol = grass * vec3(1.12, 1.06, 0.8);
	}
	fcol *= 0.86 + 0.28 * vc.w;
	float tint = fract(sin(dot(vc.zw * 7.1, vec2(127.1, 311.7))) * 43758.5453) - 0.5;
	fcol *= vec3(1.0 + 0.10 * tint, 1.0 + 0.03 * tint, 1.0 - 0.12 * tint);
	// Feld- und Waldflächen aus Rauschen (statt Bodenmaske), Felder eher in Tälern
	float fm = nz(tpos / 5200.0 + 0.21) * 0.9 - alt * 0.25;
	float fields = smoothstep(0.5, 0.56, fm + (vc.w - 0.5) * 0.5 + (n2 - 0.5) * 0.15);
	vec3 col = mix(grass, fcol, fields);
	// M4.7: wie terrain.gdshader – kleine Schläge in der Ferne zur mittleren Feldfarbe
	float foot = length(fwidth(tpos));
	col = mix(col, grass * vec3(1.35, 1.18, 1.0) + vec3(0.012, 0.006, 0.0), smoothstep(10.0, 60.0, foot) * 0.65);
	// Grafik „Rauschen“: dieselbe großflächige Farbvariation wie im Gelände-Shader (ohne die feine Lage)
	float v2 = vnoise_aa(mat2(vec2(0.276, -0.961), vec2(0.961, 0.276)) * tpos, 47.0, max(foot, 0.001));
	float v3 = vnoise_aa(tpos, 210.0, max(foot, 0.001));
	float hue = clamp((v2 - v3) * 1.6, -0.5, 0.5);
	col *= (1.0 + v2 * 0.24 + v3 * 0.2) * vec3(1.0 + 0.22 * hue, 1.0 + 0.04 * hue, 1.0 - 0.16 * hue);
	float wood = smoothstep(0.58, 0.66, nz(tpos / 4100.0 + 0.77) * 0.8 + nz(tpos / 900.0 + 0.4) * 0.3);
	vec3 forest = mix(vec3(0.016, 0.036, 0.012), vec3(0.040, 0.068, 0.020), 0.5 + 0.3 * (n1 - 0.5)) * (0.8 + 0.4 * n2);
	col = mix(col, forest, wood);
	col = mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, 0.88);
	ALBEDO = col * albedo_gain;
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;   // G5: Außenring nur aus der Ferne – kein Glanz (siehe terrain.gdshader)
	// Grafik-Schritt 2 (G5): Luftperspektive aus dem gemeinsamen Atmosphärenmodell
	FOG = atmo_fog_far((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
}
