extends SceneTree
## M4: Partie-Selbsttest von der Kommandozeile (headless, Zeitraffer, fester Seed).
##   godot --headless --path . --script res://tools/match_selftest.gd -- [--seed=1] [--tempo=schnell]
##         [--zeitlimit=75] [--zweimal]
## --zweimal: zwei Läufe mit gleichem Seed, Log-Hash muss gleich sein. Exit 0 = grün.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {seed = 1, tempo = "schnell", limit_min = 75.0}
	var twice := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			opts.seed = int(a.substr(7))
		elif a.begins_with("--tempo="):
			opts.tempo = a.substr(8)
		elif a.begins_with("--zeitlimit="):
			opts.limit_min = float(a.substr(12))
		elif a == "--zweimal":
			twice = true
	InputBindings.setup()
	var r1: Dictionary = await MatchSelftest.run(self, opts)
	var c1 := MatchSelftest.check(r1)
	print("Partie-Selbsttest 1: ", c1[1])
	var ok: bool = c1[0]
	if twice:
		var r2: Dictionary = await MatchSelftest.run(self, opts)
		var c2 := MatchSelftest.check(r2)
		print("Partie-Selbsttest 2: ", c2[1])
		var same: bool = r1.hash == r2.hash
		print("Determinismus: Hash %d / %d – %s" % [r1.hash, r2.hash, "gleich" if same else "VERSCHIEDEN"])
		ok = ok and c2[0] and same
	print("ERGEBNIS: ", "GRÜN" if ok else "ROT")
	AppShutdown.release_statics()
	quit(0 if ok else 1)
