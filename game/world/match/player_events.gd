class_name PlayerEvents
extends RefCounted
## M4.2: Spielerlebnis der Partie gegen Rot – was erreicht den Spieler (Blau, Pilot ohne Tisch-Rolle,
## alle Rollen KI-geführt)? Läuft die echte Hauptszene (main.tscn, Szenario „Partie“) im Zeitraffer
## wie MatchSelftest (Flüge abstrakt) und zeichnet die Spieler-Ereignisse auf:
##   * Meldungsfeld (MatchSetup.feed_log: Funkmeldungen der Wirtschaft/Rollen an Blau),
##   * Alarmstart der Platzleitung (Sirene, Bodenpersonal rennt),
##   * Anfragen an den Piloten (Y/N/U-Leiste).
## „Sinnvoll“ = Priorität ≥ 1 (Treffer, Angriff, Alarm, Kolonne angegriffen/verloren, Anfrage, Plot mit
## Verband) – Routine (Kolonne abgefahren/angekommen, Forschung) zählt getrennt.
## Ziel (recherche_m4_rollen P6): alle 2–4 min ein Ereignis, längste Pause < 4 min.
## Aufruf: tools/player_events.gd und tests/suites/match/test_player_events.gd.

const GAME_SCENE := "res://world/main.tscn"
const QUIET_S := 240.0


## Eine Partie im Zeitraffer. opts: seed (1), tempo („normal“), minutes (75), echt (false: Flüge abstrakt;
## true: echte Physik und KI-Flüge, headless ungebremst – langsam, für die ersten 20–30 min).
## Rückgabe: {events: [[s, art, prio, text]], minutes}.
static func run(tree: SceneTree, opts: Dictionary = {}) -> Dictionary:
	MatchRules.reset()
	EconomyEvents.reset()
	EntityIds.reset()
	var prev_kind := Game.scenario_kind
	Game.scenario_kind = Game.SCENARIO_MATCH
	var echt := bool(opts.get("echt", false))
	MatchSetup.zeitraffer = not echt
	var tp := MatchRules.parse_tempo(String(opts.get("tempo", "normal")))
	var minutes := int(opts.get("minutes", 75))
	MatchSetup.config_override = {seed = int(opts.get("seed", 1)), tempo = tp if tp >= 0 else MatchRules.Tempo.NORMAL,
		limit_min = float(minutes)}
	var g: Game = (load(GAME_SCENE) as PackedScene).instantiate()
	tree.root.add_child(g)
	MatchSetup.config_override = {}
	var m := g.m4
	var extra: Array = []
	if m != null:
		m.desk.alarm_ordered.connect(func(n, _c):
			if n == Nations.BLUE:
				extra.append([SimClock.now_s(), &"alarm", 2, "Alarmstart"]))
		EconomyEvents.bus().request_posted.connect(func(id):
			var r = m.requests.get_request(id)
			if r != null and r.nation == Nations.BLUE and r.to_role == RoleService.Role.PILOT:
				extra.append([SimClock.now_s(), &"request", 2, "Anfrage " + String(r.kind)]))
		var done := 0
		while done < minutes and m.director.phase != MatchDirector.Phase.ENDED:
			if echt:
				# echte Flüge (Physik, KI-Piloten, Posten sehen Flugzeuge): eine Minute = 3.600 Bilder
				for i in 3600:
					await tree.physics_frame
			else:
				m.clock.advance_steps(60)
			done += 1
			if echt and opts.get("progress", false):
				print("  … %d min (%d Ereignisse)" % [done, m.feed_log.size() + extra.size()])
	var ev: Array = []
	if m != null:
		for f in m.feed_log:
			ev.append(f.duplicate())
		ev.append_array(extra)
	ev.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	g.queue_free()
	await tree.process_frame
	await tree.process_frame
	MatchSetup.zeitraffer = false
	Game.scenario_kind = prev_kind
	return {events = ev, minutes = minutes}


## Auswertung: erstes Ereignis, erstes sinnvolles, Abstände, Leerlauf-Phasen (> QUIET_S ohne sinnvolles
## Ereignis) und Ereignisse je 10-min-Abschnitt.
static func analyze(r: Dictionary) -> Dictionary:
	var ev: Array = r.events
	var end_s := float(r.minutes) * 60.0
	var all_t: Array[float] = []
	var key_t: Array[float] = []
	var kinds := {}
	for e in ev:
		all_t.append(float(e[0]))
		if int(e[2]) >= 1:
			key_t.append(float(e[0]))
		kinds[String(e[1])] = int(kinds.get(String(e[1]), 0)) + 1
	var out := {first_s = all_t[0] if not all_t.is_empty() else -1.0,
		first_key_s = key_t[0] if not key_t.is_empty() else -1.0, n = all_t.size(), n_key = key_t.size(), kinds = kinds}
	out.gap_all = _gaps(all_t, end_s)
	out.gap_key = _gaps(key_t, end_s)
	var quiet := []
	var last := 0.0
	for t in key_t + [end_s]:
		if t - last > QUIET_S:
			quiet.append([last / 60.0, t / 60.0])
		last = t
	out.quiet = quiet
	var per10 := []
	for k in ceili(end_s / 600.0):
		per10.append([all_t.filter(func(t): return t >= k * 600.0 and t < (k + 1) * 600.0).size(),
			key_t.filter(func(t): return t >= k * 600.0 and t < (k + 1) * 600.0).size()])
	out.per10 = per10
	return out


## {mean, median, max} der Abstände (inkl. Start → erstes und letztes → Ende), Minuten.
static func _gaps(ts: Array[float], end_s: float) -> Dictionary:
	var g: Array[float] = []
	var last := 0.0
	for t in ts:
		g.append(t - last)
		last = t
	g.append(end_s - last)
	g.sort()
	var sum := 0.0
	for x in g:
		sum += x
	return {mean = sum / g.size() / 60.0, median = g[g.size() / 2] / 60.0, max = g.back() / 60.0}


static func table(a: Dictionary) -> String:
	var l := PackedStringArray()
	l.append("| Wert | alle Meldungen | sinnvolle (Priorität ≥ 1) |")
	l.append("|---|---|---|")
	l.append("| erstes Ereignis | %.1f min | %.1f min |" % [a.first_s / 60.0, a.first_key_s / 60.0])
	l.append("| Anzahl | %d | %d |" % [a.n, a.n_key])
	l.append("| Abstand Mittel / Median | %.1f / %.1f min | %.1f / %.1f min |" % [a.gap_all.mean, a.gap_all.median, a.gap_key.mean, a.gap_key.median])
	l.append("| längste Pause | %.1f min | %.1f min |" % [a.gap_all.max, a.gap_key.max])
	var q := PackedStringArray()
	for x in a.quiet:
		q.append("%.0f–%.0f" % [x[0], x[1]])
	l.append("| Leerlauf > 4 min (sinnvoll) | | %s |" % (", ".join(q) if not q.is_empty() else "keiner"))
	var p := PackedStringArray()
	for x in a.per10:
		p.append("%d/%d" % [x[0], x[1]])
	l.append("| je 10 min (alle/sinnvoll) | %s | |" % " · ".join(p))
	return "\n".join(l)
