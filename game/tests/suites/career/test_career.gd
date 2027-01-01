extends TestSuite
## Piloten-Karriere (docs/piloten_karriere_plan.md, PO 25.12.2026): Bergung im eigenen Gebiet, Rettungswettlauf über
## Feindgebiet (≤ 3 km hinter der Front, höchstens 4 min), Gefangenschaft + Verhör + Austausch, Lazarett, Fähigkeiten
## nur durch Tun mit Obergrenzen (Lobby „aus“), Tod → Nachfolger bei null, Wrack bergen, Asse ab Rang 5, Härtegrade,
## Ehrentafel, Determinismus. Ohne Flugphysik: Fälle kommen über CareerService.report_down bzw. die Akten direkt.

const B := Nations.BLUE
const R := Nations.RED

var clock: SimClock
var eco: Economy
var rs: RoleService
var roster: CrewRoster
var career: CareerService
var council: Council
var svc: IntelService
var rr: RadioReports


func before_each() -> void:
	CareerRules.reset()
	HonorRoll.path = "user://test_ehrentafel.cfg"
	if FileAccess.file_exists(HonorRoll.path):
		DirAccess.remove_absolute(HonorRoll.path)


func after_each() -> void:
	CareerRules.reset()
	HonorRoll.path = "user://ehrentafel.cfg"


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


## Blau: Tanklager bei x = 0 und eine Stellung bei x = 9 km; Rot: Stellung bei x = 11 km, Raffinerie bei x = 20 km.
## Front (Mittelsenkrechte der nächsten Anlagen) liegt bei x = 10 km.
func _setup(fleet := 3) -> void:
	clock = _node(SimClock.new(), "SimClock")
	_node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	var bus: RequestBus = _node(RequestBus.new(), "Requests")
	svc = _node(IntelService.new(), "Intel")
	rr = _node(RadioReports.new(), "Radio")
	eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(0, 0, 0))
	eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(9000, 0, 0))
	eco.add_structure(Economy.load_def(&"depot"), R, &"r_depot", Vector3(11000, 0, 0))
	eco.add_structure(Economy.load_def(&"refinery"), R, &"r_ref", Vector3(20000, 0, 0))
	for ne in eco.nations:               # ohne Test-Standorte von Economy.setup: nur die vier Anlagen oben
		ne.research.load_nodes()
		ne.aircraft.ready = 7
	eco.register(clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	RoleDesk.create(world, clock, rs)
	var gs := Gefechtsstand.create_services(world, clock, rs, bus)
	council = gs.council
	roster = _node(CrewRoster.new(), "CrewRoster")
	var fl := {B: [], R: []}
	for i in fleet:
		fl[B].append(10 + i)
		fl[R].append(20 + i)
	roster.setup(clock, rs, [], fl)
	career = _node(CareerService.new(), "Karriere")
	career.setup(clock, roster, null)


func _pilot(n: int, aid: int) -> Persona:
	return roster.pilot_of(n, aid)


func _rec(n: int, aid: int) -> PilotRecord:
	return career.record_of(_pilot(n, aid))


func test_territory_front() -> Array:
	_setup()
	var own := Territory.behind_m(B, Vector3(5000, 0, 0))
	var enemy := Territory.behind_m(B, Vector3(10800, 0, 0))
	var owner := Territory.owner_at(Vector3(12000, 0, 0))
	var ok: bool = own < 0.0 and enemy > 0.0 and enemy < 1000.0 and owner == R
	return [ok, "eigenes %.0f m, Feind %.0f m, Besitzer %d" % [own, enemy, owner]]


func test_rescue_own_territory() -> Array:
	_setup()
	var p := _pilot(B, 10)
	var rec := career.record_of(p)
	var pos := Vector3(4000, 0, 0)
	career.report_down(rec, pos, &"chute")
	clock.advance_steps(1)
	var missing := rec.status == PilotRecord.Status.MISSING and p.status == Persona.Status.AWAY
	var eta := career.rescue_eta(B, pos)
	clock.advance_steps(int(eta) - 5)
	var still := rec.status == PilotRecord.Status.MISSING
	clock.advance_steps(10)
	var back := rec.status == PilotRecord.Status.ACTIVE and p.status == Persona.Status.ACTIVE
	var texts := rr.reports.map(func(r): return RadioReports.text(r))
	var said: bool = texts.any(func(t): return String(t).contains("geborgen")) and texts.any(func(t): return String(t).contains("Bergungswagen"))
	var ok: bool = missing and still and back and said and eta > 60.0
	return [ok, "vermisst %s, ETA %.0f s, noch unterwegs %s, zurück %s, Funk %s" % [missing, eta, still, back, said]]


func test_enemy_race_3km_4min() -> Array:
	_setup()
	# knapp hinter der Front, nahe der eigenen Stellung: Rettungstrupp gewinnt (Gegner hat nichts gesehen)
	var r1 := _rec(B, 10)
	career.report_down(r1, Vector3(10400, 0, 0))
	# weiter drin (> 3 km): keine Rettung, nach höchstens 4 min gefangen
	var r2 := _rec(B, 11)
	career.report_down(r2, Vector3(14500, 0, 0))
	clock.advance_steps(2)
	var race1: Array = career.cases.filter(func(c): return c.rec == r1)[0].race
	var cap_t := -1.0
	for k in 300:
		clock.advance_steps(1)
		if cap_t < 0.0 and r2.status == PilotRecord.Status.CAPTURED:
			cap_t = float(k)
		if r1.status == PilotRecord.Status.ACTIVE and cap_t >= 0.0:
			break
	clock.advance_steps(400)
	var ok: bool = float(race1[0]) < CareerRules.RACE_MAX_S and r1.status == PilotRecord.Status.ACTIVE \
		and r2.status == PilotRecord.Status.CAPTURED and cap_t >= CareerRules.RACE_MAX_S - 5.0 and cap_t <= CareerRules.RACE_MAX_S + 5.0
	return [ok, "Trupp %.0f s → %s; tief drin gefangen nach %.0f s (%s)" % [float(race1[0]),
		PilotRecord.STATUS_NAMES[r1.status], cap_t, PilotRecord.STATUS_NAMES[r2.status]]]


func test_capture_interrogation_exchange() -> Array:
	_setup()
	var rec := _rec(B, 10)
	var fp0 := eco.nation(R).research.points
	var known0 := svc.intel(R).known_ids(B, -1).size() if svc.intel(R).has_method("known_ids") else 0
	career.report_down(rec, Vector3(15000, 0, 0))
	clock.advance_steps(int(CareerRules.RACE_MAX_S) + 5)
	var captured := rec.status == PilotRecord.Status.CAPTURED
	var fp_gain := eco.nation(R).research.points - fp0
	var knows: bool = svc.knows(R, eco.nation(B).structures[0].id) or svc.knows(R, eco.nation(B).structures[1].id)
	var replaced := roster.pilot_of(B, 10) != null and roster.pilot_of(B, 10).surname != rec.surname
	var honor := HonorBoard.lines(B)
	# Waffenstillstand → Austausch
	council.ceasefire_until_s = SimClock.now_s() + 600.0
	clock.advance_steps(2)
	var back := rec.status == PilotRecord.Status.ACTIVE
	var ok: bool = captured and fp_gain >= CareerRules.INTERROGATION_FP - 0.01 and knows and replaced and back \
		and "\n".join(honor).contains("gefangen")
	return [ok, "gefangen %s, Verhör +%.0f FP, Standort %s, Ersatz %s, Austausch %s, Tafel „%s“" % [captured, fp_gain,
		knows, replaced, back, honor[0] if not honor.is_empty() else ""]]


func test_hard_no_exchange_and_arcade_quick() -> Array:
	_setup()
	CareerRules.hardness = CareerRules.Hardness.HARD
	var rec := _rec(B, 10)
	career.report_down(rec, Vector3(15000, 0, 0))
	clock.advance_steps(int(CareerRules.RACE_MAX_S) + 5)
	council.ceasefire_until_s = SimClock.now_s() + 600.0
	clock.advance_steps(2)
	var hard_stays := rec.status == PilotRecord.Status.CAPTURED
	CareerRules.hardness = CareerRules.Hardness.ARCADE
	var r2 := _rec(B, 11)
	career.report_down(r2, Vector3(15000, 0, 0))
	clock.advance_steps(int(CareerRules.ARCADE_ENEMY_RETURN_S) + 3)
	var arcade_back := r2.status == PilotRecord.Status.ACTIVE
	var ok: bool = hard_stays and arcade_back
	return [ok, "Hart: bleibt gefangen %s; Arcade: zurück nach %.0f s %s" % [hard_stays, CareerRules.ARCADE_ENEMY_RETURN_S, arcade_back]]


func test_skills_by_doing_caps_and_off() -> Array:
	var rec := PilotRecord.new()
	rec.surname = "Haldmar"
	for i in 50:
		rec.add_skill(PilotSkills.GUNNERY, 1.0)            # „Farmen“ in einem Flug: gedeckelt
	var pend := rec.skill_pending[PilotSkills.GUNNERY]
	var lvl0 := rec.skill_level(PilotSkills.GUNNERY)
	rec.bank_flight()
	var lvl1 := rec.skill_level(PilotSkills.GUNNERY)
	for f in 20:
		for s in PilotSkills.COUNT:
			rec.add_skill(s, 10.0)
		rec.bank_flight()
	var max_mul := 1.0
	var min_mul := 1.0
	for m in [rec.spot_range_mul(), rec.g_tolerance_mul(), rec.repair_mul()]:
		max_mul = maxf(max_mul, m)
	for m in [rec.dispersion_mul(), rec.wound_mul()]:
		min_mul = minf(min_mul, m)
	var nav := rec.nav_radius_m()
	var base := AIDifficulty.load_level("erfahren")
	var ai := PilotSkills.ai_difficulty_for(base, rec)
	var fresh := PilotSkills.ai_difficulty_for(base, PilotRecord.new())
	CareerRules.skills = false
	var off := rec.spot_range_mul() == 1.0 and rec.dispersion_mul() == 1.0 and rec.nav_radius_m() == 0.0
	CareerRules.skills = true
	var ok: bool = pend <= PilotSkills.FLIGHT_CAP[PilotSkills.GUNNERY] and lvl0 == 0 and lvl1 == 1 \
		and absf(max_mul - 1.12) < 1e-4 and absf(min_mul - 0.88) < 1e-4 and nav == PilotSkills.NAV_RADIUS[3] \
		and ai.reaction_time < base.reaction_time and is_equal_approx(fresh.reaction_time, base.reaction_time) \
		and is_equal_approx(fresh.aim_error_mrad, base.aim_error_mrad) and off
	return [ok, "je Flug ≤ %.0f, Stufe %d→%d, Wirkung %.2f/%.2f, Navi %.0f m, KI Reaktion %.2f→%.2f, aus %s" % [pend, lvl0,
		lvl1, max_mul, min_mul, nav, base.reaction_time, ai.reaction_time, off]]


func test_death_successor_at_zero() -> Array:
	_setup()
	var h := career.make_human(1, B, "Brannak")
	h.add_skill(PilotSkills.OBSERVE, 4.0)
	h.bank_flight()
	career._kia(h, SimClock.now_s(), "abgeschossen")
	var h2 := career.make_human(1, B)
	var h3 := career.make_human(1, B)
	# KI: Pilot fällt → neue Person (Ersatz, bei null) kommt nach der Ausfallzeit an die Tür
	var p := _pilot(B, 10)
	var rec := career.record_of(p)
	rec.add_skill(PilotSkills.GUNNERY, 5.0)
	rec.bank_flight()
	career._kia(rec, SimClock.now_s(), "abgeschossen")
	var np := _pilot(B, 10)
	var nrec := career.record_of(np)
	var zero := nrec.skill_levels() == PackedInt32Array([0, 0, 0, 0, 0, 0]) and nrec.sorties == 0
	clock.advance_steps(int(CareerRules.REPLACE_S) + 5)
	var arrived := np.status == Persona.Status.ACTIVE
	var tafel := "\n".join(HonorBoard.lines(B))
	var ok: bool = h2.surname == "Brannak II" and h3.surname == "Brannak III" and h2.skill_level(PilotSkills.OBSERVE) == 0 \
		and np != p and zero and arrived and tafel.contains("gefallen") and tafel.contains(rec.surname)
	return [ok, "Nachfolger „%s“/„%s“, KI-Ersatz %s bei null %s, angekommen %s" % [h2.surname, h3.surname, np.display_name(), zero, arrived]]


func test_wreck_salvage_15min() -> Array:
	_setup()
	var pool := eco.nation(B).aircraft
	pool.ready = 3
	var rec := _rec(B, 10)
	career.report_down(rec, Vector3(3000, 0, 0), &"belly")
	clock.advance_steps(int(CareerRules.SALVAGE_S) - 10)
	var before := pool.ready
	clock.advance_steps(20)
	var after := pool.ready
	# Notlandung über Feindgebiet: kein Wrack
	career.report_down(_rec(B, 11), Vector3(14000, 0, 0), &"belly")
	var ok: bool = before == 3 and after == 4 and career.salvage.is_empty() and CareerRules.SALVAGE_S >= 900.0
	return [ok, "Hangar %d → %d nach %.0f min, Feindgebiet ohne Bergung %s" % [before, after, CareerRules.SALVAGE_S / 60.0,
		career.salvage.is_empty()]]


func test_ace_rank_and_hospital() -> Array:
	_setup()
	var rec := PilotRecord.new()
	rec.surname = "Varenti"
	rec.kills_pending = 4
	rec.bank_flight()
	var r4 := rec.rank_level()
	rec.kills_pending = 1
	rec.bank_flight()
	var r5 := rec.rank_level()
	# Lazarett mit Sanitätswesen kürzer
	var a := _rec(B, 10)
	career._hospital(a, SimClock.now_s(), 0.5)
	var t1 := a.status_until_s - SimClock.now_s()
	eco.nation(B).research.done.append(&"medical")
	var b := _rec(B, 11)
	career._hospital(b, SimClock.now_s(), 0.5)
	var t2 := b.status_until_s - SimClock.now_s()
	clock.advance_steps(int(t1) + 3)
	var healed := a.status == PilotRecord.Status.ACTIVE
	var ok: bool = r4 == 4 and r5 == 5 and t2 < t1 and healed
	return [ok, "Rang %d → %d (Ass), Lazarett %.0f s / mit Sanitätswesen %.0f s, genesen %s" % [r4, r5, t1, t2, healed]]


func test_honor_roll_local_chronicle() -> Array:
	var e := HonorRoll.append([{name = "Leutnant Arnulf Brannak", fate = "gefallen", sorties = 3, kills = 1}], "2026-12-26")
	var rec := HonorRoll.recent(5)
	var line := HonorRoll.line(rec[0]) if not rec.is_empty() else ""
	var digits := false
	for ch in line:
		if ch >= "0" and ch <= "9":
			digits = true
	var ok: bool = e == OK and rec.size() == 1 and line.contains("Brannak") and line.contains("drei Einsätze") and not digits
	return [ok, "gespeichert %d, „%s“" % [e, line]]


func test_career_deterministic() -> Array:
	var runs: Array = []
	for k in 2:
		for c in world.get_children():
			c.queue_free()
		await _step(2)
		EconomyEvents.reset()
		EntityIds.reset()
		_setup()
		career.report_down(_rec(B, 10), Vector3(4000, 0, 0))
		career.report_down(_rec(B, 11), Vector3(14500, 0, 0))
		career.report_down(_rec(B, 12), Vector3(10400, 0, 0), &"belly")
		clock.advance_steps(1200)
		runs.append(str(career.to_array()) + str(roster.to_array()))
	return [runs[0] == runs[1], "zwei Läufe gleich %s" % [runs[0] == runs[1]]]


func test_enemy_ace_named_on_radio() -> Array:
	_setup()
	var a := _spawn(false, 900.0, 80.0, 0.8)
	var b := _spawn(false, 900.0, 80.0, 0.8)
	a.nation_id = B
	b.nation_id = R
	b.global_position = a.global_position + Vector3(1200, 0, 0)
	var ace := PilotRecord.new()
	ace.nation_id = R
	ace.surname = "Varenti"
	ace.rank = 4
	ace.kills = 5
	b.pilot = ace
	var rookie := PilotRecord.new()
	rookie.surname = "Moravi"
	rookie.nation_id = R
	await _step(2)
	career._aces([a, b])
	career._aces([a, b])                   # nur einmal je 10 min
	var t := rr.reports.filter(func(r): return r.key == &"enemy_ace" and r.nation == B)
	b.pilot = rookie
	career._ace_said.clear()
	career._aces([a, b])
	var t2 := rr.reports.filter(func(r): return r.key == &"enemy_ace")
	var text := RadioReports.text(t[0]) if not t.is_empty() else ""
	var ok: bool = t.size() == 1 and t2.size() == 1 and text.contains("Varenti")
	return [ok, "Meldungen %d (Neuling danach %d): „%s“" % [t.size(), t2.size(), text]]


## Echte Partie: Spieler hat einen benannten Piloten, KI-Maschinen tragen die Akte ihrer Person, Ehrentafel hängt im
## Anbau; vermisst → Neustart gesperrt, Angebot „als Kamerad weiterfliegen“ → Tausch der Akten → Start wieder frei.
func test_match_career_wiring_and_swap() -> Array:
	Game.scenario_kind = Game.SCENARIO_MATCH
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(40)
	var m := g.m4
	if m == null or m.career == null:
		g.queue_free()
		await _step(3)
		Game.scenario_kind = &""
		return [false, "keine Karriere in der Partie"]
	var cs := m.career
	var pl: Aircraft = g.player_aircraft
	var named: bool = pl.pilot is PilotRecord and (pl.pilot as PilotRecord).surname != "" and (pl.pilot as PilotRecord).human
	var ai_ok := true
	for e in m.dispatcher.entries(Nations.BLUE):
		var a: Aircraft = e.aircraft
		var p := m.crewmates.pilot_of(Nations.BLUE, a.entity_id)
		ai_ok = ai_ok and p != null and a.pilot == cs.record_of(p)
	var board := m.post.find_child("Ehrentafel", true, false) != null
	var me: PilotRecord = pl.pilot
	cs.report_down(me, pl.global_position + Vector3(0, 0, 400))
	await _step(70)
	var gate_closed := not m._spawn_gate(pl)
	var reqs: Array = RequestBus.current.open_for_all(&"career_swap")
	var offered := not reqs.is_empty()
	if offered:
		RequestBus.current.answer((reqs[0] as RequestBus.Request).id, &"accept", m.peer)
	await _step(70)
	var now_rec: PilotRecord = cs.human.get(m.peer, null)
	var swapped := now_rec != null and now_rec != me and now_rec.available() and pl.pilot == now_rec
	var gate_open := cs.player_can_fly()
	var ok: bool = named and ai_ok and board and gate_closed and offered and swapped and gate_open
	g.queue_free()
	await _step(3)
	Game.scenario_kind = &""
	return [ok, "Spieler „%s“ %s, KI-Akten %s, Ehrentafel %s, Neustart gesperrt %s, Angebot %s, Tausch → „%s“ %s, frei %s" % [
		me.display_name, named, ai_ok, board, gate_closed, offered, now_rec.display_name if now_rec != null else "", swapped, gate_open]]


## M4.11 S5: Gefangener Spieler bekommt beim Neustart einen Nachfolger („II“) mit neuer Akte (früher alte Akte weiter).
func test_captured_player_successor() -> Array:
	_setup()
	var h := career.make_human(1, B, "Brannak")
	career.player_peer = 1
	var a := Aircraft.new()
	a.nation_id = B
	career.player_aircraft = a
	career.report_down(h, Vector3(15000, 0, 0))
	clock.advance_steps(int(CareerRules.RACE_MAX_S) + 5)
	var captured := h.status == PilotRecord.Status.CAPTURED
	career.on_respawned(a)
	var now_rec: PilotRecord = a.pilot
	var ok: bool = captured and now_rec != null and now_rec != h and now_rec.surname == "Brannak II" \
		and now_rec.status == PilotRecord.Status.ACTIVE and career.human.get(1) == now_rec
	var nm: String = now_rec.surname if now_rec != null else ""
	career.player_aircraft = null
	a.free()
	return [ok, "gefangen %s, neue Akte „%s“ (alt %s)" % [captured, nm, now_rec == h]]


## M4.11 S6: Tod bei harter Fallschirmlandung wird verbucht (gefallen, Fall weg, Ersatz, Ehrentafel).
func test_hard_chute_landing_kia() -> Array:
	_setup()
	var p := _pilot(B, 10)
	var rec := career.record_of(p)
	var ch := Parachute.new()
	ch.pilot = rec
	world.add_child(ch)
	ch.global_position = Vector3(4000, 3.0, 0)
	career.report_down(rec, ch.global_position, &"chute", false, ch)
	clock.advance_steps(1)
	ch.velocity = Vector3(0, -40.0, 0)       # Schirm zerrissen: Aufprall weit über LAND_KILL_SPEED
	for i in 10:
		if ch.on_ground:
			break
		ch.step(0.05)
	clock.advance_steps(2)
	var dead := not ch.survives and rec.status == PilotRecord.Status.KIA and rec.fate_s >= 0.0
	var no_case := career.cases.filter(func(c): return c.rec == rec).is_empty()
	var np := _pilot(B, 10)
	var replaced := np != null and np != p
	var tafel := "\n".join(HonorBoard.lines(B))
	var ok: bool = dead and no_case and replaced and tafel.contains("gefallen") and tafel.contains(rec.surname)
	ch.queue_free()
	return [ok, "gefallen %s, Fall offen %s, Ersatz %s, Tafel %s" % [dead, not no_case, replaced, tafel.contains(rec.surname)]]
