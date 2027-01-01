class_name CrewRoster
extends Node
## KI-Mitspieler als Personen (docs/ki_mitspieler_plan.md §4, Pakete K0/K1/K4). Server-Dienst je Partie:
##  * Identität (K1): je Nation 5 Rolleninhaber, 1 Melder und je KI-Maschine ein Pilot (PO F1), Namen aus zwei
##    erfundenen Klangfamilien (CrewNames), Dienstgrad, Aussehen. Mechaniker bekommen nur Namen (mechanic_name).
##  * Zuordnung neben RoleService (eingefroren, „0 = KI führt“ bleibt): welche Person hält welche Rolle, wer fliegt,
##    wer vertritt (Melder, PO F9: Rolleninhaber fliegen häufig selbst, nie zwei Vertretungen ohne Vertreter).
##  * Entscheidung (K4): Ebene 1 Vorrang (Flug, Alarm, Lagebesprechung, Ansprechen, Vertretung, Melder) hier,
##    Ebene 2 Utility in CrewMind, Ebene 3 Orte/Wegzeiten in CrewSpots. „Sim-Uhr führt, Körper folgt“: arrive_s ist
##    die Ankunft laut Sim-Uhr, die Darstellung (CrewFigures) folgt nur.
##  * Sprechen (K5-Kern): Zeilen aus CrewTalk als Ereignis said(nation, persona_id, text, concept).
##
## Balance-Stufe A (Plan §4.6): Dieser Dienst ändert NICHTS Fachliches – keine Befehle, keine Anfragen, kein Funk über
## RadioReports (der läuft in den EconomyEvents-Hash), kein Eingriff in Sorties. Er liest nur (RoleService, Council,
## SortieDispatcher, RequestBus) und schreibt eigenen Zustand. Determinismus: Entscheidungen nur im SimClock (Phase
## BRAINS, Id 2), Zufall nur aus SimRng (System &"crewmates"), Ereignisse aus dem Physik-Takt (Sortie-Zuteilung,
## Landung, Verlust, Ansprechen) werden gesammelt und im nächsten Schritt in Eingangsreihenfolge verarbeitet.

signal said(nation: int, persona_id: int, text: String, concept: StringName)
signal changed(nation: int, persona_id: int)

static var current: CrewRoster = null
## Schalter für Messungen (Stufe-A-Hash mit/ohne Kameraden) und für Tests, die ohne Kameraden laufen sollen.
static var enabled := true

## Wahrscheinlichkeit, dass bei einer Sortie-Zuteilung ein Rolleninhaber selbst fliegt (PO F9: häufig), wenn ein
## Vertreter frei ist, keine Lagebesprechung läuft und er ausgeruht ist.
const ROLE_FLY_CHANCE := 0.45
const ROLE_FLY_REST_S := 360.0
## Bereitschaftsrotte (PO F2): so viele Piloten warten an ihren Maschinen; Wechsel nach STANDBY_SHIFT_S.
const STANDBY_COUNT := 2
const STANDBY_SHIFT_S := 600.0
## Sitzbereitschaft nach Alarm (s).
const COCKPIT_S := 300.0
## Ermüdung: +je Flug, −je Partie-s in Ruhe.
const FATIGUE_FLIGHT := 0.35
const FATIGUE_REST_PER_S := 1.0 / 900.0
## Verlorener Pilot: Ersatz kommt nach (s) an die Tür.
const REPLACE_S := 180.0
## Kosmetische Fehler (PO F8): Glocke verspätet gehört, Mütze vergessen.
const LATE_BELL_CHANCE := 0.25
const LATE_BELL_S := [8.0, 18.0]
const FORGOT_CAP_CHANCE := 0.12
const FORGOT_CAP_S := 9.0
## Ansprechen „Komm mit“ / „Hilf hier“: Dauer (s).
const FOLLOW_S := 120.0
const HELP_S := 180.0
## Abstand (s) zwischen zwei Fach-Zeilen derselben Person.
const DESK_TALK_GAP_S := 40.0

## nation -> Array[Persona] (feste Reihenfolge = Id)
var people := {}
## nation -> {name: true}
var _used_names := {}
var _rng := {}
## nation -> Array[String] Mechaniker-Namen
var mechanics := {}
## Ereignisse aus dem Physik-Takt: [kind, nation, a, b]
var _events: Array = []
var _next_id := {}
var _last_seq := 0
var _last_chat_s := {}
var _standby_shift_s := {}
## [nation][role] -> Persona-Id der Person, die einen Menschen vertritt (Ansprechen „Vertritt mich“): {peer, persona}
var human_deputy := {}
## Spot -> Persona-Id (Reservierung je Nation): nation -> {spot: id}
var _taken := {}
## Gesprochene Zeilen (neueste zuletzt): [sim_s, nation, persona_id, concept, text]
var talk_log: Array = []
const TALK_LOG_MAX := 200
## Laufende Sprechzettel: persona_id -> [text, bis sim_s] (Darstellung).
var bubbles := {}
## Dienste (gesetzt in setup; Tests dürfen sie ersetzen).
var roles: RoleService = null
var dispatcher: SortieDispatcher = null
var ais: Array = []
var _clock: SimClock = null
## Position eines Menschen im Gefechtsstand (lokal) für „Komm mit/Hilf hier“: func(peer, nation) -> Vector3 (INF = fern).
var human_pos_provider: Callable = Callable()
## nation -> Array[entity_id] der KI-Maschinen (sortiert)
var fleet_ids := {}


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Anlegen (Server). fleets: nation -> Array[entity_id] der KI-Maschinen (Pilot je Maschine).
func setup(clock: SimClock, rs: RoleService, p_ais: Array, fleets: Dictionary, mechanic_count := 3) -> void:
	roles = rs
	ais = p_ais
	_clock = clock
	for n in Nations.COUNT:
		people[n] = []
		_used_names[n] = {}
		_rng[n] = SimRng.make(&"crewmates", n)
		_next_id[n] = 1
		_last_chat_s[n] = -1.0e9
		_standby_shift_s[n] = -1.0e9
		_taken[n] = {}
		human_deputy[n] = {}
		for post in [Persona.Post.COMMAND, Persona.Post.SUPPLY, Persona.Post.FIELD, Persona.Post.WORKSHOP,
				Persona.Post.RECON, Persona.Post.MELDER]:
			_make(n, post, 0)
		var ids: Array = (fleets.get(n, []) as Array).duplicate()
		ids.sort()
		fleet_ids[n] = ids
		for aid in ids:
			_make(n, Persona.Post.PILOT, int(aid))
		var mech: Array = []
		for k in mechanic_count:
			var nm := CrewNames.pick(_rng[n], n, _used_names[n])
			mech.append("%s %s" % [CrewNames.RANKS[k % 2], nm[0]])
		mechanics[n] = mech
		for p in people[n]:
			_start(p)
	if clock != null:
		clock.register(SimClock.Phase.BRAINS, Nations.NONE, 2, tick)
	_connect()


## Signale der Dienste (nur lesen): Lagebesprechung, Laufzettel, Alarmstart.
func _connect() -> void:
	var co := Council.current
	if co != null and not co.called.is_connected(on_council_called):
		co.called.connect(on_council_called)
	var b := EconomyEvents.bus()
	if not b.request_posted.is_connected(on_request_posted):
		b.request_posted.connect(on_request_posted)
	var dk := RoleDesk.current
	if dk != null and not dk.alarm_ordered.is_connected(on_alarm):
		dk.alarm_ordered.connect(on_alarm)


## Sortie-Dispatcher anhängen (Zuteilung, Ende) – Partie (MatchSetup.start).
func attach_dispatcher(d: SortieDispatcher) -> void:
	dispatcher = d
	if d != null:
		if not d.assigned.is_connected(on_assigned):
			d.assigned.connect(on_assigned)
		if not d.finished.is_connected(on_finished):
			d.finished.connect(on_finished)


func _make(n: int, post: int, aircraft_id: int) -> Persona:
	var p := Persona.new()
	p.id = _next_id[n]
	_next_id[n] = p.id + 1
	p.nation_id = n
	p.post = post
	p.aircraft_id = aircraft_id
	var rng: RandomNumberGenerator = _rng[n]
	var nm := CrewNames.pick(rng, n, _used_names[n])
	p.surname = nm[0]
	p.given = nm[1]
	match post:
		Persona.Post.COMMAND: p.rank = 5
		Persona.Post.MELDER: p.rank = 0
		Persona.Post.PILOT: p.rank = rng.randi_range(1, 4)
		_: p.rank = rng.randi_range(2, 4)
	p.look = rng.randi_range(0, 7)
	people[n].append(p)
	return p


## Startplatz: Rolleninhaber am Pult (bzw. Einsatzleiter am Lagetisch), Melder an der Tür, Piloten in Bereitschaft.
func _start(p: Persona) -> void:
	var now := SimClock.now_s()
	var spot := _home_spot(p)
	_put(p, _home_act(p), spot, now, now + CrewMind.dwell_s(_home_act(p), _rng[p.nation_id]))
	p.arrive_s = now


func _home_act(p: Persona) -> StringName:
	if p.is_role_holder():
		return CrewMind.ACT_DESK
	if p.post == Persona.Post.MELDER:
		return CrewMind.ACT_PEG
	return CrewMind.ACT_BENCH


func _home_spot(p: Persona) -> StringName:
	match _home_act(p):
		CrewMind.ACT_DESK:
			return _desk_of(p.role())
		CrewMind.ACT_PEG:
			return CrewSpots.PEG
	return _free_slot(p, CrewSpots.BENCH, CrewSpots.BENCH_X.size())


## Pult einer Rolle (Einsatzleiter: Lagetisch, Kopfplatz).
static func _desk_of(role: int) -> StringName:
	if role == RoleService.Role.COMMAND:
		return StringName("%s:0" % CrewSpots.TABLE)
	return CrewSpots.desk_spot(Workplaces.place_of(role))


# --- Abfragen (Darstellung, Steckbrett, Funk, Tests) ----------------------------------------------------------

func persons(nation: int) -> Array:
	return people.get(nation, [])


func get_person(nation: int, id: int) -> Persona:
	for p in persons(nation):
		if p.id == id:
			return p
	return null


## Person des Postens einer Rolle (Rolleninhaber).
func holder(nation: int, role: int) -> Persona:
	for p in persons(nation):
		if p.is_role_holder() and p.role() == role and p.status != Persona.Status.LOST:
			return p
	return null


func melder(nation: int) -> Persona:
	for p in persons(nation):
		if p.post == Persona.Post.MELDER:
			return p
	return null


## Wer sitzt gerade (laut Sim) am Pult dieses Platzes – Rolleninhaber oder Vertreter? null = niemand.
func seated_at(nation: int, place: StringName) -> Persona:
	var spot := CrewSpots.desk_spot(place)
	var now := SimClock.now_s()
	for p in persons(nation):
		if p.spot == spot and not p.is_traveling(now) and p.status == Persona.Status.ACTIVE:
			return p
	return null


## Pilot (Person), der die Maschine fliegt bzw. dem sie gehört.
func pilot_of(nation: int, aircraft_id: int) -> Persona:
	for p in persons(nation):
		if p.flying_aircraft == aircraft_id:
			return p
	for p in persons(nation):
		if p.post == Persona.Post.PILOT and p.aircraft_id == aircraft_id and p.status != Persona.Status.LOST:
			return p
	return null


func mechanic_name(nation: int, k: int) -> String:
	var m: Array = mechanics.get(nation, [])
	return String(m[k % m.size()]) if not m.is_empty() else ""


## Steckbrett/Funk: Name der KI-Person, die eine Rolle führt (Vertreter, wenn der Inhaber fliegt). "" = keine.
func role_name(nation: int, role: int) -> String:
	for p in persons(nation):
		if p.deputy_for == role and p.status == Persona.Status.ACTIVE:
			return p.display_name()
	var h := holder(nation, role)
	return h.display_name() if h != null else ""


## Sprechzettel einer Person (Text oder "").
func bubble_of(persona_id: int, nation: int) -> String:
	var b = bubbles.get(nation * 100000 + persona_id, null)
	if b == null or SimClock.now_s() > float(b[1]):
		return ""
	return String(b[0])


# --- Ereignisse (Physik-Takt, Signale) -----------------------------------------------------------------------

func on_assigned(nation: int, sortie_id: int, aircraft_id: int) -> void:
	_events.append([&"assigned", nation, sortie_id, aircraft_id])


func on_finished(nation: int, _sortie_id: int, aircraft_id: int) -> void:
	_events.append([&"finished", nation, aircraft_id, 0])


func on_landed(nation: int, aircraft_id: int) -> void:
	_events.append([&"landed", nation, aircraft_id, 0])


## Maschine verloren; survived = Pilot lebt (Fallschirm, Bauchlandung).
func on_lost(nation: int, aircraft_id: int, survived: bool) -> void:
	_events.append([&"lost", nation, aircraft_id, 1 if survived else 0])


func on_alarm(nation: int, _count := 0) -> void:
	_events.append([&"alarm", nation, 0, 0])


func on_council_called(nation: int, session_id: int) -> void:
	_events.append([&"council", nation, session_id, 0])


func on_request_posted(request_id: int) -> void:
	var bus := RequestBus.current
	var r: RequestBus.Request = bus.get_request(request_id) if bus != null else null
	if r != null and Laufzettel.is_slip(r.kind):
		_events.append([&"slip", r.nation, r.to_role, 0])


## Ein Mensch öffnet ein Pult (Arbeitsplatz) – die Person dort steht auf und macht Platz.
func on_human_at_desk(nation: int, place: StringName, peer: int) -> void:
	_events.append([&"human_desk", nation, String(place), peer])


## Ansprechen (PO F11): kind = &"follow" | &"help" | &"deputy" | &"deputy_off". Rückgabe RoleService.Result.
## Nur Server (Client: ServerRequests.crew_talk).
func talk_to(peer: int, nation: int, persona_id: int, kind: StringName) -> int:
	if not Authority.is_server():
		return RoleService.Result.NOT_SERVER
	if peer <= 0 or not Nations.is_valid(nation):
		return RoleService.Result.BAD_NATION if peer > 0 else RoleService.Result.INVALID
	var p := get_person(nation, persona_id)
	if p == null or p.status != Persona.Status.ACTIVE:
		return RoleService.Result.INVALID
	if not [&"follow", &"help", &"deputy", &"deputy_off"].has(kind):
		return RoleService.Result.INVALID
	_events.append([&"talk", nation, persona_id, [peer, String(kind)]])
	return RoleService.Result.OK


# --- Piloten-Karriere (CareerService) ---------------------------------------------------------------------------

## Person ist vermisst/im Lazarett (nicht im Anbau).
func career_away(nation: int, pid: int, now: float) -> void:
	var p := get_person(nation, pid)
	if p == null or p.status == Persona.Status.LOST:
		return
	p.flying_aircraft = 0     # M4.11 M9: Vertretung bleibt, bis der Inhaber zurück bzw. Ersatz da ist (_deputy_check)
	p.status = Persona.Status.AWAY
	_put(p, CrewMind.ACT_AWAY, CrewSpots.FLIGHT, now, INF)


## Person ist zurück (gerettet, genesen, ausgetauscht): erscheint an der Tür.
func career_return(nation: int, pid: int, now: float) -> void:
	var p := get_person(nation, pid)
	if p == null or p.status == Persona.Status.ACTIVE:
		return
	p.status = Persona.Status.ACTIVE
	_put(p, CrewMind.ACT_IDLE, CrewSpots.DOOR, now, now + 5.0, 0.0)
	_say(p, &"chat", {}, now + 2.0)


## Person verloren (gefallen/gefangen): Ersatz von der Schule nach delay_s. Rückgabe: die neue Person (oder null).
func career_lost(nation: int, pid: int, now: float, delay_s: float, captured: bool) -> Persona:
	var p := get_person(nation, pid)
	if p == null or p.status == Persona.Status.LOST:
		return null
	p.status = Persona.Status.LOST
	p.flying_aircraft = 0
	_put(p, CrewMind.ACT_AWAY, CrewSpots.FLIGHT, now, INF)
	var sp := _first(nation, func(q: Persona): return (q != p and q.status == Persona.Status.ACTIVE
		and CrewSpots.in_annex(q.spot)))
	if sp != null:
		_say(sp, &"lost", {who = p.display_name()}, now + 2.0)
	var r := _make(nation, p.post, p.aircraft_id)
	r.rank = 0 if p.post == Persona.Post.PILOT else maxi(p.rank - 1, 1)
	r.status = Persona.Status.AWAY
	_put(r, CrewMind.ACT_AWAY, CrewSpots.FLIGHT, now, now + delay_s)
	r.memory[&"arrives"] = now + delay_s
	return r


# --- SimClock -------------------------------------------------------------------------------------------------

func tick(_step := 0) -> void:
	if not Authority.is_server() or not enabled:
		return
	var now := SimClock.now_s()
	var ev := _events
	_events = []
	for e in ev:
		_handle(e, now)
	for n in Nations.COUNT:
		_desk_talk(n, now)
		_coverage(n, now)
		_deputy_check(n, now)
		_standby_rota(n, now)
		for p in persons(n):
			_update(p, now)
		_chat(n, now)
	for k in bubbles.keys():
		if now > float(bubbles[k][1]):
			bubbles.erase(k)


func _handle(e: Array, now: float) -> void:
	var n: int = e[1]
	if not people.has(n):
		return
	match e[0]:
		&"assigned":
			_assign_flight(n, int(e[2]), int(e[3]), now)
		&"finished":
			pass    # Rückflug: Person bleibt „fliegt“ bis zur Landung
		&"landed":
			for p in persons(n):
				if p.flying_aircraft == int(e[2]):
					_land(p, now)
		&"lost":
			for p in persons(n):
				if p.flying_aircraft == int(e[2]) or (p.post == Persona.Post.PILOT and p.aircraft_id == int(e[2])
						and p.activity == CrewMind.ACT_COCKPIT):
					_lose(p, int(e[3]) == 1, now)
		&"alarm":
			for p in persons(n):
				if p.activity == CrewMind.ACT_STANDBY and not p.is_traveling(now):
					_put(p, CrewMind.ACT_COCKPIT, CrewSpots.AIRCRAFT, now, now + COCKPIT_S, CrewSpots.STANDBY_BOARD_S)
			var sp := _first(n, func(p: Persona): return p.activity == CrewMind.ACT_COCKPIT)
			if sp != null:
				_say(sp, &"alarm", {}, now)
		&"council":
			_briefing(n, now)
		&"slip":
			_slip(n, int(e[2]), now)
		&"human_desk":
			var place := StringName(e[2])
			var sp := seated_at(n, place)
			if sp != null:
				_say(sp, &"yield_seat", {human = true}, now)
				var act := CrewMind.ACT_ASIDE if sp.is_role_holder() and sp.role() == Workplaces.role_of(place) else CrewMind.ACT_TABLE
				_put(sp, act, _aside_or_table(sp, act), now, now + CrewMind.dwell_s(act, _rng[n]))
		&"talk":
			_talk(n, int(e[2]), int(e[3][0]), StringName(e[3][1]), now)


func _aside_or_table(p: Persona, act: StringName) -> StringName:
	if act == CrewMind.ACT_ASIDE:
		return StringName("aside:%s" % Workplaces.place_of(p.role()))
	return _free_slot(p, CrewSpots.TABLE, CrewSpots.TABLE_SLOTS.size(), 6)


## PO F9: Rolleninhaber fliegen häufig selbst, wenn ein Vertreter frei ist; sonst der Pilot der Maschine.
func _assign_flight(n: int, _sortie_id: int, aircraft_id: int, now: float) -> void:
	var own := pilot_of(n, aircraft_id)
	if own != null and own.flying_aircraft == aircraft_id:
		return
	var rng: RandomNumberGenerator = _rng[n]
	var flyer: Persona = null
	var deputy: Persona = null
	if Council.current == null or Council.current.session(n) == null:
		var m := melder(n)
		var m_free := m != null and m.status == Persona.Status.ACTIVE and m.deputy_for < 0 and m.flying_aircraft == 0
		var cands: Array = []
		for p in persons(n):
			if not p.is_role_holder() or p.status != Persona.Status.ACTIVE or p.flying_aircraft != 0:
				continue
			if now - p.last_flight_end_s < ROLE_FLY_REST_S or p.fatigue > 0.6:
				continue
			var human := roles != null and roles.occupant(n, p.role()) > 0
			if human or m_free:      # Rolle hält ein Mensch: die Person ist frei; sonst braucht es den Melder
				cands.append([p, human])
		if not cands.is_empty() and rng.randf() < ROLE_FLY_CHANCE:
			var c: Array = cands[rng.randi_range(0, cands.size() - 1)]
			flyer = c[0]
			if not bool(c[1]):
				deputy = m
	if flyer == null:
		# M4.11 M8: der eigene Pilot nur, wenn er nicht schon eine andere Maschine fliegt.
		flyer = own if own != null and own.status == Persona.Status.ACTIVE and own.flying_aircraft == 0 else _first(n, func(p: Persona):
			return p.post == Persona.Post.PILOT and p.status == Persona.Status.ACTIVE and p.flying_aircraft == 0)
	if flyer == null:
		return
	flyer.flying_aircraft = aircraft_id
	flyer.sorties += 1
	var walk := CrewSpots.STANDBY_BOARD_S if flyer.activity == CrewMind.ACT_STANDBY or flyer.activity == CrewMind.ACT_COCKPIT else -1.0
	if rng.randf() < FORGOT_CAP_CHANCE and walk < 0.0:
		walk = CrewSpots.travel_s(flyer.spot, CrewSpots.AIRCRAFT) + FORGOT_CAP_S    # Mütze vergessen, kehrt kurz um
	_put(flyer, CrewMind.ACT_TO_AIRCRAFT, CrewSpots.AIRCRAFT, now, INF, walk)
	var kind := _sortie_kind_text(n, aircraft_id)
	var facts := {kind = kind}
	if deputy != null:
		deputy.deputy_for = flyer.role()
		facts["who"] = deputy.display_name()
		_put(deputy, CrewMind.ACT_DEPUTY, _desk_of(flyer.role()), now, INF)
		_say(flyer, &"sortie", facts, now)
		_say(deputy, &"deputy_take", {role = RoleService.ROLE_NAMES[flyer.role()], who = flyer.display_name()}, now + 3.0)
	else:
		facts["who"] = ""
		_say(flyer, &"sortie", facts, now)
	changed.emit(n, flyer.id)


func _sortie_kind_text(n: int, aircraft_id: int) -> String:
	var sp := SquadronPlanner.of(n)
	if sp != null:
		for s in sp.active():
			if s.aircraft_ids.has(aircraft_id):
				return ["Patrouille", "Begleitschutz", "Abfangen", "Kolonnenjagd", "Angriff", "Aufklärung"][clampi(s.kind, 0, 5)]
	return "Einsatz"


func _land(p: Persona, now: float) -> void:
	p.flying_aircraft = 0
	p.last_flight_end_s = now
	p.fatigue = clampf(p.fatigue + FATIGUE_FLIGHT, 0.0, 1.0)
	_say(p, &"landed", {}, now)
	_put(p, CrewMind.ACT_RETURN, CrewSpots.AIRCRAFT, now, now + 20.0)
	_release_deputy(p, now, true)


func _lose(p: Persona, survived: bool, now: float) -> void:
	var n := p.nation_id
	p.flying_aircraft = 0
	# M4.11 M9: kein _release_deputy hier – der Melder hält die Rolle, bis Rückkehr oder Ersatz (_deputy_check).
	var who := p.display_name()
	var sp := _first(n, func(q: Persona): return (q != p and q.status == Persona.Status.ACTIVE
		and not q.is_traveling(now) and CrewSpots.in_annex(q.spot)))
	if sp != null:
		_say(sp, &"lost", {who = who}, now + 2.0)
	if CareerService.current != null and CareerRules.enabled:
		# Piloten-Karriere entscheidet (Bergung, Wettlauf, Lazarett, Gefangenschaft, Tod): bis dahin „nicht da“
		p.status = Persona.Status.AWAY
		_put(p, CrewMind.ACT_AWAY, CrewSpots.FLIGHT, now, INF)
		return
	if survived:
		p.status = Persona.Status.AWAY
		_put(p, CrewMind.ACT_AWAY, CrewSpots.FLIGHT, now, now + REPLACE_S)
		return
	p.status = Persona.Status.LOST
	_put(p, CrewMind.ACT_AWAY, CrewSpots.FLIGHT, now, INF)
	if p.post == Persona.Post.PILOT or p.is_role_holder():
		var r := _make(n, p.post, p.aircraft_id)     # Ersatz von der Schule (Karriere-Teil: Fähigkeiten folgen)
		r.rank = 0 if p.post == Persona.Post.PILOT else maxi(p.rank - 1, 1)
		_put(r, CrewMind.ACT_IDLE, CrewSpots.DOOR, now, now + 5.0, REPLACE_S)


## Vertretung endet, wenn der Inhaber zurück ist (Landung) oder verloren (dann bleibt der Melder, bis Ersatz da ist).
func _release_deputy(p: Persona, now: float, report: bool) -> void:
	if not p.is_role_holder():
		return
	for q in persons(p.nation_id):
		if q.deputy_for == p.role() and q != p:
			q.deputy_for = -1
			if report:
				_say(q, &"deputy_back", {role = RoleService.ROLE_NAMES[p.role()], who = p.display_name()}, now + 25.0)
			_put(q, CrewMind.ACT_PEG, CrewSpots.PEG, now + 25.0, now + 60.0)


## M4.11 M9: KI-Vertretung (Melder) sauber beenden, sobald der Rolleninhaber wieder am Platz ist – zurückgekehrt
## (gerettet, genesen) oder als Ersatz angekommen. Vertretungen für Menschen (human_deputy) regelt _coverage.
func _deputy_check(n: int, now: float) -> void:
	var hd: Dictionary = human_deputy[n]
	for q in persons(n):
		if q.deputy_for < 0 or hd.has(q.deputy_for):
			continue
		var h := holder(n, q.deputy_for)
		if h == null or h == q or h.status != Persona.Status.ACTIVE or h.flying_aircraft != 0 \
				or h.activity == CrewMind.ACT_TO_AIRCRAFT or h.is_traveling(now):
			continue
		_release_deputy(h, now, true)


## Lagebesprechung: alle anwesenden Rolleninhaber/Vertreter zum Lagetisch (fliegende: Rückruf nach der Landung).
func _briefing(n: int, now: float) -> void:
	var rng: RandomNumberGenerator = _rng[n]
	var cmd := holder(n, RoleService.Role.COMMAND)
	if cmd != null and cmd.status == Persona.Status.ACTIVE and cmd.flying_aircraft == 0:
		_say(cmd, &"bell", {}, now)
	for p in persons(n):
		if p.status != Persona.Status.ACTIVE:
			continue
		var voter: bool = (p.is_role_holder() and (roles == null or roles.occupant(n, p.role()) == 0)) or p.deputy_for >= 0
		if not voter:
			continue
		if p.flying_aircraft != 0 or p.activity == CrewMind.ACT_TO_AIRCRAFT:
			p.recalled = true
			continue
		var late := rng.randf_range(LATE_BELL_S[0], LATE_BELL_S[1]) if rng.randf() < LATE_BELL_CHANCE else 0.0
		var slot := int(p.post) if p.post <= Persona.Post.MELDER else 6
		var spot := StringName("%s:%d" % [CrewSpots.TABLE, slot])
		_put(p, CrewMind.ACT_BRIEFING, spot, now, now + Council.DEADLINE_S + 10.0,
			late + CrewSpots.travel_s(p.spot, spot, true))


func _slip(n: int, to_role: int, now: float) -> void:
	var m := melder(n)
	if m == null or m.status != Persona.Status.ACTIVE or m.deputy_for >= 0 or m.activity == CrewMind.ACT_BRIEFING:
		return
	var target := _desk_of(to_role)
	_put(m, CrewMind.ACT_MELDER_RUN, StringName("aside:%s" % Workplaces.place_of(to_role)) if to_role != RoleService.Role.COMMAND else target,
		now, now + 8.0, CrewSpots.travel_s(m.spot, target, true))
	m.remember(&"slip_role", now + 60.0)
	m.memory[&"slip_to"] = float(to_role) + 0.0
	_say(m, &"slip", {role = RoleService.ROLE_NAMES[to_role]}, now + 1.0)


func _talk(n: int, persona_id: int, peer: int, kind: StringName, now: float) -> void:
	var p := get_person(n, persona_id)
	if p == null:
		return
	match kind:
		&"follow":
			if p.flying_aircraft != 0 or p.deputy_for >= 0:
				_say(p, &"answer", {kind = &"busy"}, now)
				return
			p.follow_peer = peer
			p.follow_until_s = now + FOLLOW_S
			_put(p, CrewMind.ACT_FOLLOW, p.spot, now, now + FOLLOW_S)
			_say(p, &"answer", {kind = &"follow"}, now)
		&"help":
			if p.flying_aircraft != 0 or p.deputy_for >= 0:
				_say(p, &"answer", {kind = &"busy"}, now)
				return
			p.follow_peer = peer
			p.follow_until_s = now + HELP_S
			var spot := _near_human(p, peer)
			_put(p, CrewMind.ACT_HELP, spot, now, now + HELP_S, CrewSpots.travel_s(p.spot, spot))
			_say(p, &"answer", {kind = &"help"}, now)
		&"deputy":
			var role := _human_role(n, peer)
			if role < 0:
				_say(p, &"answer", {kind = &"no"}, now)
				return
			if p.deputy_for >= 0 or (p.is_role_holder() and (roles == null or roles.occupant(n, p.role()) == 0)):
				_say(p, &"answer", {kind = &"busy"}, now)
				return
			(human_deputy[n] as Dictionary)[role] = {peer = peer, persona = p.id}
			_say(p, &"answer", {kind = &"deputy"}, now)
		&"deputy_off":
			for r in (human_deputy[n] as Dictionary).keys():
				var d: Dictionary = human_deputy[n][r]
				if int(d.peer) == peer and int(d.persona) == p.id:
					(human_deputy[n] as Dictionary).erase(r)
					if p.deputy_for == r:
						p.deputy_for = -1
						_put(p, CrewMind.ACT_IDLE, p.spot, now, now + 3.0)
			_say(p, &"answer", {kind = &"deputy_off"}, now)


func _human_role(n: int, peer: int) -> int:
	if roles == null:
		return -1
	for r in [RoleService.Role.COMMAND, RoleService.Role.SUPPLY, RoleService.Role.FIELD, RoleService.Role.WORKSHOP,
			RoleService.Role.RECON]:
		if roles.occupant(n, r) == peer:
			return r
	return -1


## Ort nahe einem Menschen (Anbau): nächster Steh-Ort; Mensch fern/außerhalb: Tür.
func _near_human(p: Persona, peer: int) -> StringName:
	var pos := Vector3.INF
	if human_pos_provider.is_valid():
		pos = human_pos_provider.call(peer, p.nation_id)
	if pos == Vector3.INF:
		return CrewSpots.DOOR
	var best := CrewSpots.DOOR
	var bd := INF
	var spots: Array = [CrewSpots.DOOR, CrewSpots.PEG]
	for i in CrewSpots.TABLE_SLOTS.size():
		spots.append(StringName("%s:%d" % [CrewSpots.TABLE, i]))
	for i in CrewSpots.BOARD_X.size():
		spots.append(StringName("%s:%d" % [CrewSpots.BOARD, i]))
	for pl in Workplaces.DESKS:
		spots.append(StringName("aside:%s" % pl))
	for s in spots:
		var taken = (_taken[p.nation_id] as Dictionary).get(s, -1)
		if int(taken) >= 0 and int(taken) != p.id:
			continue
		var d := CrewSpots.transform_of(s).origin.distance_to(pos)
		if d < bd:
			bd = d
			best = s
	return best


## Rollenabdeckung: Mensch-Vertretung („Vertritt mich“), Melder-Vertretung endet, wenn der Inhaber wieder da ist.
func _coverage(n: int, now: float) -> void:
	if roles == null:
		return
	var hd: Dictionary = human_deputy[n]
	for r in hd.keys():
		var d: Dictionary = hd[r]
		var p := get_person(n, int(d.persona))
		if p == null or p.status != Persona.Status.ACTIVE or roles.occupant(n, r) != int(d.peer):
			hd.erase(r)
			if p != null and p.deputy_for == r:
				p.deputy_for = -1
			continue
		var away := roles.is_away(int(d.peer))
		if away and p.deputy_for != r and p.flying_aircraft == 0:
			p.deputy_for = r
			_put(p, CrewMind.ACT_DEPUTY, _desk_of(r), now, INF, CrewSpots.travel_s(p.spot, _desk_of(r)))
			_say(p, &"deputy_take", {role = RoleService.ROLE_NAMES[r], who = ServerRequests.name_of(int(d.peer))}, now)
		elif not away and p.deputy_for == r:
			p.deputy_for = -1
			_say(p, &"deputy_back", {role = RoleService.ROLE_NAMES[r], who = ServerRequests.name_of(int(d.peer))}, now)
			_put(p, CrewMind.ACT_IDLE, p.spot, now, now + 3.0)


## Bereitschaftsrotte (PO F2): STANDBY_COUNT Piloten an ihren Maschinen, Wechsel alle STANDBY_SHIFT_S.
func _standby_rota(n: int, now: float) -> void:
	var on: Array = []
	for p in persons(n):
		if p.activity == CrewMind.ACT_STANDBY or p.activity == CrewMind.ACT_COCKPIT:
			on.append(p)
	if now - float(_standby_shift_s[n]) >= STANDBY_SHIFT_S:
		_standby_shift_s[n] = now
		for p in on:
			if p.activity == CrewMind.ACT_STANDBY:
				_put(p, CrewMind.ACT_RETURN, CrewSpots.AIRCRAFT, now, now + 5.0)
		on = on.filter(func(p: Persona): return p.activity == CrewMind.ACT_COCKPIT)
	if on.size() >= STANDBY_COUNT:
		return
	var free: Array = []
	for p in persons(n):
		if p.post == Persona.Post.PILOT and p.status == Persona.Status.ACTIVE and p.flying_aircraft == 0 \
				and not p.is_traveling(now) and CrewSpots.in_annex(p.spot) and p.follow_peer == 0 \
				and p.activity != CrewMind.ACT_BRIEFING:
			free.append(p)
	free.sort_custom(func(a: Persona, b: Persona): return a.fatigue < b.fatigue or (a.fatigue == b.fatigue and a.id < b.id))
	for p in free:
		if on.size() >= STANDBY_COUNT:
			break
		_put(p, CrewMind.ACT_STANDBY, CrewSpots.STANDBY, now, now + STANDBY_SHIFT_S, CrewSpots.travel_s(p.spot, CrewSpots.STANDBY))
		on.append(p)


func _update(p: Persona, now: float) -> void:
	if p.status == Persona.Status.LOST:
		return
	if p.flying_aircraft == 0 and p.activity != CrewMind.ACT_AWAY:
		p.fatigue = maxf(p.fatigue - FATIGUE_REST_PER_S, 0.0)
	if p.status == Persona.Status.AWAY:
		if now >= p.until_s:     # zurückgekehrt (ohne Karriere: feste Zeit; mit Karriere: career_return)
			p.status = Persona.Status.ACTIVE
			_put(p, CrewMind.ACT_IDLE, CrewSpots.DOOR, now, now + 5.0, 0.0)
		return
	if p.is_traveling(now):
		return
	if p.activity == CrewMind.ACT_TO_AIRCRAFT:
		p.activity = CrewMind.ACT_FLYING if p.flying_aircraft != 0 else CrewMind.ACT_IDLE
		p.spot = CrewSpots.FLIGHT if p.flying_aircraft != 0 else p.spot
		p.until_s = INF if p.flying_aircraft != 0 else now
		changed.emit(p.nation_id, p.id)
		return
	if p.activity == CrewMind.ACT_FLYING or p.activity == CrewMind.ACT_DEPUTY:
		return
	if p.activity == CrewMind.ACT_FOLLOW:
		if now >= p.follow_until_s:
			p.follow_peer = 0
		else:
			var s := _near_human(p, p.follow_peer)
			if s != p.spot:
				_put(p, CrewMind.ACT_FOLLOW, s, now, p.follow_until_s, CrewSpots.travel_s(p.spot, s))
			return
	if now < p.until_s:
		return
	p.follow_peer = 0
	if p.activity == CrewMind.ACT_RETURN and p.recalled:
		p.recalled = false
		var cs := Council.current.session(p.nation_id) if Council.current != null else null
		if cs != null:
			var slot := int(p.post) if p.post <= Persona.Post.MELDER else 6
			var spot := StringName("%s:%d" % [CrewSpots.TABLE, slot])
			_put(p, CrewMind.ACT_BRIEFING, spot, now, maxf(cs.deadline_s, now) + 10.0, CrewSpots.travel_s(p.spot, spot, true))
			return
	_decide(p, now)


func _decide(p: Persona, now: float) -> void:
	var n := p.nation_id
	var rng: RandomNumberGenerator = _rng[n]
	var human := p.is_role_holder() and roles != null and roles.occupant(n, p.role()) > 0
	var busy := false
	if p.is_role_holder() and RequestBus.current != null:
		busy = not RequestBus.current.open_for(n, p.role()).is_empty()
	var news := p.knows(&"news", now)
	var act := CrewMind.choose(CrewMind.candidates(p, {role_busy = busy, human_holds = human, news = news}), rng)
	var spot: StringName
	match act:
		CrewMind.ACT_DESK:
			spot = _desk_of(p.role())
		CrewMind.ACT_ASIDE:
			spot = StringName("aside:%s" % Workplaces.place_of(p.role())) if p.role() != RoleService.Role.COMMAND \
				else _free_slot(p, CrewSpots.TABLE, CrewSpots.TABLE_SLOTS.size(), 1)
		CrewMind.ACT_TABLE:
			spot = _free_slot(p, CrewSpots.TABLE, CrewSpots.TABLE_SLOTS.size(), 1)
		CrewMind.ACT_BOARD:
			spot = _free_slot(p, CrewSpots.BOARD, CrewSpots.BOARD_X.size())
		CrewMind.ACT_BENCH:
			spot = _free_slot(p, CrewSpots.BENCH, CrewSpots.BENCH_X.size())
		CrewMind.ACT_STOVE:
			spot = _free_slot(p, CrewSpots.STOVE, CrewSpots.STOVE_SLOTS.size())
		CrewMind.ACT_PEG:
			var who := int((_taken[n] as Dictionary).get(CrewSpots.PEG, -1))
			spot = CrewSpots.PEG if who < 0 or who == p.id else _free_slot(p, CrewSpots.TABLE, CrewSpots.TABLE_SLOTS.size(), 1)
		_:
			spot = p.spot if p.spot != &"" else CrewSpots.DOOR
	if spot == &"":
		act = CrewMind.ACT_IDLE
		spot = p.spot
	_put(p, act, spot, now, -1.0, CrewSpots.travel_s(p.spot, spot))
	p.until_s = p.arrive_s + CrewMind.dwell_s(act, rng)


## Freien Platz einer Art suchen (eigener zählt als frei). from = erster erlaubter Index. "" = keiner frei.
func _free_slot(p: Persona, kind: StringName, count: int, from := 0) -> StringName:
	var t: Dictionary = _taken[p.nation_id]
	var start := (p.id * 3) % maxi(count - from, 1)
	for k in range(count - from):
		var i := from + (start + k) % (count - from)
		var s := StringName("%s:%d" % [kind, i])
		var who := int(t.get(s, -1))
		if who < 0 or who == p.id:
			return s
	return &""


## Tätigkeit setzen. walk_s < 0: Wegzeit aus CrewSpots; until = INF/-1 erlaubt.
func _put(p: Persona, act: StringName, spot: StringName, now: float, until: float, walk_s := -1.0) -> void:
	var t: Dictionary = _taken.get(p.nation_id, {})
	if t.get(p.spot, -1) == p.id:
		t.erase(p.spot)
	var w := walk_s if walk_s >= 0.0 else CrewSpots.travel_s(p.spot, spot)
	p.from_spot = p.spot
	p.activity = act
	p.spot = spot
	p.since_s = now
	p.arrive_s = now + w
	p.until_s = until
	if spot != &"" and CrewSpots.in_annex(spot):
		t[spot] = p.id
	changed.emit(p.nation_id, p.id)


func _first(n: int, pred: Callable) -> Persona:
	for p in persons(n):
		if bool(pred.call(p)):
			return p
	return null


# --- Sprechen -------------------------------------------------------------------------------------------------

## Fach-Zeilen: Befehle, die die KI einer Rolle eben eingereicht hat (Aktionsprotokoll, Peer 0) spricht die Person,
## die die Rolle führt – mit dem Grund aus dem Vorschlag der Rollen-KI.
func _desk_talk(n: int, now: float) -> void:
	if roles == null:
		return
	var max_seq := _last_seq
	for e in roles.action_log:
		var seq := int(e.seq)
		if seq <= _last_seq:
			continue
		max_seq = maxi(max_seq, seq)
		if int(e.nation) != n or int(e.peer) != 0 or not bool(e.ok):
			continue
		var role := int(e.role)
		var p: Persona = null
		for q in persons(n):
			if q.deputy_for == role and q.status == Persona.Status.ACTIVE:
				p = q
		if p == null:
			p = holder(n, role)
		if p == null or p.status != Persona.Status.ACTIVE or p.flying_aircraft != 0 or p.knows(&"desk_talk", now):
			continue
		var reason := ""
		if n < ais.size() and ais[n] != null:
			var b = (ais[n] as NationAI).brains.get(role, null)
			# Grund nur, wenn der Vorschlag der Rollen-KI zu genau diesem Befehl gehört
			var sg: Dictionary = (b as RoleBrain).suggestion if b != null else {}
			if sg.has("reason") and sg.has("cmd") and StringName((sg.cmd as Dictionary).get("kind", &"")) == StringName(e.kind):
				reason = String(sg.reason)
		p.remember(&"desk_talk", now + DESK_TALK_GAP_S)
		for q in persons(n):
			q.remember(&"news", now + 90.0)
		_say(p, &"desk_decision", {what = CommandText.verb(StringName(e.kind)),
			reason = reason if reason != "" else "so ist es am besten"}, now)
	if n == Nations.COUNT - 1:
		_last_seq = max_seq


## Plaudereien am Ofen/auf der Bank im Takt der Gesprächigkeit.
func _chat(n: int, now: float) -> void:
	if now - float(_last_chat_s[n]) < float(CrewTalk.CHAT_GAP_S[CrewTalk.level]):
		return
	var rng: RandomNumberGenerator = _rng[n]
	var cands: Array = []
	for p in persons(n):
		if p.status == Persona.Status.ACTIVE and not p.is_traveling(now) and (p.activity == CrewMind.ACT_STOVE
				or p.activity == CrewMind.ACT_BENCH or p.activity == CrewMind.ACT_BOARD):
			cands.append(p)
	if cands.is_empty():
		return
	_last_chat_s[n] = now
	_say(cands[rng.randi_range(0, cands.size() - 1)], &"chat", {}, now)


## Sprechen: Zeile wählen und als Sprechzettel/Ereignis ausgeben. at = Partie-s (später, z. B. Antwort).
func _say(p: Persona, concept: StringName, facts: Dictionary, at: float) -> void:
	if not CrewTalk.allowed(concept):
		return
	var f := facts.duplicate()
	f["post"] = p.post
	f["name"] = p.display_name()
	var text := CrewTalk.line_for(concept, f, _rng[p.nation_id])
	if text == "":
		return
	var key := p.nation_id * 100000 + p.id
	bubbles[key] = [text, at + CrewTalk.SHOW_S]
	talk_log.append([at, p.nation_id, p.id, String(concept), text])
	while talk_log.size() > TALK_LOG_MAX:
		talk_log.pop_front()
	said.emit(p.nation_id, p.id, text, concept)


# --- Physik-Takt: Landung erkennen ----------------------------------------------------------------------------

var _poll_t := 0.0


func _physics_process(dt: float) -> void:
	if not Authority.is_server() or not enabled or dispatcher == null:
		return
	_poll_t += dt
	if _poll_t < 0.5:
		return
	_poll_t = 0.0
	for n in Nations.COUNT:
		for p in persons(n):
			if p.flying_aircraft == 0 or p.activity != CrewMind.ACT_FLYING or p.knows(&"landed_sent", SimClock.now_s()):
				continue
			for e in dispatcher.entries(n):
				var a: Aircraft = e.aircraft
				if a != null and is_instance_valid(a) and a.entity_id == p.flying_aircraft and e.sortie == null \
						and SortieDispatcher.parked(e):
					p.remember(&"landed_sent", SimClock.now_s() + 5.0)
					on_landed(n, p.flying_aircraft)


## Kompakter Zustand. Maschinen stehen als Platz in der Flotte (Reihenfolge der Ids), nicht als entity_id – die
## zählt prozessweit weiter und wäre über zwei Läufe verschieden.
func to_array() -> Array:
	var out := []
	for n in Nations.COUNT:
		var ids: Array = fleet_ids.get(n, [])
		out.append(persons(n).map(func(p: Persona):
			var a := p.to_array()
			a[7] = ids.find(p.aircraft_id)
			a[15] = ids.find(p.flying_aircraft) if p.flying_aircraft != 0 else -1
			return a))
	return [out, talk_log.size()]
