extends TestSuite
## M3.15 (PO-Entscheid): Aussteigen am Boden mit laufendem Motor – Arcade stellt ab, Realistisch
## läuft weiter. Fallschirm: das Kampf-HUD zeigt keine Flugdaten des Flugzeugs mehr.


func _game() -> Game:
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(30)
	return g


func _exit(g: Game) -> void:
	Input.action_press(&"eject_hold")
	await _step(84)
	Input.action_release(&"eject_hold")


func test_exit_engine_arcade_vs_realistic() -> Array:
	var res := {}
	for mode in [FlightAssist.Mode.ARCADE, FlightAssist.Mode.REALISTIC]:
		var g: Game = await _game()
		var ec := EngineControl.find(g.player_aircraft)
		g.player.assist_mode = mode
		ec.warm()
		await _step(5)
		await _exit(g)
		await _step(int(EngineControl.STOP_S * 60.0) + 30)
		res[mode] = [g.session.context == InputBindings.Context.CREW, ec.is_running()]
		g.queue_free()
		await _step(2)
	var a: Array = res[FlightAssist.Mode.ARCADE]
	var r: Array = res[FlightAssist.Mode.REALISTIC]
	var ok: bool = a[0] and not a[1] and r[0] and r[1]
	return [ok, "Arcade: zu Fuß %s, Motor läuft %s; Realistisch: zu Fuß %s, Motor läuft %s" % [a[0], a[1], r[0], r[1]]]


func test_parachute_hides_flight_data() -> Array:
	var g: Game = await _game()
	var pa := g.player_aircraft
	pa.place(Transform3D(pa.global_transform.basis, pa.global_position + Vector3(0, 800, 0)), 80.0, 0.8, false)
	await _step(10)
	var ch: CombatHud = g.hud.combat
	var before: bool = ch.flight_panel.visible and ch.compass.visible
	pa.damage.eject(true)
	await _step(30)
	var hidden: bool = ch.parachute_view and not ch.flight_panel.visible and not ch.compass.visible \
		and not ch.switch_panel.visible and not ch.weapon_panel.visible
	g.queue_free()
	await _step(2)
	return [before and hidden, "vorher sichtbar %s, am Fallschirm ausgeblendet %s" % [before, hidden]]


## M4.9 (Durchsicht K12, Feedback M4.6 L16): am Wrack laufen keine Flugdaten weiter.
func test_wreck_hides_flight_data() -> Array:
	var g: Game = await _game()
	var pa := g.player_aircraft
	await _step(10)
	var ch: CombatHud = g.hud.combat
	var before: bool = ch.flight_panel.visible
	pa.damage.is_destroyed = true
	await _step(5)
	var burning: bool = ch.flight_panel.visible                 # Ausstieg noch möglich: Daten bleiben
	pa.damage.outcome = DamageModel.Outcome.CRASHED
	await _step(5)
	var hidden: bool = not ch.flight_panel.visible and not ch.switch_panel.visible and not ch.compass.visible
	g.queue_free()
	await _step(2)
	return [before and burning and hidden, "vorher %s, Ausstieg möglich %s, Wrack ausgeblendet %s" % [before, burning, hidden]]
