class_name Laufzettel
extends Node
## Gefechtsstand (docs/arbeitsplaetze_konzept.md „Laufzettel/Telefon“), Grundgerüst: Anforderung von Arbeitsplatz zu
## Arbeitsplatz als Schein in den Eingangskorb der zuständigen Rolle. Technisch eine Anfrage im RequestBus (Frist, KI
## entscheidet bei Ablauf), die Arten unten sind fest:
##   AMMO   → Nachschub: Kolonne Depot → Munitionsbunker      FUEL   → Nachschub: Kolonne Depot → Tanklager
##   REPAIR → Platzleitung: Schaden gründlich instandsetzen   RECON  → Aufklärung: alle bestätigten Ziele stecken
##   ESCORT → Einsatzleiter: Begleitschutz für eine rollende Kolonne (M4.9, Teil B Punkt 7)
## Hält ein Mensch die Empfänger-Rolle, liegt der Schein in seinem Korb (Arbeitsplatz, Funk-Kurzbefehl Y/N/U); führt die
## KI sie, bearbeitet sie ihn nach AI_DELAY_S selbst. Erledigt/abgelehnt meldet der Funk an alle der Nation.
## Ausgeführt wird immer über RoleService.submit (Inhaber-Peer bzw. KI). Server-autoritativ, deterministisch.

const AMMO := &"slip_ammo"
const FUEL := &"slip_fuel"
const REPAIR := &"slip_repair"
const RECON := &"slip_recon"
## M4.8 (Teil B Punkt 2): Aufklärung → Einsatzleiter „Aufklärungsflug“. Gleiche Art wie die Anfrage der Aufklärungs-KI
## (RequestBus &"recon_flight"), damit der Staffelplaner sie wie bisher plant (SquadronPlanner._on_request).
const RECON_FLIGHT := &"recon_flight"
## M4.8 (Teil B Punkt 7): Rückfrage-Zettel – der Empfänger fragt beim Absender nach („noch nötig?“). Der Absender
## antwortet „bleibt“ (Frist des Auftrags beginnt neu) oder „zurückziehen“ (Auftrag fällt weg). Kein Zettel von Hand.
const QUERY := &"slip_query"
## M4.9 (Teil B Punkt 7): Nachschub → Einsatzleiter „Begleitschutz“. Gleiche Art wie die Anfrage vom Fahrtenbrett/der
## Nachschub-KI (RequestBus &"escort", Vertrag §5), der Staffelplaner plant sie wie bisher.
const ESCORT := &"escort"
const KINDS: Array[StringName] = [AMMO, FUEL, REPAIR, RECON, RECON_FLIGHT, ESCORT, QUERY]
const TO_ROLE := {
	&"slip_ammo": RoleService.Role.SUPPLY, &"slip_fuel": RoleService.Role.SUPPLY,
	&"slip_repair": RoleService.Role.FIELD, &"slip_recon": RoleService.Role.RECON,
	&"recon_flight": RoleService.Role.COMMAND,
	&"escort": RoleService.Role.COMMAND,
}
const TITLES := {
	&"slip_ammo": "Munition und Bomben zum Platz", &"slip_fuel": "Flugbenzin zum Platz",
	&"slip_repair": "Schaden instandsetzen", &"slip_recon": "Bestätigte Ziele auf den Lagetisch stecken",
	&"recon_flight": "Aufklärungsflug", &"escort": "Begleitschutz für eine Kolonne", &"slip_query": "Rückfrage",
}
## Wer darf welchen Schein schreiben (Rolle -> Arten). Piloten (Bereitschaftsraum) dürfen ohne Rolle.
const FROM := {
	RoleService.Role.COMMAND: [&"slip_ammo", &"slip_fuel", &"slip_repair", &"slip_recon"],
	RoleService.Role.SUPPLY: [&"slip_repair", &"escort"],
	RoleService.Role.FIELD: [&"slip_ammo", &"slip_fuel"],
	RoleService.Role.WORKSHOP: [&"slip_ammo", &"slip_fuel", &"slip_repair"],
	RoleService.Role.RECON: [&"recon_flight"],
	RoleService.Role.PILOT: [&"slip_ammo", &"slip_repair"],
}
const DEADLINE_S := 180.0
const AI_DELAY_S := 20.0

static var current: Laufzettel = null

## Ausgeführte Scheine (neueste zuletzt): [{id, nation, kind, from_role, to_role, ok, by_peer, t}]
var done: Array = []
const DONE_MAX := 40


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func setup(clock: SimClock = null) -> void:
	if clock != null:
		clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 14, tick)
	if RequestBus.current != null and not RequestBus.current.resolved.is_connected(_on_resolved):
		RequestBus.current.resolved.connect(_on_resolved)
	if RequestBus.current != null:
		RequestBus.current.gate = _gate


## M4.9: Keine Zusage ohne Maschine. Mensch nimmt an: Anfrage bleibt offen, Funk „keine Maschine frei“.
## KI bzw. Fristablauf: ein Schein bleibt offen (Frist neu, Rückfrage an den Absender), eine Anfrage der
## KI ohne Schein entfällt.
func _gate(r: RequestBus.Request, choice: StringName, peer: int) -> StringName:
	if choice != &"accept":
		return choice
	var why := SquadronPlanner.blocked_reason(r)
	if why == &"":
		return choice
	if why == &"gone":
		return &"decline"
	var slip := is_slip(r.kind) and r.payload.has("label")
	var keep := slip or peer > 0
	var now := SimClock.now_s()
	var news := peer > 0 or now - float(r.payload.get("blocked_s", -1.0e9)) >= DEADLINE_S
	if news and RadioReports.current != null:
		RadioReports.current.post(r.nation, 0, &"no_aircraft", {what = RequestPrompt.subject(r), open = keep}, 1)
	if not keep:
		return &"decline"
	if peer == 0:
		r.deadline_s = now + DEADLINE_S
		if news:
			r.payload["blocked_s"] = now
			_post_query(r, "Keine Maschine frei: %s – noch nötig?" % title(r.kind), 0)
	return &""


static func is_slip(kind: StringName) -> bool:
	return KINDS.has(kind)


static func title(kind: StringName) -> String:
	return String(TITLES.get(kind, String(kind)))


static func may_send(from_role: int, kind: StringName) -> bool:
	return (FROM.get(from_role, []) as Array).has(kind)


## Schein schreiben (Server). peer 0 = KI; ein Mensch muss die Absender-Rolle halten (Piloten: jeder Spieler).
## Rückgabe: Anfrage-Id (0 = abgelehnt).
func send(peer: int, nation: int, from_role: int, kind: StringName, payload: Dictionary = {}) -> int:
	if not Authority.is_server() or not Nations.is_valid(nation) or not is_slip(kind) or not may_send(from_role, kind):
		return 0
	var rs := RoleService.current
	var bus := RequestBus.current
	if bus == null:
		return 0
	if peer > 0 and from_role != RoleService.Role.PILOT and (rs == null or rs.occupant(nation, from_role) != peer):
		return 0
	var to_role: int = TO_ROLE[kind]
	var p := payload.duplicate(true)
	var convoy: Convoy = null
	if kind == ESCORT:
		convoy = escort_candidate(nation, int(p.get("convoy_id", 0)))
		if convoy == null:
			return 0          # keine Kolonne unterwegs (oder Begleitschutz schon angefragt)
		p["convoy_id"] = convoy.id
	for r in bus.open_for(nation, to_role):
		if r.kind == kind and int(r.payload.get("structure_id", 0)) == int(p.get("structure_id", 0)) \
				and int(r.payload.get("convoy_id", 0)) == int(p.get("convoy_id", 0)):
			return 0          # liegt schon im Korb
	if kind == RECON_FLIGHT and not p.has("pos"):
		var view := NationView.new(nation)
		var now := SimClock.now_s()
		var pos := Knowledge.next_search_point(view, Briefing._home(view), now)
		if pos == Vector3.INF:                       # alles abgesucht: ältestes bekanntes Feindziel neu aufklären
			var oldest: IntelRecord = null
			for r in view.enemy_known(DamageEvent.TargetKind.STRUCTURE):
				if oldest == null or r.age_s(now) > oldest.age_s(now):
					oldest = r
			if oldest == null:
				return 0
			pos = oldest.position
		p["pos"] = pos
	p["from_peer"] = peer
	p["label"] = title(kind)
	var id := bus.post(nation, from_role, to_role, kind, p, DEADLINE_S, 0, &"accept")
	if id != 0 and convoy != null:
		convoy.escort_request = id
	if id != 0 and RadioReports.current != null:
		RadioReports.current.post(nation, 0, &"slip_sent", {from_role = from_role, to_role = to_role, kind = kind}, 1)
	return id


## Kolonne für den Begleitschutz-Zettel: rollende Fahrzeugkolonne ohne offene Anfrage (convoy_id 0 = die erste).
static func escort_candidate(nation: int, convoy_id := 0) -> Convoy:
	var cs := ConvoyService.current
	if cs == null:
		return null
	for c in cs.convoys(nation):
		if (convoy_id == 0 or c.id == convoy_id) and c.kind == Convoy.Kind.TRUCKS and c.is_moving() and c.escort_request == 0:
			return c
	return null


## Scheine im Eingangskorb einer Rolle (älteste zuerst).
func inbox(nation: int, role: int) -> Array:
	var out: Array = []
	if RequestBus.current == null:
		return out
	for r in RequestBus.current.open_for(nation, role):
		if is_slip(r.kind):
			out.append(r)
	return out


## Schein beantworten (Mensch am Arbeitsplatz): nur der Inhaber der Empfänger-Rolle.
func answer(peer: int, request_id: int, choice: StringName) -> bool:
	var bus := RequestBus.current
	var rs := RoleService.current
	if not Authority.is_server() or bus == null or rs == null:
		return false
	var r := bus.get_request(request_id)
	if r == null or not is_slip(r.kind) or peer <= 0 or rs.occupant(r.nation, r.to_role) != peer:
		return false
	return bus.answer(request_id, choice, peer)


## Rückfrage zu einem Schein (Inhaber der Empfänger-Rolle): Zettel an den Absender. Rückgabe: Id der Rückfrage (0 = nein).
func query(peer: int, request_id: int) -> int:
	var bus := RequestBus.current
	var rs := RoleService.current
	if not Authority.is_server() or bus == null or rs == null:
		return 0
	var r := bus.get_request(request_id)
	if r == null or not is_slip(r.kind) or r.kind == QUERY or peer <= 0 or rs.occupant(r.nation, r.to_role) != peer:
		return 0
	if _open_query(request_id):
		return 0
	r.deadline_s = SimClock.now_s() + DEADLINE_S          # solange gefragt wird, läuft die Frist nicht ab
	return _post_query(r, "Rückfrage von %s: %s – noch nötig?" % [RoleService.ROLE_NAMES[r.to_role], title(r.kind)], peer)


func _open_query(about_id: int) -> bool:
	for q in RequestBus.current.open_for_all(QUERY):
		if int(q.payload.get("about_id", 0)) == about_id:
			return true
	return false


func _post_query(r: RequestBus.Request, label: String, peer: int) -> int:
	if _open_query(r.id):
		return 0
	var id := RequestBus.current.post(r.nation, r.to_role, r.from_role, QUERY,
		{about_id = r.id, about = String(r.kind), label = label, from_peer = peer}, DEADLINE_S, 0, &"accept")
	if id != 0 and RadioReports.current != null:
		RadioReports.current.post(r.nation, 0, &"slip_sent", {from_role = r.to_role, to_role = r.from_role, kind = QUERY}, 1)
	return id


## SimClock: KI-geführte Empfänger bearbeiten ihre Scheine nach AI_DELAY_S.
func tick(_step := 0) -> void:
	var bus := RequestBus.current
	var rs := RoleService.current
	if not Authority.is_server() or bus == null:
		return
	var now := SimClock.now_s()
	for n in Nations.COUNT:
		for role in RoleService.Role.values():
			if role == RoleService.Role.PILOT or (rs != null and not rs.ai_drives(n, role)):
				continue
			for r in inbox(n, role):
				var routine: bool = role in [RoleService.Role.SUPPLY, RoleService.Role.FIELD, RoleService.Role.RECON]
				if (routine or r.kind == QUERY) and now - (r.deadline_s - DEADLINE_S) >= AI_DELAY_S:
					bus.answer(r.id, &"accept", 0)


func _on_resolved(r: RequestBus.Request, choice: StringName) -> void:
	if r == null or not is_slip(r.kind) or not r.payload.has("label"):
		return            # Anfragen der KI derselben Art (recon_flight) sind keine Zettel
	var ok := false
	if r.kind == QUERY:
		var orig := RequestBus.current.get_request(int(r.payload.get("about_id", 0))) if RequestBus.current != null else null
		if orig != null:
			if choice == &"decline":
				RequestBus.current.answer(orig.id, &"decline", r.answered_by)      # Absender zieht zurück
			else:
				orig.deadline_s = SimClock.now_s() + DEADLINE_S                     # bleibt: Frist neu
		return
	if r.kind == RECON_FLIGHT or r.kind == ESCORT:
		ok = choice == &"accept"          # plant der Staffelplaner (SquadronPlanner._on_request)
		if r.kind == ESCORT and not ok and ConvoyService.current != null:
			var c := ConvoyService.current.get_convoy(int(r.payload.get("convoy_id", 0)))
			if c != null:
				c.escort_request = 0      # abgelehnt: darf erneut angefragt werden
	elif choice == &"accept":
		ok = execute(r.nation, r.kind, r.payload) == RoleService.Result.OK
	done.append({id = r.id, nation = r.nation, kind = r.kind, from_role = r.from_role, to_role = r.to_role, ok = ok,
		by_peer = r.answered_by, t = SimClock.now_s(), choice = choice})
	while done.size() > DONE_MAX:
		done.pop_front()
	if RadioReports.current != null:
		RadioReports.current.post(r.nation, 0, &"slip_done" if ok else &"slip_declined",
			{from_role = r.from_role, to_role = r.to_role, kind = r.kind}, 1)


## Befehl zum Schein (leer = nichts zu tun).
static func command_for(nation: int, kind: StringName, payload: Dictionary) -> Dictionary:
	var ne: NationEconomy = Economy.current.nation(nation) if Economy.current != null else null
	if ne == null:
		return {}
	match kind:
		AMMO:
			return RoleTabs.convoy_cmd(nation, ne, &"ammo_bunker")
		FUEL:
			return RoleTabs.convoy_cmd(nation, ne, &"fuel_store")
		RECON:
			return RoleCommand.make(RoleCommand.PIN_TARGET, {all = true})
		REPAIR:
			var sid := int(payload.get("structure_id", 0))
			var s: Structure = ne.structure(sid) if sid != 0 else null
			if s == null or s.state == Structure.State.INTACT:
				s = null
				for x in ne.structures:
					if x.state != Structure.State.INTACT and x.def != null:
						s = x
						break
			if s == null:
				return {}
			var k := BuildOrder.Kind.REBUILD if s.state == Structure.State.DESTROYED else BuildOrder.Kind.REPAIR
			return RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = k, target_id = s.id}})
	return {}


## Schein ausführen: Befehl der Empfänger-Rolle über RoleService (Inhaber-Peer bzw. KI).
func execute(nation: int, kind: StringName, payload: Dictionary) -> int:
	var rs := RoleService.current
	var cmd := command_for(nation, kind, payload)
	if rs == null or cmd.is_empty():
		return RoleService.Result.INVALID
	var role: int = TO_ROLE[kind]
	return rs.submit(rs.occupant(nation, role), nation, role, cmd)


func to_array() -> Array:
	return done.map(func(d: Dictionary) -> Array: return [d.id, d.nation, String(d.kind), d.ok, d.by_peer])
