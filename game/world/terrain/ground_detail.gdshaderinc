// M3.13: Detail-Ebene aus echten Boden-Texturen (Poly Haven, CC0) – gemeinsam für terrain.gdshader
// und ground_decal.gdshader. Texture2DArray mit 7 Ebenen (GroundTextures.L_*):
//   ter_col RGB Farbe (sRGB, AO eingerechnet), ter_nrm RG Normale (OpenGL, Y nach oben), B Rauheit, A Höhe.
// Die Textur wirkt als Verhältnis Textur / Mittelfarbe (ter_mean) auf die Großfarbe – der
// Flickenteppich und die Palette bleiben, aus der Nähe kommt die echte Struktur dazu.
// Gegen Kachelwiederholung: zwei Maßstäbe (A klein, B 3,3× größer und anders gedreht), je Ebene
// eigener Drehwinkel, Mischung nach Makro-Rauschen; Ebenen-Übergänge nach Höhe geschärft.
// Lage p in Metern (klein, lokal zur Kachel) + Versatz o (groß, nur als fract genutzt) – so bleibt
// die Genauigkeit auch 20 km vom Kartenmittelpunkt erhalten. Ableitungen außerhalb der Zweige (textureGrad).
uniform sampler2DArray ter_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ter_nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 ter_mean[7];
uniform float tex_on = 0.0;
// Stufe Hoch: 2K-Farben der Nah-Ebenen (Index GD_HI, -1 = nur 1K)
uniform sampler2DArray ter_col_hi : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_hi = 0.0;
// Stärke der Struktur und Anteil ihrer Eigenfarbe (0 = nur Helligkeit)
uniform float tex_strength = 1.0;
uniform float tex_chroma = 0.65;
uniform float tex_normal = 1.0;
// Grafik-Schritt 2 (G7): Hex-Tiling gegen das Kachelmuster (Mikkelsen 2022, „Practical Real-Time Hex-Tiling“):
// drei Abfragen je Maßstab, jede Hex-Zelle mit eigener Drehung und eigenem Versatz, Übergänge nach Gewicht
// und Texturhöhe. 0 = aus (zwei Maßstäbe wie M3.13), 1 = B mit 3, A mit 2 Abfragen (Mittel), 2 = beide mit 3 (Hoch).
uniform float tex_hex = 0.0;
// G7: Makro-Variation der Strukturstärke (Flecken 60–250 m: mal deutlich, mal ruhig) gegen gleichförmige Wiesen
uniform float tex_macro = 0.0;

// Kachelgröße je Ebene (m): Wiese, Waldboden, Laub, Schlamm, Fels, Sand, Erde
const float GD_SIZE[7] = float[7](4.0, 3.0, 2.5, 3.0, 6.0, 3.5, 3.0);
const float GD_B = 3.3;
const int GD_HI[7] = int[7](0, 1, 2, 3, -1, -1, 4);
const mat2 GD_ROT = mat2(vec2(0.276, -0.961), vec2(0.961, 0.276));   // -74°

mat2 gd_rot(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

// Normale (0..1, OpenGL) -> Neigung in Lage-Koordinaten (x, z) bei Drehung R (uv = R·p/s)
vec2 gd_slope(vec4 n, mat2 R) {
	vec2 t = n.xy * 2.0 - 1.0;
	// u wächst mit +x der Bildzeilen, v nach unten; Grün zeigt nach oben (= -v)
	return transpose(R) * vec2(t.x, -t.y);
}

vec4 gd_col(int L, vec2 uv, vec2 gx, vec2 gy) {
	int hi = GD_HI[L];
	if (tex_hi > 0.5 && hi >= 0) {
		return textureGrad(ter_col_hi, vec3(uv, float(hi)), gx, gy);
	}
	return textureGrad(ter_col, vec3(uv, float(L)), gx, gy);
}

// Mittelfarbe der Ebene aus der kleinsten Mip-Stufe derselben Textur – im selben Farbraum wie die
// Abtastung (unabhängig davon, ob der Renderer sRGB dekodiert; ter_mean nur noch als Rückfall/Diagnose)
vec3 gd_mean(int L) {
	return max(textureLod(ter_col, vec3(0.5, 0.5, float(L)), 12.0).rgb, vec3(0.004));
}

// G7: Hex-Zellen-Gitter. st in Zellen (Weltlage / Zellgröße); Gewichte w und ganzzahlige Ecken v1..v3.
void gd_hex_grid(vec2 st, out vec3 w, out vec2 v1, out vec2 v2, out vec2 v3) {
	st *= 3.4641016;   // 2 · √3
	vec2 sk = vec2(st.x, -0.57735027 * st.x + 1.15470054 * st.y);
	vec2 base = floor(sk);
	vec3 t = vec3(sk - base, 0.0);
	t.z = 1.0 - t.x - t.y;
	float sg = step(0.0, -t.z);
	float s2 = 2.0 * sg - 1.0;
	w = vec3(-t.z * s2, sg - t.y * s2, sg - t.x * s2);
	v1 = base + vec2(sg, sg);
	v2 = base + vec2(sg, 1.0 - sg);
	v3 = base + vec2(1.0 - sg, sg);
}

// ohne sin (Hoskins „hash without sine“): bei Zellnummern im Zehntausender-Bereich (20 km vom Kartenmittel)
// wurde der sin-Hash auf manchen GPUs grob und Nachbarzellen bekamen ähnliche Versätze (Wiederholung)
vec2 gd_hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// G7: eine Ebene, ein Maßstab, hex-gekachelt. taps = 3 (voll) oder 2 (sparsam: die Ecke mit dem kleinsten
// Gewicht entfällt; ihr Gewicht wird auch von den anderen abgezogen, damit der Übergang stetig bleibt). p/o = Lage in der Kachel / Kachel-Ursprung (m), R = Grunddrehung,
// sc = Texturgröße (m), hz = Hex-Zellgröße (m), gx/gy = Ableitungen der Grund-UV. Jede Zelle dreht die Textur
// um ihre eigene Ecke (in Kachel-Koordinaten gerechnet → nahtlos über Gelände-Kacheln). Liefert Farbe,
// Normal-Textur (gemischt) und Neigung.
void gd_hex_sample(int L, vec2 p, vec2 o, mat2 R, float sc, float hz, vec2 gx, vec2 gy,
		int taps, out vec4 col, out vec4 nrm, out vec2 sl) {
	vec3 w;
	vec2 v[3];
	gd_hex_grid((p + o) / hz, w, v[0], v[1], v[2]);
	vec2 uv0 = R * p / sc + fract(R * o / sc);
	vec2 fo = fract(R * o / sc);
	vec4 cs[3];
	vec4 ns[3];
	vec2 ss[3];
	vec3 wh;
	int drop = -1;
	if (taps < 3) {
		drop = w.x <= w.y ? (w.x <= w.z ? 0 : 2) : (w.y <= w.z ? 1 : 2);
		// + 0,01: im Dreiecksmittelpunkt (alle drei gleich) darf die Summe nicht 0 werden (schwarze Punkte)
		w = max(w - vec3(w[drop]), vec3(0.0)) + 0.01;
		w[drop] = 0.0;
		w /= w.x + w.y + w.z;
	}
	for (int i = 0; i < 3; i++) {
		if (i == drop) {
			cs[i] = vec4(0.0);
			ns[i] = vec4(0.0);
			ss[i] = vec2(0.0);
			wh[i] = 0.0;
			continue;
		}
		vec2 h = gd_hash2(v[i] + float(L) * 17.0);
		mat2 Q = gd_rot(h.x * 6.2831853);
		// Zellecke in Weltlage (Umkehrung des schiefen Gitters), dann in die UV der Kachel
		vec2 stv = vec2(v[i].x, (v[i].y + 0.57735027 * v[i].x) / 1.15470054) / 3.4641016;
		vec2 cv = R * (stv * hz - o) / sc + fo;
		vec2 uv = Q * (uv0 - cv) + h * 7.3;
		cs[i] = gd_col(L, uv, Q * gx, Q * gy);
		ns[i] = textureGrad(ter_nrm, vec3(uv, float(L)), Q * gx, Q * gy);
		ss[i] = gd_slope(ns[i], Q * R);
		wh[i] = w[i] * (0.3 + ns[i].a);   // Höhe schärft den Übergang (Steine/Büschel setzen sich durch)
	}
	wh = pow(wh, vec3(5.0));
	wh /= max(wh.x + wh.y + wh.z, 1e-9);
	col = cs[0] * wh.x + cs[1] * wh.y + cs[2] * wh.z;
	nrm = ns[0] * wh.x + ns[1] * wh.y + ns[2] * wh.z;
	sl = ss[0] * wh.x + ss[1] * wh.y + ss[2] * wh.z;
}

// Eine Ebene planar von oben. w = Gewicht, macro = Rauschen 0..1, fa = Anteil Maßstab A (Nähe).
// acc += (Verhältnis·w', w'), accn += (Neigung x/z·w', Rauheit·w')
void gd_layer(int L, float w, vec2 p, vec2 o, vec2 dpx, vec2 dpy, float macro, float fa,
		inout vec4 acc, inout vec3 accn) {
	float s = GD_SIZE[L];
	mat2 RA = gd_rot(float(L) * 0.9 + 0.3);
	mat2 RB = GD_ROT * RA;
	float sb = s * GD_B;
	vec3 cb = vec3(RB * p / sb + fract(RB * o / sb), float(L));
	vec4 colv;
	vec4 nb;
	vec2 sl;
	if (tex_hex > 0.5) {
		gd_hex_sample(L, p, o, RB, sb, sb * 1.6, RB * dpx / sb, RB * dpy / sb, 3, colv, nb, sl);
	} else {
		colv = gd_col(L, cb.xy, RB * dpx / sb, RB * dpy / sb);
		nb = textureGrad(ter_nrm, cb, RB * dpx / sb, RB * dpy / sb);
		sl = gd_slope(nb, RB);
	}
	vec4 nn = nb;
	float ka = fa * (1.0 - clamp(0.2 + 0.5 * macro, 0.0, 1.0));
	if (ka > 0.002) {
		vec3 ca = vec3(RA * p / s + fract(RA * o / s), float(L));
		vec4 cola;
		vec4 na;
		vec2 sla;
		// Grafik „Rauschen“: auch der nahe Maßstab A nie mehr als starre Kachel – Mittel 2, Hoch 3 Abfragen
		if (tex_hex > 0.5) {
			gd_hex_sample(L, p, o, RA, s, s * 1.6, RA * dpx / s, RA * dpy / s, tex_hex > 1.5 ? 3 : 2, cola, na, sla);
		} else {
			cola = gd_col(L, ca.xy, RA * dpx / s, RA * dpy / s);
			na = textureGrad(ter_nrm, ca, RA * dpx / s, RA * dpy / s);
			sla = gd_slope(na, RA);
		}
		colv = mix(colv, cola, ka);
		sl = mix(sl, sla, ka);
		nn = mix(nn, na, ka);
	}
	float wh = w * pow(0.15 + nn.a, 3.0);
	vec3 ratio = clamp(colv.rgb / gd_mean(L), vec3(0.15), vec3(3.0));
	acc += vec4(ratio * wh, wh);
	accn += vec3(sl * wh, nn.b * wh);
}

// Ergebnis: Verhältnis gedämpft (Eigenfarbe nach tex_chroma, Stärke k)
vec3 gd_ratio(vec3 r, float k) {
	float l = dot(r, vec3(0.2126, 0.7152, 0.0722));
	return mix(vec3(1.0), mix(vec3(l), r, tex_chroma), k * tex_strength);
}

// Welt-Normale aus Neigung g (Welt, xyz) um die Flächen-Normale N (UDN-Mischung)
vec3 gd_normal(vec3 N, vec3 g, float k) {
	g *= k * tex_normal;
	return normalize(N + g - N * dot(g, N));
}
