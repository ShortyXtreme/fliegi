class_name RoleSim
extends EconomySim
## M4 (Strang R, Paket R3): Partie ohne Grafik mit den Rollen-KIs statt des einfachen Fahrplans aus
## EconomySim (tools/economy_sim.gd): Nachschub-KI fährt die Kolonnen, Einsatzleiter-KI forscht und
## setzt Schwerpunkte, Platzleitung repariert, Staffelplaner plant Angriffe/Aufklärung. Verbrauch und
## Störungen (events) bleiben wie in EconomySim. Ohne Flugbetrieb ersetzt simulate_flights die
## Wirkung der Sorties: Aufklärung meldet am Zielpunkt (Quelle RECON_FLIGHT), ein Angriff trifft sein
## (bekanntes!) Ziel STRIKE_DELAY_S nach dem Sammeln mit einer 250-kg-Bombe (Volltreffer-Schaden).
## Aufruf: tools/role_sim.gd und Tests (ai_roles).

const STRIKE_DELAY_S := 300.0
const STRIKE_DAMAGE := 1600.0
## Punkte je simuliertem Aufklärungsflug.
const RECON_POINTS := 6

var rs: RoleService
var bus: RequestBus
var intel: IntelService
var radio: RadioReports
var desk: RoleDesk
var ais: Array[NationAI] = []
var planners: Array[SquadronPlanner] = []
var simulate_flights := true
## Sortie-Id -> erledigt (Wirkung schon angewandt).
var _flown := {}
var strikes_done := 0
var recon_done := 0
## Nation -> eingereichte Bauaufträge (Platzleitung, Mensch oder KI).
var build_orders := {}
## M4.2: Abfahrten [nation, minute, Ziel-Typ, Ladung] (Balance-Prüfwerte b/c).
var departures: Array = []


func build(parent: Node, td: TerrainData) -> void:
	super.build(parent, td)
	rs = RoleService.new()
	rs.name = "Roles"
	parent.add_child(rs)
	bus = RequestBus.new()
	bus.name = "Requests"
	parent.add_child(bus)
	radio = RadioReports.new()
	radio.name = "Radio"
	parent.add_child(radio)
	intel = IntelService.new()
	intel.name = "Intel"
	parent.add_child(intel)
	intel.observer_provider = func() -> Array: return []
	intel.setup(eco, clock)
	intel.seed_start(td)
	eco.register_handlers(rs)
	cs.register_handlers(rs)
	bs.register_handlers(rs)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 0, rs.drain)
	clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 1, bus.tick)
	desk = RoleDesk.create(parent, clock, rs)
	rs.command_queued.connect(func(_seq, n, _r, _p, cmd):
		if cmd.get("kind", &"") == RoleCommand.QUEUE_BUILD:
			build_orders[n] = int(build_orders.get(n, 0)) + 1)
	for n in Nations.COUNT:
		var ai := NationAI.create(n)
		ai.register(clock)
		ais.append(ai)
		var sp := SquadronPlanner.new().setup(n)
		sp.register(clock)
		planners.append(sp)
	clock.register(SimClock.Phase.MATCH, Nations.NONE, 5, _flights_step)
	EconomyEvents.bus().convoy_event.connect(_on_convoy_event)


func _on_convoy_event(id: int, what: StringName) -> void:
	if what != &"departed" or cs == null:
		return
	var c := cs.get_convoy(id)
	if c == null or c.kind != Convoy.Kind.TRUCKS:
		return
	var s := eco.nation(c.nation_id).structure(c.to_store)
	departures.append([c.nation_id, clock.step_index / 60.0, s.def.id if s != null and s.def != null else &"", c.cargo_dict()])


func free_nodes() -> void:
	if EconomyEvents.bus().convoy_event.is_connected(_on_convoy_event):
		EconomyEvents.bus().convoy_event.disconnect(_on_convoy_event)
	for n in [desk, intel, radio, bus, rs]:
		if is_instance_valid(n):
			n.free()
	super.free_nodes()


## Fahrplan, Fabrik und Forschung machen jetzt die Rollen-KIs.
func _schedule(_ne: NationEconomy, _t: float) -> void:
	pass


func _factory_mode(_ne: NationEconomy) -> void:
	pass


func _research(_ne: NationEconomy) -> void:
	pass


## Ersatz für den Flugbetrieb: Wirkung der Sorties (nur Server, deterministisch).
func _flights_step(step: int) -> void:
	if not simulate_flights:
		return
	var now := float(step)
	for sp in planners:
		for s in sp.active():
			if _flown.has(s.id * 10 + sp.nation_id) or s.state != Sortie.State.EN_ROUTE:
				continue
			match s.kind:
				Sortie.Kind.RECON_FLIGHT:
					_flown[s.id * 10 + sp.nation_id] = true
					# Suchflug: Zielpunkt und die nächsten offenen Punkte (≈ 40 km Flugweg)
					var p := s.target_pos
					for i in RECON_POINTS:
						if p == Vector3.INF:
							break
						intel.observe_ex(sp.nation_id, p + Vector3(0, 1000, 0), 1000.0,
							IntelService.Source.RECON_FLIGHT, 1.0, true)
						p = Knowledge.next_search_point(sp.view, p, now)
					recon_done += 1
				Sortie.Kind.STRIKE, Sortie.Kind.CONVOY_HUNT:
					if now - s.window_start_s < STRIKE_DELAY_S:
						continue
					_flown[s.id * 10 + sp.nation_id] = true
					if not sp.view.can_target(s.target_id) or reg.get_target(s.target_id) == null:
						continue
					var ev := DamageEvent.make(s.target_id, DamageEvent.Kind.BLAST, STRIKE_DAMAGE)
					ev.attacker_nation = sp.nation_id
					ev.weapon = &"bomb250"
					reg.apply_damage(ev)
					strikes_done += 1


func summary() -> Dictionary:
	var out := super.summary()
	for n in Nations.COUNT:
		var sp := planners[n]
		var raids: Array = sp.raid_times
		var mean := 0.0
		if raids.size() >= 2:
			mean = (float(raids.back()) - float(raids[0])) / (raids.size() - 1) / 60.0
		out[n].raids = raids.size()
		out[n].raid_interval_min = mean
		out[n].known_enemy = intel.intel(n).known_ids().size()
		out[n].build_orders = int(build_orders.get(n, 0))
		out[n].tier = eco.nation(n).research.tier
	out.strikes = strikes_done
	out.recon = recon_done
	return out
