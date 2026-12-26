extends SceneTree
## Piloten-Karriere: Bilder für docs/screens_karriere/.
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/screenshot_karriere.gd -- <out_dir>
## Echte Partie (Start im Anbau). Für die Bilder werden Fälle über CareerService gesetzt (Gefallener, Gefangener,
## Vermisster) und ein Chronik-Eintrag einer früheren Partie angelegt (eigene Testdatei, nicht die Spielerdatei).
##  1 ehrentafel        – Ehrentafel an der Hallenwand im Anbau (diese Partie + frühere Partien)
##  2 anbau_ehrentafel  – Anbau mit Lagetisch und Ehrentafel über den Regalen
##  3 funk              – Meldungsfeld: Bergung, Gefangenschaft, Ass im Funk, Fähigkeit gelernt

var out_dir := "user://"
var cam: Camera3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("karriere_%s.png" % name)
	img.save_png(p)
	print("gespeichert: ", p)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	HonorRoll.path = "user://screens_ehrentafel.cfg"
	if FileAccess.file_exists(HonorRoll.path):
		DirAccess.remove_absolute(HonorRoll.path)
	HonorRoll.append([{name = "Oberleutnant Magnar Fjornak", fate = "gefallen", sorties = 4, kills = 2},
		{name = "Leutnant Ivar Skaldt", fate = "gefangen", sorties = 2, kills = 0}], "2026-12-24")
	Game.scenario_kind = Game.SCENARIO_MATCH
	Game.match_start_in_hall = true
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(30)
	for lc in root.find_children("*", "LoadCover", true, false):
		lc.queue_free()
	var m := g.m4
	var cs := m.career
	var gs := m.post
	var B := Nations.BLUE
	cam = Camera3D.new()
	root.add_child(cam)
	m.clock.advance_steps(120)
	# Fälle: ein Gefallener, ein Gefangener, ein Vermisster
	var ids: Array = m.crewmates.fleet_ids[B]
	var r1 := cs.record_of(m.crewmates.pilot_of(B, ids[0]))
	r1.sorties = 3
	r1.kills = 1
	cs._kia(r1, SimClock.now_s(), "abgeschossen")
	var r2 := cs.record_of(m.crewmates.pilot_of(B, ids[1 % ids.size()]) if ids.size() > 1 else m.crewmates.holder(B, RoleService.Role.FIELD))
	r2.sorties = 2
	cs._capture(r2, Nations.RED, SimClock.now_s())
	var r3 := cs.record_of(m.crewmates.holder(B, RoleService.Role.RECON))
	cs.report_down(r3, Vector3(0, 0, 0))
	m.clock.advance_steps(2)
	var hb := gs.find_child("Ehrentafel", true, false) as HonorBoard
	hb.refresh()
	var h = g.get("hud")
	if h is CanvasLayer:
		(h as CanvasLayer).visible = false
	cam.make_current()
	cam.global_position = hb.to_global(Vector3(0.2, -0.35, 2.2))
	cam.look_at(hb.to_global(Vector3(0, 0, 0)), Vector3.UP)
	cam.fov = 50.0
	await _shot("1_ehrentafel")
	cam.global_position = gs.to_global(Vector3(3.5, 1.7, 17.5))
	cam.look_at(gs.to_global(Vector3(-4.5, 1.6, 9.4)), Vector3.UP)
	cam.fov = 66.0
	await _shot("2_anbau_ehrentafel")
	# Meldungsfeld (Flug-HUD) mit Funkzeilen der Karriere
	if h is CanvasLayer:
		(h as CanvasLayer).visible = true
	for t in ["Funk: %s ist abgesprungen – Bergungswagen fährt los" % r3.display_name,
			"Funk: %s ist in Gefangenschaft geraten" % r2.display_name,
			"Funk: Ein gefangener Feindpilot hat beim Verhör geredet – neues Ziel auf dem Lagetisch",
			"Funk: Achtung: das Ass Hptm. Varenti ist in der Luft",
			"Funk: Lt. Haldmar hat dazugelernt: Beobachtung"]:
		m._feed(t, &"career")
	var pl: Aircraft = g.player_aircraft
	cam.global_position = pl.global_position + Vector3(-9, 4, 12)
	cam.look_at(pl.global_position + Vector3(0, 1, 0), Vector3.UP)
	await _shot("3_funk")
	DirAccess.remove_absolute(HonorRoll.path)
	quit(0)
