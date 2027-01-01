extends SceneTree
## Grafik-Schritt 2: Übersetzt die Welt-Shader einmal im echten Renderer (xvfb/OpenGL) und meldet Fehler.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 320x180 --script res://tools/shader_check.gd
## Headless werden Shader nicht übersetzt – darum dieser kurze Lauf (≈ 10 s).

const SHADERS := [
	"res://world/terrain/terrain.gdshader",
	"res://world/terrain/terrain_far.gdshader",
	"res://world/terrain/water.gdshader",
	"res://world/terrain/ground_decal.gdshader",
	"res://world/terrain/ground_flat.gdshader",
	"res://world/terrain/wood.gdshader",
	"res://world/terrain/sky_hdri.gdshader",
	"res://world/vegetation/tree.gdshader",
	"res://world/vegetation/tree_far.gdshader",
	"res://world/vegetation/grass.gdshader",
	"res://world/structures/berm.gdshader",
	# Grafik „Normal Mapping“
	"res://world/materials/surface.gdshader",
	"res://world/materials/prop_weather.gdshader",
	"res://world/materials/tyre.gdshader",
	"res://world/materials/apron.gdshader",
	# Grafik „Clear Coat“
	"res://world/materials/glass.gdshader",
	"res://world/materials/contact_shadow.gdshader",
	"res://vehicles/aircraft/materials/aircraft_skin.gdshader",
	"res://vehicles/aircraft/damage/hole_skin.gdshader",
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var root3 := Node3D.new()
	root.add_child(root3)
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.position = Vector3(0, 2, 6)
	var env := Environment.new()
	var sky := Sky.new()
	var we := WorldEnvironment.new()
	we.environment = env
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	root3.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root3.add_child(sun)
	var x := -4.0
	for p in SHADERS:
		var sh: Shader = load(p)
		var m := ShaderMaterial.new()
		m.shader = sh
		if sh.get_mode() == Shader.MODE_SKY:
			sky.sky_material = m
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.material_override = m
		mi.position = Vector3(x, 0, 0)
		x += 1.0
		root3.add_child(mi)
	for i in 4:
		await process_frame
	print("shader_check: fertig")
	quit(0)
