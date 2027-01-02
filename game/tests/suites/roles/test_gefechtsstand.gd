extends TestSuite
## Gefechtsstand und Arbeitsplätze, Teil A (docs/arbeitsplaetze_konzept.md): Steckbrett ↔ RoleService, Sichtbarkeit je
## Arbeitsplatz, Tagesarbeit am Platz / große Entscheidungen nur am Lagetisch, Abstimmung (Einzelspiel ohne Wartezeit,
## Anwesenheit, Frist, Gleichstand, Kapitulation, KI-Routing), Aufklärung steckt (Mensch/Melder-KI), Laufzettel (KI und
## Mensch), Server-Autorität, Determinismus, Aufbau in der Halle (freier Vorderteil, kurze Wege).

const SUITE := "fast"

var clock: SimClock
var reg: GroundTargetRegistry
var eco: Economy
var rs: RoleService
var bus: RequestBus
var svc: IntelService
var desk: RoleDesk
var rr: RadioReports
var cs: ConvoyService
var bs: BuildService
var md: MatchDirector
var council: Council
var pins: ReconPins
var slips: Laufzettel

const B := Nations.BLUE
const R := Nations.RED
const C := RoleService.Role.COMMAND
const S := RoleService.Role.SUPPLY
const F := RoleService.Role.FIELD
const W := RoleService.Role.WORKSHOP
const A := RoleService.Role.RECON


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup(with_build := false) -> void:
	clock = _node(SimClock.new(), "SimClock")
	reg = _node(GroundTargetRegistry.new(), "GroundTargets")
	eco = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	bus = _node(RequestBus.new(), "Requests")
	svc = _node(IntelService.new(), "Intel")
	rr = _node(RadioReports.new(), "Radio")
	if with_build:
		eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
		eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
		eco.add_structure(Economy.load_def(&"creek_bridge"), B, &"t_bridge", Vector3(2015, 0, 0))
		eco.add_structure(Economy.load_def(&"refinery"), R, &"r_ref", Vector3(9000, 0, 0))
		eco.register(clock)
		cs = _node(ConvoyService.new(), "Convoys")
		cs.setup(eco, RoadNet.from_dict(load("res://tests/suites/economy/test_convoys.gd").graph()), clock)
		bs = _node(BuildService.new(), "Build")
		bs.setup(eco, cs, clock)
		cs.register_handlers(rs)
		bs.register_handlers(rs)
	else:
		eco.setup(null, clock)
	md = _node(MatchDirector.new(), "MatchDirector")
	md.setup(eco, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	eco.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	desk = RoleDesk.create(world, clock, rs)
	var gs := Gefechtsstand.create_services(world, clock, rs, bus)
	council = gs.council
	pins = gs.pins
	slips = gs.slips


func _red(def_id: StringName) -> Structure:
	return eco.nation(R).first_of(def_id)


func _see(s: Structure) -> void:
	svc.observe(B, s.position + Vector3(0, 800, 0), 800.0)


func _last_ok(kind: StringName) -> Dictionary:
	for i in range(rs.action_log.size() - 1, -1, -1):
		if rs.action_log[i].kind == kind:
			return rs.action_log[i]
	return {}


func _texts() -> Array:
	var out: Array = []
	for r in rr.reports:
		out.append(RadioReports.text(r))
	return out


# --- Steckbrett ----------------------------------------------------------------------------------------------

func test_peg_board_roleservice() -> Array:
	_setup()
	var p0 := PegBoard.plates(rs, B).map(func(p): return p.plate)
	var h1 := PegBoard.hang(rs, 1, B, S)
	var h2 := PegBoard.hang(rs, 2, B, S)                    # besetzt
	var u2 := PegBoard.unhang(rs, 2, B, S)                  # nicht sein Schild
	var p1: Dictionary = PegBoard.plates(rs, B)[1]
	var recon := PegBoard.hang(rs, 3, B, A)                 # Aufklärung am Steckbrett übernehmbar
	Authority.simulate_client = true
	var client := PegBoard.hang(rs, 4, B, F)
	var client_off := PegBoard.unhang(rs, 1, B, S)
	Authority.simulate_client = false
	var u1 := PegBoard.unhang(rs, 1, B, S)
	var plain := RoleService.new()                          # Vertragsstand ohne Gefechtsstand: Aufklärung nur KI
	var plain_recon := plain.request_take(1, B, A)
	plain.free()
	var R_ := RoleService.Result
	var ok: bool = p0 == ["KI", "KI", "KI", "KI", "KI"] and h1 == R_.OK and h2 == R_.OCCUPIED and u2 == R_.NOT_OCCUPANT \
		and p1.plate == "Spieler 1" and not p1.ai and recon == R_.OK and rs.occupant(B, A) == 3 \
		and client == R_.NOT_SERVER and client_off == R_.NOT_SERVER and u1 == R_.OK and rs.is_ai(B, S) and plain_recon == R_.NOT_ALLOWED
	return [ok, "Schilder %s, aufhängen %d/%d, fremd abnehmen %d, Schild „%s“, Aufklärung %d, Client %d/%d, abnehmen %d, ohne Gefechtsstand %d" % [
		p0, h1, h2, u2, p1.plate, recon, client, client_off, u1, plain_recon]]


func test_peg_board_visual_interaction() -> Array:
	_setup()
	var pb := PegBoardVisual.new()
	pb.nation_id = B
	world.add_child(pb)
	var row: Dictionary = pb.rows[W]
	var pt: Interactable = row.point
	var before := pt.actions_for(null).map(func(a): return a.id)
	pt.performed.emit(PegBoardVisual.ACT_HANG, null)
	var taken := rs.occupant(B, W)
	var plate := pb.plate_of(W)
	var after := pt.actions_for(null).map(func(a): return a.id)
	rs.release(1, B, W)                                     # auch über RoleService direkt: Schild folgt (role_changed)
	var plate2 := pb.plate_of(W)
	var ok: bool = before == [PegBoardVisual.ACT_HANG] and taken == 1 and plate == "Spieler 1" \
		and after == [PegBoardVisual.ACT_TAKE_OFF] and plate2 == "KI" and pb.rows.size() == 5
	return [ok, "Aktionen vorher %s, übernommen %d, Schild „%s“, nachher %s, nach Abgabe „%s“" % [before, taken, plate, after, plate2]]


# --- Sichtbarkeit und Tagesarbeit ---------------------------------------------------------------------------

func test_visibility_per_workplace() -> Array:
	_setup()
	_see(_red(&"refinery"))
	var view := NationView.new(B)
	var now := SimClock.now_s()
	var t := {}
	for p in Workplaces.PLACES:
		t[p] = "\n".join(Workplaces.lines(p, view, now))
	var supply_ok: bool = String(t[Workplaces.SUPPLY]).contains("Lager") and not String(t[Workplaces.SUPPLY]).contains("Feindziel")
	var recon_ok: bool = String(t[Workplaces.RECON]).contains("Feindziel") and not String(t[Workplaces.RECON]).contains("Lager ")
	var ws_ok: bool = String(t[Workplaces.WORKSHOP]).contains("Maschinen bereit") and not String(t[Workplaces.WORKSHOP]).contains("Betrieb") \
		and not String(t[Workplaces.WORKSHOP]).contains("Feindziel")
	var field_ok: bool = not String(t[Workplaces.FIELD]).contains("Lager ") and not String(t[Workplaces.FIELD]).contains("Feindziel")
	var pilots_ok: bool = not String(t[Workplaces.PILOTS]).contains("Lager ")
	var table_ok: bool = String(t[Workplaces.LAGETISCH]).contains("Lager") and String(t[Workplaces.LAGETISCH]).contains("Feindziel")
	# Gesamtbild nur am Lagetisch: kein Arbeitsplatz sieht Lager UND Feindlage
	var only_table := true
	for p in Workplaces.DESKS:
		if Workplaces.can_see(p, Workplaces.ENEMY) and (Workplaces.can_see(p, Workplaces.STOCKS) or Workplaces.can_see(p, Workplaces.FIELD_STOCKS)):
			only_table = false
	var ok := supply_ok and recon_ok and ws_ok and field_ok and pilots_ok and table_ok and only_table
	return [ok, "Nachschub %s, Aufklärung %s, Werkstatt %s, Platzleitung %s, Piloten %s, Lagetisch %s, Gesamtbild nur am Tisch %s" % [
		supply_ok, recon_ok, ws_ok, field_ok, pilots_ok, table_ok, only_table]]


func _workplace(place: StringName) -> Workplace:
	var w := Workplace.new()
	w.place_id = place
	w.nation_id = B
	w.show_ui = false
	world.add_child(w)
	return w


func test_workplace_daily_and_big_only_at_table() -> Array:
	_setup(true)
	var own := eco.nation(B).first_of(&"fuel_store")
	own.state = Structure.State.DAMAGED
	var wf := _workplace(Workplaces.FIELD)
	# KI führt: keine Vordrucke der Tagesarbeit – nur „Namensschild hierher holen“ (M4.7 L23)
	var none: int = (wf.content(1).actions as Array).filter(func(a): return a.group != "Rolle").size()
	rs.request_take(1, B, F)
	var acts: Array = wf.content(1).actions
	var build := acts.filter(func(a): return a.cmd.kind == RoleCommand.QUEUE_BUILD)
	var r1 := wf.request(1, build[0].cmd) if not build.is_empty() else -1
	clock.advance_steps(1)
	var applied := _last_ok(RoleCommand.QUEUE_BUILD)
	var stranger := wf.request(2, build[0].cmd) if not build.is_empty() else -1
	rs.request_take(1, B, W)
	var ww := _workplace(Workplaces.WORKSHOP)
	var wacts: Array = ww.content(1).actions
	var no_research := wacts.filter(func(a): return a.cmd.kind == RoleCommand.CHOOSE_RESEARCH).is_empty()
	var big := ww.request(1, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = &"tier2"}))
	var ok: bool = none == 0 and not build.is_empty() and r1 == RoleService.Result.OK and not applied.is_empty() and bool(applied.ok) \
		and int(applied.peer) == 1 and stranger == RoleService.Result.NOT_OCCUPANT and no_research and big == RoleService.Result.NOT_ALLOWED
	return [ok, "ohne Rolle %d Vordrucke, Bau %d → %s, Fremder %d, Werkstatt ohne Forschung %s, Forschung am Platz %d" % [
		none, r1, applied, stranger, no_research, big]]


func test_lagetisch_shows_only_big_decisions() -> Array:
	_setup()
	var ref := _red(&"refinery")
	_see(ref)
	pins.pin_now(B, ref.id)
	rs.request_take(1, B, C)
	rs.request_take(1, B, S)
	var m := StrategyMap.new()
	m.lagetisch = true
	m.setup(NationView.new(B), MapAccess.Access.PLAN, 1)
	m.selected_id = ref.id
	m.tab = C
	var ca := RoleTabs.actions(m)
	var kinds := ca.map(func(a): return StringName(a.cmd.kind))
	var proposes := ca.filter(func(a): return a.cmd.kind == Council.PROPOSE).map(func(a): return int(a.cmd.topic))
	m.tab = S
	var sa := RoleTabs.actions(m)
	var take := m.toggle_take()
	m.free()
	var ok: bool = not kinds.has(RoleCommand.ORDER_MAJOR_RAID) and not kinds.has(RoleCommand.CHOOSE_RESEARCH) \
		and proposes.has(Council.Topic.MAJOR_RAID) and proposes.has(Council.Topic.FOCUS) and proposes.has(Council.Topic.RESEARCH) \
		and proposes.has(Council.Topic.CAPITULATION) and proposes.has(Council.Topic.CEASEFIRE) and kinds.has(RoleCommand.POST_BOUNTY) \
		and sa.filter(func(a): return a.cmd.kind == RoleCommand.DISPATCH_CONVOY or a.cmd.kind == RoleCommand.SET_MIN_STOCK).is_empty() \
		and take == RoleService.Result.NOT_ALLOWED
	return [ok, "Einsatzleiter: Fragen %s, Arten %s; Nachschub-Mappe %d Vordrucke; Übernehmen am Tisch %d" % [proposes, kinds, sa.size(), take]]


# --- Abstimmung ---------------------------------------------------------------------------------------------------

func test_council_single_player_no_wait() -> Array:
	_setup()
	rs.request_take(1, B, C)
	council.set_present(1, B, true)
	var node: StringName = eco.nation(B).research.choosable()[0]
	var r := council.propose(1, B, Council.Topic.RESEARCH, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = node}))
	var votes := council.session(B).votes.size()
	var waiting := council.waiting_for(B)
	clock.advance_steps(2)
	var last := council.last_decided(B)
	var chosen := _last_ok(RoleCommand.CHOOSE_RESEARCH)
	var called := _texts().filter(func(t): return t.begins_with("Glocke")).size()
	var ok: bool = r == RoleService.Result.OK and votes == 5 and waiting.is_empty() and council.session(B) == null \
		and last != null and last.result == &"angenommen" and not chosen.is_empty() and bool(chosen.ok) and called == 1
	return [ok, "Frage %d, Stimmen sofort %d (KI vertritt), wartet auf %s, Ergebnis %s, Forschung %s, Glocke %d" % [
		r, votes, waiting, last.result if last != null else "-", chosen, called]]


func test_council_presence_deadline_and_tie() -> Array:
	_setup()
	for i in 5:
		rs.request_take(i + 1, B, Council.VOTERS[i])
	for p in [1, 2, 3, 4]:
		council.set_present(p, B, true)                     # Aufklärung (Peer 5) ist nicht am Tisch
	council.propose(1, B, Council.Topic.CEASEFIRE)
	var s := council.session(B)
	var recon_ai: bool = s.votes.has(A) and bool(s.votes[A].ai)
	var wait0 := council.waiting_for(B)
	var not_present := council.vote(5, B, A, Council.YES)
	var wrong_role := council.vote(2, B, F, Council.NO)
	council.vote(2, B, S, Council.NO)
	council.vote(3, B, F, Council.ABSTAIN)
	clock.advance_steps(3)
	var still_open := council.session(B) != null           # Werkstatt (anwesend) hat noch nicht gestimmt
	council.vote(4, B, W, Council.NO)
	# Aufklärung-KI stimmt beim Waffenstillstand mit Nein (Lage hält): Ja 1, Nein 3 → abgelehnt
	clock.advance_steps(1)
	var first := council.last_decided(B)
	# Gleichstand: Ja (Einsatzleiter) + Ja (Werkstatt) gegen Nein (Nachschub) + Nein (Aufklärung-KI), Enthaltung
	clock.advance_steps(1)
	council.propose(1, B, Council.Topic.CEASEFIRE)
	council.vote(2, B, S, Council.NO)
	council.vote(3, B, F, Council.ABSTAIN)
	council.vote(4, B, W, Council.YES)
	clock.advance_steps(1)
	var tie := council.last_decided(B)
	# Frist: anwesender Mensch stimmt nicht – nach DEADLINE_S vertritt ihn die KI
	council.propose(1, B, Council.Topic.CEASEFIRE)
	clock.advance_steps(int(Council.DEADLINE_S) - 5)
	var before_deadline := council.session(B) != null
	clock.advance_steps(10)
	var late := council.last_decided(B)
	var late_ai: bool = late != null and bool(late.votes[S].ai)
	var ok: bool = recon_ai and wait0 == [S, F, W] and not_present == RoleService.Result.NOT_ALLOWED \
		and wrong_role == RoleService.Result.NOT_OCCUPANT and still_open and first != null and first.result == &"abgelehnt" \
		and tie != null and tie.by_tie and tie.result == &"angenommen" and council.ceasefire_offered.has(B) \
		and before_deadline and late != null and late.id != tie.id and late_ai
	return [ok, "abwesend → KI %s, wartet %s, abwesend stimmt %d, fremde Rolle %d, offen %s, 1. %s, Gleichstand %s/%s, Frist %s → KI %s" % [
		recon_ai, wait0, not_present, wrong_role, still_open, first.result if first else "-", tie.by_tie if tie else false,
		tie.result if tie else "-", before_deadline, late_ai]]


func test_council_capitulation_ends_match() -> Array:
	_setup()
	for i in 5:
		rs.request_take(i + 1, B, Council.VOTERS[i])
		council.set_present(i + 1, B, true)
	council.propose(1, B, Council.Topic.CAPITULATION)
	for i in range(1, 5):
		council.vote(i + 1, B, Council.VOTERS[i], Council.YES)
	clock.advance_steps(1)
	var ok: bool = md.phase == MatchDirector.Phase.ENDED and md.winner == R and md.end_reason == &"capitulation"
	return [ok, "Partie %d, Sieger %d, Grund %s" % [md.phase, md.winner, md.end_reason]]


func test_council_server_only_and_routing() -> Array:
	_setup()
	rs.request_take(1, B, C)
	Authority.simulate_client = true
	var p := council.propose(1, B, Council.Topic.CEASEFIRE)
	var v := council.vote(1, B, C, Council.YES)
	Authority.simulate_client = false
	# KI-Einsatzleiter einer Nation ohne Menschen entscheidet allein (wie M4) …
	var node: StringName = eco.nation(R).research.choosable()[0]
	rs.submit(0, R, C, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = node}))
	clock.advance_steps(1)
	var red_direct := _last_ok(RoleCommand.CHOOSE_RESEARCH)
	var red_no_session := council.session(R) == null
	# … hält ein Mensch eine Rolle, wird der KI-Befehl zur Frage an die Lagebesprechung
	rs.release(1, B, C)
	rs.request_take(1, B, S)
	var bnode: StringName = eco.nation(B).research.choosable()[0]
	rs.submit(0, B, C, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = bnode}))
	clock.advance_steps(1)
	var routed: bool = rs.action_log.back().kind == RoleCommand.CHOOSE_RESEARCH and not bool(rs.action_log.back().ok)
	var opened: bool = council.session(B) != null or council.last_decided(B) != null
	clock.advance_steps(2)
	var dec := council.last_decided(B)
	var executed := _last_ok(RoleCommand.CHOOSE_RESEARCH)
	var ok: bool = p == RoleService.Result.NOT_SERVER and v == RoleService.Result.NOT_SERVER and bool(red_direct.get("ok", false)) \
		and red_no_session and routed and opened and dec != null and dec.result == &"angenommen" and int(executed.nation) == B and bool(executed.ok)
	return [ok, "Client %d/%d, Rot allein %s, umgeleitet %s, Beschluss %s, ausgeführt %s" % [p, v, red_direct.get("ok", false), routed,
		dec.result if dec else "-", executed]]


# --- Aufklärung steckt --------------------------------------------------------------------------------------------

func test_recon_pins_table_display() -> Array:
	_setup()
	rs.request_take(1, B, A)
	var ref := _red(&"refinery")
	_see(ref)
	var view := NationView.new(B)
	var known := view.enemy_known().map(func(r): return r.entity_id).has(ref.id)
	var m := StrategyMap.new()
	m.lagetisch = true
	m.setup(view, MapAccess.Access.PLAN, 1)
	var shown := func() -> bool:
		return m.visible_entries(SimClock.now_s()).any(func(e): return not e.own and e.id == ref.id)
	var fig := func() -> bool:
		return TableFigures.figures_for(view, SimClock.now_s()).any(func(f): return f.key == "e%d" % ref.id)
	clock.advance_steps(int(ReconPins.MELDER_DELAY_S) * 2)
	var hidden_human: bool = not shown.call() and not fig.call() and pins.pending(B).has(ref.id)
	var wp := _workplace(Workplaces.RECON)
	var pin_acts: Array = wp.content(1).actions.filter(func(a): return a.cmd.kind == RoleCommand.PIN_TARGET \
		and int(a.cmd.get("target_id", 0)) == ref.id)
	var r := wp.request(1, pin_acts[0].cmd) if not pin_acts.is_empty() else -1
	clock.advance_steps(1)
	var shown_after: bool = shown.call() and fig.call()
	# Melder-KI: Rolle frei → neues Ziel steckt nach MELDER_DELAY_S
	rs.release(1, B, A)
	var mine: Structure = null
	for st in eco.nation(R).structures:
		if not svc.intel(B).knows(st.id) and st.position.distance_to(ref.position) > 4000.0:
			mine = st
			break
	_see(mine)
	clock.advance_steps(int(ReconPins.MELDER_DELAY_S) - 5)
	var early := pins.is_pinned(B, mine.id)
	clock.advance_steps(8)
	var late := pins.is_pinned(B, mine.id)
	var still_known := svc.intel(B).knows(mine.id) and svc.intel(B).knows(ref.id)
	m.free()
	var ok: bool = known and hidden_human and r == RoleService.Result.OK and shown_after and not early and late and still_known
	return [ok, "Wissen %s, ungesteckt verborgen %s, stecken %d → sichtbar %s, Melder vor Frist %s, danach %s, Intel unverändert %s" % [
		known, hidden_human, r, shown_after, early, late, still_known]]


## M4.9 (Teil B Punkt 6): frisch gesteckte Ziele tragen eine Nadel; hat der Melder (KI) gesteckt, steht kurz seine
## Figur daneben. Startwissen und vom Spieler Gestecktes bringen keinen Melder.
func test_fresh_pin_and_melder_figure() -> Array:
	_setup()
	var view := NationView.new(B)
	var ref := _red(&"refinery")
	_see(ref)
	clock.advance_steps(int(ReconPins.MELDER_DELAY_S) + 3)          # Rolle frei → Melder steckt
	var figs := func() -> Array: return TableFigures.figures_for(view, SimClock.now_s())
	var fig := func(key: String) -> Dictionary:
		for f in figs.call():
			if f.key == key:
				return f
		return {}
	var fresh: bool = fig.call("e%d" % ref.id).get("fresh", false)
	# der Überflug deckt mehrere Anlagen auf; der Melder steht an einer davon
	var melder: bool = figs.call().any(func(f): return f.kind == &"melder")
	clock.advance_steps(int(TableFigures.MELDER_S) + 1)
	var gone: bool = not figs.call().any(func(f): return f.kind == &"melder") and bool(fig.call("e%d" % ref.id).fresh)
	clock.advance_steps(int(TableFigures.FRESH_S))
	var old: bool = not bool(fig.call("e%d" % ref.id).fresh)
	var other: Structure = null
	for st in eco.nation(R).structures:
		if not svc.intel(B).knows(st.id) and st.position.distance_to(ref.position) > 4000.0:
			other = st
			break
	_see(other)
	pins.pin_now(B, other.id)                                       # Spieler steckt: Nadel ja, Melder nein
	var by_hand: bool = bool(fig.call("e%d" % other.id).fresh) and (fig.call("m%d" % other.id) as Dictionary).is_empty()
	var ok := fresh and melder and gone and old and by_hand
	return [ok, "Nadel %s, Melder %s, Melder weg %s, Nadel weg %s, von Hand ohne Melder %s" % [fresh, melder, gone, old, by_hand]]


# --- Laufzettel ---------------------------------------------------------------------------------------------------

## M4.9 (Teil B Punkt 7): Nachschub → Einsatzleiter „Begleitschutz“ für eine rollende Kolonne.
func test_laufzettel_escort() -> Array:
	_setup(true)
	rs.request_take(1, B, S)
	rs.request_take(1, B, C)
	var none := slips.send(1, B, S, Laufzettel.ESCORT)             # keine Kolonne unterwegs
	Goods.put(eco.nation(B).store(eco.structure_at(&"t_depot").id), Goods.AVGAS, 4000.0)
	var cid := cs.dispatch(B, eco.structure_at(&"t_depot").id, eco.structure_at(&"t_fuel").id, {Goods.AVGAS: 1200.0})
	var c := cs.get_convoy(cid)
	for i in 600:                              # verladen, bis die Kolonne rollt
		if c.is_moving():
			break
		clock.advance_steps(1)
	var id := slips.send(1, B, S, Laufzettel.ESCORT)
	var marked := c.escort_request == id and id != 0
	var twice := slips.send(1, B, S, Laufzettel.ESCORT)
	var in_box := slips.inbox(B, C).size()
	slips.answer(1, id, &"decline")
	var freed := c.escort_request == 0
	var again := slips.send(1, B, S, Laufzettel.ESCORT)
	slips.answer(1, again, &"accept")
	var done: bool = not slips.done.is_empty() and bool(slips.done.back().ok) and c.escort_request == again
	var ok := none == 0 and marked and twice == 0 and in_box == 1 and freed and again != 0 and done
	return [ok, "ohne Kolonne %d, Zettel %d (vermerkt %s), doppelt %d, im Korb %d, abgelehnt frei %s, angenommen %s" % [none,
		id, marked, twice, in_box, freed, done]]


func test_laufzettel_ai_and_human() -> Array:
	_setup(true)
	var fs := eco.nation(B).first_of(&"fuel_store")
	fs.state = Structure.State.DAMAGED
	rs.request_take(1, B, W)
	var id := slips.send(1, B, W, Laufzettel.REPAIR)
	var foreign := slips.send(2, B, W, Laufzettel.REPAIR)          # hält die Werkstatt nicht
	var not_allowed := slips.send(1, B, W, Laufzettel.RECON)       # Werkstatt schickt keine Aufklärungszettel
	var in_box := slips.inbox(B, F).size()
	clock.advance_steps(int(Laufzettel.AI_DELAY_S) + 2)
	var ai_done: bool = slips.done.size() == 1 and bool(slips.done[0].ok) and int(slips.done[0].by_peer) == 0
	var queued := bs.queue_of(B).any(func(o): return o.target_id == fs.id)
	# Mensch in der Platzleitung: Zettel bleibt im Korb, bis er ihn erledigt
	rs.request_take(2, B, F)
	bs.queue_of(B).clear()
	var id2 := slips.send(1, B, W, Laufzettel.REPAIR)
	clock.advance_steps(int(Laufzettel.AI_DELAY_S) + 5)
	var waits := slips.inbox(B, F).size() == 1
	var wf := _workplace(Workplaces.FIELD)
	var box: Array = wf.content(2).inbox
	var stranger := slips.answer(1, id2, &"accept")
	var r := wf.request(2, box[0].choices[0].cmd) if not box.is_empty() and not (box[0].choices as Array).is_empty() else -1
	clock.advance_steps(1)
	var human_done: bool = slips.done.size() == 2 and bool(slips.done[1].ok) and int(slips.done[1].by_peer) == 2
	var by_human := _last_ok(RoleCommand.QUEUE_BUILD)
	var radio := _texts()
	var radio_ok := radio.any(func(t): return t.begins_with("Laufzettel von Werkstatt an Platzleitung")) \
		and radio.any(func(t): return t.begins_with("Platzleitung hat den Laufzettel erledigt"))
	var ok: bool = id != 0 and foreign == 0 and not_allowed == 0 and in_box == 1 and ai_done and queued and waits \
		and not box.is_empty() and not stranger and r == RoleService.Result.OK and human_done and int(by_human.peer) == 2 and radio_ok
	return [ok, "Zettel %d, fremd %d, unerlaubt %d, im Korb %d, KI erledigt %s (Bau %s), Mensch: wartet %s, Fremder %s, erledigt %d → %s, Funk %s" % [
		id, foreign, not_allowed, in_box, ai_done, queued, waits, stranger, r, human_done, radio_ok]]


# --- Determinismus ------------------------------------------------------------------------------------------------

func _run_once() -> Array:
	_setup(true)
	rs.request_take(1, B, C)
	council.set_present(1, B, true)
	_see(_red(&"refinery"))
	eco.nation(B).first_of(&"fuel_store").state = Structure.State.DAMAGED
	slips.send(1, B, C, Laufzettel.REPAIR)
	slips.send(1, B, C, Laufzettel.RECON)
	council.propose(1, B, Council.Topic.CEASEFIRE)
	clock.advance_steps(150)
	var out := [council.to_array(), pins.to_array(), slips.to_array(), rs.to_array(), bus.to_array()]
	for n in world.get_children():
		world.remove_child(n)
		n.free()
	EconomyEvents.reset()
	EntityIds.reset()
	return out


func test_gefechtsstand_deterministic() -> Array:
	var a := _run_once()
	var b := _run_once()
	var ok: bool = var_to_str(a) == var_to_str(b) and (a[1][B][0] as Array).size() >= 1 and (a[0][1] as Array).size() == 1
	return [ok, "gleich %s, gesteckt %s, Beschlüsse %d" % [var_to_str(a) == var_to_str(b), a[1][B][0], (a[0][1] as Array).size()]]


# --- Aufbau in der Halle ------------------------------------------------------------------------------------------

func test_gefechtsstand_layout_in_hall() -> Array:
	# M4.9: Name bleibt (Testliste), geprüft wird der Büro-Anbau hinter der Halle
	_setup()
	var g := Gefechtsstand.new()
	g.nation_id = B
	world.add_child(g)
	var front_free := g.front_is_free()
	var in_area := Workplaces.in_area(Workplaces.TABLE_POS) and Workplaces.in_area(g.peg_board.position)
	var far := 0.0
	for p in Workplaces.DESKS:
		in_area = in_area and Workplaces.in_area(Workplaces.DESK_POS[p])
		far = maxf(far, (Workplaces.DESK_POS[p] as Vector3).distance_to(Workplaces.TABLE_POS))
	var behind_hall: bool = Workplaces.AREA_Z.x + Gefechtsstand.HALL_OFFSET_Z >= AirfieldOps.HANGAR_BACK_Z and Workplaces.AREA_X + Workplaces.WALL_T <= AirfieldOps.HANGAR_HALF_W
	var points := Interactable.all().filter(func(i): return g.is_ancestor_of(i)).size()
	var table_ok: bool = g.table != null and g.table.lagetisch
	var meshes := g.find_children("*", "MeshInstance3D", true, false).filter(func(m): return not g._under_table(m)).size()
	# M4.8: +13 bewegliche Teile; M4.9: Wunschzettel der Bewaffnungstafel (7 × 3 × 2), Fenster, Lichtkegel, Figuren
	var ok: bool = meshes <= 200 and g.merged > 300 and front_free and in_area and behind_hall and far < 12.0 \
		and points == 1 + 5 + 5 + 1 + ArmsWishes.COLUMNS.size() and table_ok
	return [ok, "Meshes %d (zusammengefasst %d), Halle frei %s, im Anbau %s, hinter der Halle %s, weitester Platz %.1f m vom Lagetisch, Interaktionspunkte %d, Lagetisch %s" % [
		meshes, g.merged, front_free, in_area, behind_hall, far, points, table_ok]]


## M4.9 (PO 25.12.): Büro-Anbau an einer echten Halle – Tür in der Rückwand (Durchgang frei, daneben Wand), keine
## Kollisionsbox überlappt eine andere, Steckbrett gleich hinter der Tür, Startplatz im Anbau, jede Lampe hängt an
## einem Balken/der Decke (Kabel bis dort) oder steht auf einem Pult bzw. sitzt an der Wand, KI-Figuren sitzen an den
## Pulten der KI-Rollen und verschwinden, sobald ein Spieler die Rolle hält.
func test_annex_door_lamps_figures() -> Array:
	_setup()
	var ops := AirfieldOps.new()
	world.add_child(ops)
	var h := AirfieldOps.load_model("hangar")
	if h == null:
		return [false, "kein Hallenmodell"]
	h.name = "hangar"
	ops.add_child(h)
	AirfieldOps.dress_hangar(h)
	ops._hangar_collision(h)
	var g := Gefechtsstand.new()
	g.nation_id = B
	h.add_child(g)
	await _step(3)
	var overlaps := g.overlapping_boxes()
	var space := world.get_world_3d().direct_space_state
	var ray := func(x: float) -> bool:
		var q := PhysicsRayQueryParameters3D.create(g.to_global(Vector3(x, 1.0, 7.0)), g.to_global(Vector3(x, 1.0, 11.0)), Layers.WORLD)
		return not space.intersect_ray(q).is_empty()
	var door_open: bool = not ray.call(0.0)
	var wall_closed: bool = ray.call(5.0)
	var replaced := h.get_node_or_null("RueckwandMitTuer") != null
	# M4.9b: Fenster Anbau ↔ Halle – in der Ersatz-Rückwand kein Dreieck vor der Fenstermitte, Glas im Rahmen
	var holes := 0
	var wall_mi := h.get_node_or_null("RueckwandMitTuer") as MeshInstance3D
	for w in Workplaces.WINDOWS:
		if w[0] != &"vorn" or wall_mi == null:
			continue
		var pc := Vector2(float(w[1]), (Workplaces.WINDOW_Y.x + Workplaces.WINDOW_Y.y) * 0.5 + Gefechtsstand.HALL_FLOOR_Y)
		var covered := false
		var faces := wall_mi.mesh.get_faces()
		for fi in range(0, faces.size(), 3):
			if Geometry2D.point_is_inside_triangle(pc, Vector2(faces[fi].x, faces[fi].y), Vector2(faces[fi + 1].x, faces[fi + 1].y), Vector2(faces[fi + 2].x, faces[fi + 2].y)):
				covered = true
				break
		if not covered:
			holes += 1
	var panes := g.find_children("*", "Node3D", true, false).filter(func(n): return String(n.name).contains("Fenster")).size()
	replaced = replaced and holes == 2 and panes >= 5
	var peg_near := Vector2(Gefechtsstand.PEG_POS.x, Gefechtsstand.PEG_POS.z - Workplaces.AREA_Z.x).length() < 4.0
	var start_l := g.to_local(g.start_spot().origin)
	var start_in := Workplaces.in_area(start_l) and start_l.z > Workplaces.AREA_Z.x + 0.5
	var lamps := 0
	var bad := []
	for l: Light3D in g.find_children("*", "Light3D", true, false):
		lamps += 1
		var m: StringName = l.get_meta("mount", &"")
		match m:
			&"decke":
				var ay := float(l.get_meta("anchor_y"))
				if absf(float(l.get_meta("cable_top")) - ay) > 0.01 or ay < Workplaces.BEAM_Y - 0.01 or ay > Workplaces.CEILING_Y + 0.01:
					bad.append("%s Kabel bis %.2f, Balken/Decke %.2f" % [l.get_parent().name, float(l.get_meta("cable_top")), ay])
			&"pult":
				var by := float(l.get_meta("base_y"))
				if by < 0.77 or by > 0.83:
					bad.append("Tischlampe auf %.2f m" % by)
			&"wand":
				pass
			_:
				bad.append("%s ohne Halt" % l.name)
	var figs := g.figures.values()
	var seated := figs.size() == 4 and figs.all(func(f): return (f as DeskFigure).model == null or ((f as DeskFigure).seated \
		and absf((f as DeskFigure).hip_local.y - DeskFigure.SEAT_Y) < 0.05 and (f as DeskFigure).knee_local.z < (f as DeskFigure).hip_local.z - 0.2 \
		and (f as DeskFigure).foot_local.y < (f as DeskFigure).knee_local.y - 0.2 \
		and (f as DeskFigure).hand_local.y < 0.95 and (f as DeskFigure).hand_local.z < -0.4))      # Unterarme auf dem Pult
	var all_ai := figs.all(func(f): return (f as Node3D).visible)
	rs.request_take(1, B, S)
	g.update_figures()
	var supply_hidden := not (g.figures[Workplaces.SUPPLY] as Node3D).visible and (g.figures[Workplaces.FIELD] as Node3D).visible
	var ok: bool = overlaps.is_empty() and door_open and wall_closed and replaced and peg_near and start_in and bad.is_empty() \
		and lamps >= 6 and seated and all_ai and supply_hidden
	return [ok, "Überlappungen %s, Tür frei %s, Wand daneben %s, Rückwand mit Tür und 2 Hallenfenstern %s, Steckbrett an der Tür %s, Start im Anbau %s (%.1f/%.1f), Lampen %d (ohne Halt %s), Figuren sitzen %s, KI-Rollen besetzt %s, Spieler-Rolle ohne Figur %s" % [
		overlaps, door_open, wall_closed, replaced, peg_near, start_in, start_l.x, start_l.z, lamps, bad, seated, all_ai, supply_hidden]]


## M4.9 (PO-Zusatzauftrag 25.12.): Forschungstafel zeigt Erforschtes und Laufendes; Bewaffnungs-Wunschliste: KI-Werkstatt
## lehnt Gesperrtes ab (Forschung), ändert bei leerem Lager (Bomben), Mensch als Werkstatt entscheidet (nur er, auch per
## RPC), Ergebnis als Auftrag an den OrdnancePlanner, Rückmeldung an den Piloten, Zettel an der Tafel, Blatt „Wünsche“.
func test_research_board_and_arms_wishes() -> Array:
	_setup()
	var g := Gefechtsstand.new()
	g.nation_id = B
	world.add_child(g)
	var r: Research = eco.nation(B).research
	var first: StringName = r.choosable()[0]
	r.done.append(&"rapid_build")
	r.choose(first)
	var rl := ResearchBoard.lines(B)
	var research_ok := Array(rl).any(func(t): return String(t).begins_with("▶")) and Array(rl).any(func(t): return String(t).begins_with("✓"))
	var op := OrdnancePlanner.new()
	world.add_child(op)
	var plane := _spawn()
	plane.nation_id = B
	await _step(1)
	var pid := plane.entity_id
	var aw := ArmsWishes.current
	aw.aircraft_of = func(_n: int, p: int) -> int: return pid if p == 1 else 0
	aw.stock_of = func(_n: int, t: StringName) -> int: return 0 if t == &"bomb250" else 10
	var said := []
	aw.reported.connect(func(_n, p, t): said.append([p, t]))
	WeaponCatalog.reset()
	var r1 := ServerRequests.arms_wish(1, B, &"mgff_20")
	var no_plane := ServerRequests.arms_wish(5, B, &"mg_t1")
	g.arms_board.refresh()
	var slip := g.arms_board.slip_texts(&"mgff_20")
	clock.advance_steps(int(ArmsWishes.AI_DELAY_S) + 2)
	aw.tick()
	var rejected: bool = int(aw.wishes[pid].state) == ArmsWishes.State.REJECTED and String(aw.wishes[pid].reason).contains("erforscht")
	WeaponCatalog.unlock(B, &"waffe_127")
	aw.wish(1, B, &"hmg_127")
	aw.wish(1, B, &"jabo_heavy")
	clock.advance_steps(int(ArmsWishes.AI_DELAY_S) + 2)
	aw.tick()
	var changed: bool = int(aw.wishes[pid].state) == ArmsWishes.State.CHANGED and op.order_of(pid).get("gun", &"") == &"hmg_127"
	# Mensch hält die Werkstatt: KI wartet, nur der Inhaber entscheidet (auch über RPC)
	rs.request_take(2, B, W)
	aw.wish(1, B, &"jabo_light")
	clock.advance_steps(int(ArmsWishes.AI_DELAY_S) + 2)
	aw.tick()
	var waits: bool = int(aw.wishes[pid].state) == ArmsWishes.State.OPEN
	var sheet := AkteWorkshop.wishes_section(B, true)
	var sheet_ok: bool = (sheet.rows as Array).size() == 1 and not (sheet.rows[0].choices as Array).is_empty()
	var not_holder := ServerRequests.arms_decide(1, B, pid, ArmsWishes.CONFIRM)
	ServerRequests.current.simulate_rpc("_rpc_arms_decide", 2, [B, pid, String(ArmsWishes.CONFIRM), {}])
	var rpc_ok: bool = int(ServerRequests.current.last_result.get("arms_decide", -1)) == RoleService.Result.OK \
		and int(aw.wishes[pid].state) == ArmsWishes.State.CONFIRMED and int(op.order_of(pid).get("loadout", -1)) == StoresState.Loadout.JABO_LIGHT
	var feedback := said.filter(func(x): return int(x[0]) == 1).size() >= 4
	var ok: bool = research_ok and r1 == RoleService.Result.OK and no_plane == RoleService.Result.NOT_ALLOWED and slip.size() == 1 \
		and rejected and changed and waits and sheet_ok and not_holder == RoleService.Result.NOT_OCCUPANT and rpc_ok and feedback
	return [ok, "Forschungstafel %s (%s), Wunsch %d / ohne Maschine %d, Zettel %s, KI lehnt Gesperrtes ab %s, KI ändert bei leerem Lager %s, wartet auf Werkstatt-Spieler %s, Blatt %s, Nicht-Inhaber %d, Inhaber per RPC %s, Rückmeldungen %d" % [
		research_ok, " | ".join(rl.slice(0, 3)), r1, no_plane, slip, rejected, changed, waits, sheet_ok, not_holder, rpc_ok, said.size()]]


# --- M4.7 (Feedback M4.6 L7): Pfeiltasten-/Controller-Navigation an allen Arbeitsplätzen -------------------

func _key(code: int) -> void:
	for p in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


func _pad(button: int) -> void:
	for p in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = p
		Input.parse_input_event(ev)
		await _step(1)


func _stick_y(v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_LEFT_Y
	ev.axis_value = v
	Input.parse_input_event(ev)
	await _step(1)


## Jeder Arbeitsplatz: beim Öffnen ist der erste Vordruck markiert; ↓/↑ (Pfeiltasten), Kreuz ↑↓ und linker
## Stick gehen durch die Kette (rundum), der Fokus bleibt beim Neuaufbau, Enter/A führt aus (Schließen).
func test_workplace_arrow_and_pad_focus_chain() -> Array:
	_setup(true)
	var lines := []
	var ok := true
	for place in Workplaces.DESKS:
		var role: int = Workplaces.ROLE_OF[place]
		if role != RoleService.Role.PILOT:
			rs.request_take(1, B, role)
		var w := Workplace.new()
		w.place_id = place
		w.nation_id = B
		world.add_child(w)
		await _step(2)
		w.open_for(1)
		w.open_object()          # M4.13 Büro 3D: Mappe aufschlagen (Ebene 2), dann gelten die Pfeiltasten auf dem Papier
		await _step(5)           # Stellen der Akte entstehen mit dem ersten Bild des Papiers
		var p: WorkplacePanel = w.panel
		# M4.13 Büro 3D: die Stellen der Akte stehen vorn in der Kette (ohne Beschriftung) – Vergleich über einen Schlüssel
		# je Stelle (Id) bzw. Vordruck (Beschriftung), gemessen im Augenblick (Vordrucke werden beim Neuaufbau ersetzt)
		var n := p.buttons().size()
		var first := _nm(_fo(p))
		await _key(KEY_DOWN)
		var down := _nm(_fo(p))
		await _key(KEY_UP)
		var up := _nm(_fo(p))
		await _key(KEY_UP)
		var wrap := _nm(_fo(p))          # vom ersten nach oben = letzter (Schließen)
		await _pad(JOY_BUTTON_DPAD_DOWN)
		var pad_down := _nm(_fo(p))
		await _stick_y(0.9)
		var stick1 := _nm(_fo(p))
		await _stick_y(0.95)                  # gehalten: kein zweiter Schritt
		var stick_held := _nm(_fo(p))
		await _stick_y(0.0)
		p.refresh(true)
		await _step(2)
		var kept := _nm(_fo(p))
		var names := p.buttons().map(func(b): return _nm(b))
		var chain_ok: bool = first != "" and first == names[0] and wrap == names[n - 1] and up == first \
			and (n < 2 or (down == names[1] and pad_down == first and stick1 == names[1 % n] and stick_held == stick1 and kept == stick1))
		var desc := "%s: %d Knöpfe, erst „%s“, ↓ „%s“, rundum „%s“, Stick „%s“/„%s“, nach Neuaufbau „%s“" % [
			place, n, first, down, wrap, stick1, stick_held, kept]
		# Enter auf „Schließen“ schließt
		while p.focused_label() != "Schließen":
			await _key(KEY_DOWN)
		await _key(KEY_ENTER)
		await _step(1)
		var closed := not w.is_open()
		if role != RoleService.Role.PILOT:
			rs.release(1, B, role)
		ok = ok and chain_ok and closed
		lines.append("%s, chain %s, Enter schließt %s" % [desc, chain_ok, closed])
		w.queue_free()
		await _step(1)
	# Lagetisch: Pfeiltasten wie Kreuz ↑↓ (Befehlsliste)
	return [ok, "; ".join(lines)]


func _fo(p: WorkplacePanel) -> Control:
	return p.get_viewport().gui_get_focus_owner() if p.get_viewport() != null else null


func _nm(c: Variant) -> String:
	if c == null or not is_instance_valid(c):
		return ""
	if c is AkteSpot:
		return "Stelle %s" % (c as AkteSpot).id
	return (c as Button).text if c is Button else ""


## M4.7 (Feedback M4.6 L4, 15-19-18 „hinter der tafel drauf zugreifen“): Steckbrett und Pulte nur von vorn
## bedienbar – auch bei gedrehtem Brett; von hinten (durch das Brett) findet die Abfrage keinen Punkt.
func test_peg_board_only_from_front() -> Array:
	_setup()
	var out := []
	var ok := true
	for rot in [0.0, PI * 0.5, PI]:
		var pb := PegBoardVisual.new()
		pb.nation_id = B
		world.add_child(pb)
		pb.global_transform = Transform3D(Basis(Vector3.UP, rot), Vector3(10.0 * rot, 0.0, 0.0))
		var pt: Interactable = pb.rows[C].point
		var n := pb.global_transform.basis.z
		var front_pos := pt.global_position + n * 0.9
		var back_pos := pt.global_position - n * 0.7
		front_pos.y = pt.global_position.y - 0.2
		back_pos.y = front_pos.y
		var f := InteractionQuery.pick(front_pos, -n, [pt])
		var bk := InteractionQuery.pick(back_pos, n, [pt])
		ok = ok and f == pt and bk == null
		out.append("%.0f°: vorn %s, hinten %s" % [rad_to_deg(rot), f != null, bk != null])
		pb.queue_free()
	var wp := Workplace.new()
	wp.place_id = Workplaces.WORKSHOP
	wp.nation_id = B
	wp.show_ui = false
	world.add_child(wp)
	var p2: Interactable = wp.point
	var nz := wp.global_transform.basis.z
	var desk_front := InteractionQuery.pick(p2.global_position + nz * 0.8, -nz, [p2]) == p2
	var desk_back := InteractionQuery.pick(p2.global_position - nz * 1.2, nz, [p2]) == p2
	ok = ok and desk_front and not desk_back
	out.append("Pult vorn %s, hinten %s" % [desk_front, desk_back])
	return [ok, "; ".join(out)]


## M4.7 (Feedback M4.6 L8 „bank“): die Bank an der Einsatztafel hat eine Kollision – ein Strahl in Kniehöhe trifft sie.
func test_bench_has_collision() -> Array:
	var w := _workplace(Workplaces.PILOTS)
	await _step(2)
	var bench: Node3D = w.find_child("Bank", true, false)
	var hit := {}
	if bench != null:
		var c := bench.global_position + Vector3.UP * 0.3
		var q := PhysicsRayQueryParameters3D.create(c + bench.global_transform.basis.z * 2.0, c - bench.global_transform.basis.z * 2.0)
		q.collision_mask = Layers.WORLD
		hit = w.get_world_3d().direct_space_state.intersect_ray(q)
	var on_bench: bool = not hit.is_empty() and (hit.collider as Node).get_parent() == bench
	return [bench != null and on_bench, "Bank %s, Strahl trifft %s" % [bench != null, (hit.collider as Node).get_path() if not hit.is_empty() else "nichts"]]


## M4.7 (Feedback M4.6 L5, PO 23.12. „Übergabezettel ans Steckbrett“): Zettel nur mit eigener Rolle sichtbar und
## bedienbar; Umschreiben geht über RoleService.handover (gilt sofort für alle Rollen des Peers), Signal an die
## Partie (nächstes Einsteigen), rundum wie bisher → sparsam → aggressiv → wie bisher; fremde Peers ohne Rolle abgelehnt.
func test_handover_slip_on_peg_board_m4_7() -> Array:
	_setup()
	var pb := PegBoardVisual.new()
	pb.nation_id = B
	world.add_child(pb)
	var pt: Interactable = pb.handover_point
	var got := []
	pb.handover_changed.connect(func(p, pol): got.append([p, pol]))
	var hidden_without := not pb.handover_slip.visible and pt.actions_for(null).is_empty()
	var refused := pb.cycle_handover(1) == RoleService.Result.NOT_OCCUPANT
	pb.rows[S].point.performed.emit(PegBoardVisual.ACT_HANG, null)
	pb.rows[W].point.performed.emit(PegBoardVisual.ACT_HANG, null)
	var shown := pb.handover_slip.visible and pt.actions_for(null).size() == 1 and pb.handover_label.text.contains("wie bisher")
	var lbl0 := String(pt.get_action(PegBoardVisual.ACT_HANDOVER).label)
	pt.performed.emit(PegBoardVisual.ACT_HANDOVER, null)
	var sparing := rs.policy(B, S) == RoleService.Policy.SPARING and rs.policy(B, W) == RoleService.Policy.SPARING \
		and rs.policy(B, F) == RoleService.Policy.AS_BEFORE and pb.handover_label.text.contains("sparsam")
	pt.performed.emit(PegBoardVisual.ACT_HANDOVER, null)
	var aggressive := rs.policy(B, S) == RoleService.Policy.AGGRESSIVE
	pt.performed.emit(PegBoardVisual.ACT_HANDOVER, null)
	var wrapped := rs.policy(B, S) == RoleService.Policy.AS_BEFORE
	var sig_ok := got == [[1, 1], [1, 2], [1, 0]]
	var ok := hidden_without and refused and shown and lbl0.contains("„wie bisher“ → „sparsam“") and sparing and aggressive and wrapped and sig_ok
	return [ok, "ohne Rolle verborgen %s/abgelehnt %s, sichtbar %s („%s“), sparsam %s, aggressiv %s, rundum %s, Signal %s" % [
		hidden_without, refused, shown, lbl0, sparing, aggressive, wrapped, got]]


## M4.7 (Feedback M4.6 L6, PO 23.12. „Mappe rechts startet zugeklappt“): Lagetisch öffnet mit zugeklappter Mappe
## (Karte über die ganze Breite, Mitte = Bildmitte, Reiter bleiben); M / Y klappt auf und zu, ↑↓ und Reiterklick öffnen;
## eine neue Abstimmung klappt sie von selbst auf, danach bleibt sie zu, bis eine neue kommt.
func test_lagetisch_folder_starts_closed_m4_7() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	var g := Gefechtsstand.new()
	g.nation_id = B
	world.add_child(g)
	await _step(2)
	rs.request_take(1, B, C)
	rs.request_take(2, B, F)                 # Mitspieler: Abstimmung bleibt offen (wartet auf Stimme)
	council.set_present(2, B, true)
	g.table.open_for(1, null)
	await _step(4)
	var tv := g.table.map as TableView
	var ok := tv != null
	var out := []
	if tv != null:
		var closed0 := not tv.folder_open and not tv.panel_box.visible and tv._tabs_row.visible
		var centered := absf(tv.focus_point().x - tv.size.x * 0.5) < 1.0
		var key := InputEventKey.new()
		key.keycode = KEY_M
		key.pressed = true
		tv._input(key)
		var m_open := tv.folder_open and tv.panel_box.visible and tv.focus_point().x < tv.size.x * 0.5 - 50.0
		var y := InputEventJoypadButton.new()
		y.button_index = JOY_BUTTON_Y
		y.pressed = true
		tv.handle_pad(y)
		var y_closed := not tv.folder_open
		tv.focus_step(1)
		var arrow_open := tv.folder_open
		tv.set_folder_open(false)
		(tv._tabs_row.get_child(1) as Button).pressed.emit()
		var tab_open := tv.folder_open and tv.tab == tv.tabs()[1]
		tv.set_folder_open(false)
		var node: StringName = eco.nation(B).research.choosable()[0]
		council.propose(1, B, Council.Topic.RESEARCH, RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = node}))
		tv.refresh()
		var vote_open := tv.folder_open
		tv.set_folder_open(false)
		tv.refresh()
		var stays_closed := not tv.folder_open
		ok = closed0 and centered and m_open and y_closed and arrow_open and tab_open and vote_open and stays_closed
		out = [closed0, centered, m_open, y_closed, arrow_open, tab_open, vote_open, stays_closed]
	g.table.close()
	g.queue_free()
	await _step(1)
	get_tree().root.size = old
	return [ok, "zu beim Öffnen/Mitte %s/%s, M auf %s, Y zu %s, ↓ auf %s, Reiter auf %s, Abstimmung auf %s, bleibt zu %s" % out if out.size() == 8 else "kein TableView"]


## M4.7 (Feedback M4.6 L23 „würde gerne Rollen wechseln“, PO 23.12.): Am Pult einer KI-Rolle liegt „Namensschild
## hierher holen“ (erster Vordruck) – geht über RoleService wie das Steckbrett, das Brett zeigt danach „Spieler 1“;
## zurückhängen gibt die Rolle an die KI. Rolle eines Mitspielers: kein Knopf; Einsatztafel der Piloten: keiner.
func test_take_role_at_workplace_m4_7() -> Array:
	_setup(true)
	eco.nation(B).first_of(&"fuel_store").state = Structure.State.DAMAGED     # Tagesarbeit: Instandsetzung
	var pb := PegBoardVisual.new()
	pb.nation_id = B
	world.add_child(pb)
	var w := _workplace(Workplaces.FIELD)
	var c0 := w.content(1)
	var first: Dictionary = c0.actions[0] if not (c0.actions as Array).is_empty() else {}
	var offered: bool = String(first.get("label", "")) == Workplace.TAKE_LABEL and String(c0.status).contains("hierher holen")
	var r := w.request(1, first.cmd)
	var held := rs.occupant(B, F) == 1 and pb.plate_of(F) == "Spieler 1" and w.is_holder(1)
	var c1 := w.content(1)
	var rel := (c1.actions as Array).filter(func(a): return a.label == Workplace.RELEASE_LABEL)
	var daily := (c1.actions as Array).size() > 1
	var r2 := w.request(1, rel[0].cmd) if not rel.is_empty() else -1
	var back := rs.occupant(B, F) == 0 and pb.plate_of(F) == "KI"
	rs.request_take(2, B, F)
	var other := (w.content(1).actions as Array).filter(func(a): return a.group == "Rolle").is_empty() \
		and w.request(1, {kind = Workplace.TAKE_ROLE}) == RoleService.Result.OCCUPIED
	var p := _workplace(Workplaces.PILOTS)
	var pilots := (p.content(1).actions as Array).filter(func(a): return a.group == "Rolle").is_empty()
	var ok := offered and r == RoleService.Result.OK and held and daily and r2 == RoleService.Result.OK and back and other and pilots
	return [ok, "angeboten %s, geholt %d → Brett „%s“ %s, Tagesarbeit %s, zurück %d/%s, Mitspieler %s, Piloten %s" % [
		offered, r, pb.plate_of(F), held, daily, r2, back, other, pilots]]


## M4.7 (Feedback M4.6 L3 „Menü wie eine Akte mit Auflistungen, Diagrammen und Zahlen“): Werkstattbüro als Muster der
## Betriebsakte – Formblatt mit Einsatzbereitschaft (Kontingent), Wartungskarte je eigener Maschine (Sprit, Munition,
## Zonen) und Lagersäulen des Platz-Lagers (mit Mindestmarke); keine Feindlage, keine Fabriken. Andere Plätze: getippte
## Meldeliste nur ihrer Kategorien. Das Pult zeigt die Akte statt der Kreidetafel und zeichnet ohne Fehler.
func test_operations_file_workshop_m4_7() -> Array:
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_setup()
	var ref := _red(&"refinery")
	_see(ref)
	var fs := eco.nation(B).first_of(&"fuel_store")
	eco.nation(B).set_min_stock(fs.id, Goods.AVGAS, 2000.0)
	var a := Aircraft.create(load(Game.FIGHTER))
	a.nation_id = B
	a.set_meta("display_name", "Blau 7")
	world.add_child(a)
	a.damage.hp[DamageModel.Zone.TAIL] *= 0.4
	var view := NationView.new(B)
	var d := OperationsFile.data(Workplaces.WORKSHOP, view, 125.0)
	var kinds: Array = d.sections.filter(func(sec): return int(sec.get("page", 0)) == 0).map(func(sec): return sec.kind)
	var tally: Dictionary = d.sections[0]
	var cards: Array = d.sections[1].cards
	var mine: Array = cards.filter(func(c): return int(c.id) == a.entity_id)
	var card_ok := mine.size() == 1 and float(mine[0].zones[DamageModel.Zone.TAIL]) < 0.5 and float(mine[0].health) < 1.0 \
		and float(mine[0].fuel) > 0.0
	var cols: Array = d.sections[2].cols
	var avgas: Array = cols.filter(func(c): return c.label == Goods.display_name(Goods.AVGAS))
	var stock_ok := not avgas.is_empty() and float(avgas[0].cap) > 0.0 and is_equal_approx(float(avgas[0].min), 2000.0)
	var text := var_to_str(d.sections.filter(func(sec): return int(sec.get("page", 0)) == 0))   # M4.8: Blatt „Maschinen“
	var no_enemy := not text.contains("Raffinerie") and not text.contains("Feindziel")
	var sup := OperationsFile.data(Workplaces.SUPPLY, view, 125.0)
	var sup_ok: bool = not (sup.sections as Array).is_empty() and not var_to_str(sup).contains("Feindziel")   # M4.8: eigene Blätter
	var w := Workplace.new()
	w.place_id = Workplaces.WORKSHOP
	w.nation_id = B
	world.add_child(w)
	w.open_for(1, null)
	await _step(3)
	var p: WorkplacePanel = w.panel
	var shown: bool = p != null and p.akte != null and p.akte.is_visible_in_tree() and p.akte.size.x > 300.0 \
		and p.root_ui.get_node_or_null("Tafel") == null and (p.akte.sheet.sections as Array).size() >= 3
	w.close()
	a.queue_free()
	get_tree().root.size = old
	var ok: bool = kinds == [&"tally", &"aircraft", &"stocks"] and int(tally.ready) >= 0 and card_ok and stock_ok \
		and no_enemy and sup_ok and shown and d.form == "W 3"
	return [ok, "Abschnitte %s, Karte %s (%s), Säulen %d (Flugbenzin Mindest %s), ohne Feind %s, Schreibstube Liste %s, am Pult %s" % [
		kinds, card_ok, cards.map(func(c): return [c.name, c.fuel, c.health]), cols.size(), stock_ok, no_enemy, sup_ok, shown]]


## M4.9: ohne freie Maschine meldet weder „Begleitschutz“ noch „Aufklärungsflug“ „erledigt“.
func test_laufzettel_no_free_aircraft() -> Array:
	_setup()
	var sp := SquadronPlanner.new().setup(B)
	rs.request_take(1, B, C)
	var pool: AircraftPool = eco.nation(B).aircraft
	var had := sp.free_aircraft()
	var blocker := Sortie.new()
	sp.sorties.append(blocker)
	blocker.id = 999
	sp.want[999] = 99                    # alle Maschinen verplant
	rs.request_take(1, B, RoleService.Role.RECON)
	var id := slips.send(1, B, RoleService.Role.RECON, Laufzettel.RECON_FLIGHT, {pos = Vector3(5000, 0, 0)})
	var refused := not slips.answer(1, id, &"accept")
	var stays := bus.get_request(id) != null and slips.done.is_empty()
	var told := rr.reports.any(func(x): return x.key == &"no_aircraft") \
		and not rr.reports.any(func(x): return x.key == &"slip_done")
	bus.answer(id, &"ai")                # Fristablauf: bleibt offen, Rückfrage beim Absender
	var asked := bus.get_request(id) != null and bus.open_of_kind(B, Laufzettel.QUERY).size() == 1
	sp.want.erase(999)
	var free := sp.free_aircraft()
	var now_ok := free < 1 or (slips.answer(1, id, &"accept") and bool(slips.done.back().ok))
	var ok: bool = pool != null and id != 0 and refused and stays and told and asked and now_ok
	return [ok, "frei %d/%d, abgelehnt %s, offen %s, Funk %s, Rückfrage %s, danach %s" % [had, free, refused, stays, told, asked, now_ok]]
