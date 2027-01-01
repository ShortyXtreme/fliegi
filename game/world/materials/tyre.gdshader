// Grafik „Normal Mapping“: Gummireifen mit Profil für die im Code gebauten Räder (Schlepper). Netz:
// CylinderMesh (Achse = y), radius = Reifenhalbmesser.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
#include "res://world/materials/relief.gdshaderinc"

uniform vec4 color : source_color = vec4(0.06, 0.06, 0.06, 1.0);
uniform float radius = 0.5;

// bewusst ohne weather.gdshaderinc: dessen Instanz-Parameter belegen unter OpenGL den knappen Instanzpuffer
varying vec3 mpos;

void vertex() {
	mpos = VERTEX;
}

void fragment() {
	vec3 alb = color.rgb;
	float rough = 0.88;
	float crev = 0.0;
	if (relief > 0.5) {
		float px = length(fwidth(mpos));
		float groove;
		float h = rl_tyre(length(mpos.xz), atan(mpos.z, mpos.x), mpos.y, radius, px, groove);
		alb *= 1.0 - 0.6 * groove * (1.0 - 0.4 * cavity);   // mit Material-AO etwas weniger schwarz
		crev = 0.6 * groove;
		NORMAL = rl_bump(NORMAL, VERTEX, h);
		// Lauffläche blank gefahren, Rillen mit Staub stumpf
		float crown = smoothstep(radius - 0.05, radius - 0.015, length(mpos.xz));
		rough = rl_spec_aa(mix(0.9, mix(0.72, 0.98, groove), crown), NORMAL, px);
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	AO = 1.0 - crev * cavity;
	AO_LIGHT_AFFECT = crev * 0.5 * cavity;
}
