// Schadensmodell P5 (§4.7.2): Bespannungsfetzen am Lochrand. Ein schmales Rechteck (UV.x = 0 an
// der Wurzel), das im Fahrtwind flattert: Auslenkung entlang der Normalen wächst zur Spitze.
shader_type spatial;
render_mode cull_disabled;

uniform vec4 fabric_color : source_color = vec4(0.42, 0.44, 0.33, 1.0);
uniform float seed = 0.0;
uniform float speed = 1.0;

void vertex() {
	float t = UV.x;
	float w = sin(TIME * (22.0 + seed * 9.0) * speed + t * 5.0 + seed * 6.28);
	VERTEX.y += w * 0.35 * t * t * (0.6 + 0.4 * speed);
	VERTEX.x += sin(TIME * 13.0 + seed * 3.0) * 0.08 * t;
}

void fragment() {
	ALBEDO = fabric_color.rgb * (FRONT_FACING ? 1.0 : 0.6);
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
}
