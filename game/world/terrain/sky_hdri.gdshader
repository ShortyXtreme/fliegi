shader_type sky;
// M3.13: Himmel. Sichtbar ist ein eigener, prozeduraler Himmel: Verlauf Zenit -> Horizont, Sonnenscheibe
// mit Halo, Dunst am Horizont (Nebelfarbe), Cumulus-Felder aus drei Rauschschichten auf einer Wolkenebene
// (ziehen mit dem Wind, Bedeckung aus Weather.overcast_at: bei einer Front geschlossene Decke).
// Die HDRI-Panoramen (Poly Haven, CC0; klar kloofendal_48d_partly_cloudy, bedeckt quarry_cloudy) liefern
// nur noch das Umgebungslicht und die Reflexionen (Radiance-Durchgang AT_CUBEMAP_PASS) – Foto-Horizont,
// Baumreihe und grobe Auflösung sind so nie zu sehen. Sonne im HDRI auf Leuchtdichte 24 begrenzt.
//
// M3.16 (Durchsicht S5): Leistung.
//  - Wolken und Verlauf in halber (Texturqualität Niedrig: Viertel-) Auflösung (LOWRES-Durchgang),
//    im vollen Durchgang nur noch Hochskalieren + Sonnenscheibe (scharf, von Wolken abgedeckt).
//    Der Compatibility-Renderer kennt keine Teil-Auflösung: dort alles im Hauptdurchgang.
//  - Raymarch-Schritte je Stufe (cloud_steps), Schrittweite so, dass die Schicht ganz erfasst wird.
//  - Kein TIME und kein POSITION mehr: Kamera und Wolkenzug kommen als globale Uniforms (sky_view,
//    sky_cloud_ofs). Beides würde sonst die Radiance-Cubemap in jedem Bild neu anstoßen; der
//    Cubemap-Durchgang liest nur das HDRI und ändert sich nur mit der Bedeckung.
// M3.16 (Durchsicht S12): unter dem Horizont kein heller Dunststreifen mehr, sondern die Farbe des
// vernebelten Geländes am Kartenrand (ground_haze, aus Nebel, Licht und Bodenfarbe berechnet).

render_mode use_half_res_pass;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define LOWRES 0
#else
#define LOWRES 1
#define AT_LOWRES_PASS AT_HALF_RES_PASS
#define LOWRES_COLOR HALF_RES_COLOR
#endif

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
// S12: vernebeltes Gelände am Kartenrand (linear), unter dem Horizont
uniform vec3 ground_haze = vec3(0.20, 0.25, 0.25);
// Wolken: kachelbares Rauschen, Ebene in cloud_base m, Bedeckung (Anteil) bei klarem Wetter
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_base = 1900.0;
uniform float cloud_top = 2600.0;
uniform float cloud_scale = 13000.0;
uniform float coverage = 0.22;
// S5: Raymarch-Schritte (Stufe Niedrig/Mittel/Hoch)
uniform int cloud_steps = 40;
// S5: Kamera (Weltlage, m) und Wolkenzug (m) – global, ändern die Radiance nicht
global uniform vec4 sky_view;
global uniform vec2 sky_cloud_ofs;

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

// Verlauf, Halo, Wolken, Dunst (ohne Sonnenscheibe). a = Durchlässigkeit für die Scheibe.
vec4 sky_body(vec3 d, vec3 L, vec3 sun, vec3 cam, vec2 frag) {
	float h = max(d.y, 0.0);
	vec3 skyc = mix(horizon_color, zenith_color, pow(h, 0.5));
	skyc = mix(skyc, overcast_color * (0.85 + 0.3 * h), overcast * 0.9);
	float cs = max(dot(d, L), 0.0);
	float clear = 1.0 - overcast;
	skyc += sun * (pow(cs, 10.0) * 0.18 + pow(cs, 120.0) * 0.45) * mix(0.35, 1.0, clear);
	float T = 1.0;
	// Cumulus-Schicht cloud_base..cloud_top: kurzer Raymarch (flache Basis, gewölbte Köpfe,
	// unten grau, oben sonnenhell, Vorwärtsstreuung zur Sonne), ferne Wolken im Dunst
	float ta = (cloud_base - cam.y) / d.y;
	float tb = (cloud_top - cam.y) / d.y;
	float t0 = max(min(ta, tb), 0.0);
	float t1 = max(ta, tb);
	if (t1 > 0.0 && t0 < 60000.0) {
		t1 = min(t1, t0 + 7000.0);
		float cov = mix(coverage, 1.2, overcast);
		float lo = 1.0 - cov;
		float jit = fract(sin(dot(d.xz * 517.0 + d.y * 91.0, vec2(12.9898, 78.233))) * 43758.5453);
		// Schrittweite wächst mit der Entfernung (4,5 % je Schritt); bei wenigen Schritten so grob,
		// dass die ganze Strecke t0..t1 erfasst wird (Summe der geometrischen Reihe)
		float steps = float(max(cloud_steps, 4));
		float series = (pow(1.045, steps) - 1.0) / 0.045;
		float dt = max(max(20.0, t0 * 0.006), (t1 - t0) / series);
		float tt = t0 + dt * jit;
		vec3 acc = vec3(0.0);
		vec3 lit = sun * vec3(1.0, 0.97, 0.93) * 0.9 + horizon_color * 0.45;
		vec3 dark = mix(vec3(0.46, 0.50, 0.58), overcast_color * 0.6, overcast);
		float fwd = pow(cs, 6.0) * 0.6;
		for (int i = 0; i < 64; i++) {
			if (i >= cloud_steps || tt > t1) {
				break;
			}
			vec3 pos = cam + d * tt;
			float hf = clamp((pos.y - cloud_base) / (cloud_top - cloud_base), 0.0, 1.0);
			vec2 q = (pos.xz - sky_cloud_ofs) / cloud_scale;
			float n = cn(q) * 0.62 + cn(q * 2.63 + vec2(0.31, 0.77) + hf * 0.09) * 0.26
				+ cn(q * 6.91 + vec2(0.53, 0.11) - hf * 0.21) * 0.12;
			n -= (cn(q * 13.7 + hf * 0.6) - 0.5) * 0.07 * (0.4 + hf);
			float th = lo + hf * hf * 0.32 * (1.0 - overcast * 0.8);
			float dens = smoothstep(th, th + 0.13, n) * smoothstep(0.0, 0.04, hf);
			if (dens > 0.001) {
				float a = 1.0 - exp(-dens * 0.04 * dt);
				vec3 lp = pos + L * 220.0;
				float lhf = clamp((lp.y - cloud_base) / (cloud_top - cloud_base), 0.0, 1.0);
				float ln = cn((lp.xz - sky_cloud_ofs) / cloud_scale) * 0.62 + 0.19;
				float occ = smoothstep(lo + lhf * lhf * 0.32, lo + lhf * lhf * 0.32 + 0.2, ln) * step(lp.y, cloud_top);
				float bright = clamp(max(pow(hf, 0.8) * 0.6 + (1.0 - occ) * 0.6, (1.0 - dens) * 0.7), 0.0, 1.0);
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
	// Dunst knapp über dem Horizont (passt zur Nebelfarbe)
	float haze = 1.0 - smoothstep(0.0, 0.08, d.y);
	// S12: Dunst zur Geländefarbe hin abgedunkelt (kein heller Streifen über der Heckenlinie)
	vec3 hz = mix(horizon_color * mix(0.92, 0.85, overcast), ground_haze, 0.3);
	skyc = mix(skyc, hz, clamp(haze, 0.0, 1.0) * 0.6);
	// S12: darunter die Farbe des vernebelten Geländes am Kartenrand statt Hellgrau/Graublau
	// M3.16 (K3): weicher – direkt unter dem Horizont noch der helle Dunst, in den das Land ausläuft
	float below = smoothstep(-0.005, -0.10, d.y);
	skyc = mix(skyc, ground_haze, below);
	return vec4(skyc, T * (1.0 - below) * (1.0 - haze * 0.6));
}

void sky() {
	vec3 d = EYEDIR;
	vec3 L = LIGHT0_ENABLED ? LIGHT0_DIRECTION : normalize(vec3(-0.39, 0.74, 0.54));
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_COLOR * LIGHT0_ENERGY : vec3(1.0);
	if (AT_CUBEMAP_PASS) {
		if (has_hdri > 0.5) {
			// Umgebungslicht/Reflexionen aus dem Foto, unter dem Horizont gedämpft
			vec3 c = hdri(SKY_COORDS);
			COLOR = mix(c, horizon_color * 0.6, smoothstep(0.0, -0.1, d.y) * 0.5);
		} else {
			// ohne Paket: nur Verlauf (keine Wolken, ändert sich nicht mit Kamera/Zeit)
			float h = max(d.y, 0.0);
			vec3 c = mix(horizon_color, zenith_color, pow(h, 0.5));
			c = mix(c, overcast_color, overcast * 0.9);
			COLOR = mix(c, ground_haze, smoothstep(0.0, -0.05, d.y));
		}
	} else {
		float clear = 1.0 - overcast;
		float cs = max(dot(d, L), 0.0);
		vec3 disc = sun * smoothstep(0.99995, 0.99999, cs) * 30.0 * clear * clear;
#if LOWRES
		if (AT_LOWRES_PASS) {
			vec4 b = sky_body(d, L, sun, sky_view.xyz, FRAGCOORD.xy);
			COLOR = b.rgb;
			ALPHA = b.a;
		} else {
			COLOR = LOWRES_COLOR.rgb + disc * LOWRES_COLOR.a;
		}
#else
		vec4 b = sky_body(d, L, sun, sky_view.xyz, FRAGCOORD.xy);
		COLOR = b.rgb + disc * b.a;
#endif
	}
}
