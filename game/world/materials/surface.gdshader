// Grafik G9: prozedurale Bauflächen ohne Bilddatei, im Objektraum (Meter).
// mode 0 = Wellblech (gestrichen, mit Rost), 1 = Betonwand, 2 = Ziegel, 3 = Betonboden.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform int mode = 1;
uniform int detail = 1;
uniform vec4 color_a : source_color = vec4(0.45, 0.44, 0.41, 1.0);
uniform vec4 color_b : source_color = vec4(0.55, 0.54, 0.5, 1.0);
uniform float rust = 0.4;
// Wellblech: Richtung, entlang der die Wellen wechseln
uniform vec3 ridge_axis = vec3(0.0, 0.0, 1.0);
uniform float ground_y = 0.0;
instance uniform float scorch = 0.0;

varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 n = normalize(lnrm);
	vec3 p = lpos;
	float px = length(fwidth(p));
	// Flächenkoordinaten: u waagerecht, v nach oben (Decke/Boden: x, z)
	bool flat_face = abs(n.y) > 0.75;
	vec2 uv = flat_face ? p.xz : vec2(abs(n.x) > abs(n.z) ? p.z : p.x, p.y - ground_y);
	vec4 big = texture(noise_tex, uv / 9.0);
	vec4 mid = texture(noise_tex, uv / 2.7 + 0.31);
	vec4 fine = texture(noise_tex, uv / 0.8 + 0.63);
	vec3 alb = mix(color_a.rgb, color_b.rgb, smoothstep(0.3, 0.7, mid.r));
	float rough = 0.9;
	float metal = 0.0;
	float height = 0.0;
	float near = 1.0 - smoothstep(0.02, 0.09, px);
	if (mode == 0) {
		float a = dot(p, ridge_axis);
		float wave = sin(a * 6.28318 / 0.16);
		float fade = 1.0 - smoothstep(0.025, 0.07, px);
		height = wave * 0.012 * fade;
		// Bleche mit eigenem Ton und Rostgrad, Stöße
		vec2 sheet = vec2(floor(a / 1.12), floor((abs(p.x) * ridge_axis.z + abs(p.z) * ridge_axis.x + p.y) / 2.1));
		float h = hash(sheet);
		alb *= 0.8 + 0.4 * h;
		alb *= 1.0 + 0.1 * wave * fade;
		float seam = 1.0 - smoothstep(0.0, max(0.012, px), abs(fract(a / 1.12) - 0.5) * 1.12);
		alb *= 1.0 - 0.3 * seam * near;
		float r = smoothstep(0.62 - 0.2 * rust * step(0.6, h), 0.75, mid.g * 0.65 + big.r * 0.35);
		float run = smoothstep(0.55, 0.78, texture(noise_tex, vec2(a * 1.3, p.y * 0.09)).g) * smoothstep(0.4, 0.7, big.g);
		r = clamp(r * rust * 1.8 + run * rust, 0.0, 1.0);
		alb = mix(alb, mix(vec3(0.09, 0.035, 0.013), vec3(0.24, 0.11, 0.04), fine.g), r);
		rough = mix(0.55, 0.92, r);
		metal = mix(0.35, 0.1, r);
	} else if (mode == 2) {
		float row = floor(uv.y / 0.085);
		vec2 b = vec2(uv.x / 0.26 + 0.5 * mod(row, 2.0), uv.y / 0.085);
		vec2 f = abs(fract(b) - 0.5);
		float joint = max(smoothstep(0.43, 0.47, f.y), smoothstep(0.47, 0.49, f.x));
		float h = hash(floor(b));
		vec3 brick = color_a.rgb * (0.7 + 0.55 * h);
		vec3 far = mix(color_a.rgb, color_b.rgb, 0.18);
		alb = mix(far, mix(brick, color_b.rgb, joint), near);
		alb *= 0.85 + 0.3 * mid.r;
		height = -joint * 0.006 * near + fine.b * 0.002 * near;
	} else {
		alb *= 0.88 + 0.24 * big.r;
		alb *= 0.96 + 0.08 * fine.b;
		float joint_w = mode == 3 ? 4.0 : 3.0;
		vec2 jf = abs(fract(uv / joint_w) - 0.5) * joint_w;
		float jd = mode == 3 ? joint_w * 0.5 - max(jf.x, jf.y) : joint_w * 0.5 - jf.y;
		float joint = (1.0 - smoothstep(0.0, max(0.015, px), jd)) * (1.0 - smoothstep(0.05, 0.2, px));
		alb *= 1.0 - 0.4 * joint;
		// Risse
		float crack = (1.0 - smoothstep(0.0, 0.012 + px * 0.05, abs(mid.a - 0.5))) * smoothstep(0.55, 0.7, big.g) * near;
		alb *= 1.0 - 0.45 * crack;
		height = -joint * 0.006 - crack * 0.003 + fine.b * 0.0015 * near;
		if (mode == 3) {
			// Ölflecken und Reifenspuren
			float oil = smoothstep(0.63, 0.75, texture(noise_tex, uv / 6.3 + 0.17).g * 0.75 + fine.r * 0.25);
			alb = mix(alb, alb * vec3(0.3, 0.27, 0.22), oil);
			rough = mix(0.88, 0.35, oil);
		}
	}
	if (mode != 3 && !flat_face) {
		// Regenläufer von oben, Spritzschmutz und Moos am Sockel
		float runs = smoothstep(0.55, 0.8, texture(noise_tex, vec2(uv.x * 0.55, uv.y * 0.05)).g);
		alb *= 1.0 - 0.15 * runs;
		float base = 1.0 - smoothstep(0.1, 0.9, p.y - ground_y + (mid.r - 0.5) * 0.9);
		alb = mix(alb, mix(vec3(0.07, 0.052, 0.032), vec3(0.06, 0.08, 0.03), smoothstep(0.5, 0.7, big.a)), base * 0.75);
		rough = mix(rough, 1.0, base);
	}
	if (flat_face && mode != 3) {
		float moss = smoothstep(0.6, 0.75, big.a * 0.7 + fine.g * 0.3);
		alb = mix(alb, vec3(0.07, 0.085, 0.035), moss * 0.5);
	}
	float s = clamp(scorch * (0.6 + 1.6 * big.r), 0.0, 0.95);
	alb = mix(alb, vec3(0.012), s);
	rough = mix(rough, 1.0, s);
	if (detail > 0) {
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL);
		vec3 r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		if (abs(det) > 1e-10) {
			NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(height) * r1 + dFdy(height) * r2));
		}
	}
	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
}
