extends TestSuite
## KI-Mitspieler K7 (docs/ki_mitspieler_plan.md §4.6, §9): Balance-Stufe A – der EconomyEvents-Hash einer ganzen
## Partie im Zeitraffer ist mit und ohne Kameraden gleich (sie ändern nichts Fachliches); ihr eigener Zustand ist
## über zwei Läufe gleich (Determinismus). Dazu die echte Partie: Personen im Anbau, Steckbrett-Namen, Sitzfiguren,
## Ansprechen über ServerRequests.

const TEST_SUITES := {"test_stage_a_hash_with_without_crew": "slow"}


func after_each() -> void:
	CrewRoster.enabled = true
	Game.scenario_kind = &""
	MatchSetup.zeitraffer = false
	MatchSetup.config_override = {}
	CrewPlayerController.input_blocked = false


func _run(enabled: bool, minutes: float) -> Dictionary:
	CrewRoster.enabled = enabled
	var r: Dictionary = await MatchSelftest.run(get_tree(), {seed = 2, tempo = "schnell", limit_min = minutes, max_min = int(minutes)})
	CrewRoster.enabled = true
	return r


func test_stage_a_hash_with_without_crew() -> Array:
	var a := await _run(true, 40.0)
	var b := await _run(false, 40.0)
	var c := await _run(true, 40.0)
	var ok: bool = a.hash == b.hash and a.hash != 0 and a.crew_hash == c.crew_hash and a.crew_hash != 0 and a.errors.size() == 0
	return [ok, "Hash mit %d / ohne %d; Personen %d/%d; Zeilen %d; Fehler %d" % [a.hash, b.hash, a.crew_hash, c.crew_hash,
		a.crew_lines, a.errors.size()]]


func test_stage_a_hash_short() -> Array:
	var a := await _run(true, 12.0)
	var b := await _run(false, 12.0)
	var ok: bool = a.hash == b.hash and a.hash != 0 and a.crew_hash != 0 and a.errors.size() == 0
	return [ok, "Hash mit %d / ohne %d; Zeilen %d; Fehler %d" % [a.hash, b.hash, a.crew_lines, a.errors.size()]]


func _game(frames := 40) -> Game:
	Game.scenario_kind = Game.SCENARIO_MATCH
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(frames)
	return g


func _free(g: Game) -> void:
	g.queue_free()
	await _step(3)


## Echte Partie: Personen und Figuren im Anbau, Namen am Steckbrett, Sitzfigur = Person am Pult, Platz machen,
## Lagebesprechung → Figuren gehen sichtbar zum Lagetisch (Weg, Ankunft), Ansprechen über ServerRequests.
func test_match_crew_in_annex() -> Array:
	var g := await _game()
	var m := g.m4
	if m == null or m.crewmates == null or m.post == null or m.post.crew_figures == null:
		await _free(g)
		return [false, "keine Kameraden in der Partie"]
	var ro := m.crewmates
	var cf := m.post.crew_figures
	var n_blue := ro.persons(Nations.BLUE).size()
	var want := 6 + m.dispatcher.entries(Nations.BLUE).size()
	await _step(30)
	var figs := cf.figs.size()
	var plate := m.post.peg_board.plate_of(RoleService.Role.SUPPLY)
	var sup := ro.holder(Nations.BLUE, RoleService.Role.SUPPLY)
	var plate_ok := plate.contains(sup.surname)
	# Am Pult sitzt die Person (Sitzfigur sichtbar), Gehfigur ruht
	var seated := cf.is_seated(sup.id) and (m.post.figures[Workplaces.SUPPLY] as Node3D).visible
	# Mensch öffnet das Pult: Person macht Platz
	m._on_workplace_opened(m.peer, null, Workplaces.SUPPLY)
	await _step(70)
	var aside := sup.activity == CrewMind.ACT_ASIDE
	# Lagebesprechung: zum Tisch gehen
	var fig := cf.figure_of(sup.id)
	var r := m.council.propose(0, Nations.BLUE, Council.Topic.RESEARCH, RoleCommand.make(&"choose_research", {node_id = &"high_octane"}))
	await _step(70)
	var spot_p := CrewSpots.transform_of(sup.spot).origin
	var d0 := Vector2(fig.position.x - spot_p.x, fig.position.z - spot_p.z).length()
	var arrive := sup.arrive_s
	var t_need := int((arrive - SimClock.now_s()) * 60.0) + 90
	await _step(clampi(t_need, 30, 1800))
	var d1 := Vector2(fig.position.x - spot_p.x, fig.position.z - spot_p.z).length()
	var at_table := sup.activity == CrewMind.ACT_BRIEFING and d1 < 0.25
	# Ansprechen (Server direkt und als RPC eines Clients)
	var pil := ro.pilot_of(Nations.BLUE, ro.fleet_ids[Nations.BLUE][0])
	var t1 := ServerRequests.crew_talk(m.peer, Nations.BLUE, pil.id, &"follow")
	ServerRequests.current.simulate_rpc("_rpc_crew_talk", 2, [Nations.BLUE, pil.id, "deputy"])
	await _step(70)
	var follow := pil.activity == CrewMind.ACT_FOLLOW
	var rpc_res := int(ServerRequests.current.last_result.get("crew_talk", -99))
	var ok: bool = n_blue == want and figs == n_blue and plate_ok and seated and aside and r == RoleService.Result.OK \
		and at_table and t1 == RoleService.Result.OK and follow and rpc_res != -99
	await _free(g)
	return [ok, "Personen %d/%d, Figuren %d, Schild „%s“, sitzt %s, macht Platz %s, Tisch %.1f→%.2f m (%s), Komm mit %d → %s, RPC %d" % [
		n_blue, want, figs, plate.replace("\n", " "), seated, aside, d0, d1, at_table, t1, follow, rpc_res]]
