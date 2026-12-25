extends SceneTree
## KI-Mitspieler (docs/ki_mitspieler_plan.md): Bilder für docs/screens_ki/.
##   MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/screenshot_ki.gd -- <out_dir> [1,2,…]
## Echte Partie (Szenario „Partie“, Start im Anbau). Für die Bilder werden die Figuren an ihr Sim-Ziel gestellt
## (CrewFigures.snap_all) – im Spiel gehen sie dorthin; das zeigen die Tests (test_crew_match).
##  1 anbau_personen     – Büro-Anbau: Personen an Pulten, am Lagetisch, an der Einsatztafel
##  2 sprechzettel       – Nachschub am Pult mit Sprechzettel (Fach-Zeile mit Grund der Rollen-KI)
##  3 lagebesprechung    – Glocke: alle Rolleninhaber am Lagetisch, Stimmkarten, Zeilen
##  4 bereitschaft       – Bereitschaftsrotte an der Maschine auf dem Vorfeld
##  5 ansprechen         – Ansprechen-Menü („Komm mit / Hilf hier / Vertritt mich“)
##  6 steckbrett         – Namensschilder der KI-Personen am Steckbrett

var out_dir := "user://"
var only := PackedStringArray()
var cam: Camera3D
var g: Game


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		only = a[1].split(",")
	_run.call_deferred()


func _want(n: String) -> bool:
	return only.is_empty() or only.has(n)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	var img := root.get_texture().get_image()
	var p := out_dir.path_join("ki_%s.png" % name)
	img.save_png(p)
	print("gespeichert: ", p, " nach ", Time.get_ticks_msec() / 1000.0, " s")


func _look(from: Vector3, at: Vector3, fov := 62.0) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.fov = fov
	cam.make_current()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.scenario_kind = Game.SCENARIO_MATCH
	Game.match_start_in_hall = true
	g = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(30)
	for lc in root.find_children("*", "LoadCover", true, false):
		lc.queue_free()
	var m := g.m4
	if m == null or m.post == null or m.crewmates == null:
		push_error("keine Partie/Kameraden")
		quit(1)
		return
	var gs := m.post
	var ro := m.crewmates
	var cf := gs.crew_figures
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	var h = g.get("hud")
	if h is CanvasLayer:
		(h as CanvasLayer).visible = false
	# Partie 4 min laufen lassen (Personen verteilen sich), dann Figuren aufs Ziel stellen
	m.clock.advance_steps(240)
	await _frames(5)
	cf.snap_all()
	gs.update_figures()
	var B := Nations.BLUE
	if _want("1"):
		_look(gs.to_global(Vector3(-6.8, 1.75, 10.2)), gs.to_global(Vector3(1.5, 0.9, 16.5)), 68.0)
		await _shot("1_anbau_personen")
	if _want("2"):
		# wer gerade (laut Sim) am Pult der Schreibstube sitzt – Inhaber oder Vertreter; sonst den Inhaber hinsetzen
		var sup := ro.seated_at(B, Workplaces.SUPPLY)
		if sup == null:
			sup = ro.holder(B, RoleService.Role.SUPPLY)
			ro._put(sup, CrewMind.ACT_DESK, CrewSpots.desk_spot(Workplaces.SUPPLY), SimClock.now_s(), SimClock.now_s() + 90.0, 0.0)
			await _frames(3)
			cf.snap_all()
			gs.update_figures()
		for p in ro.persons(B):
			ro.bubbles.erase(B * 100000 + p.id)
		ro._say(sup, &"desk_decision", {what = CommandText.verb(&"dispatch_convoy"), reason = "Tanklager wird knapp"}, SimClock.now_s())
		var chair := CrewSpots.transform_of(CrewSpots.desk_spot(Workplaces.SUPPLY)).origin
		_look(gs.to_global(chair + Vector3(3.2, 1.7, 1.6)), gs.to_global(chair + Vector3(-0.4, 1.2, 0)), 55.0)
		await _shot("2_sprechzettel")
	if _want("3"):
		m.council.propose(0, B, Council.Topic.RESEARCH, RoleCommand.make(&"choose_research", {node_id = &"high_octane"}))
		await _frames(2)
		m.clock.advance_steps(2)
		await _frames(3)
		cf.snap_all()
		gs.update_figures()
		gs.update_vote_cards()
		for p in ro.persons(B):
			ro.bubbles.erase(B * 100000 + p.id)
		var vr := ro.holder(B, RoleService.Role.RECON)
		ro._say(vr, &"vote", {choice = &"ja", reason = "Forschung bringt uns weiter"}, SimClock.now_s())
		_look(gs.to_global(Workplaces.TABLE_POS + Vector3(-3.6, 1.2, -2.6)), gs.to_global(Workplaces.TABLE_POS + Vector3(0, 0.1, 0.3)), 60.0)
		await _shot("3_lagebesprechung")
	if _want("4"):
		var sb: Persona = null
		for p in ro.persons(B):
			if p.activity == CrewMind.ACT_STANDBY:
				sb = p
		if sb != null:
			var fig := cf.figure_of(sb.id)
			ro._say(sb, &"chat", {}, SimClock.now_s())
			await _frames(2)
			var fp := fig.global_position
			_look(fp + Vector3(5.5, 2.2, 4.0), fp + Vector3(0, 1.1, 0), 55.0)
			await _shot("4_bereitschaft")
	if _want("5"):
		var pil: Persona = null
		for p in ro.persons(B):
			if CrewSpots.in_annex(p.spot) and p.status == Persona.Status.ACTIVE and (pil == null or p.post == Persona.Post.PILOT):
				pil = p
		if pil != null:
			var fig := cf.figure_of(pil.id)
			var fp := fig.global_position
			_look(fp + gs.global_transform.basis * Vector3(1.8, 1.6, -2.2), fp + Vector3(0, 1.2, 0), 60.0)
			if h is CanvasLayer:
				(h as CanvasLayer).visible = false
			CrewTalkMenu.open_for(root, B, pil.id, m.peer)
			await _shot("5_ansprechen")
			if CrewTalkMenu.current != null:
				CrewTalkMenu.current.close()
	if _want("6"):
		gs.peg_board.refresh()
		var pb := gs.peg_board as Node3D
		_look(pb.to_global(Vector3(0.6, 1.5, 1.6)), pb.to_global(Vector3(0.6, 1.25, 0)), 50.0)
		await _shot("6_steckbrett")
	quit(0)
