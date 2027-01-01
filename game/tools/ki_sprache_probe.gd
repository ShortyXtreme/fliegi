extends SceneTree
## KI-Sprache: Messung mit dem echten Plugin (docs/ki_sprache_nobodywho.md §3.2). Nicht Teil der Tests.
## godot --headless --path . --script res://tools/ki_sprache_probe.gd -- --ki_sprache_dir=<ordner> [--ki_sprache_cpu]
## Lädt Plugin + erste *.gguf, formuliert einige Kameraden-Zeilen um und bildet freie Befehle ab; druckt Zeiten.

const LINES := [
	[&"answer", "Jawohl, ich komme mit.", "Pilot"],
	[&"deputy_take", "Pult Nachschub ist bei mir, bis Lt. Brandt zurück ist.", "Melder"],
	[&"landed", "Zurück. Die Maschine braucht Sprit.", "Pilot"],
	[&"alarm", "Alarmstart – zu den Maschinen!", "Einsatzleiter"],
	[&"desk_decision", "Fahrbefehl raus: Kolonne zum Flugplatz Nord.", "Nachschub"],
]
const COMMANDS := ["Komm mal mit rüber", "Können Sie mir an der Maschine zur Hand gehen?", "Halten Sie hier die Stellung, ich steige auf", "Singen Sie was"]


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var nw := CrewVoiceNobodyWho.new()
	nw.use_gpu = not OS.get_cmdline_user_args().has("--ki_sprache_cpu")
	var d := CrewVoiceNobodyWho.find_dir()
	var ok: bool = await nw.load_async(d)
	print("KI-Sprache Probe: Ordner „%s“, geladen %s (%s), Ladezeit %d ms" % [d, ok, nw.describe(), nw.load_ms])
	if not ok:
		quit(1)
		return
	for l in LINES:
		var t0 := Time.get_ticks_msec()
		var out: String = await nw.generate(CrewVoice.SYSTEM, CrewVoice.user_prompt(l[0], l[1], {name = "Uffz. Brandt",
			posten = l[2], tut = "am Platz"}))
		var ms := Time.get_ticks_msec() - t0
		print("  %5d ms  „%s“ → „%s“ (geprüft: „%s“)" % [ms, l[1], out, CrewVoice.sanitize(out)])
	var opts := [[&"follow", "Komm mit"], [&"help", "Hilf hier"], [&"deputy", "Vertritt mich (wenn ich fliege)"]]
	for c in COMMANDS:
		var t0 := Time.get_ticks_msec()
		var kw := CrewVoiceCommands.match_keywords(c, opts)
		var choices: Array = ["follow", "help", "deputy", "keiner"]
		var ans: String = await nw.choose(CrewVoiceCommands.SYSTEM, CrewVoiceCommands.prompt_for(c, opts), choices)
		print("  %5d ms  Befehl „%s“ → Stichwort %s, Modell %s" % [Time.get_ticks_msec() - t0, c, kw, ans])
	quit(0)
