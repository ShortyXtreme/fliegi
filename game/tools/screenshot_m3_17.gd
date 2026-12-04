extends SceneTree
## M3.17-Screenshots (Feedback M3.16, Gruppe B): Fallschirm mit Pilot (Fallschirmkamera) und
## Abstellplatz-Marke nach der Landung (Cockpit/Verfolger mit HUD).
## xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##   --resolution 960x540 --script res://tools/screenshot_m3_17.gd -- <out_dir> <modus>
## Modus: fallschirm, abstellplatz. Vegetation aus (schneller im Software-Renderer).

var out_dir := "user://"
var mode := "fallschirm"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		mode = args[1]
	_run.call_deferred()


func _shot(n: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(out_dir.path_join(n + ".png"))
	print("Screenshot ", out_dir.path_join(n + ".png"))


func _run() -> void:
	Game.wind_override = "aus"
	Vegetation.override_level = 0
	var game: Game = load("res://world/main.tscn").instantiate()
	root.add_child(game)
	for i in 30:
		await physics_frame
	var a := game.player_aircraft
	match mode:
		"fallschirm":
			var p := a.global_position + Vector3(300, 0, -300)
			p.y = WorldGround.height_at(p.x, p.z) + 400.0
			a.place(Transform3D(Basis.looking_at(Vector3(1, 0, -1), Vector3.UP), p), 70.0, 0.6)
			game.player.reset_state(0.6, false)
			for i in 10:
				await physics_frame
			a.damage.eject(true)
			for i in 360:
				await physics_frame
			for i in 10:
				await process_frame
			await _shot("m3_17_fallschirm")
		"abstellplatz":
			# Nach der Landung: Marke 90 m links hinten (wie Bericht 13-20-34)
			var gh = game.hud.ground_hud
			var fwd := -a.global_basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			var left := Vector3.UP.cross(fwd).normalized()
			gh.parking_target = a.global_position + left * 70.0 - fwd * 40.0
			gh.has_parking_target = true
			for i in 20:
				await process_frame
			await _shot("m3_17_abstellplatz_seitlich")
			gh.parking_target = a.global_position + fwd * 80.0 + left * 15.0
			for i in 20:
				await process_frame
			await _shot("m3_17_abstellplatz_voraus")
	quit(0)
