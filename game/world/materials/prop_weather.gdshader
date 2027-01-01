// Grafik G9: verwitterte Objekte (Fahrzeuge, Fässer, Kisten, Lager, Hallengerippe): Lack aus dem
// Bake (Albedo/Normal/ORM) plus Flecken, Rost mit Läufern, Abplatzer, Schlamm unten, Staub oben.
// Lage im Modellraum (Boden bei y = 0).
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
#include "res://world/materials/weather.gdshaderinc"
#include "res://world/materials/relief.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform int detail = 1;
uniform float rust = 0.5;
uniform float streak = 0.5;
uniform float mud = 1.0;
uniform float mud_h = 0.9;
// Grafik „AO“: Verdeckung der Unterseiten (Radkästen, Fahrgestell), 0 bei Gebäuden und Holz
uniform float under_ao = 0.0;
// Grafik „Clear Coat“: Klarlack auf Lackblech (0 bei Holz und Gebäuden)
uniform float coat_amount = 0.0;
instance uniform float scorch = 0.0;
// Grafik „Normal Mapping“, je Netz: 0 = nur Bake, 1 = Blech (Stöße, Nieten), 2 = Holzbretter, 3 = Rad, 4 = Tank,
// 5 = Hallengerippe mit Bodenplatte (nur die Platte bekommt Relief), 6 = Hallendach (verzinktes Wellblech)
instance uniform int part_kind = 0;
// Reifenhalbmesser (m) bei part_kind 3 (Netz: Achse = x, Ursprung = Nabe)
instance uniform float wheel_r = 0.46;
// Grafik „Roughness“, part_kind 5: Stellplätze der Halle (x0, z0, x1, z1) – Fahrspuren und Ölflecken
uniform vec4 berths = vec4(-5.6, -5.0, 5.6, 4.6);
varying vec3 lpos;

void vertex() {
	mpos = to_model(VERTEX);
	mnrm = dir_to_model(NORMAL);
	lpos = VERTEX;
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
	rough = mix(rough, 0.75, lens);   // ohne „Relief“ matt: die Sonnenspiegelung überstrahlte zu Weiß
	float height = 0.0;
	float crev = 0.0;   // Grafik „AO“: Fugen, Rillen, Unterseiten, Bodennähe
	float coat = 0.0;
	float coat_rough = 0.7;
	vec3 geo_n = NORMAL;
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
		if (relief > 0.5) {
			// Grafik „Roughness“: Lackblech unter Staubfilm matt (stellenweise blank gewischt), blankes
			// Metall glatt, Gummi matt; Rost, Schlamm und Staub weiter unten überschreiben das
			float film = smoothstep(0.32, 0.68, mid.r * 0.6 + big.b * 0.4);
			rough = mix(0.34, 0.86, film) + (fine.g - 0.5) * 0.14;
			rough = mix(rough, 0.26 + 0.2 * fine.g, step(0.6, metal));
			rough = mix(rough, 0.92, dark_part * (1.0 - step(0.6, metal)));
		}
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
		float oil_film = 0.0;   // Grafik „Clear Coat“: Öllachen auf der Hallenplatte
		// Kratzer und Abplatzer bis aufs Blech
		float chip = smoothstep(0.81, 0.83 + px_m, fine.b * 0.6 + fine.a * 0.4) * (1.0 - dark_part) * step(0.05, rust);
		alb = mix(alb, vec3(0.2, 0.19, 0.17), chip * 0.8);
		metal = mix(metal, 0.7, chip);
		rough = mix(rough, 0.3, chip * relief);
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
		if (relief > 0.5) {
			if (part_kind == 1 || part_kind == 4) {
				// Blech: leichte Beulen, Stöße bzw. Schweißraupen, Niet- bzw. Punktreihen
				height += sin(p.x * 5.3 + p.z * 3.1) * sin(p.y * 6.7 - p.z * 4.3) * 0.0025 * rl_fade(0.2, px_m);
				float along = abs(n.x) > abs(n.z) ? p.z : p.x;
				if (part_kind == 4) {
					float ring = rl_grid(p.z - 0.1, 0.86);
					float seam = abs(p.y - 1.55);
					float bead = max(rl_bead(ring, 0.022), rl_bead(seam, 0.018) * step(0.4, abs(n.x)));
					bead *= rl_fade(0.022, px_m) * (0.8 + 0.4 * fine.g);
					height += bead * 0.009;
					alb *= 1.0 - 0.18 * bead;
				} else {
					float side = 1.0 - smoothstep(0.6, 0.8, abs(n.y));
					// senkrechte Stöße nur unterhalb der Fenster, waagerechte an Brüstung und Dachkante
					float dv = p.y < 1.36 ? rl_grid(along - 0.07, 0.62) : 1.0;
					float dh = min(abs(p.y - 1.37), abs(p.y - 2.1));
					float d = mix(rl_grid(p.x, 0.62), min(dv, dh), side);
					// Scheiben und Kühlergrill (dunkel) bekommen keine Stöße
					float paint = smoothstep(0.06, 0.11, lum(alb));
					float groove = (1.0 - smoothstep(0.003, 0.012, d)) * rl_fade(0.014, px_m) * paint;
					float riv = rl_bead(length(vec2(d - 0.03, rl_grid(mix(p.z, dv < dh ? p.y : along, side), 0.08))), 0.011)
							* rl_fade(0.012, px_m) * paint;
					height += riv * 0.005 - groove * 0.005;
					crev = max(crev, 0.5 * groove);
					alb *= 1.0 - 0.3 * groove + 0.15 * riv;
				}
			} else if (part_kind == 2) {
				// Bretter: Fugen und Maserung
				bool lying = abs(n.y) > 0.7;
				float across = lying ? p.x : p.y;
				float along = lying ? p.z : (abs(n.x) > abs(n.z) ? p.z : p.x);
				float gap = (1.0 - smoothstep(0.003, 0.01, rl_grid(across - 0.02, 0.14))) * rl_fade(0.014, px_m);
				float grain = texture(noise_tex, vec2(along * 0.18, across * 2.6 + floor(across / 0.14) * 0.37)).g;
				height += (grain - 0.5) * 0.002 * rl_fade(0.03, px_m) - gap * 0.006;
				crev = max(crev, 0.65 * gap);
				alb *= (1.0 - 0.35 * gap) * (1.0 + (grain - 0.5) * 0.18 * rl_fade(0.03, px_m));
			} else if (part_kind == 5 && n.y > 0.8 && p.y < 0.2) {
				// Beton: Plattenfugen alle 3 m, Poren, Unebenheit der Abziehlatte, Haarrisse
				float jd = min(rl_grid(p.x, 3.0), rl_grid(p.z, 3.0));
				float joint = (1.0 - smoothstep(0.006, 0.022, jd)) * rl_fade(0.03, px_m);
				vec4 pore = texture(noise_tex, p.xz / 0.8);
				float hole = smoothstep(0.72, 0.84, pore.g) * rl_fade(0.02, px_m);
				float crack = (1.0 - smoothstep(0.0, 0.01 + px_m * 0.05, abs(mid.a - 0.5))) * smoothstep(0.55, 0.7, big.g)
						* rl_fade(0.015, px_m);
				height += (texture(noise_tex, p.xz / 1.1 + 0.3).r - 0.5) * 0.012 * rl_fade(0.1, px_m)
						- joint * 0.012 - hole * 0.003 - crack * 0.004;
				crev = max(crev, max(0.5 * joint, max(0.3 * hole, 0.35 * crack)));
				alb *= (1.0 - 0.45 * joint) * (1.0 - 0.12 * hole) * (1.0 - 0.4 * crack);
			} else if (part_kind == 3) {
				float rad = length(lpos.yz);
				float rubber = smoothstep(wheel_r * 0.66, wheel_r * 0.7, rad);
				float groove;
				float h = rl_tyre(rad, atan(lpos.z, lpos.y), lpos.x, wheel_r, px_m, groove);
				vec3 gum = vec3(0.022, 0.021, 0.02) * (0.8 + 0.5 * fine.g);
				gum = mix(gum, vec3(0.12, 0.09, 0.055), 0.65 * smoothstep(0.45, 0.75, fine.r) + 0.3 * groove);
				alb = mix(alb, gum, rubber);
				rough = mix(rough, 0.9, rubber);
				metal *= 1.0 - rubber;
				// Felge: Bördelrand und Radbolzen
				float bolt = rl_bead(length(vec2(rad - wheel_r * 0.24, rl_grid(atan(lpos.z, lpos.y), 1.0472) * rad)),
						0.022) * rl_fade(0.02, px_m);
				// Lauffläche blank gefahren, Rillen und Flanken stumpf
				rough = mix(rough, mix(0.97, 0.76, smoothstep(wheel_r - 0.05, wheel_r - 0.015, rad) * (1.0 - groove)),
						rubber);
				height += h * rubber + bolt * 0.012 + rl_bead(abs(rad - wheel_r * 0.62), 0.025) * 0.012;
				alb *= 1.0 - 0.3 * bolt;
				// Profilrillen und die vertiefte Felgenschüssel
				float dish = smoothstep(wheel_r * 0.28, wheel_r * 0.5, rad) * (1.0 - smoothstep(wheel_r * 0.6, wheel_r * 0.68, rad));
				crev = max(crev, max(0.6 * groove, 0.45 * dish * (1.0 - bolt)));
			}
		}
		if (relief > 0.5) {
			if (part_kind == 4) {
				// übergelaufener Kraftstoff: nasse, glänzende Läufer vom Tankscheitel abwärts
				float wetrun = smoothstep(0.6, 0.76, texture(noise_tex, vec2(p.z * 0.9, p.y * 0.12 + 0.4)).g)
						* smoothstep(1.0, 1.7, p.y) * (1.0 - smoothstep(0.5, 0.75, abs(p.z - 0.1)));
				alb *= 1.0 - 0.4 * wetrun;
				rough = mix(rough, 0.16, wetrun);
			} else if (part_kind == 6) {
				// verzinktes Wellblech: leicht glänzend, Bleche ungleich, Rost und Anstrichreste matt
				float zinc = (1.0 - r) * (1.0 - splash);
				float sheet = texture(noise_tex, vec2(floor(p.z / 1.1) * 0.173, floor(p.y / 2.1) * 0.311)).r;
				rough = mix(rough, 0.3 + 0.35 * sheet + (mid.r - 0.5) * 0.3, zinc);
				metal = mix(metal, 0.35, zinc);
			} else if (part_kind == 5 && n.y > 0.8 && p.y < 0.2) {
				// Beton rau; abgelaufene Fahrspuren vom Tor zu den Stellplätzen glatter, Öl unter den Motoren nass
				float lane = 0.0;
				float drip = 0.0;
				for (int i = 0; i < 2; i++) {
					vec2 b = i == 0 ? berths.xy : berths.zw;
					float dx = abs(p.x - b.x);
					float d = min(abs(dx - 1.35), dx * 1.6);   // beide Haupträder und der Sporn
					lane = max(lane, (1.0 - smoothstep(0.08, 0.5, d)) * (1.0 - smoothstep(b.y + 0.5, b.y + 2.5, p.z)));
					drip = max(drip, 1.0 - smoothstep(0.2, 1.3, length(p.xz - vec2(b.x, b.y - 2.5))));
				}
				lane *= 0.35 + 0.9 * texture(noise_tex, vec2(p.x * 0.7, p.z * 0.08)).g;
				float blot = texture(noise_tex, p.xz / 7.5 + 0.21).g * 0.65 + texture(noise_tex, p.xz / 2.3).r * 0.35;
				float oil = smoothstep(0.0, 0.05, blot - mix(0.74, 0.44, drip));
				float worn = clamp(lane, 0.0, 1.0);
				rough = mix(mix(0.9, 0.97, fine.g), 0.64 + 0.16 * fine.g, worn);
				alb *= 1.0 - 0.14 * worn;
				rough = mix(rough, 0.22 + 0.12 * mid.r, oil);
				alb *= mix(vec3(1.0), vec3(0.42, 0.38, 0.3), oil);
				metal = mix(metal, 0.0, max(worn, oil));
				height *= 1.0 - 0.7 * oil;   // der Ölfilm füllt die Poren
				oil_film = oil;
			}
		}
		if (relief > 0.5) {
			// Grafik „Clear Coat + Oberflächen“
			float paint = (1.0 - dark_part) * (1.0 - step(0.6, metal)) * (1.0 - r) * (1.0 - chip) * (1.0 - splash);
			float hull = (part_kind == 2 || part_kind == 5 || part_kind == 6) ? 0.0 : 1.0;
			float along = abs(n.x) > abs(n.z) ? p.z : p.x;
			float near_s = 1.0 - smoothstep(0.004, 0.016, px_m);
			if (coat_amount > 0.0 && hull > 0.0) {
				// Blechfelder leicht verschieden (nachlackiert, getauschte Teile)
				float ph = rl_hash(vec2(floor(along / 0.62), floor((abs(n.y) > 0.7 ? p.x : p.y) / 0.74)));
				alb *= 1.0 + (ph - 0.5) * 0.12 * paint;
				rough += (ph - 0.5) * 0.12 * paint;
				// Wischspuren waagerecht, nur im Glanzlicht sichtbar
				float scr = texture(noise_tex, vec2(along * 0.8, (p.y + p.x * 0.3) * 27.0)).g;
				rough += (scr - 0.5) * 0.26 * near_s * paint;
				// Klarlack unter Staub: dort, wo der Staubfilm dünn ist
				float clean = 1.0 - smoothstep(0.38, 0.72, mid.r * 0.6 + big.b * 0.4);
				coat = coat_amount * (0.35 + 0.65 * clean) * paint * (1.0 - top) * (0.75 + 0.5 * scr);
				// Öl- und Fettläufer unter Motor und Fahrgestell
				float drip = smoothstep(0.68, 0.82, texture(noise_tex, vec2(along * 4.3, p.y * 0.2 + 0.7)).g)
						* (1.0 - smoothstep(0.55, 1.0, p.y)) * smoothstep(0.15, 0.35, p.y)
						* (1.0 - smoothstep(0.3, 0.7, abs(n.y))) * smoothstep(0.45, 0.6, big.g) * (1.0 - dark_part);
				alb *= 1.0 - 0.55 * drip;
				rough = mix(rough, 0.2, drip);
				coat = mix(coat, 0.8, drip);
				coat_rough = mix(coat_rough, 0.25, drip);
				// Scheinwerferglas klar
				coat = mix(coat, 1.0, lens);
				coat_rough = mix(coat_rough, 0.15, lens);
			}
			if (part_kind == 4) {
				// der übergelaufene Kraftstoff liegt als Film obenauf
				float wet = smoothstep(0.6, 0.76, texture(noise_tex, vec2(p.z * 0.9, p.y * 0.12 + 0.4)).g)
						* smoothstep(1.0, 1.7, p.y) * (1.0 - smoothstep(0.5, 0.75, abs(p.z - 0.1)));
				coat = mix(coat, 0.9, wet);
				coat_rough = mix(coat_rough, 0.15, wet);
			}
			coat = mix(coat, oil_film * 0.75, step(0.001, oil_film));
			coat_rough = mix(coat_rough, 0.25, oil_film);
		}
		// Unterseiten (Radkästen, Fahrgestell), Fuß am Boden, Dachraum der Halle
		crev = max(crev, under_ao * 0.55 * smoothstep(0.1, 0.8, -n.y) * (1.0 - smoothstep(0.8, 1.8, p.y)));
		crev = max(crev, 0.3 * (1.0 - smoothstep(0.0, 0.45, p.y)) * (1.0 - smoothstep(0.7, 0.95, n.y)));
		if (part_kind == 5) {
			crev = max(crev, 0.3 * smoothstep(3.0, 7.0, p.y));
		} else if (part_kind == 6) {
			crev = max(crev, 0.3 * smoothstep(3.0, 7.0, p.y) * smoothstep(0.0, 0.5, -n.y));
		}
		// Ruß nach Treffern
		float s = clamp(scorch * (0.6 + 1.4 * big.r), 0.0, 0.95);
		alb = mix(alb, vec3(0.012), s);
		rough = mix(rough, 1.0, s);
		coat *= 1.0 - s;
		NORMAL = bump(NORMAL, VERTEX, height);
		if (relief > 0.5) {
			rough = rl_spec_aa(rough, NORMAL, px_m);
			coat = rl_coat(coat, geo_n, px_m);
		}
	}
	// Grafik „Roughness“: Glas glatt (schwaches SPECULAR hält die Spiegelung unter dem Überstrahlen)
	rough = mix(rough, 0.22, lens * relief);
	ALBEDO = alb;
	METALLIC = metal;
	SPECULAR = mix(0.5, 0.15, lens);
	ROUGHNESS = rough;
	CLEARCOAT = coat * relief;
	CLEARCOAT_ROUGHNESS = coat_rough;
	AO = ao * (1.0 - crev * cavity);
	AO_LIGHT_AFFECT = min(crev * 0.6, 0.35) * cavity;
}
