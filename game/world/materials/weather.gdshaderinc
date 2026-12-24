// Grafik G9: gemeinsame Bausteine der Verwitterungs-Shader (Flugzeug, Fahrzeuge, Gebäude).
// Alle Lagen im Modellraum (Meter), damit Spuren über Netzgrenzen hinweg zusammenpassen.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// Zeilen der Ruhelage Netz -> Modell (je Netz gesetzt)
instance uniform vec4 part_x = vec4(1.0, 0.0, 0.0, 0.0);
instance uniform vec4 part_y = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec4 part_z = vec4(0.0, 0.0, 1.0, 0.0);

varying vec3 mpos;
varying vec3 mnrm;

vec3 to_model(vec3 v) {
	vec4 h = vec4(v, 1.0);
	return vec3(dot(part_x, h), dot(part_y, h), dot(part_z, h));
}

vec3 dir_to_model(vec3 v) {
	return vec3(dot(part_x.xyz, v), dot(part_y.xyz, v), dot(part_z.xyz, v));
}

// Rauschen auf den Flächen: Seiten über (z,y)/(x,y), Ober-/Unterseite über (x,z)
vec4 surf_noise(vec3 p, vec3 n, float tile) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z + 1e-5;
	return texture(noise_tex, p.zy / tile) * w.x + texture(noise_tex, p.xz / tile + 0.37) * w.y
			+ texture(noise_tex, p.xy / tile + 0.71) * w.z;
}

// Normale aus Höhe h (Meter) über Bildschirm-Ableitungen (ohne Tangenten)
vec3 bump(vec3 n, vec3 pos, float h) {
	vec3 dx = dFdx(pos);
	vec3 dy = dFdy(pos);
	float hx = dFdx(h);
	float hy = dFdy(h);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	if (abs(det) < 1e-10) {
		return n;
	}
	return normalize(abs(det) * n - sign(det) * (hx * r1 + hy * r2));
}

float lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}
