extends SceneTree
## Diagnose: KI-Jabo-Sortie in der Partie (Laden, Start, Anflug). Aufruf headless mit --script.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Game.scenario_kind = Game.SCENARIO_MATCH
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 10:
		await physics_frame
	var m := g.m4
	var ref := m.eco.nation(Nations.BLUE).first_of(&"refinery")
	m.intel.observe_ex(Nations.RED, ref.position + Vector3(0, 800, 0), 800.0, IntelService.Source.RECON_FLIGHT, 1.0, true)
	var sp := SquadronPlanner.of(Nations.RED)
	var s := Sortie.new()
	s.kind = Sortie.Kind.STRIKE
	s.target_id = ref.id
	s.target_pos = ref.position
	s.loadout = StoresState.Loadout.JABO_HEAVY
	s.window_end_s = 3600.0
	var id := sp.add(s)
	print("Sortie ", id, " bunker bomb250 ", g.airfields.values().map(func(o): return o.bunker.available(&"bomb250")))
	s.state = Sortie.State.EN_ROUTE
	sp.want[id] = 1
	for t in 420:
		for f in 60:
			await physics_frame
		if t % 5 == 0:
			for e in m.dispatcher.entries(Nations.RED):
				if e.sortie == s:
					var a: Aircraft = e.aircraft
					var br: AIPilotBrain = e.brain
					var jobs := JobBoard.current.open_jobs(a)
					print("%d s: %s Phase %s, Bomben %s, Jobs %s, Order %s, ga %s, Abstand %.0f" % [t, a.name, br.airfield.phase_name(),
						str(a.stores.slots.map(func(x): return x.id if x != null else "-")), str(jobs.map(func(j): return j.get_class() + ":" + str(j.get("state")))),
						str(OrdnancePlanner.current.order_of(a.entity_id)), br.ground_attack.phase_name() if br.ground_attack else "-",
						a.global_position.distance_to(ref.position)])
	quit()
