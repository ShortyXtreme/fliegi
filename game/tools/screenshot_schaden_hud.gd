extends SceneTree
## Schadensmodell P8: Sichtprüfung der Schadensskizze mit Bauteilen und Systemlampen (Arcade)
## sowie der Zonen-Skizze (Realistisch).
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 900x420 --script res://tools/screenshot_schaden_hud.gd -- <ausgabeordner>

var out := "res://../docs/screens_schaden"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	_run.call_deferred()


func _run() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.32, 0.38, 0.45)
	bg.size = Vector2(900, 420)
	root.add_child(bg)
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"), false)
	root.add_child(a)
	a.place(Transform3D(Basis(), Vector3(0, 1500, 0)), 100.0, 0.8, false)
	var dm := a.damage
	dm.detach_part(dm.layout.idx(&"wingtip_L"))
	dm.detach_part(dm.layout.idx(&"elevator_R"))
	dm._hole(dm.layout.idx(&"wing_root_R"), 0.25)
	dm._spar(dm.layout.idx(&"wing_outer_R"), 30.0)
	dm._hole(dm.layout.idx(&"fus_rear"), 0.3)
	dm.coolant_leak = 0.3
	dm.oil_leak = 0.1
	dm.sys_hp[DamageLayout.Sys.CABLE_YAW] = 0.0
	dm._sync_facade()
	var panels := []
	for k in 2:
		var p := WeaponPanel.new()
		p.position = Vector2(40 + k * 440, 60)
		p.scale = Vector2(1.2, 1.2)
		root.add_child(p)
		p.set_data(WeaponPanel.gather(a, k == 1), 0.0)
		panels.append(p)
	for i in 8:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join("hud_skizze_arcade_realistisch.png"))
	print("Screenshot hud_skizze_arcade_realistisch")
	quit()
