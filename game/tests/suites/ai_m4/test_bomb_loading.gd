extends TestSuite
## Paket A4 (docs/m4_vertrag.md §3.5): Bomben laden am Boden – Zeiten je Realismusstufe,
## Mengen-Erhalt, Wagenplätze, KI-Bodenpersonal lädt nach SET_LOADOUT, Zünder vergessen =
## Blindgänger, Client abgelehnt, Waffen-Upgrade aus der Forschung.

const SUITE := "fast"
const StubCrew := preload("res://tests/suites/ai_ground/stub_crew.gd")


func after_each() -> void:
	GroundCrewBrain.player_probe = Callable()
	WeaponCatalog.reset()


func _job(a: Aircraft, hp: String, ord: StringName, store: AmmoStore, unload := false) -> LoadOrdnanceJob:
	var j := LoadOrdnanceJob.new()
	j.target = a
	j.hardpoint = hp
	j.ordnance = ord
	j.store = store
	j.unload = unload
	return j


func _board(realism: int) -> JobBoard:
	var b := JobBoard.new()
	b.rules = GroundRules.for_realism(realism)
	world.add_child(b)
	return b


## Job ohne Figur (Sim-LOD/abstrakt) Schritt für Schritt abarbeiten. Rückgabe: Arbeitssekunden.
func _work(b: JobBoard, id: int, max_s := 300.0, skip_fuse := false) -> float:
	var j := b.get_job(id)
	var t := 0.0
	while j.is_open() and t < max_s:
		if skip_fuse and j.current_step() == &"fuse":
			break
		if not b.request_step(0, id, j.current_step(), 0.25):
			if j.blocked_reason != &"":
				break
		t += 0.25
	return t


func test_load_times_per_stage() -> Array:
	var a := _spawn(true)
	await _step(2)
	var res := {}
	for r in 3:
		var rules := GroundRules.for_realism(r)
		var j50 := _job(a, "hardpoint_wing_L", &"bomb50", null)
		j50.configure(rules)
		var j250 := _job(a, "hardpoint_center", &"bomb250", null)
		j250.configure(rules)
		res[r] = [j50.work_seconds(rules), j250.work_seconds(rules), j250.steps.has(&"fuse")]
	var E: Array = res[MatchRules.GroundRealism.EINFACH]
	var S: Array = res[MatchRules.GroundRealism.STANDARD]
	var A: Array = res[MatchRules.GroundRealism.AUTHENTISCH]
	# Jabo leicht = 2 × 50 kg (zwei Jobs), Jabo schwer = 1 × 250 kg
	var ok: bool = E[0] < S[0] and S[0] < A[0] and E[1] < S[1] and S[1] < A[1] \
		and E[0] * 2 <= 15.0 and S[1] >= 20.0 and S[1] <= 60.0 and A[1] <= 90.0 and A[2] and not S[2] and not E[2]
	return [ok, "Arbeitszeit 50 kg / 250 kg: Einfach %.0f/%.0f s, Standard %.0f/%.0f s, Authentisch %.0f/%.0f s (Zünder %s)" % [
		E[0], E[1], S[0], S[1], A[0], A[1], A[2]]]


func test_bomb_conservation() -> Array:
	var a := _spawn(true)
	await _step(2)
	var b := _board(MatchRules.GroundRealism.STANDARD)
	var bunker := AmmoBunker.new({&"bomb50": 3, &"bomb250": 1})
	var total0 := bunker.available(&"bomb50") + bunker.available(&"bomb250")
	var ids := []
	ids.append(b.add_job(_job(a, "hardpoint_wing_L", &"bomb50", bunker)))
	ids.append(b.add_job(_job(a, "hardpoint_wing_R", &"bomb50", bunker)))
	for id in ids:
		_work(b, id)
	var on := a.stores.count()
	# Abbruch mit Bombe in der Hand: zurück in den Bunker
	var jc := _job(a, "hardpoint_center", &"bomb250", bunker)
	var idc := b.add_job(jc)
	while jc.current_step() != &"hoist":
		b.request_step(0, idc, jc.current_step(), 0.25)
	var in_hand := jc.holding
	var mid := bunker.available(&"bomb250")
	b.cancel(idc)
	var after_cancel := bunker.available(&"bomb250")
	# Abnehmen: Bombe zurück
	var ju := b.add_job(_job(a, "hardpoint_wing_L", &"bomb50", bunker, true))
	_work(b, ju)
	var total1 := bunker.available(&"bomb50") + bunker.available(&"bomb250") + a.stores.count()
	var ok: bool = on == 2 and in_hand == 1 and mid == 0 and after_cancel == 1 and total1 == total0 \
		and a.stores.count() == 1 and a.stores.armed[a.stores.hardpoint_index("hardpoint_wing_R")] == 1
	return [ok, "2 × 50 kg eingehängt %d, Abbruch mit Bombe in der Hand -> Bunker %d/%d, Summe %d = %d" % [
		on, mid, after_cancel, total1, total0]]


func test_cart_bomb_slots() -> Array:
	var cart := AmmoBunker.new({AmmoBunker.AMMO_792: 3000})
	var bunker := AmmoBunker.new({&"bomb50": 10, &"bomb250": 3})
	var n50 := BombLoading.load_cart(cart, bunker, &"bomb50", 10)
	var n250_full := BombLoading.load_cart(cart, bunker, &"bomb250", 1)
	var back := BombLoading.unload_cart(cart, bunker, &"bomb50")
	var n250 := BombLoading.load_cart(cart, bunker, &"bomb250", 3)
	var n50_after := BombLoading.load_cart(cart, bunker, &"bomb50", 1)
	var ok: bool = n50 == 4 and n250_full == 0 and back == 4 and n250 == 1 and n50_after == 0 \
		and bunker.available(&"bomb50") == 10 and bunker.available(&"bomb250") == 2 and cart.available(AmmoBunker.AMMO_792) == 3000
	return [ok, "Wagen: %d × 50 kg, dann 250 kg %d, zurück %d, 250 kg %d, danach 50 kg %d" % [n50, n250_full, back, n250, n50_after]]


func test_fuse_forgotten_is_dud() -> Array:
	var a := _spawn(true)
	await _step(2)
	var b := _board(MatchRules.GroundRealism.AUTHENTISCH)
	var bunker := AmmoBunker.new({&"bomb250": 2})
	var c := a.stores.hardpoint_index("hardpoint_center")
	var id := b.add_job(_job(a, "hardpoint_center", &"bomb250", bunker))
	_work(b, id, 300.0, true)
	var dud := a.stores.slots[c] != null and a.stores.armed[c] == 0
	_work(b, id)
	var armed := a.stores.armed[c] == 1 and b.get_job(id).is_done()
	return [dud and armed, "ohne Zünder eingehängt: Blindgänger %s; nach Zünder scharf %s" % [dud, armed]]


func test_client_rejected() -> Array:
	var a := _spawn(true)
	await _step(2)
	var b := _board(MatchRules.GroundRealism.STANDARD)
	var bunker := AmmoBunker.new({&"bomb50": 4})
	var cart := AmmoBunker.new({})
	var pl := OrdnancePlanner.new()
	world.add_child(pl)
	var id := b.add_job(_job(a, "hardpoint_wing_L", &"bomb50", bunker))
	Authority.simulate_client = true
	var step_ok := b.request_step(0, id, &"rack", 0.25)
	var order_ok := pl.set_order(a.nation_id, a.entity_id, StoresState.Loadout.JABO_LIGHT)
	var cart_n := BombLoading.load_cart(cart, bunker, &"bomb50", 2)
	var add := b.add_job(_job(a, "hardpoint_wing_R", &"bomb50", bunker))
	Authority.simulate_client = false
	var ok: bool = not step_ok and not order_ok and cart_n == 0 and add == 0 and bunker.available(&"bomb50") == 4 \
		and a.stores.is_empty()
	return [ok, "Client: Schritt %s, Auftrag %s, Wagen %d, Job %d" % [step_ok, order_ok, cart_n, add]]


## KI-Personal lädt nach SET_LOADOUT (über RoleService, Werkstatt) – mit Figuren, Sim-LOD.
func test_ai_loads_for_sortie() -> Array:
	var a := _spawn(true)
	await _step(2)
	var b := _board(MatchRules.GroundRealism.STANDARD)
	var disp := GroundCrewDispatch.new()
	disp.board = b
	disp.depot = FuelDepot.new()
	disp.store = AmmoBunker.new({AmmoBunker.AMMO_792: 20000, &"bomb50": 8, &"bomb250": 2})
	disp.aircraft = [a]
	disp.nation_id = a.nation_id
	var side := Vector3(a.global_transform.basis.x.x, 0.0, a.global_transform.basis.x.z).normalized()
	disp.crew_spawn = a.global_position + side * -15.0
	disp.cart_pos = a.global_position + side * -10.0
	disp.has_cart_pos = true
	world.add_child(disp)
	var pl := OrdnancePlanner.new()
	world.add_child(pl)
	var rs := RoleService.new()
	rs.name = "Roles"
	world.add_child(rs)
	pl.register_handlers(rs)
	var said := []
	disp.crew_report.connect(func(t, _b, ch): said.append([t, ch]))
	var res := rs.submit(0, a.nation_id, RoleService.Role.WORKSHOP, RoleCommand.make(RoleCommand.SET_LOADOUT,
		{aircraft_id = a.entity_id, loadout = StoresState.Loadout.JABO_HEAVY}))
	rs.drain()
	for k in 2:
		var br := GroundCrewBrain.new()
		br.dispatch = disp
		br.board = b
		br.force_mode = 1
		br.sim_pos = disp.crew_spawn + Vector3(k, 0, 0)
		var c := StubCrew.new()
		world.add_child(c)
		c.global_position = br.sim_pos
		c.add_child(br)
		c.crew_seat.possess(br)
	var t := 0.0
	while t < 240.0 and not OrdnancePlanner.is_loaded(a, StoresState.Loadout.JABO_HEAVY):
		await get_tree().physics_frame
		t += 1.0 / 60.0
	await _step(2)
	var loaded := OrdnancePlanner.is_loaded(a, StoresState.Loadout.JABO_HEAVY)
	var c := a.stores.hardpoint_index("hardpoint_center")
	var ok: bool = res == RoleService.Result.OK and rs.action_log[0].ok and loaded and a.stores.armed[c] == 1 \
		and disp.store.available(&"bomb250") == 1 and said.any(func(x): return String(x[0]).contains("eingehängt") and x[1] == &"ammo")
	return [ok, "SET_LOADOUT %d, nach %.0f s geladen %s, Bunker 250 kg %d, Funk %s" % [
		res, t, loaded, disp.store.available(&"bomb250"), said.map(func(x): return x[0])]]


func test_weapon_upgrade_from_research() -> Array:
	var eco := Economy.new()
	eco.name = "Economy"
	world.add_child(eco)
	var a := _spawn(true)
	await _step(2)
	var ne := eco.nation(a.nation_id)
	ne.research.load_nodes()
	var before := WeaponUpgrades.equip_best(a, eco)
	ne.research.done.append(&"weapon_127")
	var mid := WeaponUpgrades.equip_best(a, eco)
	ne.research.done.append(&"weapon_20")
	var after := WeaponUpgrades.equip_best(a, eco)
	var w := a.weapons.weapon_of_group()
	var ok: bool = before == &"mg_t1" and mid == &"hmg_127" and after == &"mgff_20" and w == WeaponCatalog.weapon(&"mgff_20") \
		and a.weapons.ammo() > 0
	return [ok, "Flügelwaffe ohne Forschung %s, mit 12,7 mm %s, mit 2 cm %s (Munition %d)" % [before, mid, after, a.weapons.ammo()]]
