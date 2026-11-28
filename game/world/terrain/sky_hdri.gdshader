shader_type sky;
// M3.13: Himmel. Sichtbar ist ein eigener, prozeduraler Himmel: Verlauf Zenit -> Horizont, Sonnenscheibe
// mit Halo, Dunst am Horizont (Nebelfarbe), Cumulus-Felder aus drei Rauschschichten auf einer Wolkenebene
// (ziehen mit dem Wind, Bedeckung aus Weather.overcast_at: bei einer Front geschlossene Decke).
// Die HDRI-Panoramen (Poly Haven, CC0; klar kloofendal_48d_partly_cloudy, bedeckt quarry_cloudy) liefern
// nur noch das Umgebungslicht und die Reflexionen (Radiance-Durchgang AT_CUBEMAP_PASS) – Foto-Horizont,
// Baumreihe und grobe Auflösung sind so nie zu sehen. Sonne im HDRI auf Leuchtdichte 24 begrenzt.

uniform sampler2D sky_clear : filter_linear, repeat_enable, hint_default_black;
uniform sampler2D sky_overcast : filter_linear, repeat_enable, hint_default_black;
uniform float has_hdri = 1.0;
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform float energy_clear = 1.0;
uniform float energy_overcast = 0.5;
uniform float u_offset_overcast = 0.0;
// sichtbarer Himmel (linear)
uniform vec3 zenith_color = vec3(0.075, 0.19, 0.52);
uniform vec3 horizon_color = vec3(0.42, 0.52, 0.65);
uniform vec3 overcast_color = vec3(0.36, 0.39, 0.42);
// Wolken: kachelbares Rauschen, Ebene in cloud_base m, Bedeckung (Anteil) bei klarem Wetter
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_base = 1900.0;
uniform float cloud_top = 2600.0;
uniform float cloud_scale = 13000.0;
uniform float coverage = 0.22;
uniform vec2 cloud_wind = vec2(4.0, 2.0);

float cn(vec2 p) {
	return texture(cloud_noise, p).r;
}

vec3 hdri(vec2 uv) {
	vec3 c = texture(sky_clear, uv).rgb * energy_clear;
	if (overcast > 0.001) {
		c = mix(c, texture(sky_overcast, uv + vec2(u_offset_overcast, 0.0)).rgb * energy_overcast, overcast);
	}
	return c;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 L = LIGHT0_ENABLED ? LIGHT0_DIRECTION : normalize(vec3(-0.39, 0.74, 0.54));
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_COLOR * LIGHT0_ENERGY : vec3(1.0);
	if (AT_CUBEMAP_PASS && has_hdri > 0.5) {
		// Umgebungslicht/Reflexionen aus dem Foto, unter dem Horizont gedämpft
		vec3 c = hdri(SKY_COORDS);
		COLOR = mix(c, horizon_color * 0.6, smoothstep(0.0, -0.1, d.y) * 0.5);
	} else {
		float h = max(d.y, 0.0);
		vec3 skyc = mix(horizon_color, zenith_color, pow(h, 0.5));
		skyc = mix(skyc, overcast_color * (0.85 + 0.3 * h), overcast * 0.9);
		float cs = max(dot(d, L), 0.0);
		// Halo (Mie) und Scheibe
		float clear = 1.0 - overcast;
		skyc += sun * (pow(cs, 10.0) * 0.18 + pow(cs, 120.0) * 0.45) * mix(0.35, 1.0, clear);
		skyc += sun * smoothstep(0.99995, 0.99999, cs) * 30.0 * clear * clear;
		// Cumulus-Schicht cloud_base..cloud_top: kurzer Raymarch (flache Basis, gewölbte Köpfe,
		// unten grau, oben sonnenhell, Vorwärtsstreuung zur Sonne), ferne Wolken im Dunst
		float ta = (cloud_base - POSITION.y) / d.y;
		float tb = (cloud_top - POSITION.y) / d.y;
		float t0 = max(min(ta, tb), 0.0);
		float t1 = max(ta, tb);
		if (t1 > 0.0 && t0 < 60000.0) {
			t1 = min(t1, t0 + 7000.0);
			float cov = mix(coverage, 1.2, overcast);
			float lo = 1.0 - cov;
			// Schrittweite wächst mit der Entfernung (nah fein, fern grob), Dither am Start gegen Stufen
			float jit = fract(sin(dot(d.xz * 517.0 + d.y * 91.0, vec2(12.9898, 78.233))) * 43758.5453);
			float dt = max(20.0, t0 * 0.006);
			float tt = t0 + dt * jit;
			float T = 1.0;
			vec3 acc = vec3(0.0);
			vec3 lit = sun * vec3(1.0, 0.97, 0.93) * 0.9 + horizon_color * 0.45;
			vec3 dark = mix(vec3(0.46, 0.50, 0.58), overcast_color * 0.6, overcast);
			float fwd = pow(cs, 6.0) * 0.6;
			for (int i = 0; i < 64; i++) {
				if (tt > t1) {
					break;
				}
				vec3 pos = POSITION + d * tt;
				float hf = clamp((pos.y - cloud_base) / (cloud_top - cloud_base), 0.0, 1.0);
				vec2 q = (pos.xz - cloud_wind * TIME) / cloud_scale;
				// mit der Höhe leicht versetzt und von feinem Rauschen angefressen -> keine senkrechten Wände
				float n = cn(q) * 0.62 + cn(q * 2.63 + vec2(0.31, 0.77) + hf * 0.09) * 0.26
					+ cn(q * 6.91 + vec2(0.53, 0.11) - hf * 0.21) * 0.12;
				n -= (cn(q * 13.7 + hf * 0.6) - 0.5) * 0.07 * (0.4 + hf);
				// Köpfe: Schwelle steigt mit der Höhe (Kuppeln), Basis scharf
				float th = lo + hf * hf * 0.32 * (1.0 - overcast * 0.8);
				float dens = smoothstep(th, th + 0.13, n) * smoothstep(0.0, 0.04, hf);
				if (dens > 0.001) {
					float a = 1.0 - exp(-dens * 0.04 * dt);
					// oben und an dünnen Rändern hell, im dichten Bauch grau
					// Lichtprobe zur Sonne: liegt dort Wolke, ist diese Stelle im Schatten
					vec3 lp = pos + L * 220.0;
					float lhf = clamp((lp.y - cloud_base) / (cloud_top - cloud_base), 0.0, 1.0);
					float ln = cn((lp.xz - cloud_wind * TIME) / cloud_scale) * 0.62 + 0.19;
					float occ = smoothstep(lo + lhf * lhf * 0.32, lo + lhf * lhf * 0.32 + 0.2, ln) * step(lp.y, cloud_top);
					float bright = clamp(max(pow(hf, 0.8) * 0.6 + (1.0 - occ) * 0.6, (1.0 - dens) * 0.7), 0.0, 1.0);
					// graue, flache Unterseite
					bright *= mix(0.45, 1.0, smoothstep(0.0, 0.35, hf));
					vec3 c = mix(dark, lit, bright * (1.0 - 0.35 * overcast)) + sun * fwd * (1.0 - dens) * (1.0 - overcast);
					acc += T * a * c;
					T *= 1.0 - a;
					if (T < 0.02) {
						break;
					}
				}
				tt += dt;
				dt *= 1.045;
			}
			float far = smoothstep(5000.0, 45000.0, t0);
			acc = mix(acc, horizon_color * (1.0 - T), far * 0.75);
			skyc = skyc * T + acc;
		}
		// Dunst am Horizont (passt zur Nebelfarbe), darunter etwas dunkler
		float haze = 1.0 - smoothstep(0.0, 0.10, abs(d.y));
		skyc = mix(skyc, horizon_color * mix(1.0, 0.9, overcast), haze * 0.75);
		if (d.y < 0.0) {
			skyc = mix(skyc, horizon_color * 0.8, smoothstep(0.0, -0.1, d.y));
		}
		COLOR = skyc;
	}
}
