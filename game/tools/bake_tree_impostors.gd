extends SceneTree
## Grafik G8: Bildkarten (Impostoren) der Bäume backen – je Art drei Blickhöhen, unbeleuchtet (Farbe mit
## Selbstverschattung, Alpha). Nach Änderungen an VegetationMeshes oder am Blatt-Atlas neu aufrufen:
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 320x180 --script res://tools/bake_tree_impostors.gd

const SS := 2   # Überabtastung

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
void fragment() {
	vec3 col = COLOR.rgb * 1.6;
	if (UV2.x > 0.5) {
		vec4 t = texture(leaf_tex, UV);
		if (t.a < 0.5) discard;
		col = t.rgb * COLOR.rgb;
	}
	ALBEDO = col;
}
"""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cell := VegetationMeshes.IMPOSTOR_CELL
	var cols := VegetationMeshes.IMPOSTOR_ELEV.size()
	var ns := VegetationGen.SPECIES.size()
	var atlas := Image.create(cell * cols, cell * ns, false, Image.FORMAT_RGBA8)
	var vp := SubViewport.new()
	vp.size = Vector2i(cell * SS, cell * SS)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("leaf_tex", load(VegetationMeshes.LEAF_TEX))
	var mi := MeshInstance3D.new()
	mi.material_override = mat
	vp.add_child(mi)
	for sp in ns:
		mi.mesh = VegetationMeshes.mesh(sp, 0)
		var f := VegetationMeshes.impostor_frame(sp)
		cam.size = f.x
		for k in cols:
			var el := deg_to_rad(float(VegetationMeshes.IMPOSTOR_ELEV[k]))
			var centre := Vector3(0, f.y, 0)
			cam.position = centre + Vector3(0, sin(el), cos(el)) * 60.0
			cam.look_at(centre, Vector3.UP)
			# von oben ist die Karte so hoch wie breit (Shader): Bild entsprechend füllen
			for i in 4:
				await process_frame
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(cell, cell, Image.INTERPOLATE_LANCZOS)
			atlas.blit_rect(img, Rect2i(0, 0, cell, cell), Vector2i(k * cell, sp * cell))
	atlas.fix_alpha_edges()
	var path := ProjectSettings.globalize_path(VegetationMeshes.IMPOSTOR_TEX)
	atlas.save_webp(path, true, 0.92)
	atlas.save_png("/tmp/impostor_atlas.png")
	print("Impostor-Atlas ", path, " ", atlas.get_size())
	quit(0)
