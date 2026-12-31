extends TestSuite
## KI-Mitspieler K0/K1/K4 (docs/ki_mitspieler_plan.md §4, §9): Personen je Nation, Namen, Zuordnung, Entscheidung
## (Utility unter den besten drei, Mindestdauer), Vorrang (Lagebesprechung, Flug, Alarm), Vertretung durch den Melder
## (PO F9), Ansprechen (PO F11), Sprechzettel ohne Ziffern, Determinismus, Server-Autorität.

const B := Nations.BLUE
const R := Nations.RED

var clock: SimClock
var rs: RoleService
var bus: RequestBus
var roster: CrewRoster
var council: Council
var desk: RoleDesk


func _node(n: Node, nm: String) -> Node:
	n.name = nm
	world.add_child(n)
	return n


func _setup(fleet := 3) -> void:
	clock = _node(SimClock.new(), "SimClock")
	_node(GroundTargetRegistry.new(), "GroundTargets")
	var eco: Economy = _node(Economy.new(), "Economy")
	rs = _node(RoleService.new(), "Roles")
	bus = _node(RequestBus.new(), "Requests")
	var svc: IntelService = _node(IntelService.new(), "Intel")
	_node(RadioReports.new(), "Radio")
	eco.setup(null, clock)
	svc.setup(eco, clock)
	svc.observer_provider = func() -> Array: return []
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	desk = RoleDesk.create(world, clock, rs)
	var gs := Gefechtsstand.create_services(world, clock, rs, bus)
	council = gs.council
	roster = _node(CrewRoster.new(), "CrewRoster")
	var fl := {B: [], R: []}
	for i in fleet:
		fl[B].append(10 + i)
		fl[R].append(20 + i)
	roster.setup(clock, rs, [], fl)


func _posts(n: int) -> Array:
	return roster.persons(n).map(func(p: Persona): return p.post)


func test_roster_people_names() -> Array:
	_setup(4)
	var posts := _posts(B)
	var want := [0, 1, 2, 3, 4, 5, 6, 6, 6, 6]
	var names := {}
	var dup := false
	var digits := false
	for n in [B, R]:
		for p in roster.persons(n):
			if names.has(p.surname):
				dup = true
			names[p.surname] = n
			for ch in p.display_name():
				if ch >= "0" and ch <= "9":
					digits = true
	var blue_family: bool = CrewNames.SURNAMES[0].has(roster.holder(B, RoleService.Role.SUPPLY).surname)
	var red_family: bool = CrewNames.SURNAMES[1].has(roster.holder(R, RoleService.Role.SUPPLY).surname)
	var mech := roster.mechanic_name(B, 0)
	var pilot := roster.pilot_of(B, 12)
	var start_ok: bool = roster.holder(B, RoleService.Role.SUPPLY).spot == CrewSpots.desk_spot(Workplaces.SUPPLY) \
		and roster.melder(B).spot == CrewSpots.PEG and pilot != null and pilot.post == Persona.Post.PILOT
	var ok := posts == want and not dup and not digits and blue_family and red_family and mech != "" and start_ok
	return [ok, "Posten %s, doppelt %s, Ziffern %s, Familien %s/%s, Mechaniker „%s“, Start %s" % [posts, dup, digits,
		blue_family, red_family, mech, start_ok]]


func test_roster_deterministic_and_moves() -> Array:
	_setup()
	clock.advance_steps(1200)
	var a := roster.to_array()
	var acts := {}
	for p in roster.persons(B):
		acts[String(p.activity)] = true
	var log_a := roster.talk_log.size()
	for c in world.get_children():
		c.queue_free()
	await _step(2)
	EconomyEvents.reset()
	EntityIds.reset()
	_setup()
	clock.advance_steps(1200)
	var b := roster.to_array()
	var ok: bool = a == b and acts.size() >= 3
	return [ok, "gleich %s, Tätigkeiten %s, Zeilen %d" % [a == b, acts.keys(), log_a]]


func test_utility_top3_and_dwell() -> Array:
	var p := Persona.new()
	p.post = Persona.Post.PILOT
	var rng := SimRng.make(&"test_mind", 0)
	var counts := {}
	for i in 600:
		var a := CrewMind.choose(CrewMind.candidates(p, {}), rng)
		counts[a] = int(counts.get(a, 0)) + 1
	# Pilot: Bank/Tafel/Ofen/Lagetisch – nur die besten drei werden gewählt, die beste am häufigsten
	var top3: bool = not counts.has(CrewMind.ACT_TABLE) and counts.size() == 3
	var best: bool = int(counts.get(CrewMind.ACT_BENCH, 0)) > int(counts.get(CrewMind.ACT_STOVE, 0))
	var holder := Persona.new()
	holder.post = Persona.Post.SUPPLY
	var desk_first := CrewMind.candidates(holder, {role_busy = true})
	var d := CrewMind.dwell_s(CrewMind.ACT_DESK, rng)
	var ok: bool = top3 and best and desk_first[0][0] == CrewMind.ACT_DESK and d >= 50.0 and d <= 110.0
	return [ok, "Wahl %s, Pult %.0f s" % [counts, d]]


func test_briefing_walk_and_late() -> Array:
	_setup()
	clock.advance_steps(30)
	var ref := RoleCommand.make(&"choose_research", {node_id = &"high_octane"})
	var r := council.propose(0, B, Council.Topic.RESEARCH, ref)
	clock.advance_steps(1)
	var at_table := 0
	var latest := 0.0
	for p in roster.persons(B):
		if p.activity == CrewMind.ACT_BRIEFING:
			at_table += 1
			latest = maxf(latest, p.arrive_s - SimClock.now_s())
	var bell := roster.talk_log.filter(func(l): return l[3] == "bell").size()
	var ok: bool = r == RoleService.Result.OK and at_table == 5 and latest <= 30.0 and bell == 1
	return [ok, "Frage %d, am Tisch %d, späteste Ankunft %.1f s, Glocke %d" % [r, at_table, latest, bell]]


func test_flight_deputy_and_recall() -> Array:
	_setup()
	clock.advance_steps(400)
	# viele Zuteilungen: Rolleninhaber fliegen häufig selbst, der Melder vertritt höchstens einen
	var role_flights := 0
	var max_deputies := 0
	var ok_deputy := true
	for k in 12:
		roster.on_assigned(B, 100 + k, 10 + (k % 3))
		clock.advance_steps(1)
		var deps := 0
		for p in roster.persons(B):
			if p.deputy_for >= 0:
				deps += 1
				var h := roster.holder(B, p.deputy_for)
				ok_deputy = ok_deputy and h != null and h.flying_aircraft != 0
		max_deputies = maxi(max_deputies, deps)
		for p in roster.persons(B):
			if p.is_role_holder() and p.flying_aircraft != 0:
				role_flights += 1
		clock.advance_steps(80)
		for p in roster.persons(B):
			if p.flying_aircraft != 0 and p.activity == CrewMind.ACT_FLYING:
				roster.on_landed(B, p.flying_aircraft)
		clock.advance_steps(400)
	var ok: bool = role_flights >= 1 and max_deputies <= 1 and ok_deputy
	return [ok, "Rollen-Flüge %d, Vertretungen max %d, Vertretung passt %s" % [role_flights, max_deputies, ok_deputy]]


func test_alarm_standby_to_cockpit() -> Array:
	_setup(4)
	clock.advance_steps(200)
	var standby := roster.persons(B).filter(func(p: Persona): return p.activity == CrewMind.ACT_STANDBY)
	roster.on_alarm(B)
	clock.advance_steps(1)
	var cockpit := roster.persons(B).filter(func(p: Persona): return p.activity == CrewMind.ACT_COCKPIT)
	var said := roster.talk_log.filter(func(l): return l[3] == "alarm").size()
	var ok: bool = standby.size() == CrewRoster.STANDBY_COUNT and cockpit.size() == CrewRoster.STANDBY_COUNT and said == 1
	return [ok, "Bereitschaft %d, Sitzbereitschaft %d, Zuruf %d" % [standby.size(), cockpit.size(), said]]


func test_talk_to_server_only_and_deputy() -> Array:
	_setup()
	rs.request_take(1, B, RoleService.Role.FIELD)
	clock.advance_steps(5)
	var m := roster.melder(B)
	Authority.simulate_client = true
	var client := roster.talk_to(1, B, m.id, &"deputy")
	Authority.simulate_client = false
	var bad := roster.talk_to(1, B, m.id, &"tanz")
	var r := roster.talk_to(1, B, m.id, &"deputy")
	clock.advance_steps(2)
	rs.set_away(1, true)
	clock.advance_steps(2)
	var deputizing := m.deputy_for == RoleService.Role.FIELD and m.activity == CrewMind.ACT_DEPUTY
	var name_ok := roster.role_name(B, RoleService.Role.FIELD) == m.display_name()
	rs.set_away(1, false)
	clock.advance_steps(2)
	var back := m.deputy_for == -1
	var f := roster.talk_to(1, B, roster.pilot_of(B, 10).id, &"follow")
	clock.advance_steps(2)
	var following := roster.pilot_of(B, 10).activity == CrewMind.ACT_FOLLOW
	var ok: bool = client == RoleService.Result.NOT_SERVER and bad == RoleService.Result.INVALID and r == RoleService.Result.OK \
		and deputizing and name_ok and back and f == RoleService.Result.OK and following
	return [ok, "Client %d, falsch %d, Vertritt %d → %s/%s, zurück %s, Komm mit %d → %s" % [client, bad, r, deputizing,
		name_ok, back, f, following]]


func test_talk_lines_no_digits_and_quiet() -> Array:
	var rng := SimRng.make(&"test_talk", 0)
	var digits := false
	for r in CrewTalk.RULES:
		for i in 6:
			var t := CrewTalk.line_for(r[0], {choice = &"ja", reason = "Ziel 3 bekannt", what = "Kolonne 2", kind = &"follow",
				role = "Nachschub", who = "Lt. Haldmar", post = Persona.Post.PILOT}, rng)
			for ch in t:
				if ch >= "0" and ch <= "9":
					digits = true
	var spec := CrewTalk.line_for(&"vote", {choice = &"nein", reason = "zu teuer"}, rng)
	var prev := CrewTalk.level
	CrewTalk.level = CrewTalk.Level.QUIET
	var quiet_chat := CrewTalk.allowed(&"chat")
	var quiet_vote := CrewTalk.allowed(&"vote")
	CrewTalk.level = prev
	var ok: bool = not digits and spec.contains("zu teuer") and not spec.begins_with("Ich bin dafür") and not quiet_chat and quiet_vote
	return [ok, "Ziffern %s, spezifisch „%s“, still: Plaudern %s/Stimme %s" % [digits, spec, quiet_chat, quiet_vote]]


## M4.11 M8: Ein Pilot, der schon eine andere Maschine fliegt, wird nicht zusätzlich in seine eigene gesetzt.
func test_pilot_not_two_aircraft_m4_11() -> Array:
	_setup()
	clock.advance_steps(5)
	var now := SimClock.now_s()
	for p in roster.persons(B):
		if p.is_role_holder():
			p.last_flight_end_s = now     # Rolleninhaber ruhen: nur Piloten kommen in Frage
	var own := roster.pilot_of(B, 10)
	own.flying_aircraft = 12             # fliegt gerade die Maschine eines Kameraden
	roster._assign_flight(B, 0, 10, now)
	var flyers: Array = roster.persons(B).filter(func(p: Persona): return p.flying_aircraft == 10)
	var ok: bool = own.flying_aircraft == 12 and flyers.size() == 1 and flyers[0] != own
	return [ok, "eigener Pilot fliegt %d, Maschine 10 fliegt %s" % [own.flying_aircraft,
		flyers.map(func(p: Persona): return p.display_name())]]


## M4.11 M9: Fällt der fliegende Rolleninhaber, hält der Melder die Vertretung, bis der Ersatz da ist – dann endet sie.
func test_deputy_held_until_replacement_m4_11() -> Array:
	_setup()
	clock.advance_steps(5)
	var now := SimClock.now_s()
	var role := RoleService.Role.SUPPLY
	var h := roster.holder(B, role)
	var m := roster.melder(B)
	h.flying_aircraft = 10
	m.deputy_for = role
	roster._put(m, CrewMind.ACT_DEPUTY, CrewRoster._desk_of(role), now, INF)
	roster.on_lost(B, 10, false)
	clock.advance_steps(2)
	var held := m.deputy_for == role and h.status == Persona.Status.LOST
	clock.advance_steps(int(CrewRoster.REPLACE_S) + 10)
	var nh := roster.holder(B, role)
	var ended := nh != null and nh != h and nh.status == Persona.Status.ACTIVE and m.deputy_for == -1 \
		and m.activity != CrewMind.ACT_DEPUTY
	var ok: bool = held and ended
	return [ok, "Vertretung nach Verlust gehalten %s, nach Ersatz beendet %s (Melder %s)" % [held, ended, m.activity]]
