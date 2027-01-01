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
	if (relief > 0.5) {
		float px = length(fwidth(mpos));
		float groove;
		float h = rl_tyre(length(mpos.xz), atan(mpos.z, mpos.x), mpos.y, radius, px, groove);
		alb *= 1.0 - 0.6 * groove;
		NORMAL = rl_bump(NORMAL, VERTEX, h);
	}
	ALBEDO = alb;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
}
