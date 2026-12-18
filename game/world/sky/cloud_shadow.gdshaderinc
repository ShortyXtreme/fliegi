// Grafik-Schritt 2 (G6): Wolkenschatten aus derselben deterministischen Wetterkarte wie die Wolken
// (CloudWeatherMap: Partie-Seed + Weather.time) – für Gelände, Gras, Bäume und Platzflächen.
// Vorher world/sky/atmosphere.gdshaderinc einbinden (Sonnenrichtung atmo_sun, Bedeckung atmo_cam.w).
//
// Der Punkt wird entlang der Sonne auf die Wolkenschicht projiziert und dort dieselbe Dichte gerechnet wie
// im Himmels-Shader: Wetterkarte (regionale Bedeckung) × 2D-Wolkenschicht (Rauschen, zieht mit sky_cloud_ofs).
// Bei „Einfach“ deckt sich der Schatten so mit den sichtbaren Wolken; bei „Volumetrisch“ folgt er den
// Wolkenfeldern der Karte (die Einzelwolke formt dort das 3D-Rauschen des Plugins, das die CPU nicht kennt).
// Kosten: 4 Texturabfragen je Pixel.

global uniform vec2 sky_cloud_ofs;
global uniform sampler2D cloud_noise_tex : filter_linear_mipmap, repeat_enable;
global uniform sampler2D cloud_weather_tex : filter_linear, repeat_enable;
// x an (1) / aus (0), y Bedeckung der Schicht (Anteil, wie coverage im Himmel), z Schattenstärke, w Schichtmitte (m)
global uniform vec4 cloud_shadow;
// xy Versatz der Wetterkarte (m, CloudWeatherMap.drift), z Kartenbreite (m), w Einfluss der Karte auf die Bedeckung
global uniform vec4 cloud_map;

const float CLOUD_SCALE = 13000.0;

// regionale Wolkendichte 0..1 der Wetterkarte an der absoluten Lage p (x, z) – wie CloudWeatherMap.density_at
float cloud_map_density(vec2 p) {
	return texture(cloud_weather_tex, (p - cloud_map.xy) / cloud_map.z + 0.5).a;
}

// Bedeckung der 2D-Schicht an p: Grundbedeckung cov, verschoben durch die Wetterkarte
float cloud_cov_at(vec2 p, float cov) {
	return cov + (cloud_map_density(p) - 0.5) * cloud_map.w;
}

// Sichtbarkeit der Sonne (1 = frei) am Punkt pa (absolute Lage, y = Höhe über NN)
float cloud_sun_vis(vec3 pa) {
	if (cloud_shadow.x < 0.5) {
		return 1.0;
	}
	vec3 L = atmo_sun.xyz;
	float t = (cloud_shadow.w - pa.y) / max(L.y, 0.2);
	vec2 p = pa.xz + L.xz * t;
	vec2 q = (p - sky_cloud_ofs) / CLOUD_SCALE;
	// wie sky_body bei hf ≈ 0,4 (untere Hälfte der Schicht, dort ist die Wolke am breitesten)
	float n = texture(cloud_noise_tex, q).r * 0.62 + texture(cloud_noise_tex, q * 2.63 + vec2(0.31, 0.77) + 0.036).r * 0.26
		+ texture(cloud_noise_tex, q * 6.91 + vec2(0.53, 0.11) - 0.084).r * 0.12;
	float oc = atmo_cam.w;
	float th = 1.0 - mix(cloud_cov_at(p, cloud_shadow.y), 1.2, oc) + 0.0512 * (1.0 - oc * 0.8);
	float op = smoothstep(th - 0.03, th + 0.15, n);
	return 1.0 - cloud_shadow.z * op;
}

// Weltlage (Szene) → absolute Lage (Floating Origin): Kamera absolut + Abstand zur Kamera
vec3 cloud_abs_pos(vec3 world_pos, vec3 cam_world) {
	return atmo_cam.xyz + (world_pos - cam_world);
}
