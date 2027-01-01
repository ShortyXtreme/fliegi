class_name WoundOverlay
extends ColorRect
## Schadensmodell P2: Bildeffekte für den eigenen Piloten und die Haube.
##  - Pilot verwundet: roter, pulsierender Rand (Herzschlag), leicht entsättigt, kurzer Schreck-
##    Blitz bei jedem Pilotentreffer.
##  - Drastische Darstellung (Einstellung „Drastische Darstellung“, Standard An; PO-Antwort 3):
##    je Pilotentreffer ein dunkelroter, ausgefranster Rand, der in HIT_FADE_S abklingt (M4.11: statt der
##    Blutkleckse, die wie Farbflecken in der Landschaft standen). Die Bildmitte bleibt immer frei.
##  - Haube getroffen: Sternbruch im Glas (immer, nicht drastisch).
##  - Ölleck: bräunlicher Ölfilm von unten auf der Scheibe.
## Liest nur den DamageModel-Zustand (auch auf Clients). Liegt über dem 3D-Bild, unter dem HUD-Text
## (CombatHud fügt es vor GEffectOverlay ein).

static var drastic := true
## Abklingzeit des Treffer-Rands (s) und Zuwachs je Treffer.
const HIT_FADE_S := 6.0
const HIT_STEP := 0.7
const MAX_CRACKS := 4

const SHADER := """
shader_type canvas_item;
uniform float wound = 0.0;
uniform float flash = 0.0;
uniform float pulse = 0.0;
uniform float aspect = 1.777;
uniform float hit = 0.0;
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
	a = edge + flash * (0.08 + 0.25 * smoothstep(0.3, 1.0, r));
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
	// Treffer (drastisch): nur am Rand, unregelmäßig ausgefranst, klingt ab
	if (hit > 0.0) {
		float n = noise(p * 5.0) * 0.65 + noise(p * 13.0) * 0.35;
		float h = smoothstep(0.62, 1.02, r + (n - 0.5) * 0.28) * hit * 0.72;
		col = mix(col, vec3(0.22, 0.0, 0.0), clamp(h / max(a + h, 1e-3), 0.0, 1.0));
		a = max(a, h);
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
## Stärke des Treffer-Rands 0..1 (klingt ab).
var hit := 0.0
## Risse (Bildschirm-UV, Größe, Seed) – deterministisch aus der Trefferzahl.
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
		hit = minf(hit + HIT_STEP, 1.0)
	_last_cockpit = cp
	var ci := d.layout.idx(&"canopy")
	var canopy := d.part_skin[ci] if ci >= 0 and d.part_off[ci] == 0 else 1.0
	if canopy < _last_canopy - 1e-4 and cracks.size() < MAX_CRACKS:
		var h := hash([d.aircraft.get("entity_id"), cracks.size(), 7])
		cracks.append(Vector4(0.25 + (h % 1000) / 2000.0, 0.15 + ((h / 1000) % 1000) / 2500.0, 0.12 + ((h / 7) % 100) / 900.0, (h % 97) / 97.0))
	_last_canopy = canopy
	_flash = maxf(_flash - dt * 4.0, 0.0)
	hit = maxf(hit - dt / HIT_FADE_S, 0.0)
	var wound := 0.0
	if d.pilot_state == DamageModel.PilotState.WOUNDED:
		wound = clampf(1.0 - d.hp_fraction(DamageModel.Zone.COCKPIT) / maxf(d.profile.wounded_below, 0.01), 0.35, 1.0)
	var oil := clampf((1.0 - d.oil_fraction()) * 1.4, 0.0, 1.0) if d.oil_leak > 0.0 else 0.0
	var shown := hit_level()
	visible = wound > 0.0 or _flash > 0.0 or shown > 0.0 or not cracks.is_empty() or oil > 0.0
	if not visible:
		return
	_mat.set_shader_parameter("wound", wound)
	_mat.set_shader_parameter("flash", _flash)
	_mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(_t * TAU * 1.6))
	_mat.set_shader_parameter("oil", oil)
	var sz := size if size.y > 0.0 else Vector2(16, 9)
	_mat.set_shader_parameter("aspect", sz.x / maxf(sz.y, 1.0))
	_mat.set_shader_parameter("hit", shown)
	_mat.set_shader_parameter("crack_count", cracks.size())
	var cr := []
	for k in MAX_CRACKS:
		cr.append(cracks[k] if k < cracks.size() else Vector4.ZERO)
	_mat.set_shader_parameter("cracks", cr)


## Gezeigte Stärke des Treffer-Rands (0 ohne drastische Darstellung).
func hit_level() -> float:
	return hit if drastic else 0.0


func _reset() -> void:
	hit = 0.0
	cracks.clear()
	_flash = 0.0
	_last_cockpit = -1.0
	_last_canopy = 1.0
