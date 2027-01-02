class_name DeskPaper
extends RefCounted
## M4.13 Büro 3D (docs/buero_3d_konzept.md, PO-Entscheidung 02.01.: Richtung A „Registratur“): Papier und Pappe für
## die Gegenstände auf dem Arbeitstisch. Ein Shader für alle Blätter (Faser, leichte Wölbung am Falz, Ausschnitt einer
## gemeinsamen Textur über uv_rect – so teilen sich linke und rechte Seite einer Mappe ein SubViewport-Bild), dazu
## gebackene Deckel-Texturen (Pappe mit Fasern, Griffkante, gedrucktem Titelfeld) und die Farben der Richtung A.

## Richtung A: Papier, Blauschwarz-Tinte, Kopierstift-Violett (Markierung), Stempelrot, Pappe.
const PAPER := Color("ece5d2")
const INK := Color("1d2330")
const INK_SOFT := Color(0.114, 0.137, 0.188, 0.70)
const MARK := Color("4a3c8f")
const RED := Color("a3261c")
const GOOD := Color("2f5d3a")
const COVER := Color("c6a468")
## Signalreiter (aus Richtung C): Zustand als Farbe des Blechreiters an der Registerlasche.
const SIG_OPEN := Color("2e5b8c")
const SIG_RUN := Color("d4a02a")
const SIG_DONE := Color("4d7a3c")
const SIG_ALERT := Color("b0382a")

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform bool use_tex = true;
uniform vec4 base : source_color = vec4(0.93, 0.90, 0.82, 1.0);
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float grain = 0.045;
uniform float curl = 0.0;
uniform float curl_w = 0.16;
uniform float curl_side = 0.0;
uniform float size_x = 0.3;
uniform float rough = 0.9;
uniform float light = 1.0;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	if (curl > 0.0) {
		float d = curl_side < 0.5 ? UV.x : 1.0 - UV.x;
		float t = clamp(1.0 - d / curl_w, 0.0, 1.0);
		VERTEX.y += curl * t * t;
		float dydu = -2.0 * curl * t / curl_w * (curl_side < 0.5 ? 1.0 : -1.0);
		NORMAL = normalize(vec3(-dydu / size_x, 1.0, 0.0));
	}
}
void fragment() {
	vec2 uv = uv_rect.xy + UV * uv_rect.zw;
	vec3 c = use_tex ? texture(tex, uv).rgb : base.rgb;
	float n = vn(UV * vec2(900.0, 1200.0)) * 0.6 + vn(UV * vec2(90.0, 120.0)) * 0.4;
	float f = vn(vec2(UV.x * 2400.0, UV.y * 160.0));
	c *= (1.0 - grain * (n - 0.5) - 0.035 * smoothstep(0.82, 1.0, f)) * light;
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
"""

## Bedruckte Seiten der offenen Mappe: gleichmäßig ausgeleuchtet (Lesbarkeit vor Lichtspiel) – warmer Lampenton,
## Falzschatten zur Mitte, leichte Vignette zum Rand, Faser; keine harten Kegelkanten der Tischlampe auf der Schrift.
const PAGE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float curl = 0.0;
uniform float curl_w = 0.16;
uniform float curl_side = 0.0;
uniform vec4 tint : source_color = vec4(0.93, 0.89, 0.82, 1.0);
uniform float fold = 0.18;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	if (curl > 0.0) {
		float d = curl_side < 0.5 ? UV.x : 1.0 - UV.x;
		float t = clamp(1.0 - d / curl_w, 0.0, 1.0);
		VERTEX.y += curl * t * t;
	}
}
void fragment() {
	vec2 uv = uv_rect.xy + UV * uv_rect.zw;
	vec3 c = texture(tex, uv).rgb;
	float d = curl_side < 0.5 ? UV.x : 1.0 - UV.x;
	float sh = 1.0 - fold * pow(clamp(1.0 - d / 0.09, 0.0, 1.0), 2.0);
	vec2 q = UV - 0.5;
	float vig = 1.0 - 0.10 * dot(q, q) * 2.2;
	float n = vn(UV * vec2(900.0, 1200.0)) * 0.6 + vn(UV * vec2(90.0, 120.0)) * 0.4;
	c *= tint.rgb * sh * vig * (1.0 - 0.04 * (n - 0.5));
	ALBEDO = c;
}
"""

static var _shader: Shader = null
static var _page_shader: Shader = null


## Bedruckte Seite (unshaded, siehe PAGE_SHADER).
static func page_mat(tex: Texture2D, uv_rect: Rect2, curl := 0.0, curl_side := 0.0) -> ShaderMaterial:
	if _page_shader == null:
		_page_shader = Shader.new()
		_page_shader.code = PAGE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _page_shader
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("uv_rect", Vector4(uv_rect.position.x, uv_rect.position.y, uv_rect.size.x, uv_rect.size.y))
	m.set_shader_parameter("curl", curl)
	m.set_shader_parameter("curl_side", curl_side)
	return m
static var _cover_cache := {}


## Papiermaterial: tex = Textur (null = Grundfarbe), uv_rect = Ausschnitt (x, y, w, h), curl = Wölbung am Falz.
static func mat(tex: Texture2D, size_x: float, uv_rect := Rect2(0, 0, 1, 1), curl := 0.0, curl_side := 0.0,
		base := PAPER, grain := 0.045) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("use_tex", tex != null)
	if tex != null:
		m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("uv_rect", Vector4(uv_rect.position.x, uv_rect.position.y, uv_rect.size.x, uv_rect.size.y))
	m.set_shader_parameter("size_x", size_x)
	m.set_shader_parameter("curl", curl)
	m.set_shader_parameter("curl_side", curl_side)
	m.set_shader_parameter("grain", grain)
	return m


## Liegendes Blatt (+y oben) mit feiner Unterteilung für die Wölbung.
static func sheet(parent: Node3D, size: Vector2, m: Material, pos: Vector3, yaw := 0.0, shadow := false) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = size
	pm.subdivide_width = 32
	pm.subdivide_depth = 1
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Deckel einer Mappe als Bild (Pappe, Fasern, Griffkante; optional Titelfeld mit Titel und Unterzeile).
## Ohne Grafik (headless) null – dann bleibt die Grundfarbe.
static func cover_image(base: Color, title: String, sub := "", px := Vector2i(256, 352)) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var img := Image.create(px.x, px.y, false, Image.FORMAT_RGBA8)
	img.fill(base)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(title) ^ px.x
	for i in px.x * px.y / 90:
		var x := rng.randi_range(0, px.x - 1)
		var y := rng.randi_range(0, px.y - 1)
		var d := rng.randf_range(-0.07, 0.06)
		var c := img.get_pixel(x, y)
		for k in rng.randi_range(2, 7):
			var xx := clampi(x + k, 0, px.x - 1)
			img.set_pixel(xx, y, Color(c.r + d, c.g + d, c.b + d * 1.2))
	# Griffkante (dunkler zum Rand) – nur der Randstreifen
	const E := 12
	for e in E:
		var k := 0.16 * (1.0 - float(e) / E)
		for x in range(e, px.x - e):
			for y in [e, px.y - 1 - e]:
				img.set_pixel(x, y, img.get_pixel(x, y).darkened(k))
		for y in range(e + 1, px.y - 1 - e):
			for x in [e, px.x - 1 - e]:
				img.set_pixel(x, y, img.get_pixel(x, y).darkened(k))
	return img


## Deckel-Textur (gecacht je Farbe/Titel): Pappe + Titelfeld, gezeichnet über ein Bild (kein Viewport nötig).
static func cover(base: Color, title := "", sub := "") -> Texture2D:
	var key := "%s|%s|%s" % [base.to_html(), title, sub]
	if _cover_cache.has(key):
		return _cover_cache[key]
	var img := cover_image(base, title, sub)
	var t: Texture2D = null
	if img != null:
		img.generate_mipmaps()
		t = ImageTexture.create_from_image(img)
	_cover_cache[key] = t
	return t


## Signalreiter-Farbe eines Blattes der Akte (Registerlasche): Laufzettel warten = Rot, Forschung läuft = Gelb,
## Forschung wählbar = Blau, sonst keiner (Color(0,0,0,0)).
static func page_signal(place: StringName, sheet: Dictionary, page: int, nation: int) -> Color:
	var pages: Array = sheet.get("pages", [])
	if page < 0 or page >= pages.size():
		return Color(0, 0, 0, 0)
	var t := String(pages[page])
	for sec in sheet.get("sections", []):
		if int(sec.get("page", 0)) != page:
			continue
		if StringName(sec.get("kind", &"")) == &"mail" and not (sec.get("inbox", []) as Array).is_empty():
			return SIG_ALERT
	if t.begins_with("Forschung") and place == Workplaces.WORKSHOP and Economy.current != null:
		var ne := Economy.current.nation(nation)
		if ne != null and ne.research != null:
			return SIG_RUN if ne.research.current != &"" else SIG_OPEN
	return Color(0, 0, 0, 0)
