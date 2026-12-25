class_name SquadronPlanner
extends RefCounted
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket R3): verteilt die KI-Piloten
## einer Nation auf Sorties nach den Vorgaben des Einsatzleiters (Mensch oder CommandBrain):
## Angriffe ab Ende der Schutzphase alle 8–12 min, Sammeln 2–5 min vorher (EconomyEvents.
## raid_announced, für Posten sichtbar), Reaktion nach Treffer (Patrouille 15 min + Flak-Wunsch
## an die Platzleitung), Mindestreserve 2 Jäger. Maschinen nur aus dem AircraftPool.
##
## R3: Ziele nur aus dem Wissen der Nation (Sortie.validate über NationView). Reihenfolge der
## Angriffsziele: Großangriff-Befehl (RoleDesk) > Schwerpunkt 1 > lohnendstes bekanntes Ziel
## (Briefing.best_target). Ist nichts bekannt, wird statt eines Angriffs aufgeklärt (RECON_FLIGHT
## zum nächsten nicht gesehenen Punkt im Feindgebiet). Alarmstart-Wünsche (RoleDesk) werden zu
## INTERCEPT auf den nächsten Plot, angenommene Begleitschutz-Anfragen (RequestBus) zu PATROL über
## der Kolonne. Wie viele Maschinen eine Sortie braucht, steht in want[sortie.id]; die Ausführung
## (Spawn, aircraft_ids, AIPilotBrain.sortie) macht die Integration bzw. Strang A.

const MIN_RESERVE := 2
const RAID_INTERVAL_S := Vector2(480.0, 720.0)
const RALLY_S := Vector2(120.0, 300.0)
## Angriff: so lange gilt die Sortie nach dem Sammeln (Anflug, Angriff, Rückflug).
const RAID_WINDOW_S := 900.0
const PATROL_S := 900.0
const RECON_WINDOW_S := 900.0
const INTERCEPT_WINDOW_S := 600.0
## Aufklärung, solange weniger als so viele Feindgebäude bekannt sind.
const RECON_KNOWN_MIN := 4
const RAID_SIZE := Vector2i(2, 4)

static var _by_nation := {}

var nation_id: int = Nations.NONE
var view: NationView
var rng: RandomNumberGenerator
var sorties: Array[Sortie] = []
var _next := 0
## Sortie-Id -> gewünschte Maschinen.
var want := {}
var next_raid_s := -1.0
## Statistik (Tests, Dienstbilanz): Partie-s der angekündigten Angriffe.
var raid_times: Array[float] = []
## Ziel-Ids, nach deren Treffer schon reagiert wurde (je Ziel einmal je 15 min).
var _reacted := {}
var _connected := false


func setup(nation: int) -> SquadronPlanner:
	nation_id = nation
	view = NationView.new(nation)
	rng = SimRng.make(&"squadron", nation)
	var bus := EconomyEvents.bus()
	if not bus.structure_state.is_connected(_on_structure_state):
		bus.structure_state.connect(_on_structure_state)
	_by_nation[nation] = weakref(self)
	return self


## Planer einer Nation (Werkstatt-KI, Karte, Integration).
static func of(nation: int) -> SquadronPlanner:
	var w: WeakRef = _by_nation.get(nation)
	return w.get_ref() as SquadronPlanner if w != null else null


## Sortie aufnehmen (nur wenn validate() passt). Rückgabe: Id oder 0.
func add(s: Sortie) -> int:
	if not Authority.is_server() or s == null or not s.validate(view):
		return 0
	_next += 1
	s.id = _next
	s.nation_id = nation_id
	sorties.append(s)
	return s.id


func active() -> Array[Sortie]:
	var out: Array[Sortie] = []
	for s in sorties:
		if s.state != Sortie.State.DONE and s.state != Sortie.State.ABORTED:
			out.append(s)
	return out


func get_sortie(id: int) -> Sortie:
	for s in sorties:
		if s.id == id:
			return s
	return null


## Im SimClock anmelden (Phase BRAINS, Id 1 – nach NationAI).
func register(clock: SimClock) -> void:
	clock.register(SimClock.Phase.BRAINS, nation_id, 1, tick)


# --- Maschinen ----------------------------------------------------------------------------------

func _pool() -> AircraftPool:
	var ne := view.own()
	return ne.aircraft if ne != null else null


## Maschinen, die Sorties belegen dürfen: einsatzbereit minus Mindestreserve minus schon verplant.
func free_aircraft() -> int:
	var p := _pool()
	if p == null:
		return 0
	var used := 0
	for s in active():
		used += int(want.get(s.id, 0))
	return maxi(p.operational() - MIN_RESERVE - used, 0)


func _policy() -> int:
	return RoleService.current.policy(nation_id, RoleService.Role.COMMAND) if RoleService.current != null \
		else RoleService.Policy.AS_BEFORE


# --- Schritt ------------------------------------------------------------------------------------

## Ein Schritt (SimClock Phase BRAINS, nach NationAI).
func tick(step_index: int) -> void:
	if not Authority.is_server() or view.own() == null:
		return
	_connect()
	var now := float(step_index)
	_advance_states(now)
	_alarms(now)
	if next_raid_s < 0.0:
		next_raid_s = protection_end_s() + rng.randf_range(0.0, 120.0)
	if now >= next_raid_s and Council.ceasefire_active(nation_id):
		next_raid_s = now + 60.0         # M4.8: Waffenstillstand – Angriffsruhe, Abwehr (Alarmstart) bleibt
	elif now >= next_raid_s:
		if not _plan_raid(now):
			next_raid_s = now + 60.0     # kein Ziel bzw. keine Maschine: in 1 min wieder prüfen
			return
		var iv := rng.randf_range(RAID_INTERVAL_S.x, RAID_INTERVAL_S.y)
		match _policy():
			RoleService.Policy.SPARING:
				iv *= 1.3
			RoleService.Policy.AGGRESSIVE:
				iv *= 0.8
		next_raid_s = now + iv
	elif step_index % 60 == 0:
		_maybe_recon(now)


static func protection_end_s() -> float:
	return MatchRules.protection_min * 60.0


func _advance_states(now: float) -> void:
	for s in active():
		match s.state:
			Sortie.State.PLANNED, Sortie.State.RALLY:
				if now >= s.window_start_s:
					s.state = Sortie.State.EN_ROUTE
			_:
				if s.window_end_s > 0.0 and now >= s.window_end_s:
					s.state = Sortie.State.DONE


func _connect() -> void:
	if _connected:
		return
	_connected = true
	if RequestBus.current != null:
		RequestBus.current.resolved.connect(_on_request)


# --- Angriffe -----------------------------------------------------------------------------------

## Angriffsziel nach Vorgaben: Großangriff > Schwerpunkt 1 > lohnendstes bekanntes Ziel.
func pick_target() -> Dictionary:
	var d: RoleDesk.NationDesk = RoleDesk.current.desk(nation_id) if RoleDesk.current != null else null
	if d != null:
		for r in d.raids:
			if view.can_target(int(r.target_id)):
				return {id = int(r.target_id), major = true}
		var f: Dictionary = d.focus[0]
		if not f.is_empty() and int(f.get("target_id", 0)) != 0 and view.can_target(int(f.target_id)):
			var rec := view.intel().record(int(f.target_id))
			if rec != null and rec.state != Structure.State.DESTROYED:
				return {id = int(f.target_id), major = false}
	var bt := Briefing.best_target(view)
	if not bt.is_empty():
		return {id = (bt.record as IntelRecord).entity_id, major = false}
	var trucks := view.enemy_known(DamageEvent.TargetKind.TRUCK)
	if not trucks.is_empty():
		return {id = trucks.back().entity_id, major = false, hunt = true}
	return {}


func _plan_raid(now: float) -> bool:
	var t := pick_target()
	if t.is_empty():
		_maybe_recon(now, true)
		return false
	var free := free_aircraft()
	var n := mini(RAID_SIZE.y if t.get("major", false) else rng.randi_range(RAID_SIZE.x, RAID_SIZE.y), free)
	if n < 1:
		return false
	var rec := view.intel().record(int(t.id))
	var s := Sortie.new()
	s.kind = Sortie.Kind.CONVOY_HUNT if t.get("hunt", false) else Sortie.Kind.STRIKE
	s.target_id = int(t.id)
	s.target_pos = rec.position
	s.rally_s = rng.randf_range(RALLY_S.x, RALLY_S.y)
	s.window_start_s = now + s.rally_s
	s.window_end_s = s.window_start_s + RAID_WINDOW_S
	s.loadout = StoresState.Loadout.FIGHTER if s.kind == Sortie.Kind.CONVOY_HUNT else StoresState.Loadout.JABO_HEAVY
	if RoleDesk.current != null:
		s.bounty_pct = int(RoleDesk.current.desk(nation_id).bounties.get(s.target_id, 0))
	if add(s) == 0:
		return false
	s.state = Sortie.State.RALLY
	var esc := 1 if n >= 3 else 0
	want[s.id] = n - esc
	raid_times.append(now)
	EconomyEvents.bus().raid_announced.emit(nation_id, rec.type, s.rally_s)
	if RadioReports.current != null:   # M4.2: freie Piloten (Mensch) können mitfliegen
		RadioReports.current.post(nation_id, 8, &"raid_planned", {type = rec.type, owner = rec.owner_nation,
			rally_s = s.rally_s, hunt = s.kind == Sortie.Kind.CONVOY_HUNT}, 1)
	if esc > 0:
		var e := Sortie.new()
		e.kind = Sortie.Kind.ESCORT
		e.escort_of = s.id
		e.target_pos = s.target_pos
		e.rally_s = s.rally_s
		e.window_start_s = s.window_start_s
		e.window_end_s = s.window_end_s
		if add(e) != 0:
			e.state = Sortie.State.RALLY
			want[e.id] = esc
	return true


## Aufklärungsflug, solange wenig bekannt ist (oder statt eines Angriffs ohne Ziel).
func _maybe_recon(now: float, force := false) -> void:
	for s in active():
		if s.kind == Sortie.Kind.RECON_FLIGHT:
			return
	var known := view.enemy_known(DamageEvent.TargetKind.STRUCTURE).size()
	if not force and known >= RECON_KNOWN_MIN:
		return
	if free_aircraft() < 1:
		return
	var home := Briefing._home(view)
	var p := Knowledge.next_search_point(view, home, now)
	if p == Vector3.INF:
		return
	request_recon(p, now)


func request_recon(pos: Vector3, now: float) -> int:
	var s := Sortie.new()
	s.kind = Sortie.Kind.RECON_FLIGHT
	s.target_pos = pos
	s.window_start_s = now
	s.window_end_s = now + RECON_WINDOW_S
	s.loadout = StoresState.Loadout.FIGHTER
	if add(s) == 0:
		return 0
	want[s.id] = 1
	if RadioReports.current != null:   # M4.2: Spieler kann den Aufklärungsflug übernehmen
		var home := Briefing._home(view)
		var dv := pos - home
		RadioReports.current.post(nation_id, 8, &"recon_planned", {bearing = fposmod(rad_to_deg(atan2(dv.x, -dv.z)), 360.0)}, 1)
	return s.id


# --- Abwehr -------------------------------------------------------------------------------------

## Alarmstart-Wünsche der Platzleitung -> INTERCEPT auf den nächsten Plot.
func _alarms(now: float) -> void:
	if RoleDesk.current == null:
		return
	var d: RoleDesk.NationDesk = RoleDesk.current.desk(nation_id)
	if d.alarms.is_empty():
		return
	var plots := view.plots()
	var home := Briefing._home(view)
	for a in d.alarms:
		var best: Plot = null
		for p in plots:
			if p.owner_nation != nation_id and (best == null or p.position.distance_to(home) < best.position.distance_to(home)):
				best = p
		var n := mini(int(a.count), maxi(free_aircraft() + MIN_RESERVE, 0))
		if best == null or n < 1:
			continue
		var s := Sortie.new()
		s.kind = Sortie.Kind.INTERCEPT
		s.plot_id = best.id
		s.target_pos = best.position
		s.window_start_s = now
		s.window_end_s = now + INTERCEPT_WINDOW_S
		if add(s) != 0:
			s.state = Sortie.State.EN_ROUTE
			want[s.id] = n
	d.alarms.clear()


## Reaktion nach Treffer auf ein eigenes Schlüsselziel: Patrouille 15 min + Flak-Wunsch an die Platzleitung.
func _on_structure_state(id: int, _old: int, new_state: int) -> void:
	if not Authority.is_server() or new_state == Structure.State.INTACT:
		return
	var ne := view.own()
	var s := ne.structure(id) if ne != null else null
	if s == null or s.def == null or s.def.war_power_weight < 1.0:
		return
	var now := SimClock.now_s()
	if now - float(_reacted.get(id, -1.0e9)) < PATROL_S:
		return
	_reacted[id] = now
	if free_aircraft() >= 1:
		var p := Sortie.new()
		p.kind = Sortie.Kind.PATROL
		p.target_pos = s.position
		p.window_start_s = now
		p.window_end_s = now + PATROL_S
		if add(p) != 0:
			p.state = Sortie.State.EN_ROUTE
			want[p.id] = mini(2, free_aircraft())
	if RequestBus.current != null and RequestBus.current.open_of_kind(nation_id, &"flak_wish").is_empty():
		RequestBus.current.post(nation_id, RoleService.Role.COMMAND, RoleService.Role.FIELD, &"flak_wish",
			{structure_id = id, pos = s.position}, 180.0, 0, &"accept")


## M4.9: Warum eine angenommene Begleitschutz- bzw. Aufklärungsanfrage nichts starten würde:
## &"no_aircraft", &"gone" (Kolonne gibt es nicht mehr) oder &"" (geht, auch ohne Planer).
static func blocked_reason(r: RequestBus.Request) -> StringName:
	if r == null or (r.kind != &"escort" and r.kind != &"recon_flight"):
		return &""
	var sp := of(r.nation)
	if sp == null:
		return &""
	if r.kind == &"escort":
		var cs := ConvoyService.current
		var c: Convoy = cs.get_convoy(int(r.payload.get("convoy_id", 0))) if cs != null else null
		if c == null or c.trucks.is_empty():
			return &"gone"
	return &"no_aircraft" if sp.free_aircraft() < 1 else &""


## Angenommene Begleitschutz-Anfrage -> PATROL über der Kolonne (10 min).
func _on_request(r: RequestBus.Request, choice: StringName) -> void:
	if r.nation != nation_id or choice != &"accept":
		return
	match r.kind:
		&"escort":
			var cs := ConvoyService.current
			var c: Convoy = cs.get_convoy(int(r.payload.get("convoy_id", 0))) if cs != null else null
			if c == null or c.trucks.is_empty() or free_aircraft() < 1:
				return
			var s := Sortie.new()
			s.kind = Sortie.Kind.PATROL
			s.target_pos = c.trucks[0].position
			s.window_start_s = SimClock.now_s()
			s.window_end_s = s.window_start_s + 600.0
			if add(s) != 0:
				s.state = Sortie.State.EN_ROUTE
				want[s.id] = 1
		&"recon_flight":
			if free_aircraft() >= 1:
				request_recon(r.payload.get("pos", Vector3.ZERO), SimClock.now_s())


func to_array() -> Array:
	return [nation_id, sorties.map(func(s: Sortie) -> Array: return s.to_array()), want.duplicate(), next_raid_s]
