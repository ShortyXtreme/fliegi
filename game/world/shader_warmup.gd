class_name ShaderWarmup
extends Node3D
## M3.17 (Ruckler: in allen Testberichten Minimum ≈ 40 fps bei 140 fps im Mittel): Shader und
## Render-Pipelines von Effekten, die erst mitten im Spiel zum ersten Mal sichtbar werden
## (Rauch, Flammen, Dampf, Explosion mit Krater-Decal und Licht, Wasserfontäne, Treffer-Funken,
## Staub, Fallschirm mit Pilot, Abstellplatz-Marke; M4.11: Blechfetzen und verbranntes Wrack), vorab einmal zeichnen. Ohne Vorwärmen kompiliert
## der Treiber sie im ersten Bild, in dem sie zu sehen sind – eine Einzelbild-Spitze.
##
## Ablauf: beim Spielstart ein Knoten FRAMES Bilder lang 6 m vor der Kamera, winzig skaliert
## (SCALE), danach weg. Pipelines hängen nicht von der Größe ab. Tonquellen werden sofort gestoppt.
## Headless: nichts. Pipeline-Zählung vorher/nachher in compiled (Diagnose, Log).

const FRAMES := 4
const SCALE := 0.02
const DIST := 6.0

var cam: Camera3D
var _left := FRAMES
var _p0 := 0
## Pipelines, die das Vorwärmen ausgelöst hat (Diagnose).
var compiled := 0
var _wfx: Node


## wreck_source: ein Flugzeug (AircraftVisual.model_root), dessen Kopie als Wrack vorgewärmt wird.
static func run(parent: Node, camera: Camera3D, weapon_fx: Node = null, wreck_source: Aircraft = null) -> ShaderWarmup:
	if DisplayServer.get_name() == "headless" or parent == null or camera == null:
		return null
	var w := ShaderWarmup.new()
	w.name = "ShaderWarmup"
	w.cam = camera
	w.top_level = true
	parent.add_child(w)
	w._build(weapon_fx)
	w._build_wreck(wreck_source)
	return w


## M4.11: Aufschlag mit Trümmern – Blechfetzen und die verbrannte Haut sind eigene Pipelines
## (gemessen: +7 und +2 beim ersten Absturz).
func _build_wreck(source: Aircraft) -> void:
	WreckLook.scatter(self, global_position, true, 5, 6)
	if source == null or source.visual == null or source.visual.model_root == null:
		return
	var model := source.visual.model_root.duplicate() as Node3D
	add_child(model)
	model.position = Vector3(0.0, 0.3, 0.0)
	WreckLook.apply(model, true, 5)


func _build(weapon_fx: Node) -> void:
	_p0 = FrameProbe.pipelines()
	var items: Array[Node3D] = []
	items.append(DamageFx.make_smoke(true))
	items.append(DamageFx.make_smoke(false))
	items.append(DamageFx.make_flame())
	items.append(DamageFx.make_vapor())
	var crash := CrashFx.new()
	crash.set_process(false)
	items.append(crash)
	var water := CrashFx.new()
	water.set_process(false)
	items.append(water)
	var chute := Parachute.new()
	chute.set_physics_process(false)
	items.append(chute)
	var mk := ParkingGuide.build_marker()
	mk.top_level = false
	items.append(mk)
	# Schadensmodell P5: Lochshader der Flugzeughaut (erste Kopie entsteht beim ersten Treffer)
	var hole := MeshInstance3D.new()
	hole.mesh = BoxMesh.new()
	hole.material_override = HoleSkin.warmup_material()
	items.append(hole)
	# Grafik G9: Lack-Shader der intakten Haut
	var paint := MeshInstance3D.new()
	paint.mesh = BoxMesh.new()
	var pm := ShaderMaterial.new()
	pm.shader = AircraftPaint.SHADER
	pm.set_shader_parameter(&"noise_tex", WeatherNoise.texture())
	paint.material_override = pm
	items.append(paint)
	for sh: Shader in [WeatherMaterials.PROP, WeatherMaterials.SURFACE]:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		var wm := ShaderMaterial.new()
		wm.shader = sh
		wm.set_shader_parameter(&"noise_tex", WeatherNoise.texture())
		box.material_override = wm
		items.append(box)
	var k := 0
	for n in items:
		add_child(n)
		n.position = Vector3((k % 4 - 1.5) * 0.15, (k / 4 - 0.5) * 0.15, 0.0)
		if n is GPUParticles3D:
			(n as GPUParticles3D).emitting = true
		k += 1
	crash._build(true)
	water._build_water()
	chute._build_visual()
	chute._apply_open(1.0)
	for n in find_children("*", "AudioStreamPlayer3D", true, false):
		(n as AudioStreamPlayer3D).stop()
		(n as AudioStreamPlayer3D).volume_db = -80.0
	for n in find_children("*", "OmniLight3D", true, false):
		(n as OmniLight3D).light_energy = 0.01
	_wfx = weapon_fx
	_place()


func _place() -> void:
	if cam == null or not is_instance_valid(cam):
		return
	global_transform = Transform3D(cam.global_basis.scaled(Vector3.ONE * SCALE),
		cam.global_position - cam.global_basis.z * DIST)


func _process(_dt: float) -> void:
	_place()
	# Treffer-Funken und Staub der Waffen-Effekte (Pools existieren schon, nur noch nie gezeigt),
	# im zweiten Bild, wenn die Kamera steht
	if _left == FRAMES - 1 and _wfx != null and is_instance_valid(_wfx) and _wfx.has_method("on_impact"):
		var p := cam.global_position - cam.global_basis.z * (DIST * 4.0)
		_wfx.on_impact(0, p, -cam.global_basis.z, ProjectileSystem.Impact.TARGET, null, 0)
		_wfx.on_impact(0, p, -cam.global_basis.z, ProjectileSystem.Impact.GROUND, null, 0)
	_left -= 1
	if _left <= 0:
		compiled = FrameProbe.pipelines() - _p0
		print("Vorwärmen: %d Pipelines in %d Bildern" % [compiled, FRAMES])
		queue_free()
