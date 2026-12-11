extends SceneTree
## Erzeugt die Höhenkarte der Prototyp-Karte (Paket 12) und speichert sie als Ressource.
## Aufruf (aus game/): godot --headless --path . --script res://tools/build_terrain.gd [-- seed]
## M4 (Paket W5): danach legt MapPlanner Standorte (TerrainData.sites) und Straßengraph
## (TerrainData.roads) an. Mit `-- --nur-karte` wird nur das vorhandene Gelände neu beplant
## (Höhen bleiben bitgleich).

const OUT := "res://world/terrain/data/terrain_main.res"


func _initialize() -> void:
	var s := 1916
	var args := OS.get_cmdline_user_args()
	var only_map := args.has("--nur-karte")
	for a in args:
		if a.is_valid_int():
			s = int(a)
	var t0 := Time.get_ticks_msec()
	var td: TerrainData
	if only_map:
		td = (load(OUT) as TerrainData).duplicate()
	else:
		var gen := TerrainGenerator.new(s)
		td = gen.build()
	print("Gelände fertig nach %.1f s, plane Standorte und Straßen …" % [(Time.get_ticks_msec() - t0) / 1000.0])
	for line in MapPlanner.plan(td):
		print("  ", line)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var err := ResourceSaver.save(td, OUT, ResourceSaver.FLAG_COMPRESS)
	var size := FileAccess.get_file_as_bytes(OUT).size()
	print("Gelände (Seed %d) in %.1f s erzeugt: %s, %.1f MB, Fehler %d" % [s, (Time.get_ticks_msec() - t0) / 1000.0, OUT, size / 1048576.0, err])
	for a in td.airfields:
		print("  Flugplatz %s: %s" % [a.name, a.center])
	for t in td.targets:
		print("  Ziel %s: %s" % [t.name, t.pos])
	if OS.has_environment("TERRAIN_PREVIEW"):
		_preview(td, OS.get_environment("TERRAIN_PREVIEW"))
	quit(0 if err == OK else 1)


## Übersichtsbild (Schummerung + Maske) zur Kontrolle.
func _preview(td: TerrainData, path: String) -> void:
	var hs := td.decode_heights()
	var mask := td.decode_mask()
	var n := td.samples
	var r := 1024
	var img := Image.create(r, r, false, Image.FORMAT_RGB8)
	var step := (n - 1) / r
	for j in r:
		for i in r:
			var gi := clampi(i * step, 1, n - 2)
			var gj := clampi(j * step, 1, n - 2)
			var h := hs[gj * n + gi]
			var shade := clampf(0.75 + (hs[gj * n + gi - 1] - hs[gj * n + gi + 1]) * 0.03 + (hs[(gj - 1) * n + gi] - hs[(gj + 1) * n + gi]) * 0.03, 0.2, 1.3)
			var m := mask.get_pixel(i, j)
			var c := Color(0.45, 0.6, 0.3).lerp(Color(0.75, 0.68, 0.4), m.a * 0.6)
			c = c.lerp(Color(0.15, 0.3, 0.12), m.r).lerp(Color(0.2, 0.35, 0.6), m.b).lerp(Color(0.8, 0.8, 0.8), m.g)
			c = c.lerp(Color(0.6, 0.55, 0.5), clampf((h - 450.0) / 400.0, 0.0, 1.0))
			img.set_pixel(i, j, c * shade)
	# M4: Straßen (Straße weiß, Feldweg gelb, Brücke rot, Furt blau) und Standorte
	var roads: Dictionary = td.roads
	if not roads.is_empty():
		var nd: PackedVector3Array = roads.nodes
		var cols := [Color(1, 1, 1), Color(1, 0.9, 0.3), Color(1, 0.1, 0.1), Color(0.1, 0.4, 1)]
		for e in roads.edges:
			var a: Vector3 = nd[int(e.a)]
			var b: Vector3 = nd[int(e.b)]
			var steps := int(a.distance_to(b) / (td.size_m / r)) + 2
			for k in steps + 1:
				var p := a.lerp(b, float(k) / steps)
				var px := int((p.x + td.size_m * 0.5) / td.size_m * r)
				var pz := int((p.z + td.size_m * 0.5) / td.size_m * r)
				for dd in ([Vector2i(0, 0)] if int(e.kind) < 2 else [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]):
					if px + dd.x >= 0 and pz + dd.y >= 0 and px + dd.x < r and pz + dd.y < r:
						img.set_pixel(px + dd.x, pz + dd.y, cols[int(e.kind)])
	for st in td.sites:
		var p: Vector3 = st.pos
		var px := int((p.x + td.size_m * 0.5) / td.size_m * r)
		var pz := int((p.z + td.size_m * 0.5) / td.size_m * r)
		var c := Color(0.2, 0.5, 1.0) if int(st.nation) == Nations.BLUE else Color(1.0, 0.3, 0.2)
		for dj in range(-2, 3):
			for di in range(-2, 3):
				if px + di >= 0 and pz + dj >= 0 and px + di < r and pz + dj < r:
					img.set_pixel(px + di, pz + dj, c)
	img.save_png(path)
