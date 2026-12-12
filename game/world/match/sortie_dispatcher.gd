class_name SortieDispatcher
extends Node
## M4 (Integration, docs/m4_vertrag.md §3.10/§10 R3 Nr. 4): führt die Sorties der Staffelplaner mit
## echten KI-Maschinen aus. Der Planer (Strang R) legt fest, WAS geflogen wird (want[sortie_id]
## Maschinen), der Dispatcher, WER fliegt:
##  - Einteilen: abgestellte, freie KI-Maschinen der Nation (nach entity_id) bekommen die Sortie,
##    ihre Id kommt in Sortie.aircraft_ids, die Startsperre (AirfieldPhases.launch_hold) fällt.
##    Bomben-Sorties bestellen die Ausrüstung beim OrdnancePlanner (Werkstatt-Ausführung).
##  - Sammeln (RALLY): Kreisen über dem eigenen Platz, ab EN_ROUTE fliegt GroundAttack (Strang A).
##  - Ende (RETURN/DONE/ABORTED oder GroundAttack im Rückflug): Rückflug, Landung, danach wieder
##    abgestellt mit Startsperre.
## Nur Server, Takt TICK_S (Knoten-Zugriff, daher nicht im SimClock).
##
## Zeitraffer (abstract_flights, Selbsttest/Partie-Lauf headless): Flüge lassen sich nicht
## beschleunigen. Dann bleiben die Maschinen am Boden, und die Wirkung der Sorties rechnet der
## SimClock wie RoleSim (Aufklärung meldet am Zielpunkt, Angriff trifft sein bekanntes Ziel
## STRIKE_DELAY_S nach dem Sammeln) – deterministisch für den Log-Hash.

signal assigned(nation: int, sortie_id: int, aircraft_id: int)
signal finished(nation: int, sortie_id: int, aircraft_id: int)

const TICK_S := 0.5
const RALLY_AGL := 1200.0
const STRIKE_DELAY_S := 300.0
const STRIKE_DAMAGE := 1600.0
const RECON_POINTS := 6
## Bomben-Sortie: so lange wartet die Maschine abgestellt auf das Bodenpersonal (Bomben einhängen),
## danach startet sie mit dem, was hängt (Bordwaffen-Tiefangriff).
const LOAD_WAIT_S := 300.0

## Nation -> Array[Dictionary] {aircraft, brain, home, sortie}
var fleets := {}
var abstract_flights := false
## Zähler (Selbsttest/Diagnose): eingeteilte Maschinen, abstrakte Angriffe/Aufklärungen je Nation.
var launches := {}
var abstract_strikes := {}
var abstract_recons := {}
var _flown := {}
var _t := 0.0


## KI-Maschine einer Nation anmelden. home = Platzmitte (Szene) für Sammeln und Rückflug.
func add(nation: int, a: Aircraft, br: AIPilotBrain, home: Vector3) -> void:
	if not fleets.has(nation):
		fleets[nation] = []
	(fleets[nation] as Array).append({aircraft = a, brain = br, home = home, sortie = null, wait_s = 0.0})
	if br != null:
		br.home = home + Vector3(0, 600.0, 0)


## Eintrag einer Maschine entfernen (z. B. vom Spieler übernommen).
func remove(a: Aircraft) -> void:
	for n in fleets:
		var arr: Array = fleets[n]
		for i in range(arr.size() - 1, -1, -1):
			if arr[i].aircraft == a:
				arr.remove_at(i)


func entries(nation: int) -> Array:
	return fleets.get(nation, [])


## SimClock anmelden (nur für den Zeitraffer).
func register(clock: SimClock) -> void:
	if clock != null:
		clock.register(SimClock.Phase.MATCH, Nations.NONE, 5, _abstract_step)


func _physics_process(dt: float) -> void:
	if not Authority.is_server():
		return
	_t += dt
	if _t < TICK_S:
		return
	_t = 0.0
	update()


## Ein Durchgang (öffentlich für Tests).
func update() -> void:
	var nations := fleets.keys()
	nations.sort()
	for n in nations:
		var sp := SquadronPlanner.of(n)
		var arr: Array = fleets[n]
		for e in arr:
			_check(e)
		if sp != null and not abstract_flights:
			for s in sp.active():
				_staff(n, sp, s)
		for e in arr:
			_steer(e)


static func _alive(a: Aircraft) -> bool:
	return a != null and is_instance_valid(a) and a.is_inside_tree() and not a.damage.is_destroyed \
		and a.damage.outcome == DamageModel.Outcome.FLYING


static func parked(e: Dictionary) -> bool:
	var a: Aircraft = e.aircraft
	var br: AIPilotBrain = e.brain
	return _alive(a) and br != null and br.airfield != null \
		and br.airfield.phase == AirfieldPhases.Phase.PARKED and a.seat_on_ground()


## Verlust/zerstört: Sortie lösen.
func _check(e: Dictionary) -> void:
	if e.sortie != null and not _alive(e.aircraft):
		_finish(e)


func _staff(n: int, sp: SquadronPlanner, s: Sortie) -> void:
	if s.state != Sortie.State.RALLY and s.state != Sortie.State.EN_ROUTE:
		return
	var have := 0
	for e in fleets[n]:
		if e.sortie == s:
			have += 1
	var need := int(sp.want.get(s.id, 0)) - have
	if need <= 0:
		return
	for e in fleets[n]:
		if need <= 0:
			break
		if e.sortie != null or not parked(e):
			continue
		_assign(n, e, s)
		need -= 1


func _assign(n: int, e: Dictionary, s: Sortie) -> void:
	var a: Aircraft = e.aircraft
	var br: AIPilotBrain = e.brain
	e.sortie = s
	e.wait_s = 0.0
	if not s.aircraft_ids.has(a.entity_id):
		s.aircraft_ids.append(a.entity_id)
	br.airfield.launch_hold = false
	br.airfield.phase_time = 0.0
	if s.loadout != StoresState.Loadout.FIGHTER and OrdnancePlanner.current != null \
			and not OrdnancePlanner.is_loaded(a, s.loadout):
		OrdnancePlanner.current.set_order(n, a.entity_id, s.loadout)
	launches[n] = int(launches.get(n, 0)) + 1
	assigned.emit(n, s.id, a.entity_id)


func _steer(e: Dictionary) -> void:
	var a: Aircraft = e.aircraft
	var br: AIPilotBrain = e.brain
	if br == null or not is_instance_valid(br):
		return
	var s: Sortie = e.sortie
	if s == null:
		br.sortie = null
		if br.airfield != null:
			if br.airfield.phase == AirfieldPhases.Phase.PARKED:
				br.airfield.launch_hold = true
			elif br.airfield.phase == AirfieldPhases.Phase.COMBAT and _alive(a) and br.target == null:
				br.airfield.set_phase(AirfieldPhases.Phase.RTB)
		return
	# Bomben-Sortie: abgestellt warten, bis die Bomben hängen (höchstens LOAD_WAIT_S)
	if br.airfield != null and br.airfield.phase == AirfieldPhases.Phase.PARKED and _alive(a) \
			and s.loadout != StoresState.Loadout.FIGHTER and s.state != Sortie.State.DONE and s.state != Sortie.State.ABORTED:
		e.wait_s = float(e.get("wait_s", 0.0)) + TICK_S
		var waiting: bool = not OrdnancePlanner.is_loaded(a, s.loadout) and e.wait_s < LOAD_WAIT_S
		if waiting != br.airfield.launch_hold:
			br.airfield.launch_hold = waiting
			if not waiting:
				br.airfield.phase_time = 0.0
	match s.state:
		Sortie.State.PLANNED, Sortie.State.RALLY:
			br.sortie = null
			var h: Vector3 = e.home
			br.patrol_center = h
			br.patrol_altitude = h.y + RALLY_AGL
			br.patrol_radius = 1200.0
		Sortie.State.EN_ROUTE, Sortie.State.ATTACK:
			br.sortie = s
			if br.ground_attack != null and br.ground_attack.sortie == s \
					and br.ground_attack.phase == GroundAttack.Phase.RETURN:
				_finish(e)
		_:
			_finish(e)


func _finish(e: Dictionary) -> void:
	var s: Sortie = e.sortie
	var a: Aircraft = e.aircraft
	var br: AIPilotBrain = e.brain
	e.sortie = null
	if br != null and is_instance_valid(br):
		br.sortie = null
		if br.airfield != null and br.airfield.phase == AirfieldPhases.Phase.COMBAT and _alive(a):
			br.airfield.set_phase(AirfieldPhases.Phase.RTB)
	if s != null and a != null and is_instance_valid(a):
		finished.emit(s.nation_id, s.id, a.entity_id)


## Zeitraffer: Wirkung der Sorties ohne Flug (wie RoleSim._flights_step, deterministisch).
func _abstract_step(step: int) -> void:
	if not abstract_flights or not Authority.is_server():
		return
	var now := float(step)
	var intel := IntelService.current
	var reg := GroundTargetRegistry.current
	for n in Nations.COUNT:
		var sp := SquadronPlanner.of(n)
		if sp == null:
			continue
		for s in sp.active():
			var key := s.id * 10 + n
			if _flown.has(key) or s.state != Sortie.State.EN_ROUTE:
				continue
			match s.kind:
				Sortie.Kind.RECON_FLIGHT:
					_flown[key] = true
					var p := s.target_pos
					for i in RECON_POINTS:
						if p == Vector3.INF or intel == null:
							break
						intel.observe_ex(n, p + Vector3(0, 1000, 0), 1000.0, IntelService.Source.RECON_FLIGHT, 1.0, true)
						p = Knowledge.next_search_point(sp.view, p, now)
					abstract_recons[n] = int(abstract_recons.get(n, 0)) + 1
				Sortie.Kind.STRIKE, Sortie.Kind.CONVOY_HUNT:
					if now - s.window_start_s < STRIKE_DELAY_S:
						continue
					_flown[key] = true
					if reg == null or not sp.view.can_target(s.target_id) or reg.get_target(s.target_id) == null:
						continue
					var ev := DamageEvent.make(s.target_id, DamageEvent.Kind.BLAST, STRIKE_DAMAGE)
					ev.attacker_nation = n
					ev.weapon = &"bomb250"
					reg.apply_damage(ev)
					abstract_strikes[n] = int(abstract_strikes.get(n, 0)) + 1
