// Grafik-Schritt 2 (G5): Atmosphäre und Luftperspektive – EIN Modell für Gelände, Außenring, Wasser,
// Vegetation, Platzflächen und den Himmel (Horizont, Wolken in der Ferne). Werte setzt world/sky/atmosphere.gd
// je Bild als globale Uniforms (project.godot [shader_globals]).
//
// Einfachstreuung in einer exponentiell geschichteten Luft (analytisch integriert, keine Schritte):
//  - Rayleigh (Luft): β je Farbkanal (blau ≈ 6 × rot), Skalenhöhe 8 km → bläuliche Ferne, die
//    Entfernungen lesbar macht (Hügelketten hintereinander werden heller und blauer).
//  - Mie (Dunst): grau, zwei Schichten – breiter Dunst (Skalenhöhe ≈ 1,4 km) und Talnebel (≈ 0,3 km):
//    über 1.500 m klare Luft, in Tälern dichter. Vorwärtsstreuung zur Sonne (Henyey-Greenstein) →
//    Sonnenhof im Dunst, Gegenlicht heller, mit der Sonne im Rücken klarer.
// Ergebnis für Godots FOG-Ausgang: rgb = Einstreu-Farbe, a = 1 − Transmission (grün). Godot mischt
// final = farbe·(1 − a) + rgb·a; die Kanal-Unterschiede stecken in rgb (Einstreuung je Kanal).
// Materialien ohne dieses Include (StandardMaterial3D: Flugzeuge, Hallen, Fahrzeuge) bekommen Godots
// Tiefennebel mit Dichte/Farbe aus demselben Modell (Atmosphere.apply_environment_fog).

// xyz Kamera (absolute Lage, y = Höhe über NN), w = Bedeckung 0..1
global uniform vec4 atmo_cam;
// xyz Richtung zur Sonne (Welt, normiert), w = Henyey-Greenstein g
global uniform vec4 atmo_sun;
// x Dunst β (1/m auf 0 m NN), y Dunst-Skalenhöhe (m), z Talnebel β, w Talnebel-Skalenhöhe
global uniform vec4 atmo_mie;
// rgb Rayleigh β (1/m auf 0 m NN), w Skalenhöhe (m)
global uniform vec4 atmo_ray;
// rgb Sonnenlicht für die Streuung (linear, mit Energie), w Anteil Sonne in der Rayleigh-Streuung
global uniform vec4 atmo_sun_col;
// rgb Himmelslicht (isotrop) für die Streuung, w Anteil Sonne in der Mie-Streuung
global uniform vec4 atmo_amb_col;

// ∫ exp(−(h + s·dy)/H) ds über s = 0..D (Strecke D, Höhenänderung dy) – numerisch stabil
// (Endhöhe auf ≥ −200 m begrenzt: Blicke unter den Horizont enden vorher am Boden, exp() bleibt endlich)
float atmo_column(float h, float dy, float D, float H) {
	dy = max(dy, -200.0 - h);
	float a = exp(-h / H);
	float k = dy / H;
	if (abs(k) < 0.002) {
		return D * exp(-(h + 0.5 * dy) / H);
	}
	return D * (a - exp(-(h + dy) / H)) / k;
}

// Einstreuung I (fertig gewichtet) und Transmission T je Kanal entlang des Welt-Vektors r ab der Kamera.
vec3 atmo_scatter(vec3 r, out vec3 T) {
	float D = length(r);
	float h = atmo_cam.y;
	float tm = atmo_mie.x * atmo_column(h, r.y, D, atmo_mie.y) + atmo_mie.z * atmo_column(h, r.y, D, atmo_mie.w);
	vec3 tr = atmo_ray.rgb * atmo_column(h, r.y, D, atmo_ray.w);
	vec3 tau = tr + vec3(tm);
	T = exp(-tau);
	float mu = dot(r / max(D, 1e-3), atmo_sun.xyz);
	float g = atmo_sun.w;
	float pm = (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * mu, 1e-4), 1.5);
	float pr = 0.75 * (1.0 + mu * mu);
	vec3 lm = atmo_sun_col.rgb * (pm * atmo_amb_col.w) + atmo_amb_col.rgb;
	vec3 lr = atmo_sun_col.rgb * (pr * atmo_sun_col.w) + atmo_amb_col.rgb;
	vec3 linf = (tr * lr + tm * lm) / max(tau, vec3(1e-7));
	return linf * (vec3(1.0) - T);
}

// Für Godots FOG-Ausgang: r = Welt-Vektor Kamera → Punkt, z. B. (INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz
vec4 atmo_fog(vec3 r) {
	vec3 T;
	vec3 I = atmo_scatter(r, T);
	float a = clamp(1.0 - T.g, 0.0, 1.0);
	return vec4(I / max(a, 1e-4), a);
}

// Grafik-Reste (Kartenrand/Horizont): Fernes Land geht in genau die Farbe über, die der Himmel in dieselbe
// Richtung zeigt – bevor die Sichtweite der Kamera (60 km) den Außenring abschneidet (vorher: gezackte,
// helle Kante vor einem dunkleren Band). Gleiche Rechnung wie sky_hdri.gdshader ohne Wolken.
// rgb Farbe des Himmels am Horizont (linear, ohne Dunst), w Beginn der Überblendung (m)
global uniform vec4 atmo_horizon;
// rgb mittlere Geländefarbe unter dem Horizont, w mittlere Geländehöhe (m)
global uniform vec4 atmo_ground;

vec3 atmo_sky_low(vec3 d) {
	float cs = max(dot(d, atmo_sun.xyz), 0.0);
	float clear = 1.0 - atmo_cam.w;
	vec3 skyc = atmo_horizon.rgb + atmo_sun_col.rgb * (pow(cs, 10.0) * 0.18 + pow(cs, 120.0) * 0.45)
		* mix(0.35, 1.0, clear);
	vec3 Ta;
	vec3 Ia = atmo_scatter(normalize(vec3(d.x, max(d.y, 0.0), d.z)) * 200000.0, Ta);
	vec3 Tg;
	float tg = min((atmo_cam.y - atmo_ground.w) / max(-d.y, 1e-4), 400000.0);
	vec3 Ig = atmo_scatter(d * max(tg, 1.0), Tg);
	return mix(skyc * Ta + Ia, atmo_ground.rgb * Tg + Ig, smoothstep(0.0, -0.012, d.y));
}

// Wie atmo_fog, dazu der weiche Übergang in den Horizont (Gelände, Außenring, Wasser).
vec4 atmo_fog_far(vec3 r) {
	vec4 f = atmo_fog(r);
	float D = length(r);
	float w = smoothstep(atmo_horizon.w, 57000.0, D);
	if (w <= 0.0) {
		return f;
	}
	float a = 1.0 - (1.0 - f.a) * (1.0 - w);
	return vec4((f.rgb * f.a * (1.0 - w) + atmo_sky_low(r / D) * w) / max(a, 1e-4), a);
}
