class_name Atmosphere
extends RefCounted
## Grafik-Schritt 2 (G5, docs/grafik_schritt2.md): Atmosphäre und Luftperspektive aus EINEM Modell.
## Shader-Seite: world/sky/atmosphere.gdshaderinc (Einfachstreuung, Rayleigh + zwei Mie-Schichten,
## analytisch integriert). Diese Klasse setzt je Bild die globalen Uniforms (Kamera, Sonne, Bedeckung)
## und leitet daraus Godots Tiefennebel für alle Materialien ohne eigenes Nebel-Include ab
## (Flugzeuge, Hallen, Fahrzeuge, Figuren: StandardMaterial3D).
##
## Lesbarkeit (War Thunder): Flugzeuge bekommen Godots Nebel mit der mittleren Dichte zwischen Kamera und
## Boden – in Kampfentfernung (≤ 2–3 km) bleiben sie klar (am Boden ≈ 11 % bei 2 km, in 1.000 m Höhe
## ≈ 8 %), das Gelände dahinter wird heller und blauer → Gegner heben sich dunkel ab.
## Alle Grafikstufen gleich (Dunst ist im Mehrspieler kein Vorteil, der sich abschalten lässt).

## Rayleigh-β auf 0 m NN (1/m, rot/grün/blau; Erde ≈ 5,8/13,5/33,1 · 10⁻⁶), Skalenhöhe 8 km
const RAYLEIGH := Vector3(5.8e-6, 13.5e-6, 33.1e-6)
const RAYLEIGH_H := 8000.0
## Dunst (Mie): breite Schicht und Talnebel, β auf 0 m NN [klar, bedeckt], Skalenhöhen (m).
## Am Platz (≈ 150 m) zusammen mit Rayleigh ≈ 5,5 · 10⁻⁵/m (bis M4.1 Godot-Nebel 7 · 10⁻⁵): Sicht ≈ 55 km,
## 10 km Abstand ≈ 45 % Dunst. Über 1.500 m nur noch ≈ 1/3 davon (klare Luft über der Dunstschicht).
const MIE_HAZE := [2.6e-5, 4.6e-5]
const MIE_HAZE_H := 1400.0
const MIE_VALLEY := [3.5e-5, 6.0e-5]
const MIE_VALLEY_H := 350.0
## Henyey-Greenstein g (Vorwärtsstreuung zur Sonne) [klar, bedeckt]
const MIE_G := [0.65, 0.4]
## Anteil Sonnenlicht in der Mie- bzw. Rayleigh-Streuung (Abstimmung gegen die Himmelsfarbe am Horizont)
const SUN_MIE := 0.2
const SUN_RAY := 0.15
## Himmelslicht in der Streuung (linear) [klar, bedeckt]
const AMBIENT := [Color(0.33, 0.41, 0.55), Color(0.36, 0.38, 0.40)]
## Mittlere Geländefarbe im Licht (linear) – Himmel unter dem Horizont = vernebeltes Land jenseits 60 km
const GROUND_FAR := Color(0.085, 0.10, 0.055)
## Godots Nebel: Weglänge des typischen Blicks (schräg nach unten) für die mittlere Dichte
const GODOT_FOG_PATH := 4000.0
## Sonnenhof in Godots Nebel (fog_sun_scatter, Anteil der Sonnenfarbe)
const GODOT_SUN_SCATTER := 0.12

## zuletzt gesetzte Werte (Tests, F8-Bericht)
static var last := {}


## Modellwerte zur Bedeckung oc (0..1).
static func params(oc: float) -> Dictionary:
	oc = clampf(oc, 0.0, 1.0)
	return {
		"mie": Vector4(lerpf(MIE_HAZE[0], MIE_HAZE[1], oc), MIE_HAZE_H,
			lerpf(MIE_VALLEY[0], MIE_VALLEY[1], oc), MIE_VALLEY_H),
		"ray": RAYLEIGH,
		"g": lerpf(MIE_G[0], MIE_G[1], oc),
		"amb": (AMBIENT[0] as Color).lerp(AMBIENT[1], oc),
	}


## Je Bild: Kamera (absolut), Sonne (Richtung zur Sonne, Farbe × Energie), Bedeckung → globale Uniforms.
static func update(cam_abs: Vector3, sun_dir: Vector3, sun_col: Color, oc: float) -> void:
	var p := params(oc)
	var amb: Color = p.amb
	var ray: Vector3 = p.ray
	var vals := {
		&"atmo_cam": Vector4(cam_abs.x, cam_abs.y, cam_abs.z, oc),
		&"atmo_sun": Vector4(sun_dir.x, sun_dir.y, sun_dir.z, p.g),
		&"atmo_mie": p.mie,
		&"atmo_ray": Vector4(ray.x, ray.y, ray.z, RAYLEIGH_H),
		&"atmo_sun_col": Vector4(sun_col.r, sun_col.g, sun_col.b, SUN_RAY),
		&"atmo_amb_col": Vector4(amb.r, amb.g, amb.b, SUN_MIE),
	}
	for k in vals:
		if last.get(k) != vals[k]:
			RenderingServer.global_shader_parameter_set(k, vals[k])
	last.merge(vals, true)
	last["sun_dir"] = sun_dir
	last["sun_col"] = sun_col


## CPU-Spiegel von atmo_column (atmosphere.gdshaderinc).
static func column(h: float, dy: float, d: float, sh: float) -> float:
	dy = maxf(dy, -200.0 - h)
	var k := dy / sh
	if absf(k) < 0.002:
		return d * exp(-(h + 0.5 * dy) / sh)
	return d * (exp(-h / sh) - exp(-(h + dy) / sh)) / k


## CPU-Spiegel von atmo_scatter: {"I": Vector3 Einstreuung, "T": Vector3 Transmission, "tau": Vector3}.
## h = Kamerahöhe über NN, r = Weltvektor Kamera → Punkt, sun_dir/sun_col wie update().
static func scatter(h: float, r: Vector3, sun_dir: Vector3, sun_col: Color, oc: float) -> Dictionary:
	var p := params(oc)
	var mie: Vector4 = p.mie
	var d := r.length()
	var tm := mie.x * column(h, r.y, d, mie.y) + mie.z * column(h, r.y, d, mie.w)
	var tr: Vector3 = (p.ray as Vector3) * column(h, r.y, d, RAYLEIGH_H)
	var tau := tr + Vector3.ONE * tm
	var t := Vector3(exp(-tau.x), exp(-tau.y), exp(-tau.z))
	var mu := r.normalized().dot(sun_dir) if d > 0.001 else 0.0
	var g: float = p.g
	var pm := (1.0 - g * g) / pow(maxf(1.0 + g * g - 2.0 * g * mu, 1e-4), 1.5)
	var pr := 0.75 * (1.0 + mu * mu)
	var amb: Color = p.amb
	var sc := Vector3(sun_col.r, sun_col.g, sun_col.b)
	var av := Vector3(amb.r, amb.g, amb.b)
	var lm := sc * (pm * SUN_MIE) + av
	var lr := sc * (pr * SUN_RAY) + av
	var linf := (tr * lr + lm * tm) / Vector3(maxf(tau.x, 1e-7), maxf(tau.y, 1e-7), maxf(tau.z, 1e-7))
	return {"I": linf * (Vector3.ONE - t), "T": t, "tau": tau}


## Anteil Dunst (0..1, Godot-Mischfaktor wie im Shader: 1 − T grün) über die Strecke r.
static func fog_amount(h: float, r: Vector3, oc: float) -> float:
	var s := scatter(h, r, Vector3.UP, Color.WHITE, oc)
	return 1.0 - (s.T as Vector3).y


## Godots Tiefennebel für Materialien ohne eigenes Include: Dichte = mittlere Extinktion (grün) entlang
## eines typischen Blicks (GODOT_FOG_PATH, am Boden waagerecht, in der Luft schräg bis zum Boden),
## Farbe = Einstreuung quer zur Sonne (isotroper Teil), Sonnenhof über fog_sun_scatter.
static func apply_environment_fog(env: Environment, cam_h: float, agl: float, sun_dir: Vector3, sun_col: Color,
		oc: float) -> void:
	if env == null:
		return
	var dy := -minf(maxf(agl, 0.0), GODOT_FOG_PATH * 0.7)
	var horiz := sqrt(maxf(GODOT_FOG_PATH * GODOT_FOG_PATH - dy * dy, 1.0))
	var side := sun_dir.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var r := side * horiz + Vector3(0, dy, 0)
	var s := scatter(cam_h, r, sun_dir, sun_col, oc)
	var tau: Vector3 = s.tau
	var a := 1.0 - (s.T as Vector3).y
	var i: Vector3 = s.I / maxf(a, 1e-4)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = tau.y / GODOT_FOG_PATH
	env.fog_light_color = Color(i.x, i.y, i.z).linear_to_srgb()
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = GODOT_SUN_SCATTER * (1.0 - 0.7 * oc)
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.fog_height_density = 0.0
	last["godot_density"] = env.fog_density
	last["godot_color"] = env.fog_light_color


## Mittlere Geländefarbe im Licht (linear) für den Himmel unter dem Horizont; sun_scale = Sonne relativ zu klar.
static func ground_far(sun_scale: float, oc: float) -> Color:
	var k := 0.7 * sun_scale + 0.3 * lerpf(1.0, 1.2, oc)
	return Color(GROUND_FAR.r * k, GROUND_FAR.g * k, GROUND_FAR.b * k)


## Zustand für den F8-Bericht (TerrainWorld füllt: bake, shadow_dist, clouds, hex)
static var status := {}


## Zeile „Atmosphäre/Schatten wirksam“ im F8-Bericht.
static func describe() -> String:
	if last.is_empty():
		return "nicht aktiv (kein Gelände)"
	var cam: Vector4 = last.get(&"atmo_cam", Vector4.ZERO)
	var d := float(last.get("godot_density", 0.0))
	var f2 := fog_amount(cam.y, Vector3(2000, 0, 0), cam.w) * 100.0
	var f10 := fog_amount(cam.y, Vector3(10000, 0, 0), cam.w) * 100.0
	return "Dunst auf %.0f m: 2 km %.0f %%, 10 km %.0f %% (Godot-Nebel %.1f·10⁻⁵/m), Hügelschatten %s, Schatten %s %.0f m, Wolkenschatten %s, Hex-Tiling %s" % [
		cam.y, f2, f10, d * 1e5, "an" if status.get("bake", false) else "aus", GraphicsQuality.shadows,
		float(status.get("shadow_dist", 0.0)), String(status.get("clouds", "aus")), String(status.get("hex", "aus"))]
