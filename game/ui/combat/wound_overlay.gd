class_name WoundOverlay
extends ColorRect
## Schadensmodell P2: Bildeffekte für den eigenen Piloten und die Haube.
##  - Pilot verwundet: roter, pulsierender Rand (Herzschlag), leicht entsättigt, kurzer Schreck-
##    Blitz bei jedem Pilotentreffer.
##  - Drastische Darstellung (Einstellung „Drastische Darstellung“, Standard An; PO-Antwort 3):
##    Blutspritzer auf dem Kabinenglas je Pilotentreffer (höchstens MAX_SPLATS).
##  - Haube getroffen: Sternbruch im Glas (immer, nicht drastisch).
##  - Ölleck: bräunlicher Ölfilm von unten auf der Scheibe.
## Liest nur den DamageModel-Zustand (auch auf Clients). Liegt über dem 3D-Bild, unter dem HUD-Text
## (CombatHud fügt es vor GEffectOverlay ein).

static var drastic := true
const MAX_SPLATS := 6
const MAX_CRACKS := 4

const SHADER := """
shader_type canvas_item;
uniform float wound = 0.0;
uniform float flash = 0.0;
uniform float pulse = 0.0;
uniform float aspect = 1.777;
uniform int splat_count = 0;
uniform vec4 splats[6];
uniform int crack_count = 0;
uniform vec4 cracks[4];
uniform float oil = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float r = length(p) / (0.5 * length(vec2(aspect, 1.0)));
	vec3 col = vec3(0.0);
	float a = 0.0;
	// Verwundung: roter Rand, pulsiert
	float w = wound * (0.75 + 0.25 * pulse);
	float edge = smoothstep(0.45, 1.05, r) * w * 0.85;
	col = vec3(0.35, 0.0, 0.0);
	a = edge + flash * 0.35;
	// Ölfilm von unten
	if (oil > 0.0) {
		float o = smoothstep(1.0 - oil * 0.55, 1.05, UV.y + noise(UV * vec2(18.0, 4.0)) * 0.15) * oil;
		col = mix(col, vec3(0.16, 0.10, 0.03), clamp(o / max(a + o, 1e-3), 0.0, 1.0));
		a = max(a, o * 0.75);
	}
	// Sternbruch
	for (int i = 0; i < crack_count; i++) {
		vec2 d = (UV - cracks[i].xy) * vec2(aspect, 1.0);
		float l = length(d);
		float ang = atan(d.y, d.x);
		float rays = pow(abs(sin(ang * (5.0 + cracks[i].w * 4.0) + cracks[i].w * 20.0)), 40.0);
		float c = rays * smoothstep(cracks[i].z, 0.0, l) + smoothstep(0.012, 0.0, abs(l - cracks[i].z * 0.35)) * 0.6;
		c += smoothstep(0.02, 0.0, l) * 0.8;
		col = mix(col, vec3(0.85, 0.9, 0.95), clamp(c / max(a + c, 1e-3), 0.0, 1.0));
		a = max(a, c * 0.6);
	}
	// Blutspritzer (drastisch)
	for (int i = 0; i < splat_count; i++) {
		vec2 d = (UV - splats[i].xy) * vec2(aspect, 1.0);
		float n = noise(d * 18.0 + splats[i].w * 31.0) * 0.6 + noise(d * 55.0 + splats[i].w * 7.0) * 0.4;
		float s = smoothstep(splats[i].z, splats[i].z * 0.55, length(d) * (0.7 + n * 0.8));
		// Tropfen nach unten
		vec2 dr = d - vec2(0.0, 0.0);
		float drip = smoothstep(0.008, 0.0, abs(dr.x + (noise(vec2(splats[i].w * 9.0, 0.0)) - 0.5) * 0.02))
			* step(0.0, dr.y) * smoothstep(splats[i].z * 2.2, 0.0, dr.y);
		s = max(s, drip * 0.8);
		col = mix(col, vec3(0.30, 0.01, 0.01), clamp(s / max(a + s, 1e-3), 0.0, 1.0));
		a = max(a, s * 0.88);
	}
	COLOR = vec4(col, clamp(a, 0.0, 1.0));
}
"""

var _mat: ShaderMaterial
var _damage: DamageModel
var _last_cockpit := -1.0
var _last_canopy := 1.0
var _flash := 0.0
var _t := 0.0
## Spritzer/Risse (Bildschirm-UV, Größe, Seed) – deterministisch aus der Trefferzahl.
var splats: Array[Vector4] = []
var cracks: Array[Vector4] = []


func _init() -> void:
	name = "WoundOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(0, 0, 0, 0)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material = _mat
	visible = false


## Zustand eines Frames übernehmen (auch headless testbar).
func update_from(d: DamageModel, dt: float) -> void:
	if d != _damage:
		_damage = d
		_reset()
	if d == null:
		visible = false
		return
	_t += dt
	var cp := d.hp[DamageModel.Zone.COCKPIT]
	if _last_cockpit < 0.0 or cp > _last_cockpit + 0.5:
		_reset()   # Neustart/Reparatur
	elif cp < _last_cockpit - 0.01:
		_flash = 1.0
		_add_splat(d)
	_last_cockpit = cp
	var ci := d.layout.idx(&"canopy")
	var canopy := d.part_skin[ci] if ci >= 0 and d.part_off[ci] == 0 else 1.0
	if canopy < _last_canopy - 1e-4 and cracks.size() < MAX_CRACKS:
		var h := hash([d.aircraft.get("entity_id"), cracks.size(), 7])
		cracks.append(Vector4(0.25 + (h % 1000) / 2000.0, 0.15 + ((h / 1000) % 1000) / 2500.0, 0.12 + ((h / 7) % 100) / 900.0, (h % 97) / 97.0))
	_last_canopy = canopy
	_flash = maxf(_flash - dt * 4.0, 0.0)
	var wound := 0.0
	if d.pilot_state == DamageModel.PilotState.WOUNDED:
		wound = clampf(1.0 - d.hp_fraction(DamageModel.Zone.COCKPIT) / maxf(d.profile.wounded_below, 0.01), 0.35, 1.0)
	var oil := clampf((1.0 - d.oil_fraction()) * 1.4, 0.0, 1.0) if d.oil_leak > 0.0 else 0.0
	var show_splats := drastic and not splats.is_empty()
	visible = wound > 0.0 or _flash > 0.0 or show_splats or not cracks.is_empty() or oil > 0.0
	if not visible:
		return
	_mat.set_shader_parameter("wound", wound)
	_mat.set_shader_parameter("flash", _flash)
	_mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(_t * TAU * 1.6))
	_mat.set_shader_parameter("oil", oil)
	var sz := size if size.y > 0.0 else Vector2(16, 9)
	_mat.set_shader_parameter("aspect", sz.x / maxf(sz.y, 1.0))
	_mat.set_shader_parameter("splat_count", splats.size() if drastic else 0)
	var sp := []
	for k in MAX_SPLATS:
		sp.append(splats[k] if k < splats.size() else Vector4.ZERO)
	_mat.set_shader_parameter("splats", sp)
	_mat.set_shader_parameter("crack_count", cracks.size())
	var cr := []
	for k in MAX_CRACKS:
		cr.append(cracks[k] if k < cracks.size() else Vector4.ZERO)
	_mat.set_shader_parameter("cracks", cr)


func _add_splat(d: DamageModel) -> void:
	if splats.size() >= MAX_SPLATS:
		return
	var h := hash([d.aircraft.get("entity_id"), splats.size(), 3])
	splats.append(Vector4(0.15 + (h % 1000) / 1430.0, 0.12 + ((h / 1000) % 1000) / 1700.0,
			0.06 + ((h / 13) % 100) / 1400.0, (h % 89) / 89.0))


func _reset() -> void:
	splats.clear()
	cracks.clear()
	_flash = 0.0
	_last_cockpit = -1.0
	_last_canopy = 1.0
