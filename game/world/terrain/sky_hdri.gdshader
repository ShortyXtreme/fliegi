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
uniform float cloud_base = 1700.0;
uniform float cloud_scale = 7000.0;
uniform float coverage = 0.34;
uniform vec2 cloud_wind = vec2(4.0, 2.0);

float cn(vec2 p) {
	return texture(cloud_noise, p).r;
}

// Dichte der Wolken an Ebenen-Position p (m)
float cloud_density(vec2 p, float cov) {
	vec2 q = p / cloud_scale;
	float n = cn(q) * 0.58 + cn(q * 2.63 + vec2(0.31, 0.77)) * 0.29 + cn(q * 6.91 + vec2(0.53, 0.11)) * 0.13;
	float lo = 1.0 - cov;
	return smoothstep(lo - 0.02, lo + 0.16, n);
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
		// Wolkenebene (von unten oder, über ihr, von oben)
		float t = (cloud_base - POSITION.y) / d.y;
		if (t > 0.0 && t < 60000.0) {
			vec2 p = POSITION.xz + d.xz * t - cloud_wind * TIME;
			float cov = mix(coverage, 1.15, overcast);
			float dens = cloud_density(p, cov);
			if (dens > 0.001) {
				// Selbstschatten: Dichte zur Sonne hin -> dunkle Unterseiten, helle Ränder
				float toward = cloud_density(p + L.xz / max(L.y, 0.2) * 260.0, cov);
				float shade = clamp(toward * 1.1 - dens * 0.25, 0.0, 1.0);
				vec3 lit = sun * vec3(1.0, 0.98, 0.95) * 0.95 + horizon_color * 0.35;
				vec3 base = mix(vec3(0.30, 0.33, 0.40), horizon_color * 0.75, 0.3);
				vec3 cc = mix(lit, base, shade * 0.85);
				cc += sun * pow(cs, 8.0) * 0.5 * (1.0 - dens);
				cc = mix(cc, overcast_color * mix(0.75, 1.05, 1.0 - shade), overcast * 0.85);
				// Ferne Wolken im Dunst
				float far = smoothstep(4000.0, 40000.0, t);
				dens *= 1.0 - far * 0.85;
				skyc = mix(skyc, mix(cc, horizon_color, far * 0.7), dens);
			}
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
