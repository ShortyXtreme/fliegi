// Grafik G9: verwitterte Objekte (Fahrzeuge, Fässer, Kisten, Lager, Hallengerippe): Lack aus dem
// Bake (Albedo/Normal/ORM) plus Flecken, Rost mit Läufern, Abplatzer, Schlamm unten, Staub oben.
// Lage im Modellraum (Boden bei y = 0).
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
#include "res://world/materials/weather.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform int detail = 1;
uniform float rust = 0.5;
uniform float streak = 0.5;
uniform float mud = 1.0;
uniform float mud_h = 0.9;
instance uniform float scorch = 0.0;

void vertex() {
	mpos = to_model(VERTEX);
	mnrm = dir_to_model(NORMAL);
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float ao = orm.r;
	float rough = orm.g;
	float metal = orm.b;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	// Grafik-Reste: Scheinwerfergläser (hell und glatt im Bake) wirkten reinweiß – gelbliches Streuglas
	// Erkannt an der Farbe des Bakes (helles Creme, r ≈ g > b) – die Rauheitskarte ist dafür zu grob
	float lens = smoothstep(0.55, 0.65, alb.r) * (1.0 - smoothstep(0.04, 0.08, abs(alb.r - alb.g)))
		* smoothstep(0.6, 0.66, alb.b / max(alb.r, 0.001)) * (1.0 - smoothstep(0.9, 0.93, alb.b / max(alb.r, 0.001)));
	alb = mix(alb, vec3(0.52, 0.44, 0.26), lens);
	rough = mix(rough, 0.75, lens);   // matt: die Sonnenspiegelung überstrahlte zu Weiß
	float height = 0.0;
	vec3 p = mpos;
	vec3 n = normalize(mnrm);
	if (detail > 0) {
		float px_m = length(fwidth(p));
		vec4 big = surf_noise(p, n, 3.7);
		vec4 mid = surf_noise(p.zxy, n.zxy, 2.1);
		vec4 fine = surf_noise(p, n, 0.53);
		float dark_part = 1.0 - smoothstep(0.012, 0.035, lum(alb));   // Reifen, Gummi
		alb *= 0.8 + 0.4 * big.r;
		rough = clamp(rough * (0.85 + 0.35 * big.g), 0.2, 1.0);
		// Ausbleichen und Staub auf waagerechten Flächen
		float top = smoothstep(0.5, 0.95, n.y) * smoothstep(0.3, 0.7, mid.r);
		alb = mix(alb, vec3(lum(alb)) * 1.15 + vec3(0.035, 0.028, 0.015), 0.45 * top);
		rough = mix(rough, 0.9, top);
		// Rost: Nester, unten häufiger, mit Läufern an senkrechten Flächen
		float low = 1.0 - smoothstep(0.2, 1.8, p.y);
		float spot = smoothstep(0.76 - 0.07 * low * rust - 0.05 * rust, 0.83, mid.g * 0.7 + fine.r * 0.3);
		float along = abs(n.x) > abs(n.z) ? p.z : p.x;
		float run = texture(noise_tex, vec2(along * 1.9, p.y * 0.16)).g;
		float runs = smoothstep(0.66, 0.86, run) * smoothstep(0.5, 0.75, big.g) * (1.0 - smoothstep(0.3, 0.7, abs(n.y)));
		float r = clamp(max(spot * rust * 1.4, runs * streak) * (1.0 - dark_part), 0.0, 1.0);
		vec3 rc = mix(vec3(0.07, 0.028, 0.012), vec3(0.23, 0.095, 0.03), fine.g);
		alb = mix(alb, rc, r * (0.6 + 0.4 * spot));
		rough = mix(rough, 0.92, r);
		metal = mix(metal, 0.15, r);
		height += spot * rust * 0.0015 * (1.0 - smoothstep(0.01, 0.04, px_m));
		// Kratzer und Abplatzer bis aufs Blech
		float chip = smoothstep(0.81, 0.83 + px_m, fine.b * 0.6 + fine.a * 0.4) * (1.0 - dark_part) * step(0.05, rust);
		alb = mix(alb, vec3(0.2, 0.19, 0.17), chip * 0.8);
		metal = mix(metal, 0.7, chip);
		// Schlamm: Spritzer bis mud_h, unten geschlossen
		float h = p.y / max(mud_h, 0.05);
		float splash = (1.0 - smoothstep(0.35, 1.05, h + (fine.r - 0.5) * 0.55 + (mid.r - 0.5) * 0.35)) * mud;
		// Spritzer treffen keine Bodenplatten (Vorfeld, Tanklager-Sockel)
		splash *= 1.0 - smoothstep(0.7, 0.9, n.y) * (1.0 - smoothstep(0.15, 0.3, p.y));
		vec3 mc = mix(vec3(0.085, 0.06, 0.035), vec3(0.19, 0.145, 0.09), smoothstep(0.3, 0.7, fine.g));
		alb = mix(alb, mc, splash * (0.92 - 0.3 * dark_part));
		rough = mix(rough, 0.97, splash);
		metal *= 1.0 - splash;
		height += splash * fine.b * 0.003 * (1.0 - smoothstep(0.01, 0.04, px_m));
		// Ruß nach Treffern
		float s = clamp(scorch * (0.6 + 1.4 * big.r), 0.0, 0.95);
		alb = mix(alb, vec3(0.012), s);
		rough = mix(rough, 1.0, s);
		NORMAL = bump(NORMAL, VERTEX, height);
	}
	ALBEDO = alb;
	METALLIC = metal;
	SPECULAR = mix(0.5, 0.15, lens);
	ROUGHNESS = rough;
	AO = ao;
}
