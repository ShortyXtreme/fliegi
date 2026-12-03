extends SceneTree
## M3.16 (Durchsicht S13): Beenden über das Pausenmenü prüfen. Hauptszene, ein paar Sekunden
## Flug/Boden, dann Pausenmenü › Beenden › „Ja, beenden“ (wie mit dem Pad). Exit-Code 0 = sauber.
##   godot --headless --path . --script res://tests/diag/quit_diag.gd [-- --alt] [-- --lambda]
## --alt:    alter Weg (get_tree().quit() ohne AppShutdown) zum Vergleich.
## --lambda: zusätzlich ein Lambda an CombatEvents.bus() hängen (kleinster Nachbau des Abbruchs).

var g: Game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var ua := OS.get_cmdline_user_args()
	g = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(180)
	if "--lambda" in ua:
		var n := [0]
		CombatEvents.bus().shot_fired.connect(func(_s, _g, _i): n[0] += 1)
	g.open_pause_menu()
	await process_frame
	var m: GameMenu = g.pause_menu
	if "--alt" in ua:
		m.quit_action = func(): quit()
	m.ask_confirm("quit")
	print("Rückfrage: %s, Fokus %s" % [m.page, m.list.current_id()])
	m._on_activated("confirm_yes")
	print("Beenden angefordert (%s)" % ("alt" if "--alt" in ua else "AppShutdown"))
