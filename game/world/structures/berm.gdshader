shader_type spatial;
// M4.1 (Feedback M4.0 H1): Erdwall (Splitterschutzwall, Flak-Stellung). Grasnarbe oben und an
// flachen Hängen, Erde/Schlamm an steilen Flanken und unten am Fuß. Struktur aus dem Gelände-Array
// (ground_detail.gdshaderinc, wie Boden und Platzflächen) – dreiseitig projiziert, damit die Flanken
// nicht verzerren. Grundfarbe aus der Vertexfarbe (R/G/B), ohne Textur (Stufe Niedrig) nur sie.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://world/sky/atmosphere.gdshaderinc"
#include "res://world/sky/cloud_shadow.gdshaderinc"

#include "res://world/terrain/ground_detail.gdshaderinc"

uniform vec3 grass_col : source_color = vec3(0.47, 0.53, 0.27);
uniform vec3 earth_col : source_color = vec3(0.50, 0.41, 0.30);

varying vec3 rel;
varying vec3 wn;
varying float hy;

void vertex() {
	rel = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - NODE_POSITION_WORLD;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	hy = VERTEX.y;
}

void fragment() {
	vec3 n = normalize(wn);
	// Gras auf der Krone und flachen Hängen, Erde an steilen Flanken; am Fuß zertretene Erde
	// Grasnarbe auf Krone und Flanken (Sodenwall), Erde an Stirnseiten, am Fuß und fleckig an den Flanken
	float grass = smoothstep(0.2, 0.5, n.y) * smoothstep(0.0, 0.45, hy);
	grass = clamp(grass * (0.75 + 0.5 * COLOR.b) + COLOR.g * 0.3 - COLOR.r * 0.6, 0.0, 1.0);
	vec3 c = mix(earth_col, grass_col, grass) * (0.94 + 0.12 * COLOR.b);
	float r = 0.95;
	float dist = length(VERTEX);
	float fb = 1.0 - smoothstep(350.0, 1400.0, dist);
	if (tex_on > 0.5 && fb > 0.001) {
		float fa = 1.0 - smoothstep(120.0, 450.0, dist);
		vec3 bw = pow(abs(n), vec3(4.0));
		bw /= bw.x + bw.y + bw.z;
		vec4 ag = vec4(0.0);
		vec3 ng = vec3(0.0);
		vec4 ae = vec4(0.0);
		vec3 ne = vec3(0.0);
		vec2 pxz = rel.xz;
		vec2 pzy = rel.zy;
		vec2 pxy = rel.xy;
		gd_layer(0, bw.y, pxz, vec2(0.0), dFdx(pxz), dFdy(pxz), 0.5, fa, ag, ng);
		gd_layer(0, bw.x, pzy, vec2(0.0), dFdx(pzy), dFdy(pzy), 0.5, fa, ag, ng);
		gd_layer(0, bw.z, pxy, vec2(0.0), dFdx(pxy), dFdy(pxy), 0.5, fa, ag, ng);
		gd_layer(6, bw.y, pxz, vec2(0.0), dFdx(pxz), dFdy(pxz), 0.5, fa, ae, ne);
		gd_layer(6, bw.x, pzy, vec2(0.0), dFdx(pzy), dFdy(pzy), 0.5, fa, ae, ne);
		gd_layer(6, bw.z, pxy, vec2(0.0), dFdx(pxy), dFdy(pxy), 0.5, fa, ae, ne);
		vec3 rg = ag.rgb / max(ag.w, 1e-4);
		vec3 re = ae.rgb / max(ae.w, 1e-4);
		c *= gd_ratio(mix(re, rg, grass), fb);
		r = mix(r, mix(ne.z / max(ae.w, 1e-4), ng.z / max(ag.w, 1e-4), grass), fb);
	}
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.2;
	// G6: Wolkenschatten (ohne eigenes light(): Albedo ≈ Anteil Himmelslicht + Sonne · Sichtbarkeit)
	{
		vec3 cwp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		ALBEDO *= 0.32 + 0.68 * cloud_sun_vis(cloud_abs_pos(cwp, CAMERA_POSITION_WORLD));
	}
	// Grafik-Schritt 2 (G5): Luftperspektive aus dem gemeinsamen Atmosphärenmodell
	FOG = atmo_fog((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
}
