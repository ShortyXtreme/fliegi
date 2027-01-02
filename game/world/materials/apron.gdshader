// Grafik „Roughness“: Betonplatten des Hallenvorfelds (Box, Mitte x = 0 = Hallenmitte). Rauer Beton, vom
// Rollen glattere Fahrspuren in der Flucht der Stellplätze, nasse Öl- und Kraftstoffflecken. Fugen und
// Markierungen sind eigene Netze (hangar_dressing.gd).
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
#include "res://world/materials/relief.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(0.42, 0.41, 0.38, 1.0);
uniform vec2 berth_x = vec2(-5.6, 5.6);
varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec2 uv = lpos.xz;
	float px = length(fwidth(lpos));
	vec4 big = texture(noise_tex, uv / 9.0);
	vec4 mid = texture(noise_tex, uv / 2.7 + 0.31);
	vec4 fine = texture(noise_tex, uv / 0.8 + 0.63);
	vec3 alb = color.rgb * (0.86 + 0.26 * big.r) * (0.94 + 0.12 * fine.b) * (0.94 + 0.12 * mid.r);
	float dx = min(abs(uv.x - berth_x.x), abs(uv.x - berth_x.y));
	float d = min(abs(dx - 1.35), dx * 1.6);
	float lane = clamp((1.0 - smoothstep(0.08, 0.5, d)) * (0.45 + texture(noise_tex, vec2(uv.x * 0.7, uv.y * 0.08)).g),
			0.0, 1.0);
	float blot = texture(noise_tex, uv / 8.0 + 0.57).g * 0.65 + texture(noise_tex, uv / 2.6).r * 0.35;
	float oil = smoothstep(0.0, 0.1, blot - mix(0.74, 0.62, 1.0 - smoothstep(0.3, 1.6, dx)));
	alb *= 1.0 - 0.16 * lane;
	alb *= mix(vec3(1.0), vec3(0.4, 0.36, 0.28), oil);
	float rough = 0.93;
	float coat = 0.0;
	vec3 geo_n = NORMAL;
	if (relief > 0.5) {
		rough = mix(0.88 + 0.1 * fine.g, 0.56 + 0.2 * fine.g, lane);
		rough = mix(rough, 0.32 + 0.14 * mid.r, oil);
		float height = (texture(noise_tex, uv / 1.4 + 0.27).r - 0.5) * 0.008 * rl_fade(0.1, px)
				- smoothstep(0.62, 0.7, texture(noise_tex, uv / 0.21).g) * 0.004 * rl_fade(0.012, px) * (1.0 - oil);
		NORMAL = rl_bump(NORMAL, VERTEX, height);
		rough = rl_spec_aa(rough, NORMAL, px);
		// Grafik „Clear Coat“: nasser Film auf den Flecken über dem rauen Beton
		coat = rl_coat(0.75 * oil, geo_n, px);
	}
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.25;
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
}
