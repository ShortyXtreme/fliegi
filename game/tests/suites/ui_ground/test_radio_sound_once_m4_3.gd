extends TestSuite
## M4.3 (K10): Ein Funkspruch löst den Funk-Ton genau einmal aus – Wiederholungen derselben Zeile und
## Plot-Aktualisierungen (alle paar Sekunden) laufen nur ins Protokoll.


func _hud() -> GroundHud:
	InputBindings.setup()
	var g := GroundHud.create(null)
	world.add_child(g)
	g.set_context(InputBindings.Context.CREW)
	return g


func test_one_command_one_tone() -> Array:
	var g := _hud()
	await _step(2)
	var was := RadioPanel.beep_on
	RadioPanel.beep_on = true
	g._on_crew_report("verstanden – Tanken", null, &"fuel")
	g._on_crew_report("verstanden – Tanken", null, &"fuel")    # Wiederholung derselben Zeile
	g._on_crew_report("verstanden – Tanken", null, &"fuel")
	var one: int = g.radio.sounds.empfang
	var log_n: int = g.channel_by_id(&"fuel").log.size()
	g._on_crew_report("Halb voll.", null, &"fuel")             # andere Zeile direkt danach: Mindestabstand
	var burst: int = g.radio.sounds.empfang
	RadioPanel.beep_on = was
	g.queue_free()
	return [one == 1 and log_n == 3 and burst == 1, "Töne nach 3 gleichen Zeilen %d, Protokoll %d, nach Stoß %d" % [one, log_n, burst]]


func test_plot_updates_silent() -> Array:
	var ch := RadioChannel.make(&"field", 7, "Platzleitung", &"field", "Platzleitung", "4,0", [])
	var heard := []
	ch.answered.connect(func(t): heard.append(t))
	var logged := []
	ch.logged.connect(func(t): logged.append(t))
	var ad := RadioRoleAdapter.new()
	ad.channels = [ch]
	for i in 5:
		ad._plot_audible(null, 7, 1)     # gleicher Plot, Priorität 1 = Routine
	ch.answer("Platzleitung: Plot A", ad._plot_audible(null, 7, 1))
	var first := ad._plot_audible(null, 9, 1)
	var esc1 := ad._plot_audible(null, 9, 2)
	var esc2 := ad._plot_audible(null, 9, 2)
	return [heard.is_empty() and logged.size() == 1 and first and esc1 and not esc2,
		"hörbar %s, Protokoll %s, neu %s, Eskalation %s/%s" % [heard, logged, first, esc1, esc2]]
