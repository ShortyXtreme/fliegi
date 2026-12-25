class_name MatchSelftest
extends RefCounted
## M4 (Integration, Selbsttest §6/§7): eine komplette Partie in der echten Hauptszene (main.tscn,
## Szenario „Partie“, alle M4-Dienste wie im Spiel), headless im Zeitraffer mit festem Seed.
## Der SimClock läuft ohne Physik-Bilder in Minutenschritten bis zum Partieende; Flüge wirken
## abstrakt (SortieDispatcher.abstract_flights), damit der Lauf deterministisch und schnell ist.
## Prüfungen: kein Fehler im Log (eigener Logger), Partie endet regulär (Zeitlimit/Kapitulation),
## beide Nationen greifen an (Bodentreffer mit Angreifer-Nation), Kolonnen fahren, Forschung läuft,
## Log-Hash der Wirtschaft (EconomyEvents) – zwei Läufe mit gleichem Seed müssen gleich sein.
## Aufruf: tests/suites/match/test_match_selftest.gd (slow) und tools/match_selftest.gd.

const GAME_SCENE := "res://world/main.tscn"


## Zählt Fehler/Skriptfehler aus dem Godot-Log (OS.add_logger) während eines Laufs.
class ErrorCounter extends Logger:
	var errors := PackedStringArray()
	var _m := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		_m.lock()
		if errors.size() < 50:
			errors.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function])
		_m.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


## Eine Partie. opts: seed (1), tempo (&"schnell"), limit_min (75), max_min (Sicherheitsgrenze 120).
## Rückgabe: Ergebnis-Dictionary (siehe Ende).
static func run(tree: SceneTree, opts: Dictionary = {}) -> Dictionary:
	var counter := ErrorCounter.new()
	OS.add_logger(counter)
	MatchRules.reset()
	EconomyEvents.reset()
	EntityIds.reset()
	var bus := EconomyEvents.bus()
	bus.log_enabled = true
	var attacks := {}
	var convoy_events := {}
	var research := {}
	var tiers := {}
	var on_dmg := func(ev: DamageEvent):
		if ev.attacker_nation >= 0 and ev.applied > 0.0 and ev.target_kind != DamageEvent.TargetKind.AIRCRAFT:
			var t = GroundTargetRegistry.current.get_target(ev.target_id) if GroundTargetRegistry.current != null else null
			if t == null or t.nation != ev.attacker_nation:
				attacks[ev.attacker_nation] = int(attacks.get(ev.attacker_nation, 0)) + 1
	bus.damage_applied.connect(on_dmg)
	bus.convoy_event.connect(func(_id, kind): convoy_events[kind] = int(convoy_events.get(kind, 0)) + 1)
	bus.research_done.connect(func(n, _node): research[n] = int(research.get(n, 0)) + 1)
	bus.tier_reached.connect(func(n, t): tiers[n] = t)
	var prev_kind := Game.scenario_kind
	Game.scenario_kind = Game.SCENARIO_MATCH
	MatchSetup.zeitraffer = true
	var tp := MatchRules.parse_tempo(String(opts.get("tempo", "schnell")))
	MatchSetup.config_override = {seed = int(opts.get("seed", 1)), tempo = tp if tp >= 0 else MatchRules.Tempo.SCHNELL,
		limit_min = float(opts.get("limit_min", 75.0))}
	var g: Game = (load(GAME_SCENE) as PackedScene).instantiate()
	tree.root.add_child(g)
	MatchSetup.config_override = {}
	var t0 := Time.get_ticks_msec()
	var m := g.m4
	var ok_setup := m != null and m.clock != null
	var minutes := 0
	var max_min := int(opts.get("max_min", 120))
	if ok_setup:
		while minutes < max_min and m.director.phase != MatchDirector.Phase.ENDED:
			m.clock.advance_steps(60)
			minutes += 1
	var res := {
		setup = ok_setup,
		minutes = minutes,
		ended = ok_setup and m.director.phase == MatchDirector.Phase.ENDED,
		reason = m.director.end_reason if ok_setup else &"",
		winner = m.director.winner if ok_setup else Nations.NONE,
		war_power = [m.eco.nation(Nations.BLUE).war_power, m.eco.nation(Nations.RED).war_power] if ok_setup else [],
		attacks = attacks.duplicate(),
		strikes = m.dispatcher.abstract_strikes.duplicate() if ok_setup else {},
		recons = m.dispatcher.abstract_recons.duplicate() if ok_setup else {},
		convoy_events = convoy_events.duplicate(),
		research = research.duplicate(),
		tiers = tiers.duplicate(),
		hash = bus.log_hash(),
		events = bus.event_log.size(),
		real_ms = Time.get_ticks_msec() - t0,
		# KI-Mitspieler: Zustand der Personen (Determinismus), Anzahl Sprechzeilen
		crew_hash = hash(str(m.crewmates.to_array())) if ok_setup and m.crewmates != null else 0,
		crew_lines = m.crewmates.talk_log.size() if ok_setup and m.crewmates != null else 0,
		crew_array = m.crewmates.to_array() if ok_setup and m.crewmates != null else [],
	}
	bus.damage_applied.disconnect(on_dmg)
	g.queue_free()
	await tree.process_frame
	await tree.process_frame
	OS.remove_logger(counter)
	res.errors = counter.errors
	MatchSetup.zeitraffer = false
	Game.scenario_kind = prev_kind
	bus.log_enabled = false
	return res


## Prüfung eines Laufs: [ok, Text].
static func check(r: Dictionary) -> Array:
	var miss := PackedStringArray()
	if not r.setup:
		miss.append("Partie nicht angelegt")
	if not r.ended or not (r.reason in [&"time_limit", &"capitulation"]):
		miss.append("kein reguläres Ende (%s nach %d min)" % [r.reason, r.minutes])
	for n in [Nations.BLUE, Nations.RED]:
		if int(r.attacks.get(n, 0)) < 1:
			miss.append("%s greift nicht an" % Nations.display_name(n))
	if int(r.convoy_events.get(&"arrived", 0)) < 2:
		miss.append("zu wenige Kolonnen angekommen")
	if r.hash == 0:
		miss.append("Log-Hash leer")
	if not (r.errors as PackedStringArray).is_empty():
		miss.append("Fehler im Log: %s" % "; ".join(r.errors))
	return [miss.is_empty(), "%s – Ende %s nach %d min, Sieger %s, KK %s, Angriffe %s, Schläge %s, Aufkl. %s, Kolonnen %s, Forschung %s, Stufe %s, Hash %d, %d Ereignisse, %d ms" % [
		"OK" if miss.is_empty() else "; ".join(miss), r.reason, r.minutes,
		Nations.display_name(r.winner) if r.winner >= 0 else "keiner", str(r.war_power), str(r.attacks),
		str(r.strikes), str(r.recons), str(r.convoy_events.get(&"arrived", 0)), str(r.research), str(r.tiers),
		r.hash, r.events, r.real_ms]]
