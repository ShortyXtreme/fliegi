// Grafik „Clear Coat“ (docs/grafik_clearcoat.md): Glas der Kabinenhaube. Vorgemischtes Alpha, damit die
// Spiegelung nicht mit der Durchsichtigkeit verblasst; zum flachen Blick hin spiegelt es stärker (Fresnel),
// dazu leichter Schmutzschleier und feine Wischkratzer (nur im Glanzlicht). relief = 0: wie vorher.
shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back;
#include "res://world/materials/relief.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.8, 0.88, 0.92, 0.22);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec3 alb = tint.rgb;
	float a = tint.a;
	float rough = 0.05;
	float spec = 0.5 * tint.a;   // wie das frühere Standardmaterial (Spiegelung × Deckkraft)
	if (relief > 0.5) {
		float px = length(fwidth(lpos));
		float ndv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
		float fres = pow(1.0 - ndv, 5.0);
		float smear = texture(noise_tex, vec2(lpos.z * 1.7 + lpos.x, lpos.y * 2.3)).r;
		float dirt = smoothstep(0.5, 0.75, smear);
		float scr = texture(noise_tex, vec2((lpos.z + lpos.y) * 2.1, (lpos.y - lpos.z * 0.6 + lpos.x) * 44.0)).g;
		float scratch = smoothstep(0.66, 0.8, scr) * (1.0 - smoothstep(0.003, 0.012, px));
		alb = mix(alb * 0.55, vec3(0.45, 0.4, 0.3), dirt * 0.6);
		a = clamp(0.14 + 0.07 * dirt + 0.45 * fres, 0.0, 0.62);
		rough = rl_spec_aa(0.05 + 0.18 * scratch + 0.12 * dirt, NORMAL, px);
		spec = 0.6;
	}
	ALBEDO = alb;
	ALPHA = a;
	PREMUL_ALPHA_FACTOR = a;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
