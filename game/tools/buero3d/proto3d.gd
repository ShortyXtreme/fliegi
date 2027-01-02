extends RefCounted
## Prototyp „Büro 3D“ (Phase 1, nur für Probebilder – docs/buero_3d_konzept.md): 3D-Bausteine für die Arbeitstische.
## Papierflächen mit eigenem Shader (Faser, Wölbung zum Falz, Kante), Aktenmappe mit Registerlaschen, Karteikasten mit
## Leitkarten und Signalreitern, Reißbrett mit Pauspapier, Miniaturen aus TableMeshes. Bewusst ohne class_name
## (Werkzeug, nicht im Export). Alle Maße in Metern, Ursprung = Tischplatte (y = 0).

const PAPER_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform bool use_tex = true;
uniform vec4 base : source_color = vec4(0.93, 0.90, 0.82, 1.0);
uniform float grain = 0.05;
uniform float fibre = 0.04;
uniform float curl = 0.0;          // Anheben am Falz (m)
uniform float curl_w = 0.18;       // Breite der Wölbung (Anteil)
uniform float curl_side = 0.0;     // 0 = Falz links (u = 0), 1 = Falz rechts
uniform float size_x = 0.3;
uniform float alpha = 1.0;
uniform float rough = 0.9;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	float d = curl_side < 0.5 ? UV.x : 1.0 - UV.x;
	float t = clamp(1.0 - d / curl_w, 0.0, 1.0);
	VERTEX.y += curl * t * t;
	if (curl > 0.0) {
		float dydu = -2.0 * curl * t / curl_w * (curl_side < 0.5 ? 1.0 : -1.0);
		NORMAL = normalize(vec3(-dydu / size_x, 1.0, 0.0));
	}
}
void fragment() {
	vec3 c = use_tex ? texture(tex, UV).rgb : base.rgb;
	if (!use_tex) { c = base.rgb; }
	float n = vn(UV * vec2(900.0, 1200.0)) * 0.6 + vn(UV * vec2(90.0, 120.0)) * 0.4;
	float f = vn(vec2(UV.x * 2400.0, UV.y * 160.0));
	c *= 1.0 - grain * (n - 0.5) - fibre * smoothstep(0.82, 1.0, f);
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	ALPHA = alpha;
}
"""

const TRANSPARENT_SHADER := """
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform float alpha = 0.55;
void fragment() {
	vec4 t = texture(tex, UV);
	// Pauspapier: milchig, die Striche (dunkel) voll deckend
	float ink = 1.0 - min(min(t.r, t.g), t.b);
	ALBEDO = mix(vec3(0.93, 0.94, 0.92), t.rgb, smoothstep(0.15, 0.6, ink));
	ALPHA = clamp(alpha + ink * 0.9, 0.0, 1.0);
	ROUGHNESS = 0.55;
}
"""

static var _paper: Shader = null
static var _trans: Shader = null
static var _mats := {}


static func paper_mat(tex: Texture2D, size_x: float, curl := 0.0, curl_side := 0.0, base := Color(0.93, 0.90, 0.82), grain := 0.05) -> ShaderMaterial:
	if _paper == null:
		_paper = Shader.new()
		_paper.code = PAPER_SHADER
	var m := ShaderMaterial.new()
	m.shader = _paper
	m.set_shader_parameter("use_tex", tex != null)
	if tex != null:
		m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("size_x", size_x)
	m.set_shader_parameter("curl", curl)
	m.set_shader_parameter("curl_side", curl_side)
	m.set_shader_parameter("grain", grain)
	return m


static func tracing_mat(tex: Texture2D, alpha := 0.5) -> ShaderMaterial:
	if _trans == null:
		_trans = Shader.new()
		_trans.code = TRANSPARENT_SHADER
	var m := ShaderMaterial.new()
	m.shader = _trans
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("alpha", alpha)
	m.render_priority = 1
	return m


static func mat(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func wood(tint: Color, scale := 1.4) -> StandardMaterial3D:
	var m := mat(tint, 0.62)
	var t := "res://assets/textures/polyhaven/bretter_col_1k.webp"
	if ResourceLoader.exists(t):
		m.albedo_texture = load(t)
		m.albedo_color = tint
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * scale
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var n := "res://assets/textures/polyhaven/bretter_nrm_1k.webp"
		if ResourceLoader.exists(n):
			m.normal_enabled = true
			m.normal_texture = load(n)
			m.normal_scale = 0.35
	return m


static func box(parent: Node3D, size: Vector3, m: Material, pos: Vector3, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func cyl(parent: Node3D, rt: float, rb: float, h: float, m: Material, pos: Vector3, rot := Vector3.ZERO, seg := 24) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## Papierblatt (liegend, +y oben): Ebene mit Unterteilung (für die Wölbung), Textur aus einem gebackenen Blatt.
static func sheet(parent: Node3D, size: Vector2, m: Material, pos: Vector3, yaw := 0.0, shadow := true) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = size
	pm.subdivide_width = 48
	pm.subdivide_depth = 2
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func label(parent: Node3D, text: String, pos: Vector3, size := 40, px := 0.0006, col := Color(0.12, 0.1, 0.08),
		flat := true, font: Font = null, rot_y := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	if font != null:
		l.font = font
	l.position = pos
	if flat:
		l.rotation = Vector3(-PI * 0.5, rot_y, 0)
	parent.add_child(l)
	return l


# --- Tisch und Raum ------------------------------------------------------------------------------------------

## Arbeitstisch 1,6 × 0,8 m, Platte bei y = 0 (Knoten liegt auf 0,78 m über dem Boden). top = Material der Platte.
static func desk(parent: Node3D, top: Material, frame: Material, w := 1.6, d := 0.8) -> Node3D:
	var n := Node3D.new()
	n.name = "Tisch"
	parent.add_child(n)
	box(n, Vector3(w, 0.04, d), top, Vector3(0, -0.02, 0))
	box(n, Vector3(w + 0.02, 0.02, d + 0.02), frame, Vector3(0, -0.05, 0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(n, Vector3(0.06, 0.72, 0.06), frame, Vector3(sx * (w * 0.5 - 0.06), -0.42, sz * (d * 0.5 - 0.06)))
	box(n, Vector3(0.42, 0.62, d - 0.1), frame, Vector3(w * 0.5 - 0.27, -0.37, 0))
	return n


## Schreibtischlampe mit schattenwerfendem Spot (nur bei offenem Pult – hier immer an).
static func lamp(parent: Node3D, pos: Vector3, aim: Vector3, shade_col: Color, energy := 3.2, warm := Color(1.0, 0.80, 0.56)) -> SpotLight3D:
	var n := Node3D.new()
	n.name = "Lampe"
	parent.add_child(n)
	n.position = pos
	var flat := Vector3(aim.x - pos.x, 0, aim.z - pos.z)
	n.rotation.y = atan2(-flat.x, -flat.z)         # lokale −z zeigt zum Ziel
	var brass := mat(Color(0.70, 0.55, 0.28), 0.32, 0.85)
	cyl(n, 0.065, 0.08, 0.022, brass, Vector3(0, 0.011, 0))
	cyl(n, 0.007, 0.007, 0.44, brass, Vector3(0, 0.24, 0))
	box(n, Vector3(0.012, 0.012, 0.2), brass, Vector3(0, 0.455, -0.09))
	var head := Vector3(0, 0.43, -0.2)
	var tilt := Vector3(-0.75, 0, 0)
	var shade := cyl(n, 0.03, 0.095, 0.09, mat(shade_col, 0.35, 0.1), head, tilt)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner := cyl(n, 0.028, 0.092, 0.088, mat(Color(0.95, 0.92, 0.84), 0.6), head, tilt)
	(inner.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_FRONT
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulb := cyl(n, 0.02, 0.02, 0.03, mat(Color(1, 0.95, 0.8), 0.3), head + Vector3(0, -0.02, -0.015), tilt)
	var bm := bulb.material_override as StandardMaterial3D
	bm.emission_enabled = true
	bm.emission = Color(1.0, 0.86, 0.6)
	bm.emission_energy_multiplier = 6.0
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := SpotLight3D.new()
	l.light_color = warm
	l.light_energy = energy
	l.spot_range = 2.4
	l.spot_angle = 55.0
	l.spot_angle_attenuation = 1.4
	l.spot_attenuation = 0.9
	l.shadow_enabled = true
	l.shadow_blur = 2.0
	l.shadow_bias = 0.02
	l.position = head + Vector3(0, -0.04, -0.02)
	n.add_child(l)
	var tgt := Transform3D(Basis(Vector3.UP, n.rotation.y), pos).affine_inverse() * aim
	l.transform = Transform3D(Basis.looking_at(tgt - l.position, Vector3.FORWARD), l.position)
	return l


## Raum hinter dem Tisch: Wand mit Fenster-Streulicht, Boden. Ruhig und dunkel, damit der Tisch trägt.
static func room(parent: Node3D, wall: Color, floor_c: Color) -> void:
	box(parent, Vector3(6, 3.2, 0.1), mat(wall, 0.95), Vector3(0, 0.82, -0.75), Vector3.ZERO, false)
	box(parent, Vector3(6, 0.02, 6), wood(floor_c, 0.6), Vector3(0, -0.79, 0), Vector3.ZERO, false)
	# Fußleiste und Bilderleiste (Struktur in der Wand)
	box(parent, Vector3(6, 0.12, 0.03), mat(wall.darkened(0.35), 0.8), Vector3(0, -0.72, -0.69), Vector3.ZERO, false)
	box(parent, Vector3(6, 0.03, 0.03), mat(wall.darkened(0.25), 0.8), Vector3(0, 1.32, -0.69), Vector3.ZERO, false)


static func environment(parent: Node, bg: Color, ambient: Color, energy := 0.35) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient
	env.ambient_light_energy = energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.glow_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)


# --- Requisiten ------------------------------------------------------------------------------------------------

static func phone(parent: Node3D, pos: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var bk := mat(Color(0.035, 0.03, 0.03), 0.22)
	box(n, Vector3(0.15, 0.065, 0.19), bk, Vector3(0, 0.0325, 0))
	cyl(n, 0.045, 0.05, 0.012, mat(Color(0.85, 0.82, 0.74), 0.5), Vector3(0, 0.07, 0.04), Vector3(-0.35, 0, 0))
	box(n, Vector3(0.05, 0.03, 0.2), bk, Vector3(0, 0.1, -0.02))
	cyl(n, 0.03, 0.03, 0.04, bk, Vector3(0, 0.1, -0.12), Vector3(PI * 0.5, 0, 0))
	cyl(n, 0.03, 0.03, 0.04, bk, Vector3(0, 0.1, 0.08), Vector3(PI * 0.5, 0, 0))
	return n


static func stamp(parent: Node3D, pos: Vector3, rubber: Color) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	cyl(n, 0.012, 0.016, 0.07, wood(Color(0.55, 0.36, 0.2), 6), Vector3(0, 0.06, 0))
	cyl(n, 0.02, 0.02, 0.012, wood(Color(0.55, 0.36, 0.2), 6), Vector3(0, 0.102, 0), Vector3.ZERO, 16)
	box(n, Vector3(0.055, 0.016, 0.03), mat(Color(0.15, 0.12, 0.1), 0.7), Vector3(0, 0.016, 0))
	box(n, Vector3(0.05, 0.006, 0.026), mat(rubber, 0.9), Vector3(0, 0.004, 0))
	return n


static func stamp_pad(parent: Node3D, pos: Vector3, ink: Color) -> void:
	box(parent, Vector3(0.11, 0.014, 0.075), mat(Color(0.10, 0.10, 0.11), 0.35, 0.6), pos + Vector3(0, 0.007, 0))
	box(parent, Vector3(0.095, 0.002, 0.06), mat(ink, 1.0), pos + Vector3(0, 0.0145, 0))


static func pencil(parent: Node3D, pos: Vector3, yaw: float, col: Color, l := 0.17) -> void:
	var p := cyl(parent, 0.0042, 0.0042, l, mat(col, 0.45), pos + Vector3(0, 0.0042, 0), Vector3(0, 0, PI * 0.5), 6)
	p.rotation = Vector3(0, yaw, PI * 0.5)


static func mug(parent: Node3D, pos: Vector3) -> void:
	cyl(parent, 0.04, 0.036, 0.09, mat(Color(0.88, 0.86, 0.8), 0.25), pos + Vector3(0, 0.045, 0))
	cyl(parent, 0.036, 0.036, 0.002, mat(Color(0.18, 0.1, 0.05), 0.1), pos + Vector3(0, 0.085, 0))


## Geschlossene Aktenmappe (liegend) mit Aufkleber und Reiter; Reiter-Text als Label3D.
static func closed_folder(parent: Node3D, pos: Vector3, yaw: float, cover: Color, top_tex: Texture2D,
		tab_x := 0.0, size := Vector2(0.25, 0.33), h := 0.012) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	var side := mat(cover.darkened(0.1), 0.9)
	box(n, Vector3(size.x, h, size.y), side, Vector3(0, h * 0.5, 0))
	box(n, Vector3(0.075, h * 0.6, 0.02), side, Vector3(-size.x * 0.5 + 0.05 + tab_x, h * 0.3, -size.y * 0.5 - 0.009))
	sheet(n, size, paper_mat(top_tex, size.x, 0.0, 0.0), Vector3(0, h + 0.0004, 0))
	# Bindfaden-Verschluss (Zeitstil): zwei Knöpfe, Faden
	var brass := mat(Color(0.62, 0.50, 0.30), 0.4, 0.6)
	cyl(n, 0.008, 0.008, 0.002, brass, Vector3(size.x * 0.38, h + 0.001, 0.0))
	box(n, Vector3(0.001, 0.0008, size.y * 0.55), mat(Color(0.85, 0.80, 0.68), 0.9), Vector3(size.x * 0.38, h + 0.0012, size.y * 0.1), Vector3(0, 0.1, 0), false)
	return n


## Miniatur (TableMeshes-Figur) in lackierter Nationalfarbe.
static func miniature(parent: Node3D, kind: StringName, pos: Vector3, col: Color, scale := 1.0, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = TableMeshes.figure(kind)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.roughness = 0.38
	m.metallic_specular = 0.6
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * scale
	parent.add_child(mi)
	return mi


static func kind_of(def: String) -> StringName:
	if def.contains("hangar"):
		return &"hangar"
	if def.contains("flak"):
		return &"flak"
	if def.contains("store") or def.contains("bunker") or def.contains("depot") or def.contains("tank"):
		return &"store"
	if def.contains("factory") or def.contains("refinery") or def.contains("mine") or def.contains("works") or def.contains("mill") or def.contains("saw"):
		return &"factory"
	return &"building"
