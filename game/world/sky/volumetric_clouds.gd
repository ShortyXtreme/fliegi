class_name VolumetricClouds
extends Node
## Wolken-Prototyp (Grafik G6, 1 Tag): Sunshine Clouds 2 (Bonkahe, MIT, game/addons/SunshineClouds2)
## als CompositorEffect, gefüttert mit einer eigenen, deterministischen Wetterkarte (CloudWeatherMap).
## Einstellung „Wolken: Volumetrisch (Test)“; Standard bleibt „Einfach“ (Wolken im Himmels-Shader).
##
## Statt des Plugin-Treibers (SunshineCloudsDriverGD, summiert Wind × delta je Bild → je Rechner
## verschieden) setzt dieser Knoten alle Lagen direkt aus Weather.time und Seed:
##  - Maske (extra_large_used_as_mask): Alpha = Wolkendichte der Wetterkarte, RGB = Farbton (weiß);
##    Mitte der Maske = Kartenmitte + Windversatz, folgt dem Floating Origin (TerrainWorld.origin()).
##  - Rauschschichten groß/mittel/klein: Kartenmitte + Wind × Weather.time × Faktor.
##  - Bedeckung (clouds_coverage) aus Weather.overcast_at.
## Nur Forward+/Mobile mit RenderingDevice; sonst (Compatibility, headless) wird nichts angelegt und der
## einfache Himmel bleibt (supported() = false).

const ADDON_EFFECT := "res://addons/SunshineClouds2/SunshineClouds.gd"
## Im Export im optionalen Paket Flugkern_wolken.pck (Skripte liegen im Hauptpaket)
const ADDON_CURL := "res://addons/SunshineClouds2/NoiseTextures/curl_noise_varied.tga"
## Wolkenuntergrenze/-obergrenze (m über NN; Gelände 0–600 m). Wie der Himmels-Shader: Basis 1.900 m.
const FLOOR := 1900.0
const CEILING := 4200.0
## Auflösung des Raymarch-Durchgangs je Grafikstufe (0 Voll, 1 Halb, 2 Viertel, 3 Achtel)
const RES_SCALE := {"niedrig": 3, "mittel": 2, "hoch": 1}
const MAX_STEPS := {"niedrig": 64, "mittel": 96, "hoch": 160}
const LIGHT_STEPS := {"niedrig": 6, "mittel": 8, "hoch": 12}

var effect: CompositorEffect
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var tw: TerrainWorld
var map: CloudWeatherMap
var _last_light := Vector4.ZERO
var _level := ""


static func supported() -> bool:
	return GraphicsQuality.is_rd_renderer() and DisplayServer.get_name() != "headless" \
		and RenderingServer.get_rendering_device() != null and ResourceLoader.exists(ADDON_EFFECT) \
		and ResourceLoader.exists(ADDON_CURL)


static func create(p_tw: TerrainWorld, p_env: WorldEnvironment, p_sun: DirectionalLight3D) -> VolumetricClouds:
	if not supported():
		return null
	var vc := VolumetricClouds.new()
	vc.name = "VolumetricClouds"
	vc.tw = p_tw
	vc.world_env = p_env
	vc.sun = p_sun
	return vc


func _ready() -> void:
	map = CloudWeatherMap.new(Weather.seed_value)
	var script: Script = load(ADDON_EFFECT)
	effect = script.new()
	effect.set("extra_large_used_as_mask", true)
	effect.set("extra_large_noise_patterns", map.texture)
	effect.set("mask_width_km", CloudWeatherMap.WIDTH / 1000.0)
	effect.set("cloud_floor", FLOOR)
	effect.set("cloud_ceiling", CEILING)
	effect.set("clouds_density", 0.12)
	effect.set("atmospheric_density", 0.35)
	effect.set("use_environment_fog", 1.0)
	effect.set("fog_effect_ground", 0.0)   # Bodennebel macht weiter Godots Tiefennebel
	effect.set("min_step_distance", 120.0)
	effect.set("max_step_distance", 400.0)
	_apply_level()
	var comp := world_env.compositor if world_env.compositor != null else Compositor.new()
	var fx: Array[CompositorEffect] = comp.compositor_effects
	fx.append(effect)
	comp.compositor_effects = fx
	world_env.compositor = comp
	_update(true)


func _exit_tree() -> void:
	if world_env != null and world_env.compositor != null and effect != null:
		var fx: Array[CompositorEffect] = world_env.compositor.compositor_effects
		fx.erase(effect)
		world_env.compositor.compositor_effects = fx
	effect = null


func _apply_level() -> void:
	var lv := GraphicsQuality.override_level
	if lv == "":
		lv = {"smaa": "niedrig", "fsr2_77": "mittel"}.get(GraphicsQuality.aa, "hoch")
	_level = lv
	effect.set("resolution_scale", RES_SCALE.get(lv, 2))
	effect.set("max_step_count", float(MAX_STEPS.get(lv, 96)))
	effect.set("max_lighting_steps", float(LIGHT_STEPS.get(lv, 8)))


func _process(_dt: float) -> void:
	_update(false)


## Alle Lagen aus Weather.time (deterministisch, unabhängig von der Bildrate).
func _update(force: bool) -> void:
	if effect == null or tw == null:
		return
	var t := Weather.time
	var center := tw.origin()   # Szenenlage der Kartenmitte (Floating Origin)
	var drift := CloudWeatherMap.drift(t)
	effect.set("origin_offset", center + Vector3(drift.x, 0.0, drift.y))
	effect.set("large_scale_clouds_position", center + Vector3(drift.x, 0.0, drift.y) * 1.0)
	effect.set("medium_scale_clouds_position", center + Vector3(drift.x, 0.0, drift.y) * 1.3)
	effect.set("detail_clouds_position", center + Vector3(drift.x, t * 0.6, drift.y) * 1.6)
	effect.set("wind_direction", Vector3(drift.x, 0.0, drift.y).normalized() if drift.length() > 1.0 else Vector3(1, 0, 0))
	effect.set("clouds_coverage", CloudWeatherMap.coverage_param(Weather.overcast_at(t)))
	var env := world_env.environment
	if env != null:
		effect.set("sampled_environment_fog_color", env.fog_light_color)
	# Sonne: Richtung + Farbe/Energie (wie SunshineCloudsDriverGD, Übergabe im Render-Thread)
	var d := sun.global_basis.z.normalized()
	var li := Vector4(sun.light_color.r, sun.light_color.g, sun.light_color.b, sun.light_energy)
	if force or li != _last_light:
		_last_light = li
		var dir_data: Array[Vector4] = [Vector4(d.x, d.y, d.z, 12.0), li]
		var empty: Array[Vector4] = []
		RenderingServer.call_on_render_thread(_apply_lights.bind(effect, dir_data, empty))


static func _apply_lights(fx: CompositorEffect, dir_data: Array[Vector4], empty: Array[Vector4]) -> void:
	if fx == null:
		return
	fx.set("directional_lights_data", dir_data)
	fx.set("point_lights_data", empty)
	fx.set("point_effector_data", empty)
	fx.set("lights_updated", true)
