// Grafik „Normal Mapping“ (docs/grafik_normal_mapping.md): prozedurale Höhen (Meter) für die Oberflächen-
// Normale. Die Normale entsteht mit bump() aus den Bildschirm-Ableitungen der Höhe – ohne Tangenten und UVs,
// also auch ohne Nähte. px = Meter je Pixel: jede Lage blendet aus, bevor sie feiner als das Pixelraster wird.
// relief = 0 (Einstellung „Oberflächen-Relief“ aus bzw. Texturqualität Niedrig): alles wie vorher.
uniform float relief = 0.0;
// Grafik „Ambient Occlusion“ (docs/grafik_ao.md): Material-AO aus Fugen, Rillen, Mulden (0 = aus). Sie geht
// in AO – Godot kombiniert sie mit der Bildschirm-AO per min(), also keine doppelte Abdunklung.
uniform float cavity = 0.0;

// 1 = Struktur der Breite w (m) auflösbar, 0 = ausgeblendet (gegen Flimmern/Moiré)
float rl_fade(float w, float px) {
	return 1.0 - smoothstep(0.35 * w, 1.1 * w, px);
}

// Abstand (m) zur nächsten Linie eines Rasters
float rl_grid(float c, float spacing) {
	return (0.5 - abs(fract(c / spacing) - 0.5)) * spacing;
}

// runder Wulst/Kopf: 1 in der Mitte, 0 ab Halbmesser r
float rl_bead(float d, float r) {
	float a = clamp(d / r, 0.0, 1.0);
	return sqrt(1.0 - a * a);
}

// Reifen in Netzkoordinaten (Achse = axial): Höhe (m) der Lauffläche (Pfeilstollen) und Flankenrippen.
// rad = Abstand von der Achse, ang = Winkel (rad), R = Reifenradius. groove = 1 in der Profilrille.
float rl_tyre(float rad, float ang, float axial, float R, float px, out float groove) {
	float pitch = 6.2831853 * R / 26.0;
	float u = ang / 6.2831853 * 26.0 * pitch + abs(axial) * 0.9;
	float d = rl_grid(u, pitch);
	float tread = smoothstep(R - 0.05, R - 0.015, rad);
	float k = rl_fade(0.035, px);
	groove = (1.0 - smoothstep(0.012, 0.022, d)) * tread * k;
	// Längsrille in der Mitte
	groove = max(groove, (1.0 - smoothstep(0.006, 0.014, abs(axial))) * tread * k);
	float ribs = rl_bead(abs(rad - R * 0.84), 0.014) * 0.006 + rl_bead(abs(rad - R * 0.66), 0.01) * 0.005;
	return -0.012 * groove + ribs * k;
}

// Normale aus Höhe h (Meter) über Bildschirm-Ableitungen (wie bump() in weather.gdshaderinc)
vec3 rl_bump(vec3 n, vec3 pos, float h) {
	vec3 dx = dFdx(pos);
	vec3 dy = dFdy(pos);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	if (abs(det) < 1e-10) {
		return n;
	}
	return normalize(abs(det) * n - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2));
}

// Grafik „Roughness“ (docs/grafik_roughness.md): gegen Glitzern (Specular-Aliasing). Ändert sich die
// Normale innerhalb eines Bildpunkts (Krümmung, Nieten, Fugen, Beulen), wird die Rauheit angehoben
// (geometrische Rauheit nach Kaplanyan/Tokuyoshi, Godot: alpha = rough²). px = Meter je Pixel: in der
// Ferne bekommt auch Glattes eine Mindestrauheit, weil die Kleinteile darin nicht mehr auflösbar sind.
float rl_spec_aa(float rough, vec3 n, float px) {
	vec3 dx = dFdx(n);
	vec3 dy = dFdy(n);
	float var = min(0.5 * (dot(dx, dx) + dot(dy, dy)), 0.18);
	float r = max(rough, 0.32 * smoothstep(0.008, 0.08, px));
	return clamp(sqrt(sqrt(r * r * r * r + var)), 0.0, 1.0);
}

// Grafik „Clear Coat“ (docs/grafik_clearcoat.md): Godots Klarlack liegt auf der Netz-Normale (ohne Relief)
// und hat ein enges Glanzlicht. Gegen Flimmern blendet er auf stark gekrümmten Bildpunkten und in der Ferne aus.
// geo_n = NORMAL vor dem Relief, px = Meter je Pixel.
float rl_coat(float coat, vec3 geo_n, float px) {
	vec3 dx = dFdx(geo_n);
	vec3 dy = dFdy(geo_n);
	float curve = sqrt(dot(dx, dx) + dot(dy, dy));
	return clamp(coat * (1.0 - smoothstep(0.12, 0.45, curve)) * (1.0 - smoothstep(0.012, 0.06, px)), 0.0, 1.0);
}

float rl_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
