// Schadensmodell P5 (docs/recherche_schadensmodell.md §4.7.1, Variante C): Flugzeughaut mit
// Lochliste im Objektraum. Ersetzt das StandardMaterial3D (Albedo/Normal/ORM aus dem Bake) nur
// an getroffenen Bauteilen (HoleSkin legt die Materialkopie beim ersten Loch an).
// Löcher: Abstand der Modellraum-Position zu bis zu MAX Lochmittelpunkten; große Löcher werden
// ausgestanzt (discard, man sieht durch Ein- und Austritt), kleine (< 7,5 mm) nur als dunkler Punkt.
// Ränder: Blankmetall (abgeplatzter Lack), Ruß bei Brand-/Sprenggeschossen, Zacken bzw.
// Blütenblätter je Seed, Stoff reißt in Flugrichtung (Modell-z). Innenseite Zinkchromat.
// Ab lod_distance (Kamera) entfällt die Schleife: nur die Grundhaut (Löcher sind dort < 1 Pixel).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#define MAX_HOLES 24

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec4 interior_color : source_color = vec4(0.36, 0.40, 0.22, 1.0);
uniform int hole_count = 0;
// xyz = Mittelpunkt (Modellraum), w = Radius (m)
uniform vec4 holes[MAX_HOLES];
// x = Art (0 Eintritt Metall, 1 Austritt Metall, 2 Stoff, 3 Spreng), y = Seed 0..1, z = Ruß 0..1
uniform vec4 hole_info[MAX_HOLES];
uniform float lod_distance = 400.0;
uniform float discard_min_radius = 0.0075;

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

// Zacken am Rand: Winkelrauschen über die Richtung vom Lochmittelpunkt (kein Tangentenraum nötig).
float jag(vec3 dn, float seed, float k) {
	float a = sin(dot(dn, vec3(11.3, 7.7, 5.1)) * k + seed * 6.2831);
	float b = sin(dot(dn, vec3(-3.1, 9.7, 13.3)) * k * 1.7 + seed * 19.1);
	return a * 0.65 + b * 0.35;
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float ao = orm.r;
	float rough = orm.g;
	float metal = orm.b;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	float bare = 0.0;
	float soot = 0.0;
	float dark = 0.0;
	if (hole_count > 0 && -VERTEX.z < lod_distance) {
		for (int i = 0; i < MAX_HOLES; i++) {
			if (i >= hole_count) {
				break;
			}
			vec4 h = holes[i];
			vec4 inf = hole_info[i];
			vec3 d = obj_pos - h.xyz;
			bool fabric = inf.x > 1.5 && inf.x < 2.5;
			if (fabric) {
				d.z *= 0.5;   // Riss in Flugrichtung länger
			}
			float l = length(d);
			float r = h.w;
			if (l > r * 3.5 + 0.02) {
				continue;
			}
			vec3 dn = d / max(l, 1e-5);
			float amp = inf.x > 2.5 ? 0.38 : (inf.x > 0.5 ? 0.28 : 0.16);
			float k = inf.x > 2.5 ? 7.0 : 4.0;
			float re = max(r, 0.006) * (1.0 + amp * jag(dn, inf.y, k));
			if (l < re) {
				if (r >= discard_min_radius) {
					discard;
				}
				dark = 1.0;
			}
			float t = (l - re) / max(r, 0.004);
			if (fabric) {
				dark = max(dark, 1.0 - smoothstep(0.0, 0.35, t));
			} else {
				// Lack platzt um das Loch ab (≈ 1–2 Radien): auch kleine Löcher bleiben lesbar
				float ring = inf.x > 0.5 && inf.x < 1.5 ? 0.8 : 1.4;
				bare = max(bare, 1.0 - smoothstep(0.0, ring, t));
			}
			soot = max(soot, inf.z * (1.0 - smoothstep(0.2, inf.x > 2.5 ? 2.8 : 1.8, t)));
		}
	}
	alb = mix(alb, vec3(0.70, 0.71, 0.72), bare);
	metal = mix(metal, 1.0, bare);
	rough = mix(rough, 0.3, bare);
	alb *= 1.0 - 0.85 * soot;
	rough = mix(rough, 1.0, soot);
	alb = mix(alb, vec3(0.025), dark);
	if (!FRONT_FACING) {
		// Innenseite der Haut (durch ein Loch gesehen): Zinkchromat, im Schatten
		alb = interior_color.rgb * 0.45;
		metal = 0.0;
		rough = 0.8;
		ao = 0.4;
	}
	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = rough;
	AO = ao;
}
