shader_type spatial;
// Gelände-Kacheln (Paket 12, M3.7). Die Höhen kommen aus derselben Höhenkarte wie die
// Physik (texelFetch, gleiche Dreiecksteilung im LOD 0). Oberfläche nach Höhe, Neigung
// und Bodenmaske: Wiese, Felder (Voronoi mit verzogenen Rändern, Hecken), Erde, Wald,
// Fels (triplanar), Sand/Kies am Wasser, Wasser.
// M3.7: Detail-Kacheln aus der Nähe (zwei Maßstäbe, gegeneinander gedreht und per Makro-
// Rauschen gemischt gegen sichtbare Wiederholung), Normal-Detail, Höhenstufen, Feldfrüchte.
// M3.13: echte Boden-Texturen als Detail-Ebene (ground_detail.gdshaderinc, GroundTextures):
// Wiese/Feldrand aerial_grass_rock, Waldboden forest_ground_04 + leaves_forest_ground, Ufer/Schlamm
// brown_mud_leaves_01, Fels rocks_ground_02 (triplanar), Sand/Kies coast_sand_rocks_02, offene
// Erde/Acker dirt_floor. Die Ebenen-Gewichte laufen parallel zur Großfarbe mit (wa, wb). Stufe
// Niedrig (tex_on = 0): die prozeduralen Kacheln wie bisher.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://world/sky/atmosphere.gdshaderinc"
#include "res://world/sky/cloud_shadow.gdshaderinc"

uniform sampler2D heightmap : filter_nearest, repeat_disable;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// M3.7: kleine kachelbare Detail-Texturen (zur Laufzeit erzeugt, siehe TerrainWorld._material)
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable;   // feines fBm
uniform sampler2D cell_tex : filter_linear_mipmap_anisotropic, repeat_enable;     // Zellen (Schollen, Steine, Risse)
uniform sampler2D detail_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// M3.8: Uferabstand (R: 64 + 2 · m, < 64 im Wasser, 255 = kein Gewässer), Wasserspiegel (G/B 16 bit · 1/64 m),
// A = 1 am Bach. Je Höhenpunkt (samples²), siehe TerrainGenerator._build_shore.
uniform sampler2D shore_tex : filter_linear, repeat_disable;
// Grafik-Reste: exakter Abstand zur Bach-Kante (RiverNet.creek_lookup) gegen das Rautenmuster der Ufer
uniform sampler2D creek_idx : filter_nearest, repeat_disable;
uniform sampler2D creek_seg : filter_nearest, repeat_disable;
uniform float creek_on = 0.0;
// M3.7: Felder (Schläge, Flurstücke) – gemeinsam mit dem Gras-Shader, auf der CPU nachgerechnet
#include "res://world/terrain/fields.gdshaderinc"
#include "res://world/terrain/ground_detail.gdshaderinc"
// Grafik „Normal Mapping“: Ackerfurchen als Relief (Normale), 0 = aus
uniform float relief = 0.0;
// Grafik „AO“: Waldboden unter den Kronen dunkler (0 = aus)
uniform float cavity = 0.0;
uniform float spacing = 19.53125;
uniform float half_size = 20000.0;
uniform int samples = 2049;
uniform int tile_cells = 128;
uniform float skirt_depth = 40.0;
// Palette ist auf Cycles-Licht der Vorschau abgestimmt; Godot-Sonne ist schwächer
// M3.16 (PO-Wunsch B „Boden leuchtet“): 2,1 -> 1,85 und 12 % entsättigt, Spekular 0,3 -> 0,15 –
// von oben gedeckter wie auf Sommerluftbildern (sonnige Hänge waren gelbgrün, ~(150,170,70) sRGB)
uniform float albedo_gain = 1.85;
// M3.7: Radius, in dem echte Bäume stehen (Vegetation); darin zeigt der Waldboden statt
// der Kronen-Farbe. 0 = keine Bäume (Kronen-Farbe überall).
uniform float tree_radius = 0.0;

// Szenen-Lage des Gelände-Bezugs (verschiebt sich mit Floating Origin); die Kachel
// ergibt sich aus der Knotenlage (keine Instanz-Uniforms, die im Kompatibilitäts-
// Renderer bei vielen Instanzen fehlschlagen).
uniform vec3 terrain_origin = vec3(0.0);
uniform float lod_step = 1.0;
// Grafik-Schritt 2 (G3): vorberechnete Geländeschatten (TerrainBake, je Höhenpunkt): R Sonne, G Himmel (AO),
// B/A Normale x/z. bake_on = 0: ohne (Vertex-Normale, kein Hügelschatten, kein Horizont-AO).
uniform sampler2D bake_tex : filter_linear, repeat_disable;
uniform float bake_on = 0.0;
uniform float bake_ao = 0.85;
// Sonnen-Sichtbarkeit (Hügelschatten × Wolkenschatten) und Spiegel-F0 für light()
varying float v_sun;
varying float v_f0;
varying float v_film;
varying vec3 v_flat;

varying vec2 tpos;
varying float th;
// M3.13: Lage in der Kachel (m, genau) und Kachel-Ursprung (m ab Kartenrand)
varying vec2 tloc;
varying flat vec2 tile_o;

float H(ivec2 p) {
	p = clamp(p, ivec2(0), ivec2(samples - 1));
	return texelFetch(heightmap, p, 0).r;
}

void vertex() {
	float tile_m = float(tile_cells) * spacing;
	vec2 tile_idx = round((NODE_POSITION_WORLD.xz - terrain_origin.xz + half_size) / tile_m - 0.5);
	ivec2 g = ivec2(tile_idx) * tile_cells + ivec2(round(VERTEX.xz));
	tloc = vec2(round(VERTEX.xz)) * spacing;
	tile_o = tile_idx * tile_m;
	float h = H(g);
	int s = int(lod_step);
	float hl = H(g - ivec2(s, 0));
	float hr = H(g + ivec2(s, 0));
	float hd = H(g - ivec2(0, s));
	float hu = H(g + ivec2(0, s));
	NORMAL = normalize(vec3(hl - hr, 2.0 * spacing * float(s), hd - hu));
	// Tangentenraum für das Normal-Detail: u = Welt-x, v = Welt-z
	TANGENT = normalize(vec3(1.0, 0.0, 0.0) - NORMAL * NORMAL.x);
	BINORMAL = normalize(cross(TANGENT, NORMAL));
	float half_cells = float(tile_cells) * 0.5;
	VERTEX = vec3((VERTEX.x - half_cells) * spacing, h - VERTEX.y * skirt_depth, (VERTEX.z - half_cells) * spacing);
	tpos = vec2(g) * spacing - half_size;
	th = h;
}

// Nicht-ganzzahlige Eingaben (nur Optik, nicht nachgerechnet)
vec2 hash22f(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float nz(vec2 p) {
	return texture(noise_tex, p).r;
}

const mat2 ROT_A = mat2(vec2(0.799, 0.602), vec2(-0.602, 0.799));   // 37°
const mat2 ROT_B = mat2(vec2(0.276, -0.961), vec2(0.961, 0.276));   // -74°

// Detail-Kachel in zwei Maßstäben, gedreht, je nach Makro-Rauschen gemischt (gegen Wiederholung)
float detail(sampler2D t, vec2 p, float scale, float macro) {
	float a = texture(t, p / scale).r;
	float b = texture(t, ROT_A * p / (scale * 2.7) + 0.31).r;
	return mix(a, b, clamp(0.25 + 0.5 * macro, 0.0, 1.0));
}

// Abstand (m) zur nächsten Bach-Wasserkante, < 0 im Lauf; 1000 = kein Bach in der Nähe. Die Nummern der
// vier umliegenden Höhenpunkte samt Nachbarsegmenten decken jeden Punkt der Zelle ab.
float creek_edge(vec2 suv, vec2 p) {
	float best = 1000.0;
	ivec2 base = ivec2(floor(suv));
	int last = 0;
	for (int c = 0; c < 4; c++) {
		ivec2 q = clamp(base + ivec2(c & 1, c >> 1), ivec2(0), ivec2(samples - 1));
		vec2 t = texelFetch(creek_idx, q, 0).rg * 255.0;
		int id = int(t.r + 0.5) + 256 * int(t.g + 0.5);
		if (id == 0 || id == last) {
			continue;
		}
		last = id;
		for (int k = -1; k <= 1; k++) {
			int s = id + k;
			ivec2 at = ivec2((s % 1024) * 2, s / 1024);
			vec4 h = texelFetch(creek_seg, at + ivec2(1, 0), 0);
			if (h.x <= 0.0) {
				continue;
			}
			vec4 a = texelFetch(creek_seg, at, 0);
			vec2 ab = a.zw - a.xy;
			float f = clamp(dot(p - a.xy, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
			best = min(best, distance(p, a.xy + ab * f) - mix(h.x, h.y, f));
		}
	}
	return best;
}

// --- Grafik „prozedurales Rauschen“ gegen Kachelwiederholung ----------------------------------------
// Die kleinen Detail-Kacheln (1–8 m) standen starr nebeneinander (Rautenmuster). Jetzt wählt ein großräumiges
// Rauschen zufällige Versätze; zwischen zwei Versätzen wird weich überblendet (nach I. Quilez, „texture
// repetition“): 2 Abfragen statt 1, ein gemeinsames k je Bildpunkt. textureGrad: keine Sprünge in den Mips.
vec4 tex_nr(sampler2D t, vec2 uv, vec2 gx, vec2 gy, float k) {
	float i = floor(k);
	vec2 oa = fract(sin(vec2(3.0, 7.0) * i) * 43.758);
	vec2 ob = fract(sin(vec2(3.0, 7.0) * (i + 1.0)) * 43.758);
	float f = smoothstep(0.25, 0.75, k - i);
	return mix(textureGrad(t, uv + oa, gx, gy), textureGrad(t, uv + ob, gx, gy), f);
}

// wie detail(), aber ohne sichtbare Wiederholung; dx/dy = Ableitungen von p
float detail_nr(sampler2D t, vec2 p, vec2 dx, vec2 dy, float scale, float macro, float k) {
	float a = tex_nr(t, p / scale, dx / scale, dy / scale, k).r;
	float sb = scale * 2.7;
	float b = tex_nr(t, ROT_A * p / sb + 0.31, ROT_A * dx / sb, ROT_A * dy / sb, k + 0.5).r;
	return mix(a, b, clamp(0.25 + 0.5 * macro, 0.0, 1.0));
}

// Rauschen mit kurzer Kachel (a m): zweite, gedrehte Lage mit unrundem Verhältnis hebt die Periode auf
float nz2(vec2 p, float a, float ofs) {
	return clamp(0.5 + (nz(p / a + ofs) + nz(ROT_A * p / (a * 1.37) + ofs * 1.7) - 1.0) * 0.7, 0.0, 1.0);
}

// Wert-Rauschen −0,5..0,5 mit Zellgröße a (m); px = Meter je Pixel: unter ~3 Pixeln je Zelle ausgeblendet
float vnoise_aa(vec2 p, float a, float px) {
	float k = 1.0 - smoothstep(0.15, 0.4, px / a);
	if (k <= 0.0) {
		return 0.0;
	}
	vec2 q = p / a;
	vec2 i = floor(q);
	vec2 f = q - i;
	f = f * f * (3.0 - 2.0 * f);
	float v = mix(mix(gd_hash2(i).x, gd_hash2(i + vec2(1.0, 0.0)).x, f.x),
		mix(gd_hash2(i + vec2(0.0, 1.0)).x, gd_hash2(i + vec2(1.0, 1.0)).x, f.x), f.y);
	return (v - 0.5) * k;
}

// 1 = Streifenmuster auflösbar, 0 = feiner als das Pixelraster (dphase = Phasenschritt je Pixel)
float stripe_aa(float dphase) {
	return 1.0 - smoothstep(0.7, 2.0, dphase);
}

void fragment() {
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// G3: Normale, Hügelschatten und Horizont-AO aus der vorberechneten Karte – gleich in allen LODs (kein
	// Licht-Sprung beim LOD-Wechsel, Relief auch aus 3.000 m über den groben 312-m-Kacheln lesbar)
	vec2 suv = (tpos + half_size) / spacing;
	vec4 bake = texture(bake_tex, (suv + 0.5) / float(samples));
	v_sun = 1.0;
	// Grafik-Reste: Am Bach zeichnet das grobe Raster die Rinne als Rauten – Licht und Neigung glätten
	float creek = creek_on > 0.5 ? creek_edge(suv, tpos) : 1000.0;
	float creek_flat = 0.75 * (1.0 - smoothstep(4.0, 22.0, creek));
	if (bake_on > 0.5) {
		// volle Auflösung nur in der Nähe; ab 1,5–3 km die LOD-Normale (großräumiges Relief, ohne Mip-Stufen
		// würde das 19,5-m-Rauschen der Karte in der Ferne zu grauem Flimmern und das Relief flacher)
		vec2 nxz = bake.ba * 2.0 - 1.0;
		vec3 bn = normalize(vec3(nxz.x, sqrt(max(1.0 - dot(nxz, nxz), 0.04)), nxz.y));
		wn = normalize(mix(bn, wn, smoothstep(1500.0, 3000.0, length(VERTEX))));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		v_sun = bake.r;
	}
	if (creek_flat > 0.0) {
		wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), creek_flat));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		v_sun = mix(v_sun, 1.0, creek_flat);
	}
	// G6: Wolkenschatten (dämpft nur das direkte Sonnenlicht, siehe light())
	v_sun *= cloud_sun_vis(vec3(tpos.x, th, tpos.y));
	if (bake_on > 0.5) {
		AO = mix(1.0, bake.g * bake.g, bake_ao * (1.0 - creek_flat));   // quadratisch: Täler und Hangfüße deutlicher
		AO_LIGHT_AFFECT = 0.0;
	}
	float slope = 1.0 - wn.y;
	vec2 muv = (tpos + half_size) / (2.0 * half_size);
	vec4 m = texture(mask_tex, muv);
	float dist = length(VERTEX);
	// feine Details mit der Entfernung ausblenden (gegen Flimmern)
	float close = 1.0 - smoothstep(60.0, 400.0, dist);
	float near = 1.0 - smoothstep(600.0, 2500.0, dist);
	float mid = 1.0 - smoothstep(3000.0, 9000.0, dist);

	float n1 = nz(tpos / 2300.0);
	float n2 = nz(tpos / 610.0 + 0.37);
	float n3 = mix(0.5, nz2(tpos, 97.0, 0.71), mid);
	float n4 = mix(0.5, nz2(tpos, 13.0, 0.19), near);
	// Detail aus der Nähe: fBm (Grasbüschel, Erdkrume) und Zellen (Schollen, Steine)
	// M3.13: mit echten Texturen nur noch schwach (sonst doppelte Struktur)
	float pclose = close * (1.0 - 0.75 * tex_on);
	vec2 tdx = dFdx(tloc);
	vec2 tdy = dFdy(tloc);
	float d1 = 0.5;
	float d2 = 0.5;
	float d3 = 0.5;
	float kv = 0.0;   // Versatz-Index (Flecken von wenigen Metern)
	if (pclose > 0.0) {
		kv = nz(ROT_B * tpos / 131.0 + 0.11) * 40.0;
		d1 = mix(0.5, detail_nr(detail_tex, tpos, tdx, tdy, 3.1, n2, kv), pclose);
		d2 = mix(0.5, detail_nr(cell_tex, tpos, tdx, tdy, 1.7, n3, kv + 0.33), pclose);
		d3 = mix(0.5, detail_nr(detail_tex, ROT_B * tpos, ROT_B * tdx, ROT_B * tdy, 0.9, n4, kv + 0.67), pclose * pclose);
	}

	// Farben linear (Palette der Stil-B-Vorschau, art/scripts/preview_scene.py)
	vec3 grass = mix(vec3(0.040, 0.085, 0.016), vec3(0.075, 0.110, 0.025), n1);
	grass *= 0.85 + 0.3 * n2;
	grass *= 0.93 + 0.14 * n3;
	// Höhenstufen: in den Tälern satt, oben trockener und bräunlicher (Bergwiese)
	float alt = smoothstep(350.0, 750.0, th + (n1 - 0.5) * 160.0);
	grass = mix(grass, grass * vec3(1.35, 1.05, 0.75) + vec3(0.02, 0.008, 0.0), alt);
	// Gras-Detail: dunkle Büschel, trockene Halme, Blühflecken (nur nah)
	vec3 grass_d = grass * (0.72 + 0.56 * d1) * (0.9 + 0.2 * d3);
	grass_d = mix(grass_d, grass_d * vec3(1.6, 1.35, 0.7), smoothstep(0.62, 0.8, d3) * 0.5 * close);
	grass = grass_d;

	// Erde (offener Boden): Krume mit Schollen
	vec3 soil = mix(vec3(0.085, 0.060, 0.038), vec3(0.13, 0.095, 0.06), n3) * (0.75 + 0.5 * d1);
	soil *= 0.85 + 0.3 * smoothstep(0.2, 0.6, d2);
	// M3.13: Ebenen-Gewichte (wa: Wiese, Waldboden, Laub, Schlamm; wb: Fels, Sand, Erde, –)
	const vec4 GA = vec4(1.0, 0.0, 0.0, 0.0);
	const vec4 ZA = vec4(0.0);
	const vec4 DB = vec4(0.0, 0.0, 1.0, 0.0);
	vec4 wa = GA;
	vec4 wb = ZA;

	// Felder: Flurstücke (große Voronoi-Zellen mit eigener Ausrichtung), darin
	// gestreckte Schläge mit verzogenen Rändern. Kein Raster, keine Drehung um den
	// Kartenursprung (sonst Strudel).
	vec4 reg;
	vec2 fq;
	vec4 vc = field_cell(tpos, reg, fq);
	float cell = vc.z;
	// Bearbeitungsrichtung je Schlag
	float sang = vc.w * 3.14159;
	vec2 sdir = vec2(cos(sang), sin(sang));
	// Grafik „Rauschen“: Reihen aus der Weltlage statt aus den verzogenen Feld-Koordinaten (deren 8-bit-Rauschen
	// zerhackte die Furchen in Stufen → Karomuster auf Äckern); leichte, stufenlose Krümmung
	float row = dot(tpos, sdir) + 0.7 * sin(dot(tpos, vec2(-sdir.y, sdir.x)) * 0.043 + vc.w * 40.0);
	// M4.7 (Feedback M4.6 „graubraunes Band“): Reihenmuster nur so weit zeichnen, wie sie im Pixel auflösbar
	// sind (Phase je Pixel = fwidth(row) · Frequenz) – sonst Moiré (wellige, graubraune Streifen quer im Feld)
	float fw_row = fwidth(row);
	vec3 fcol;
	float furrow = 0.0;   // Stärke der Reihen/Furchen
	float fdirt = 0.0;    // M3.13: Anteil Erde (dirt_floor) statt Wiese in der Detail-Ebene
	// M3.16 (Durchsicht S11/K6): Mitteleuropa 1938 – Getreide gold/ocker, Grünland, Brache braun,
	// Klee und Kartoffel/Rübe dunkelgrün; kein Rosa/Lila mehr (Farbstich je Schlag nur noch
	// warm/kühl entlang Braun-Gelb), Raps selten und entsättigt, Kontrast der Schläge geringer.
	if (cell < 0.14) {           // reifes Getreide (Weizen/Roggen), gold/ocker
		fcol = vec3(0.205, 0.160, 0.068) * (0.88 + 0.24 * d1);
		furrow = 0.25;
		fdirt = 0.35;
	} else if (cell < 0.25) {    // Stoppeln mit Strohresten (blass ocker)
		fcol = vec3(0.175, 0.150, 0.090) * (0.85 + 0.3 * smoothstep(0.3, 0.7, d3));
		fcol = mix(fcol, soil, 0.2);
		furrow = 0.4;
		fdirt = 0.55;
	} else if (cell < 0.40) {    // junge Saat (Reihen auf Erde) bzw. Grünland
		float srow = 0.12 + 0.24 * close * stripe_aa(fw_row * 4.2) * (0.5 + 0.5 * sin(row * 4.2));
		fcol = mix(vec3(0.045, 0.090, 0.024), soil, srow);
		furrow = 0.3;
		fdirt = 0.3 + srow;
	} else if (cell < 0.50) {    // Klee (dunkelgrün)
		fcol = vec3(0.040, 0.085, 0.022) * (0.85 + 0.3 * d1);
		furrow = 0.1;
	} else if (cell < 0.57) {    // Rüben/Kartoffeln (dunkelgrüne Reihen)
		// M4.7: das Laub deckt den Boden – Grundanteil Erde klein, sonst wirkt der Schlag aus der Luft graubraun
		float srow = 0.10 + 0.32 * close * stripe_aa(fw_row * 2.1) * smoothstep(0.2, 0.9, sin(row * 2.1));
		fcol = mix(vec3(0.03, 0.07, 0.02), soil, srow);
		furrow = 0.35;
		fdirt = srow;
	} else if (cell < 0.67) {    // gepflügt bzw. Brache (braun)
		fcol = soil * vec3(1.08, 1.0, 0.80);
		furrow = 0.9;
		fdirt = 1.0;
	} else if (cell < 0.685) {   // Senf/Raps (selten, entsättigt gelb)
		fcol = vec3(0.19, 0.17, 0.06) * (0.88 + 0.24 * d1);
		furrow = 0.1;
	} else {
		fcol = grass * vec3(1.12, 1.06, 0.8);   // Weide
	}
	fcol *= 0.86 + 0.28 * vc.w;
	// Farbstich je Schlag: warm (gelbbraun) bis kühl (grünlich) – R und B gegenläufig, nie Magenta
	float tint = hash22f(vc.zw * 7.1).x - 0.5;
	fcol *= vec3(1.0 + 0.10 * tint, 1.0 + 0.03 * tint, 1.0 - 0.12 * tint);
	fcol *= 0.9 + 0.2 * n3;
	// Bearbeitungsstreifen (mittlere Entfernung) und Furchen (nah)
	// (7,8 m Abstand: hier die verzogene Feld-Lage wie bisher – gerade Bahnen standen aus 150 m als Raster da;
	// die 8-bit-Stufen sind bei dieser Wellenlänge nicht zu sehen)
	float row_w = dot(fq, sdir);
	float stripe = sin(row_w * 0.8);
	fcol *= 1.0 + stripe * 0.06 * near * step(cell, 0.70) * stripe_aa(fwidth(row_w) * 0.8);
	// Furchen fleckenweise deutlich oder verschlämmt (gegen das gleichförmige Streifenbild)
	float furrow_v = 0.3 + 1.4 * smoothstep(0.3, 0.7, nz(ROT_A * tpos / 71.0 + 0.9));
	fcol *= 1.0 - furrow * 0.17 * furrow_v * close * stripe_aa(fw_row * 6.0) * smoothstep(-0.2, 0.9, sin(row * 6.0 + d1 * 4.0));
	// Feldraine/Hecken an Schlag- und Flurgrenzen, lückig, mit der Entfernung dünner
	float hw = mix(0.05, 0.02, mid);
	float fw_h = fwidth(vc.y);
	float hedge = (1.0 - smoothstep(hw * 0.4 - fw_h, hw + fw_h, vc.y)) * step(0.4, nz(tpos / 160.0))
		* clamp(hw * 0.8 / max(fw_h * 1.5, 1e-6), 0.0, 1.0);
	float fw_r = fwidth(reg.y);
	hedge = max(hedge, (1.0 - smoothstep(0.004 - fw_r, 0.012 + fw_r, reg.y)) * clamp(0.012 / max(fw_r * 1.5, 1e-6), 0.0, 1.0));
	// Grasrain zwischen den Schlägen (schmaler als die Hecke, immer da)
	float verge = 1.0 - smoothstep(hw * 0.25, hw * 0.55, vc.y);
	fcol = mix(fcol, grass * 1.1, verge * 0.8);
	fdirt *= 1.0 - verge * 0.8;
	// ganze Schläge an/aus (Feldgrenzen statt weicher Flecken), Rand nur wenig weich
	float fields = smoothstep(0.5, 0.56, m.a * 0.9 + (vc.w - 0.5) * 0.5 + (n2 - 0.5) * 0.15);
	// Wiesen-Parzellen außerhalb der Felder: gemähte Heuwiese heller, Weide dunkler
	vec3 meadow = grass * mix(vec3(0.86, 0.9, 0.9), vec3(1.18, 1.12, 0.88), smoothstep(0.3, 0.7, vc.w));
	meadow = mix(meadow, grass, verge);
	vec3 col = mix(meadow, fcol, fields);
	wa = mix(GA, vec4(1.0 - fdirt, 0.0, 0.0, 0.0), fields);
	wb = mix(ZA, DB * fdirt, fields);
	// Schlaggrenzen als feine dunkle Linien (Furche/Rain) – macht den Flickenteppich lesbar.
	// M3.17 (F2 „Strich am Boden“): Die Linien liefen auch quer über reine Wiesen (Weide an Weide)
	// und wirkten aus 150–300 m wie schwarze Striche/Wege. Jetzt: auf Wiesen nur ein Hauch (6 %),
	// an Äckern wie bisher; beide geglättet über fwidth (Kante mindestens ~1 Pixel weich, schmaler
	// als ein Pixel → schwächer statt flimmernd/„wandernd“ an der Grenze der Auflösbarkeit).
	float fw_vc = fwidth(vc.y);
	float l_cov1 = clamp(hw * 0.6 / max(fw_vc * 1.5, 1e-6), 0.0, 1.0);
	float l_cov2 = clamp(hw * 0.5 / max(fw_vc * 1.5, 1e-6), 0.0, 1.0);
	col *= 1.0 - (1.0 - smoothstep(hw * 0.3 - fw_vc, hw * 0.9 + fw_vc, vc.y)) * mix(0.06, 0.35, fields) * l_cov1;
	col *= 1.0 - (1.0 - smoothstep(hw * 0.2 - fw_vc, hw * 0.7 + fw_vc, vc.y)) * 0.06 * mid * (1.0 - fields) * l_cov2;
	float hk = hedge * fields * 0.8 * mix(0.5, 1.0, mid);
	col = mix(col, vec3(0.018, 0.04, 0.012) * (0.8 + 0.4 * d1), hk);
	wa = mix(wa, vec4(0.0, 0.0, 1.0, 0.0), hk);
	wb = mix(wb, ZA, hk);

	// M4.7 (Kartenrand/Horizont „kantig und fleckig“): Schläge, die nur noch wenige Pixel groß sind, laufen in
	// die mittlere Feldfarbe aus – sonst grieselt die Ferne aus harten hellen und rötlich-grauen Flecken
	float foot = length(fwidth(tpos));   // Meter je Pixel
	col = mix(col, grass * vec3(1.35, 1.18, 1.0) + vec3(0.012, 0.006, 0.0), smoothstep(10.0, 60.0, foot) * 0.65);

	// Offene Erde: Viehtritt/Gatter auf Weiden, Hangabbrüche an mittleren Neigungen
	float bare = smoothstep(0.74, 0.86, nz(tpos / 55.0 + 0.13) * 0.7 + n2 * 0.3) * (1.0 - fields) * 0.7;
	bare = max(bare, smoothstep(0.17, 0.30, slope + (d1 - 0.5) * 0.08 * close + (n3 - 0.5) * 0.1) * 0.8);
	col = mix(col, soil, bare * (1.0 - m.g));
	wa = mix(wa, ZA, bare * (1.0 - m.g));
	wb = mix(wb, DB, bare * (1.0 - m.g));

	// Feuchte Aue
	col = mix(col, col * vec3(0.75, 0.95, 0.85), clamp(m.b * 1.5, 0.0, 1.0) * (1.0 - step(0.85, m.b)));

	// Wald: dunkle, fleckige Kronen, ausgefranster Rand. Im Baum-Radius Waldboden
	// (Laub, Nadelstreu, Moos) – die Bäume stehen dann als Modelle darauf.
	// Grafik G8: Maske kurzwellig verzogen (wie VegetationGen.forest_at) – Waldrand mit Buchten statt Lineal
	vec2 fwarp = vec2(nz(tpos / 53.0 + 0.31), nz(tpos / 53.0 + 0.67)) - 0.5;
	float fmask = texture(mask_tex, muv + fwarp * 56.0 / (2.0 * half_size)).r;
	float fedge = smoothstep(0.34, 0.6, fmask + (nz(tpos / 140.0 + 0.4) - 0.5) * 0.4);
	float crowns = mix(0.5, mix(nz(tpos / 31.0 + 0.6), nz2(tpos, 8.0, 0.2), near * 0.6), mid);
	vec3 forest = mix(vec3(0.016, 0.036, 0.012), vec3(0.040, 0.068, 0.020), crowns * 0.6 + n3 * 0.4);
	forest *= 0.8 + 0.4 * n2;
	vec3 floor_c = mix(vec3(0.05, 0.04, 0.022), vec3(0.035, 0.055, 0.02), smoothstep(0.35, 0.65, d1 * 0.6 + n4 * 0.4));
	floor_c *= 0.8 + 0.4 * d2;
	float fl = tree_radius > 0.0 ? 1.0 - smoothstep(tree_radius * 0.75, tree_radius, dist) : 0.0;
	col = mix(col, mix(forest, floor_c, fl), fedge);
	// Grafik „AO“: unter den Baum-Modellen fehlt Himmelslicht (nur wo Bäume stehen, sonst ist es die Kronenfarbe)
	float under_crowns = fedge * fl * cavity;
	col *= 1.0 - 0.18 * under_crowns;
	AO = min(AO, 1.0 - 0.4 * under_crowns);
	// Waldboden: Nadelstreu/Moos und Laub nach Rauschen gemischt
	float leafk = smoothstep(0.35, 0.65, nz(tpos / 47.0 + 0.83));
	wa = mix(wa, vec4(0.0, 1.0 - leafk, leafk, 0.0), fedge);
	wb = mix(wb, ZA, fedge);

	// Gemähte Flächen (Flugplätze, Ziel-Plätze)
	vec3 mown = mix(vec3(0.06, 0.10, 0.022), vec3(0.085, 0.12, 0.03), n3) * (0.8 + 0.4 * n4);
	mown *= 0.82 + 0.36 * d1;
	float mk = smoothstep(0.3, 0.8, m.g);
	col = mix(col, mown, mk);
	wa = mix(wa, GA, mk);
	wb = mix(wb, ZA, mk);

	// Fels nach Neigung und Höhe, triplanar (sonst an Steilhängen verzogen)
	float rock = smoothstep(0.30, 0.48, slope + (n2 - 0.5) * 0.15);
	rock = max(rock, smoothstep(720.0, 900.0, th + n2 * 80.0) * smoothstep(0.08, 0.2, slope));
	vec3 wp = vec3(tpos.x, th, tpos.y);
	vec3 bw = pow(abs(wn), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	float rc = texture(cell_tex, wp.zy / 7.0).r * bw.x + texture(cell_tex, wp.xz / 7.0).r * bw.y
		+ texture(cell_tex, wp.xy / 7.0).r * bw.z;
	float rf = texture(detail_tex, wp.zy / 2.3).r * bw.x + texture(detail_tex, wp.xz / 2.3).r * bw.y
		+ texture(detail_tex, wp.xy / 2.3).r * bw.z;
	rc = mix(0.5, rc, near);
	rf = mix(0.5, rf, close);
	vec3 rockc = mix(vec3(0.11, 0.10, 0.085), vec3(0.18, 0.16, 0.13), n3) * (0.85 + 0.3 * n4);
	rockc *= (0.7 + 0.5 * smoothstep(0.05, 0.35, rc)) * (0.85 + 0.3 * rf);
	// Flechten/Moos in den Fugen
	rockc = mix(rockc, vec3(0.05, 0.065, 0.03), (1.0 - smoothstep(0.03, 0.15, rc)) * 0.4 * near);
	col = mix(col, rockc, rock);
	wa = mix(wa, ZA, rock);
	wb = mix(wb, vec4(1.0, 0.0, 0.0, 0.0), rock);

	// Grafik „Rauschen“: großflächige Farb- und Helligkeitsvariation in drei Größen (Flecken ≈ 8 m, 40 m,
	// 200 m), gedreht und unrund skaliert. Die Mip-Stufen mitteln in der Ferne von selbst (kein Flimmern).
	// Echtes Wert-Rauschen (gerechnet, ohne Periode): eine Kachel-Textur stünde aus der Höhe als Gitter da.
	// Lagen, die feiner als etwa drei Pixel würden, blenden aus (vnoise_aa).
	float px = max(length(fwidth(tloc)), 0.001);   // Meter je Pixel
	float v1 = vnoise_aa(ROT_A * tpos, 11.0, px);
	float v2 = vnoise_aa(ROT_B * tpos, 47.0, px);
	float v3 = vnoise_aa(tpos, 210.0, px);
	float var_k = (1.0 - rock) * (1.0 - fedge);
	col *= 1.0 + (v1 * 0.2 + v2 * 0.24 + v3 * 0.2) * var_k;
	// Farbton: trockener (gelbbraun) ↔ saftiger (kühlgrün)
	float hue = clamp((v2 - v3 + v1 * 0.5) * 1.6, -0.5, 0.5) * var_k;
	col *= vec3(1.0 + 0.22 * hue, 1.0 + 0.04 * hue, 1.0 - 0.16 * hue);

	// M3.8: Ufer und Flussbett aus dem Gewässernetz (Wasser selbst: water.gdshader)
	float sr = texture(shore_tex, (suv + 0.5) / float(samples)).r * 255.0;
	float edge = (sr - 64.0) * 0.5;               // m zur Wasserkante, < 0 im Lauf
	ivec2 si = clamp(ivec2(round(suv)), ivec2(0), ivec2(samples - 1));
	vec4 sx = texelFetch(shore_tex, si, 0);
	float wlevel = (sx.g * 255.0 * 256.0 + sx.b * 255.0) / 64.0;
	float is_stream = sx.a;
	float wdepth = sr < 254.0 ? wlevel - th : -10.0;
	// Grafik-Reste: am Bach Uferlinie aus dem Abstand je Bildpunkt (nicht aus dem Raster)
	bool at_creek = creek < 999.0 && (is_stream > 0.5 || creek < edge);
	if (at_creek) {
		edge = creek;
		is_stream = 1.0;
	}
	float n_sh = (n4 - 0.5) * 2.0 + (d1 - 0.5) * close;
	float flat_k = 1.0 - smoothstep(0.10, 0.28, slope);
	// nasser Schlamm direkt an der Kante, Kies-/Sandbänke auf flachem Ufer, sonst Lehm
	vec3 mud = mix(vec3(0.055, 0.045, 0.032), vec3(0.075, 0.062, 0.042), d1) * (0.85 + 0.3 * n3);
	vec3 gravel = mix(vec3(0.17, 0.155, 0.125), vec3(0.12, 0.11, 0.09), smoothstep(0.25, 0.65, d2)) * (0.8 + 0.4 * d1);
	vec3 sand = mix(vec3(0.21, 0.185, 0.13), vec3(0.16, 0.14, 0.10), smoothstep(0.2, 0.6, d2)) * (0.85 + 0.3 * d1);
	vec3 bank = mix(gravel, sand, smoothstep(0.35, 0.65, nz(tpos / 140.0 + 0.3)) * (1.0 - is_stream));
	float bank_w = mix(7.0, 3.5, is_stream) + 3.0 * n_sh;
	// Kies-/Sandbänke nur stellenweise (sonst Wiese bis ans Wasser)
	float bars = smoothstep(0.55, 0.68, nz(tpos / 210.0 + 0.71) + (n2 - 0.5) * 0.3);
	float bank_k = (1.0 - smoothstep(bank_w, bank_w + 3.0, edge)) * flat_k * (1.0 - rock) * mix(bars, 0.7, is_stream);
	col = mix(col, bank, bank_k);
	wa = mix(wa, ZA, bank_k);
	wb = mix(wb, vec4(0.0, 1.0, 0.0, 0.0), bank_k);
	float mud_k = (1.0 - smoothstep(0.3 + 0.8 * n_sh, 1.6 + 1.2 * n_sh, edge)) * (1.0 - rock * 0.6) * (1.0 - bank_k * 0.7);
	// Uferwiese satter/dunkler (Röhricht, Hochstauden)
	col = mix(col, col * vec3(0.8, 1.0, 0.75), (1.0 - smoothstep(3.0, 18.0, edge)) * (1.0 - bank_k) * (1.0 - rock));
	col = mix(col, mud, mud_k);
	// Böschung (steil am Wasser): Lehm statt Gras
	float bk = (1.0 - smoothstep(4.0, 12.0, edge)) * (1.0 - flat_k) * (1.0 - rock);
	col = mix(col, soil * 0.9, bk);
	const vec4 MA = vec4(0.0, 0.0, 0.0, 1.0);
	wa = mix(wa, MA, max(mud_k, bk));
	wb = mix(wb, ZA, max(mud_k, bk));
	// Flussbett unter Wasser: Schlick und Steine, tiefer dunkler
	float under = smoothstep(-0.05, 0.12, wdepth) * step(sr, 250.0);
	if (at_creek) {
		under = 1.0 - smoothstep(-0.5, 0.7, edge + n_sh * 0.5);
	}
	// M4.7: Bachbett nach Uferabstand statt nach Gittertiefe abgedunkelt (sonst Rauten im Wasser)
	float bed_d = mix(wdepth, clamp(-edge * 0.15, 0.0, 1.2), is_stream);
	vec3 bed = mix(vec3(0.09, 0.08, 0.06), vec3(0.04, 0.045, 0.035), smoothstep(0.3, 2.5, bed_d));
	bed *= 0.75 + 0.5 * smoothstep(0.3, 0.7, d2);
	col = mix(col, bed, under);
	wa = mix(wa, MA, under);
	wb = mix(wb, ZA, under);
	float water = under * smoothstep(0.2, 1.5, at_creek ? -edge * 0.6 : wdepth);
	// Grafik G10: feuchter, dunkler Saum an der Wasserlinie (unregelmäßig, 1–3 m breit, ins Flache hinein)
	float wet = sr < 254.0 ? (1.0 - smoothstep(0.4, 3.2, edge + n_sh * 1.4)) * (1.0 - rock * 0.5) : 0.0;
	col *= mix(vec3(1.0), vec3(0.56, 0.59, 0.55), wet * mix(1.0, 0.6, is_stream));

	// M3.13: Detail-Ebene aus echten Texturen (Maßstab A bis ~450 m, B bis ~1,4 km)
	vec2 dpx = dFdx(tloc);
	vec2 dpy = dFdy(tloc);
	vec3 dwx = dFdx(wp);
	vec3 dwy = dFdy(wp);
	float fa = 1.0 - smoothstep(120.0, 450.0, dist);
	float fb = 1.0 - smoothstep(350.0, 1400.0, dist);
	float rough_t = 0.95;
	vec3 nw = wn;
	if (tex_on > 0.5 && fb > 0.001) {
		vec4 acc = vec4(0.0);
		vec3 accn = vec3(0.0);
		vec3 accg = vec3(0.0);
		float ws[7] = float[7](wa.x, wa.y, wa.z, wa.w, wb.x, wb.y, wb.z);
		for (int L = 0; L < 7; L++) {
			if (L == 4 || ws[L] < 0.02) {
				continue;
			}
			gd_layer(L, ws[L], tloc, tile_o, dpx, dpy, n2, fa, acc, accn);
		}
		accg = vec3(accn.x, 0.0, accn.y);
		// Fels triplanar (Steilhänge), ein Maßstab je Projektion
		if (ws[4] >= 0.02) {
			float s = GD_SIZE[4];
			vec3 wl = vec3(tloc.x, th, tloc.y);
			vec3 wo = fract(vec3(tile_o.x, 0.0, tile_o.y) / s) * s;
			vec3 q = (wl + wo) / s;
			vec4 cx = textureGrad(ter_col, vec3(q.zy, 4.0), dwx.zy / s, dwy.zy / s);
			vec4 nx = textureGrad(ter_nrm, vec3(q.zy, 4.0), dwx.zy / s, dwy.zy / s);
			vec4 cy = textureGrad(ter_col, vec3(q.xz, 4.0), dwx.xz / s, dwy.xz / s);
			vec4 ny = textureGrad(ter_nrm, vec3(q.xz, 4.0), dwx.xz / s, dwy.xz / s);
			vec4 cz = textureGrad(ter_col, vec3(q.xy, 4.0), dwx.xy / s, dwy.xy / s);
			vec4 nzz = textureGrad(ter_nrm, vec3(q.xy, 4.0), dwx.xy / s, dwy.xy / s);
			vec3 rcol = cx.rgb * bw.x + cy.rgb * bw.y + cz.rgb * bw.z;
			vec4 rn = nx * bw.x + ny * bw.y + nzz * bw.z;
			vec2 tx = nx.xy * 2.0 - 1.0;
			vec2 ty = ny.xy * 2.0 - 1.0;
			vec2 tz = nzz.xy * 2.0 - 1.0;
			vec3 g = vec3(0.0, -tx.y, tx.x) * bw.x + vec3(ty.x, 0.0, -ty.y) * bw.y + vec3(tz.x, -tz.y, 0.0) * bw.z;
			float wh = ws[4] * pow(0.15 + rn.a, 3.0);
			acc += vec4(clamp(rcol / gd_mean(4), vec3(0.15), vec3(3.0)) * wh, wh);
			accn.z += rn.b * wh;
			accg += g * wh;
		}
		if (acc.w > 1e-4) {
			// G7: Makro-Variation – die Struktur ist fleckenweise (60–250 m) deutlicher oder ruhiger, die Wiese
			// etwas heller/dunkler; bricht die Wiederholung, die auch Hex-Tiling aus großer Höhe nicht ganz löst
			float mv = nz(tpos / 173.0 + 0.57) * 0.6 + nz(tpos / 61.0 + 0.23) * 0.4;
			col *= gd_ratio(acc.rgb / acc.w, fb * mix(1.0, 0.45 + 1.1 * mv, tex_macro));
			col *= mix(1.0, 0.9 + 0.2 * mv, tex_macro * wa.x);
			rough_t = mix(0.95, accn.z / acc.w, fb);
			// sanfte Bodenwellen (≈ 2–8 m) nur im Licht, damit auch die Schattierung nicht gleichförmig bleibt
			vec2 bn2 = textureGrad(detail_nrm, ROT_B * tpos / 43.0, ROT_B * tdx / 43.0, ROT_B * tdy / 43.0).rg * 2.0 - 1.0;
			vec2 bump = transpose(ROT_B) * vec2(bn2.x, -bn2.y) * 0.22 * (1.0 - smoothstep(80.0, 300.0, dist)) * (1.0 - rock);
			nw = gd_normal(wn, accg / acc.w + vec3(bump.x, 0.0, bump.y), fb * (1.0 - water));
		}
	}

	// Grafik „Normal Mapping“: Furchen und Saatreihen nah als Relief – gleiche Phase wie die dunklen Linien
	// oben (dort ist die Rinne). Blendet aus, bevor die Reihen feiner als das Pixelraster werden.
	float fur_k = relief * furrow * fields * (1.0 - smoothstep(35.0, 140.0, dist)) * (1.0 - smoothstep(0.35, 1.1, fw_row * 6.0))
		* (1.0 - water) * (1.0 - bare);
	if (fur_k > 0.001) {
		float ph = row * 6.0 + d1 * 4.0;
		// Höhe = −cos(ph − π/2) · amp; Steigung entlang der Reihen-Normalen sdir, Krumen stören die Kämme
		float slope_row = -cos(ph) * 0.42 * furrow_v * (0.6 + 0.8 * d2);
		nw = normalize(nw - vec3(sdir.x, 0.0, sdir.y) * slope_row * fur_k);
	}

	// Grafik „Roughness“: Acker und Gras rau; im nassen Uferschlamm stehen nah kleine Pfützen (glatt, eben).
	// Blenden mit der Entfernung aus (kein Glitzern).
	float puddle = 0.0;
	// Grafik „Clear Coat“: dünner Wasserfilm über dem rauen Grund (eigene Glanzlage in light())
	v_film = 0.0;
	if (relief > 0.5) {
		rough_t = max(rough_t, mix(rough_t, 0.88, (1.0 - rock) * (1.0 - bare)));
		float pk = max(mud_k, wet * 0.7) * flat_k * (1.0 - water) * (1.0 - under) * (1.0 - smoothstep(60.0, 220.0, dist));
		if (pk > 0.01) {
			float pn = nz(tpos / 23.0 + 0.41) * 0.7 + nz(tpos / 6.1 + 0.13) * 0.3;
			puddle = smoothstep(0.52, 0.6, pn) * smoothstep(0.0, 0.5, pk);
			col *= 1.0 - 0.35 * puddle;
			nw = normalize(mix(nw, vec3(0.0, 1.0, 0.0), puddle));
		}
		float film = max(max(puddle, wet * 0.8), mud_k * 0.5) * flat_k * (1.0 - water) * (1.0 - under)
				* (1.0 - smoothstep(60.0, 220.0, dist));
		if (film > 0.01) {
			v_film = film * mix(smoothstep(0.35, 0.65, nz(tpos / 2.3 + 0.71)), 1.0, puddle);
			// der Film folgt dem Gelände (Pfützen: eben), nicht den Körnern darunter
			v_flat = normalize((VIEW_MATRIX * vec4(mix(wn, vec3(0.0, 1.0, 0.0), puddle), 0.0)).xyz);
		}
	}

	col = mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, 0.88);
	ALBEDO = col * albedo_gain;
	ROUGHNESS = mix(rough_t, 0.35, max(water, max(mud_k * 0.7, wet * 0.8)));
	SPECULAR = mix(0.15, 0.5, max(water, max(mud_k * 0.5, wet * 0.6)));
	ROUGHNESS = mix(ROUGHNESS, 0.1, puddle);
	SPECULAR = mix(SPECULAR, 0.5, puddle);
	// G5: in der Ferne kein Glanz – unter flachem Blickwinkel spiegelte der raue Boden den hellen Himmel
	// (Fresnel im Umgebungslicht) und das ferne Land wurde zum weißlichen Streifen über dem Dunst
	SPECULAR *= 1.0 - smoothstep(1500.0, 6000.0, dist) * (1.0 - water);
	v_f0 = 0.16 * SPECULAR * SPECULAR;
	// Normal-Detail nah (Fels stärker), auf Wasser keines; M3.13: mit Texturen aus der Detail-Ebene
	NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	if (tex_on < 0.5 && close > 0.0) {
		NORMAL_MAP = tex_nr(detail_nrm, tpos / 3.1, tdx / 3.1, tdy / 3.1, kv).rgb;
	}
	NORMAL_MAP_DEPTH = close * mix(0.6, 1.6, max(rock, bare)) * (1.0 - water) * (1.0 - tex_on);
	if (tex_on > 0.5) {
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
	// Grafik-Schritt 2 (G5): Luftperspektive aus dem gemeinsamen Atmosphärenmodell
	FOG = atmo_fog_far((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
}

// G3/G6: eigenes Licht, damit Hügel- und Wolkenschatten nur das direkte Sonnenlicht dämpfen (das
// Himmelslicht dämpft der Horizont-AO). Lambert + GGX wie Godots Standard (Burley weicht bei rauem Boden
// um wenige Prozent ab). LIGHT_COLOR enthält Energie · π.
void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float vis = LIGHT_IS_DIRECTIONAL ? v_sun : 1.0;
	vec3 lc = LIGHT_COLOR * ATTENUATION * vis;
	DIFFUSE_LIGHT += lc * ndl / PI;
	vec3 hv = normalize(VIEW + LIGHT);
	float ndh = clamp(dot(NORMAL, hv), 0.0, 1.0);
	float ndv = clamp(dot(NORMAL, VIEW), 1e-3, 1.0);
	float ldh = clamp(dot(LIGHT, hv), 0.0, 1.0);
	float a = max(ROUGHNESS * ROUGHNESS, 0.002);
	float a2 = a * a;
	float dd = ndh * ndh * (a2 - 1.0) + 1.0;
	float d = a2 / (PI * dd * dd);
	float k = a * 0.5;
	float g = 0.25 / ((ndl * (1.0 - k) + k) * (ndv * (1.0 - k) + k));
	float f = v_f0 + (1.0 - v_f0) * pow(1.0 - ldh, 5.0);
	SPECULAR_LIGHT += lc * ndl * d * g * f;
	// Grafik „Clear Coat“: Wasserfilm (GGX, Alpha 0,08, F0 = 0,02, Sichtbarkeit nach Kelemen)
	if (v_film > 0.001) {
		float nh = clamp(dot(v_flat, hv), 0.0, 1.0);
		float df = nh * nh * (0.0064 - 1.0) + 1.0;
		float coat = 0.0064 / (PI * df * df) * 0.25 / max(ldh * ldh, 0.05) * (0.02 + 0.98 * pow(1.0 - ldh, 5.0));
		SPECULAR_LIGHT += lc * clamp(dot(v_flat, LIGHT), 0.0, 1.0) * coat * v_film;
	}
}
