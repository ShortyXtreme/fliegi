// Grafik G9: Flugzeughaut – PBR-Lack (Albedo/Normal/ORM aus dem Bake) mit Verwitterung im
// Flugzeugraum (Nase +Z, links +X): Kantenabrieb, Abgas-/Öl-/Mündungsspuren, Staub unten,
// Ausbleichen oben, Panel-Linien und Nieten (gleiche Lage wie im Bake, build_game_aircraft.py),
// Stoffbespannung der Ruder, Kennband in Nationalfarbe; burn/crumple für Wracks.
// Mit #define HOLES: Lochliste des Schadensmodells (P5, siehe hole_skin.gdshader).
// detail: 0 = nur Bake (Stufe Niedrig), 1 = Verwitterung und Linien, 2 = dazu Nieten.
#include "res://world/materials/weather.gdshaderinc"
#include "res://world/materials/relief.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec4 band_color : source_color = vec4(0.05, 0.12, 0.35, 1.0);
// 0 = Rumpf/Leitwerk (M_Fuselage), 1 = Flügel (M_Wings), 2 = Kleinteile (M_Details)
uniform int skin_kind = 0;
uniform int detail = 1;
uniform float burn = 0.0;
uniform float crumple = 0.0;
// je Netz: 1 = stoffbespanntes Ruder, Rippenband quer zu x (0) oder y (1)
instance uniform float fabric = 0.0;
instance uniform float rib_axis = 0.0;

#ifdef HOLES
#define MAX_HOLES 24
uniform vec4 interior_color : source_color = vec4(0.36, 0.40, 0.22, 1.0);
uniform int hole_count = 0;
// xyz = Mittelpunkt (Netzraum), w = Radius (m)
uniform vec4 holes[MAX_HOLES];
// x = Art (0 Eintritt Metall, 1 Austritt Metall, 2 Stoff, 3 Spreng), y = Seed 0..1, z = Ruß 0..1
uniform vec4 hole_info[MAX_HOLES];
uniform float lod_distance = 400.0;
uniform float discard_min_radius = 0.0075;
varying vec3 obj_pos;

// Zacken am Rand: Winkelrauschen über die Richtung vom Lochmittelpunkt (kein Tangentenraum nötig).
float jag(vec3 dn, float seed, float k) {
	float a = sin(dot(dn, vec3(11.3, 7.7, 5.1)) * k + seed * 6.2831);
	float b = sin(dot(dn, vec3(-3.1, 9.7, 13.3)) * k * 1.7 + seed * 19.1);
	return a * 0.65 + b * 0.35;
}
#endif

void vertex() {
#ifdef HOLES
	obj_pos = VERTEX;
#endif
	mpos = to_model(VERTEX);
	mnrm = dir_to_model(NORMAL);
	if (crumple > 0.0) {
		vec3 p = mpos;
		float a = sin(dot(p, vec3(5.1, 3.3, 4.7))) * sin(dot(p, vec3(-2.9, 6.1, 3.1)));
		float b = sin(dot(p, vec3(1.7, -2.3, 1.3)) + 1.9);
		VERTEX += NORMAL * (a * 0.055 + b * 0.04) * crumple;
	}
}

// Abstand zur nächsten Linie im Raster (wie build_game_aircraft.py dist_lines)
float grid_dist(float c, float spacing, float off) {
	float f = fract((c + off) / spacing);
	return (0.5 - abs(f - 0.5)) * spacing;
}

float rivet(float d, float along) {
	float a = d - 0.022;
	float b = grid_dist(along, 0.045, 0.0);
	return 1.0 - smoothstep(0.0025, 0.0055, sqrt(a * a + b * b));
}

void fragment() {
	vec4 tex_a = texture(albedo_tex, UV);
	vec3 alb = tex_a.rgb * albedo_color.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float ao = orm.r;
	float rough = orm.g;
	float metal = orm.b;
	float spec = 0.5;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	float height = 0.0;
	float crev = 0.0;   // Grafik „AO“: Fugen, Radmulden, Flügelwurzel
	float coat = 0.0;   // Grafik „Clear Coat“: Wachs-/Politurflecken, Öl- und Nässefilm
	float coat_rough = 0.7;
	vec3 geo_n = NORMAL;
	vec3 p = mpos;
	vec3 n = normalize(mnrm);

	if (detail > 0 && skin_kind < 2) {
		bool wing = skin_kind == 1;
		bool tail = !wing && p.z < -4.6 && (abs(p.x) > 0.12 || p.y > 0.55);
		float cloth = fabric;
		float px_m = length(fwidth(p));
		vec4 big = surf_noise(p, n, 3.1);
		vec4 fine = surf_noise(p, n, 0.62);

		// Kennband in Nationalfarbe (Stelle des gebackenen Rumpfbands)
		if (!wing && !tail && p.y < 0.75) {
			float band = step(-2.84, p.z) * step(p.z, -2.55);
			alb = mix(alb, band_color.rgb * (0.85 + 0.3 * big.g), band);
			alb = mix(alb, vec3(0.62, 0.6, 0.53), band * step(abs(abs(p.z + 2.695) - 0.132), 0.013));
		}

		// Lackflecken (nachgestrichen, verwittert) und Glanzunterschiede
		alb *= 0.86 + 0.28 * big.r;
		rough = clamp(rough * (0.86 + 0.3 * big.g) - 0.03, 0.2, 1.0);
		if (relief > 0.5) {
			// Grafik „Roughness“: matt bis seidenmatt – nachgestrichene Stellen glänzen etwas mehr
			float mid_g = surf_noise(p.zxy, n.zxy, 1.3).g;
			float satin = smoothstep(0.46, 0.62, big.r * 0.5 + mid_g * 0.5);
			rough = mix(rough + 0.1 + (fine.g - 0.5) * 0.18, 0.34, satin);
		}

		// Ausbleichen oben
		float sun = smoothstep(0.35, 0.95, n.y) * smoothstep(0.3, 0.7, big.g);
		alb = mix(alb, vec3(lum(alb)) * 1.2 + vec3(0.02, 0.018, 0.01), 0.4 * sun);
		rough = mix(rough, max(rough, 0.68), sun);

		// Staub und Dreck unten (stärker nahe am Fahrwerk und am Sporn)
		float below = smoothstep(0.15, 0.85, -n.y);
		float low = smoothstep(-0.2, -0.65, p.y);
		float dust = clamp((below * 0.55 + low * 0.5) * smoothstep(0.3, 0.72, big.r + fine.g * 0.35 - 0.15), 0.0, 0.75);
		alb = mix(alb, vec3(0.17, 0.135, 0.085), dust);
		rough = mix(rough, 0.92, dust);

		// Panel-Linien, Schmutzrand und Nieten (Lage wie im Bake: Blender y = -z, z = y)
		if (cloth < 0.5) {
			float d1 = grid_dist(-p.z, 0.82, 0.21);
			float d = d1;
			float riv = rivet(d1, wing ? p.x : (tail ? p.y : p.y + abs(p.x)));
			if (wing) {
				float d2 = grid_dist(p.x, 1.15, 0.3);
				d = min(d, d2);
				riv = max(riv, rivet(d2, -p.z));
			} else if (tail) {
				float d3 = grid_dist(p.y, 0.55, 0.1);
				d = min(d, d3);
				riv = max(riv, rivet(d3, -p.z));
			} else {
				float d4 = min(abs(p.y - 0.17), abs(p.y + 0.33));
				float d5 = abs(p.z - 2.62);
				d = min(d, min(d4, d5));
				riv = max(riv, rivet(d4, -p.z));
			}
			// Linie mindestens pixelbreit, in der Ferne ausblenden
			float near_l = 1.0 - smoothstep(0.015, 0.05, px_m);
			float line = (1.0 - smoothstep(0.0, max(0.0055, px_m), d)) * near_l;
			height -= line * mix(0.0014, 0.0026, relief);
			ao *= 1.0 - 0.4 * line;
			alb *= 1.0 - 0.22 * line;
			crev = 0.3 * (1.0 - smoothstep(0.0, 0.03, d)) * near_l;
			float wash = (1.0 - smoothstep(0.0, 0.06, d)) * smoothstep(0.42, 0.7, fine.r);
			alb *= 1.0 - 0.3 * wash;
			// Schmutz in den Stößen ist matt
			rough = mix(rough, 0.85, relief * max(line, wash * 0.6));
			if (relief > 0.5) {
				// Blechwellen zwischen den Nietreihen und Nietköpfe als Relief (auch auf Stufe Mittel)
				// (glatte Felder: jedes Blech wölbt sich leicht zwischen den Stößen, weich verschieden hoch)
				float belly = smoothstep(0.0, 0.16, d);
				float wave = sin(p.x * 4.1 + p.z * 2.3) * sin(p.z * 5.3 - p.y * 3.7 + p.x * 1.9);
				height += belly * (0.0016 + 0.0014 * wave) * rl_fade(0.08, px_m);
				height += riv * 0.0016 * (1.0 - smoothstep(0.004, 0.01, px_m));
				// Nietköpfe blank gerieben: leicht glänzend
				rough -= 0.16 * riv * (1.0 - smoothstep(0.004, 0.012, px_m));
			}
			if (detail > 1) {
				float near_r = 1.0 - smoothstep(0.004, 0.012, px_m);
				height += riv * 0.0009 * near_r * (1.0 - relief);
				alb *= 1.0 + 0.22 * riv * near_r;
				rough -= 0.12 * riv * near_r;
			}
		} else {
			// Stoffbespannung: matt, Rippenbänder, leicht eingefallene Felder
			float rib = grid_dist(rib_axis < 0.5 ? p.x : p.y, 0.23, 0.0);
			float tape = 1.0 - smoothstep(0.012, 0.022 + px_m, rib);
			float near_l = 1.0 - smoothstep(0.02, 0.07, px_m);
			height += (tape * 0.0016 + smoothstep(0.0, 0.11, rib) * -0.0022) * near_l * (1.0 + 1.5 * relief);
			alb *= 1.0 + 0.1 * tape;
			// Spannlack auf Stoff: matt, Gewebe fleckig, Rippenbänder minimal glatter
			rough = mix(0.86, 0.9 + (fine.g - 0.5) * 0.12 - 0.08 * tape, relief);
			metal = 0.0;
			spec = 0.25;
		}

		// Abgasfahne an beiden Rumpfseiten ab den Stutzen (±0,51 | 0,19 | 1,70)
		float aft = 1.7 - p.z;
		if (!wing && aft > -0.12 && aft < 3.9 && abs(p.x) > 0.16) {
			float cy = 0.19 - aft * 0.035;
			float half_w = 0.075 + aft * 0.065;
			float e = (p.y - cy) / half_w;
			float streak = texture(noise_tex, vec2(p.z * 0.11, p.y * 2.3)).g;
			float soot = exp(-e * e) * smoothstep(-0.12, 0.12, aft) * (1.0 - smoothstep(0.7, 3.9, aft));
			soot = clamp(soot * (0.2 + 1.45 * streak), 0.0, 0.9);
			vec3 col = mix(vec3(0.11, 0.06, 0.032), vec3(0.012, 0.011, 0.01), smoothstep(0.05, 0.6, aft));
			alb = mix(alb, col, soot);
			// am Stutzen ölig glänzend, weiter hinten rußig-matt
			float sr = mix(0.82, mix(0.34, 0.93, smoothstep(0.1, 0.9, aft + (fine.r - 0.5) * 0.6)), relief);
			rough = mix(rough, sr, soot);
			metal *= 1.0 - soot;
			coat *= 1.0 - clamp(soot * 1.6, 0.0, 1.0) * smoothstep(0.1, 0.7, aft);
		}
		// Öl unter Motor und Rumpf: glänzende Schlieren
		if (!wing && n.y < -0.15 && p.z < 2.4 && p.z > -3.0) {
			float s = texture(noise_tex, vec2(p.x * 1.6, p.z * 0.09)).g;
			float oil = smoothstep(0.5, 0.72, s) * smoothstep(0.15, 0.6, -n.y)
					* smoothstep(-3.0, 0.5, p.z) * (1.0 - smoothstep(0.35, 0.6, abs(p.x)));
			alb = mix(alb, vec3(0.022, 0.016, 0.008), oil * 0.85);
			rough = mix(rough, mix(0.2, 0.12 + 0.22 * fine.g, relief), oil);
			coat = mix(coat, 0.85 * relief, oil);
			coat_rough = mix(coat_rough, 0.2, oil);
		}
		// Pulverschmauch hinter den Flügelwaffen (x = ±2,35)
		if (wing) {
			float gx = abs(abs(p.x) - 2.35);
			float back = 0.9 - p.z;
			float s = texture(noise_tex, vec2(p.x * 3.0, p.z * 0.2)).g;
			float gun = (1.0 - smoothstep(0.02, 0.07 + back * 0.08, gx)) * (1.0 - smoothstep(0.2, 1.4, back))
					* step(-0.2, back);
			gun = clamp(gun * (0.4 + 1.3 * s), 0.0, 0.85);
			alb = mix(alb, vec3(0.014), gun);
			rough = mix(rough, 0.85, gun);
			coat *= 1.0 - gun;
		}

		// Kantenabrieb: Vorderkanten, Einstieg (links) und Flügelwurzel, vereinzelt überall
		if (cloth < 0.5) {
			float wear = 0.0;
			if (wing || tail) {
				wear = smoothstep(0.45, 0.8, n.z) * 0.85;
			} else {
				wear = smoothstep(0.55, 0.9, n.z) * step(2.0, p.z) * 0.6;
				float entry = step(0.22, p.x) * smoothstep(-1.95, -1.6, p.z) * (1.0 - smoothstep(-0.8, -0.45, p.z))
						* smoothstep(0.1, 0.3, p.y) * (1.0 - smoothstep(0.55, 0.75, p.y));
				wear = max(wear, entry * 0.8);
			}
			if (wing) {
				float walk = smoothstep(0.5, 0.62, abs(p.x)) * (1.0 - smoothstep(1.0, 1.35, abs(p.x)))
						* smoothstep(0.5, 0.9, n.y) * smoothstep(-1.4, -1.0, p.z);
				wear = max(wear, walk * (p.x > 0.0 ? 0.62 : 0.4));
			}
			float grain = fine.b * 0.65 + fine.r * 0.35;
			float thr = mix(0.85, 0.535, wear);
			float chip = smoothstep(thr, thr + 0.025 + px_m, grain);
			float halo = smoothstep(thr - 0.06, thr, grain) * step(0.05, wear) * (1.0 - chip);
			alb = mix(alb, vec3(0.19, 0.21, 0.1), halo * 0.75);
			// abgegriffener Lack glänzt speckig, die freigelegte Grundierung ist matt
			rough = mix(rough, 0.36, relief * wear * smoothstep(0.35, 0.65, fine.r) * 0.6);
			rough = mix(rough, 0.72, relief * halo);
			vec3 bare = vec3(0.52, 0.53, 0.53) * (0.75 + 0.5 * fine.g);
			alb = mix(alb, bare, chip);
			metal = mix(metal, 0.85, chip);
			rough = mix(rough, mix(0.34, 0.22 + 0.24 * fine.g, relief), chip);
			height -= chip * 0.0004;
			coat = (1.0 - chip) * (1.0 - halo) * (1.0 - 0.7 * wear);
		}

		if (relief > 0.5) {
			// Grafik „Oberflächen“: jedes Blechfeld minimal anders im Ton und Glanz (gleiches Raster wie die Stöße)
			float near_p = 1.0 - smoothstep(0.02, 0.09, px_m);
			float side = step(0.0, p.x);
			vec2 cell = vec2(floor((-p.z + 0.21) / 0.82), wing ? floor((p.x + 0.3) / 1.15)
					: (tail ? floor((p.y + 0.1) / 0.55) : step(0.17, p.y) + step(-0.33, p.y) + 3.0 * side));
			float ph = rl_hash(cell + (wing ? 11.0 : 0.0));
			float ph2 = rl_hash(cell.yx + 5.3);
			if (cloth < 0.5) {
				alb *= 1.0 + (ph - 0.5) * 0.13;
				alb *= vec3(1.0 + (ph2 - 0.5) * 0.06, 1.0, 1.0 - (ph2 - 0.5) * 0.06);
				rough += (ph2 - 0.5) * 0.1;
			}

			// Polierspuren und Mikro-Kratzer in Flugrichtung: nur die Rauheit, also nur im Glanzlicht zu sehen
			float across = wing ? p.x : p.y + abs(p.x) * 0.6;
			float scr = texture(noise_tex, vec2(p.z * 0.7, across * 23.0)).g;
			float scr2 = texture(noise_tex, vec2((p.z + across) * 1.3, (across - p.z * 0.12) * 61.0)).r;
			float near_s = 1.0 - smoothstep(0.004, 0.016, px_m);
			rough += ((scr - 0.5) * 0.24 + (scr2 - 0.5) * 0.12) * near_s * (1.0 - cloth);

			// Staubschleier auf waagerechten Flächen, fleckig
			float film = smoothstep(0.82, 0.98, n.y) * smoothstep(0.42, 0.68, big.b * 0.6 + fine.g * 0.4);
			alb = mix(alb, vec3(0.2, 0.17, 0.11), 0.16 * film);
			rough = mix(rough, 0.82, 0.5 * film);

			// Klarlack: 1930er-Lack ist matt bis seidenmatt – nur fleckig frisch gewachst, am stärksten an
			// Haubenumrandung und Rumpfoberseite vorn (dort wird gewischt und poliert)
			float wax = smoothstep(0.4, 0.62, big.r * 0.55 + fine.g * 0.45);
			float zone = 0.0;
			if (!wing && !tail) {
				float surround = smoothstep(0.25, 0.45, p.y) * smoothstep(-2.2, -1.85, p.z) * (1.0 - smoothstep(-0.6, -0.2, p.z));
				float nose = smoothstep(0.25, 0.65, n.y) * smoothstep(-0.7, -0.2, p.z);
				zone = max(surround, nose);
			}
			coat *= (0.07 + wax * (0.22 + 0.5 * zone) + zone * 0.12) * (1.0 - 0.6 * sun) * (1.0 - clamp(dust * 2.0, 0.0, 1.0))
					* (1.0 - 0.6 * film) * (0.75 + 0.5 * scr);
			coat = mix(coat, 0.0, cloth);

			// Regen-/Tauspuren: blasse, senkrechte Läufer an den Rumpfflanken
			float flank = smoothstep(0.55, 0.85, abs(n.x)) * (wing ? 0.0 : 1.0) * near_p;
			float rain = smoothstep(0.62, 0.8, texture(noise_tex, vec2(p.z * 2.9, p.y * 0.17 + side * 0.41)).g);
			alb *= 1.0 - 0.07 * rain * flank;
			rough += 0.1 * rain * flank;

			// Öl-Läufer: aus den Motorverkleidungen mit der Schwerkraft nach unten
			if (!wing && !tail && p.z > -0.4 && p.z < 2.5) {
				float run = smoothstep(0.66, 0.8, texture(noise_tex, vec2(p.z * 5.5 + side * 0.37, p.y * 0.22)).g)
						* smoothstep(0.15, -0.15, p.y) * smoothstep(-0.65, -0.35, p.y) * flank
						* smoothstep(-0.4, 0.3, p.z) * smoothstep(0.35, 0.55, big.g);
				alb = mix(alb, vec3(0.03, 0.022, 0.01), 0.75 * run);
				rough = mix(rough, 0.18, run);
				coat = mix(coat, 0.8, run);
				coat_rough = mix(coat_rough, 0.25, run);
			}
			// Schlamm, den die Haupträder (x = ±1,6) nach hinten unter Fläche und Rumpf werfen
			float behind = 0.35 - p.z;
			if (behind > -0.3 && behind < 2.4 && n.y < -0.2) {
				float lane = 1.0 - smoothstep(0.1, 0.35 + 0.2 * max(behind, 0.0), abs(abs(p.x) - 1.6));
				float spat = smoothstep(0.54, 0.7, fine.a * 0.5 + texture(noise_tex, vec2(p.x * 6.0, p.z * 1.4)).r * 0.5);
				float mud = lane * spat * smoothstep(-0.3, 0.0, behind) * (1.0 - smoothstep(0.6, 2.4, behind))
						* smoothstep(0.2, 0.6, -n.y);
				alb = mix(alb, vec3(0.13, 0.095, 0.055), 0.85 * mud);
				rough = mix(rough, 0.96, mud);
				coat *= 1.0 - mud;
				height += mud * 0.0012 * (1.0 - smoothstep(0.006, 0.02, px_m));
			}
		} else {
			coat = 0.0;
		}
	} else if (detail > 0) {
		// Kleinteile (Fahrwerk, Räder, Stutzen): Staub unten, leichte Unregelmäßigkeit
		vec4 fine = surf_noise(p, n, 0.55);
		alb *= 0.85 + 0.3 * fine.r;
		float dust = smoothstep(-0.7, -1.5, p.y) * smoothstep(0.4, 0.8, fine.r) * 0.32;
		alb = mix(alb, vec3(0.17, 0.135, 0.085), dust);
		if (relief > 0.5) {
			// Gummi matt, blanke Fahrwerksteile glatt (fleckig), Lack dazwischen seidenmatt
			float rubber = (1.0 - smoothstep(0.015, 0.045, lum(alb))) * (1.0 - step(0.4, metal));
			rough = mix(rough, max(rough, 0.72), rubber);
			rough = mix(rough, 0.24 + 0.22 * fine.g, step(0.6, metal));

			// Grafik „Oberflächen“: Spinner poliert (ringförmige Polierspuren), Blätter gebürstet mit
			// blank geschlagener Nase – Spuren quer zur Achse, sichtbar nur im Glanzlicht
			float axr = length(p.xy - vec2(0.0, 0.03));
			float ang = atan(p.y - 0.03, p.x);
			float px_m = length(fwidth(p));
			float near_s = 1.0 - smoothstep(0.004, 0.014, px_m);
			if (p.z > 2.6 && axr < 0.335) {
				float ring = texture(noise_tex, vec2(ang * 0.16, (p.z + axr * 0.5) * 34.0)).g;
				rough = mix(0.3, rough, 0.35) + (ring - 0.5) * 0.3 * near_s;
				coat = (0.6 + 0.25 * smoothstep(0.3, 0.7, fine.g)) * (1.0 - dust);
				coat_rough = 0.45;
			} else if (p.z > 2.78 && p.z < 3.12 && axr >= 0.335 && axr < 1.7) {
				float brush = texture(noise_tex, vec2(ang * 0.21, axr * 31.0)).g;
				rough += (brush - 0.5) * 0.34 * near_s;
				coat = 0.22 * smoothstep(0.35, 0.65, fine.g) * (1.0 - dust);
			}
		}
		rough = mix(rough, 0.92, dust);
	}

	if (detail > 0 && skin_kind == 1) {
		// Flügelwurzel, Radmulde (Unterseite, wohin das Rad einfährt) und Ansatz der Fahrwerksbeine
		float root = 0.45 * (1.0 - smoothstep(0.55, 1.05, abs(p.x)));
		float under = smoothstep(0.2, 0.7, -n.y);
		float well = 1.0 - smoothstep(0.24, 0.42, length(vec2(abs(p.x) - 0.75, p.z - 0.35)));
		float leg = 1.0 - smoothstep(0.06, 0.32, length(vec2(abs(p.x) - 1.8, p.z - 0.2)));
		crev = max(crev, max(root, under * max(0.55 * well, 0.6 * leg)));
	} else if (detail > 0 && skin_kind == 0) {
		// Rumpfseite am Flügelanschluss
		float junction = (1.0 - smoothstep(0.08, 0.36, abs(p.y + 0.3))) * smoothstep(-1.9, -1.4, p.z)
				* (1.0 - smoothstep(0.8, 1.3, p.z)) * smoothstep(0.3, 0.5, abs(p.x));
		crev = max(crev, 0.4 * junction);
	}

	if (burn > 0.0) {
		vec4 big = surf_noise(p, n, 4.6);
		vec4 mid = surf_noise(p.zxy, n.zxy, 8.5);
		vec4 fine = surf_noise(p, n, 2.6);
		float heat = clamp(burn * 1.5 - 0.5 + (big.r - 0.5) * 2.2 + burn * 0.3, 0.0, 1.0);
		float soot = max(heat, burn * 0.55 * smoothstep(0.3, 0.6, big.g));
		// verkohlter, blasiger Lack
		coat *= 1.0 - clamp(burn * 2.0, 0.0, 1.0);
		alb = mix(alb, vec3(0.018, 0.015, 0.013) * (0.5 + fine.g), clamp(soot * 1.1, 0.0, 0.94));
		rough = mix(rough, 0.92, soot);
		metal *= 1.0 - soot;
		// ausgeglüht: große Flächen Rost und angelaufenes Blech, scharf begrenzt
		float rust = smoothstep(0.52, 0.66, mid.r + (fine.g - 0.5) * 0.12) * smoothstep(0.55, 0.85, burn);
		vec3 rc = mix(vec3(0.085, 0.032, 0.014), vec3(0.25, 0.11, 0.035), smoothstep(0.35, 0.65, fine.r));
		alb = mix(alb, rc, rust * 0.92);
		metal = mix(metal, 0.3, rust);
		rough = mix(rough, 0.82, rust);
		float flake = smoothstep(0.63, 0.7, mid.g + (fine.b - 0.5) * 0.08) * smoothstep(0.3, 0.75, heat);
		alb = mix(alb, vec3(0.13, 0.125, 0.12) * (0.7 + 0.6 * fine.r), flake);
		metal = mix(metal, 0.45, flake);
		rough = mix(rough, 0.5, flake);
		// helle Asche
		float ash = smoothstep(0.63, 0.82, big.a * 0.75 + fine.r * 0.25) * heat * (1.0 - flake);
		alb = mix(alb, vec3(0.34, 0.32, 0.3), ash * 0.85);
		height += (mid.b - 0.5) * 0.006 * heat - flake * 0.001;
		spec = mix(spec, 0.25, soot * (1.0 - flake));
	}

#ifdef HOLES
	float bare_h = 0.0;
	float soot_h = 0.0;
	float dark = 0.0;
	float dent = 0.0;
	if (hole_count > 0 && -VERTEX.z < lod_distance) {
		for (int i = 0; i < MAX_HOLES; i++) {
			if (i >= hole_count) {
				break;
			}
			vec4 h = holes[i];
			vec4 inf = hole_info[i];
			vec3 d = obj_pos - h.xyz;
			bool is_fabric = inf.x > 1.5 && inf.x < 2.5;
			if (is_fabric) {
				d.z *= 0.5;   // Riss in Flugrichtung länger
			}
			float l = length(d);
			float r = h.w;
			if (l > r * 3.5 + 0.02) {
				continue;
			}
			vec3 dn = d / max(l, 1e-5);
			float amp = inf.x > 2.5 ? 0.38 : (inf.x > 0.5 ? 0.28 : 0.16);
			float k = inf.x > 2.5 ? 7.0 : 4.0;
			float re = max(r, 0.006) * (1.0 + amp * jag(dn, inf.y, k));
			if (l < re) {
				if (r >= discard_min_radius) {
					discard;
				}
				dark = 1.0;
			}
			float t = (l - re) / max(r, 0.004);
			if (is_fabric) {
				dark = max(dark, 1.0 - smoothstep(0.0, 0.35, t));
			} else {
				// Lack platzt um das Loch ab (≈ 1–2 Radien): auch kleine Löcher bleiben lesbar
				float ring = inf.x > 0.5 && inf.x < 1.5 ? 0.8 : 1.4;
				bare_h = max(bare_h, 1.0 - smoothstep(0.0, ring, t));
			}
			// Grafik „Normal Mapping“: Beule passend zum Loch – Eintritt eingedrückt, Austritt aufgeworfen,
			// Sprengtreffer tiefe, unregelmäßige Delle mit aufgebogenem Rand
			if (relief > 0.5 && !is_fabric && r >= 0.003) {
				float rr = max(r, 0.012);
				float q = (l - r) / rr;   // glatt um die Lochmitte (nicht dem Zackenrand folgen)
				float dish = 1.0 - smoothstep(0.0, 2.2, q);
				float lip = rl_bead(abs(q - 0.25), 0.6);
				float petal = 0.8 + 0.2 * jag(dn, inf.y + 0.31, 2.5);
				if (inf.x > 2.5) {
					dent += rr * (-0.22 * dish + 0.18 * lip * petal);
				} else if (inf.x > 0.5) {
					dent += rr * (0.16 * dish + 0.3 * lip * petal);
				} else {
					dent += rr * (-0.24 * dish + 0.1 * lip);
				}
			}
			soot_h = max(soot_h, inf.z * (1.0 - smoothstep(0.2, inf.x > 2.5 ? 2.8 : 1.8, t)));
		}
	}
	height += clamp(dent, -0.025, 0.025) * rl_fade(0.03, length(fwidth(obj_pos)));
	alb = mix(alb, vec3(0.70, 0.71, 0.72), bare_h);
	metal = mix(metal, 1.0, bare_h);
	rough = mix(rough, 0.3, bare_h);
	alb *= 1.0 - 0.85 * soot_h;
	rough = mix(rough, 1.0, soot_h);
	alb = mix(alb, vec3(0.025), dark);
	coat *= (1.0 - bare_h) * (1.0 - clamp(soot_h + dark, 0.0, 1.0));
	if (!FRONT_FACING) {
		// Innenseite der Haut (durch ein Loch gesehen): Zinkchromat, im Schatten
		alb = interior_color.rgb * 0.45 * (1.0 - 0.9 * burn);
		metal = 0.0;
		rough = 0.8;
		ao = 0.4;
		height = 0.0;
		coat = 0.0;
	}
#endif

	if (crumple > 0.0) {
		// geknicktes Blech: Flächennormalen anteilig durchscheinen lassen
		vec3 face = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
		face *= sign(dot(face, NORMAL) + 1e-5);
		NORMAL = normalize(mix(NORMAL, face, 0.6 * crumple));
	}
#ifdef HOLES
	bool has_dent = relief > 0.5 && hole_count > 0;
#else
	bool has_dent = false;
#endif
	if (detail > 0 || burn > 0.0 || has_dent) {
		NORMAL = bump(NORMAL, VERTEX, height);
	}
	ALBEDO = alb;
	METALLIC = metal;
	if (relief > 0.5) {
		rough = rl_spec_aa(rough, NORMAL, length(fwidth(mpos)));
		CLEARCOAT = rl_coat(coat, geo_n, length(fwidth(mpos)));
	} else {
		CLEARCOAT = 0.0;
	}
	CLEARCOAT_ROUGHNESS = coat_rough;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = spec;
	AO = ao * (1.0 - crev * cavity);
	AO_LIGHT_AFFECT = min(crev * 0.8, 0.4) * cavity;
}
