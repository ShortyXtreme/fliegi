class_name Council
extends Node
## Gefechtsstand (docs/arbeitsplaetze_konzept.md „Große Entscheidungen nur am Lagetisch, gemeinsam“): Lagebesprechung
## mit Abstimmung. Themen: Großangriff, Forschungsrichtung, Schwerpunkt-Wechsel (Schwerpunkt 1), Waffenstillstand,
## Kapitulation.
##  * propose(): ein Rolleninhaber (oder die KI) stellt eine Frage; die Glocke läutet (Funk an alle, Taste nichts).
##  * Stimmberechtigt sind die fünf Tisch-Rollen (VOTERS). Ein Mensch stimmt nur, solange er am Lagetisch steht
##    (set_present über PlanningTable opened/closed); abwesende Inhaber und freie Rollen vertritt die KI sofort
##    (ai_vote, mit Begründung). Wer fragt, stimmt mit Ja.
##  * Entschieden wird, sobald alle anwesenden Menschen gestimmt haben – im Einzelspiel also sofort nach dem
##    eigenen Vorschlag (keine Wartezeit) – spätestens nach DEADLINE_S (fehlende Stimmen: KI).
##  * Mehrheit der Ja/Nein-Stimmen entscheidet, Enthaltungen zählen nicht; bei Gleichstand gibt die Stimme des
##    Einsatzleiters den Ausschlag (Ja = angenommen, sonst abgelehnt).
##  * Angenommen: Befehl über RoleService.submit als Einsatzleiter (Inhaber-Peer bzw. KI), Kapitulation beendet die
##    Partie (MatchDirector), Waffenstillstand wird als Angebot vermerkt (Diplomatie folgt später).
##  * KI-Routing (install): Will die Einsatzleiter-/Werkstatt-KI eine große Entscheidung treffen, während Menschen in
##    der Nation Rollen halten, wird daraus eine Abstimmung statt eines Alleingangs.
## Server-autoritativ (simulierter Client wird abgelehnt), deterministisch (SimClock, feste Reihenfolge der Rollen).

enum Topic { MAJOR_RAID, RESEARCH, FOCUS, CEASEFIRE, CAPITULATION }
const TOPIC_NAMES := ["Großangriff", "Forschungsrichtung", "Schwerpunkt-Wechsel", "Waffenstillstand", "Kapitulation"]
const TOPIC_KINDS := [&"order_major_raid", &"choose_research", &"set_focus", &"", &""]
const VOTERS: Array[int] = [RoleService.Role.COMMAND, RoleService.Role.SUPPLY, RoleService.Role.FIELD,
	RoleService.Role.WORKSHOP, RoleService.Role.RECON]
const YES := &"ja"
const NO := &"nein"
const ABSTAIN := &"enthaltung"
const CHOICES: Array[StringName] = [YES, NO, ABSTAIN]
const DEADLINE_S := 90.0
## Nach einer Ablehnung fragt die KI dasselbe Thema frühestens nach so vielen Sekunden wieder.
const AI_COOLDOWN_S := 300.0
## Pseudo-Befehlsarten der Tisch-Vordrucke (StrategyMap.request leitet sie hierher, nicht an RoleService).
const PROPOSE := &"council_propose"     ## {topic, cmd}
const VOTE := &"council_vote"           ## {role, choice}
## Markierung eines beschlossenen Befehls (KI-Routing lässt ihn durch).
const DECIDED_KEY := "_council"

signal called(nation: int, session_id: int)
signal decided(nation: int, session_id: int, accepted: bool)

static var current: Council = null


class Session:
	var id := 0
	var nation: int = Nations.NONE
	var topic := 0
	var cmd := {}
	var proposer_peer := 0
	var opened_s := 0.0
	var deadline_s := 0.0
	## role -> {choice: StringName, peer: int, ai: bool, reason: String}
	var votes := {}
	var result: StringName = &""          ## &"" offen, &"angenommen", &"abgelehnt"
	var by_tie := false
	var exec_result := -1

	func title() -> String:
		return Council.title_of(topic, cmd, nation)

	func count(choice: StringName) -> int:
		var c := 0
		for r in votes:
			if StringName(votes[r].choice) == choice:
				c += 1
		return c

	func to_array() -> Array:
		var v := []
		for r in Council.VOTERS:
			if votes.has(r):
				v.append([r, String(votes[r].choice), int(votes[r].peer), bool(votes[r].ai)])
		return [id, nation, topic, cmd.duplicate(true), proposer_peer, opened_s, deadline_s, v, String(result), by_tie]


## nation -> Session (offen)
var open := {}
## Entschiedene Sitzungen (neueste zuletzt, höchstens HISTORY).
var history: Array = []
const HISTORY := 12
var _next_id := 0
## [nation] -> {peer: true} – wer steht gerade am Lagetisch.
var _present: Array = []
## Waffenstillstand angeboten: nation -> Partie-s.
var ceasefire_offered := {}
## M4.8 (Teil B Punkt 9): angenommener Waffenstillstand – Angriffsruhe bis Partie-s (alle Nationen des Paares).
var ceasefire_until_s := -1.0
## M4.11 M3: Angebote, die warten, bis die Gegennation ihre laufende Sitzung beschlossen hat (Gegennation → Anbieter).
var _pending_offers := {}
const CEASEFIRE_S := 600.0
## [nation][topic] -> Partie-s der letzten Ablehnung (KI-Sperre).
var _rejected_s: Array = []
## KI-Routing großer Entscheidungen (install). false = KI entscheidet allein wie in M4.
var route_ai := true


func _init() -> void:
	for n in Nations.COUNT:
		_present.append({})
		var t := []
		for i in Topic.size():
			t.append(-INF)
		_rejected_s.append(t)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Im SimClock laufen (COMMANDS, Id 12 – nach RoleDesk) und große KI-Befehle umleiten (nach RoleDesk.create, damit die
## Hülle außen liegt: Befehlspunkte werden erst beim Beschluss fällig).
func setup(rs: RoleService, clock: SimClock = null) -> void:
	if clock != null:
		clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 12, tick)
	if rs != null:
		for kind in [RoleCommand.ORDER_MAJOR_RAID, RoleCommand.CHOOSE_RESEARCH, RoleCommand.SET_FOCUS]:
			rs.wrap_handler(kind, _route.bind(kind))


static func is_big(kind: StringName, cmd: Dictionary = {}) -> bool:
	if kind == RoleCommand.ORDER_MAJOR_RAID or kind == RoleCommand.CHOOSE_RESEARCH:
		return true
	return kind == RoleCommand.SET_FOCUS and int(cmd.get("slot", 0)) == 0 and cmd.has("target_id")


static func topic_of(kind: StringName) -> int:
	return TOPIC_KINDS.find(kind)


static func title_of(topic: int, cmd: Dictionary, nation: int) -> String:
	var t: String = TOPIC_NAMES[topic] if topic >= 0 and topic < TOPIC_NAMES.size() else "?"
	match topic:
		Topic.MAJOR_RAID, Topic.FOCUS:
			var tid := int(cmd.get("target_id", 0))
			var it: Intel = IntelService.current.intel(nation) if IntelService.current != null else null
			if it != null and it.knows(tid):
				t += ": " + Knowledge.target_name(it.record(tid))
		Topic.CEASEFIRE:
			if cmd.has("accept_from"):
				t += ": Angebot von %s annehmen" % Nations.display_name(int(cmd.accept_from))
		Topic.RESEARCH:
			var ne: NationEconomy = Economy.current.nation(nation) if Economy.current != null else null
			var nd = ne.research.node(StringName(cmd.get("node_id", &""))) if ne != null else null
			if nd != null:
				t += ": " + (nd.display_name if nd.display_name != "" else String(cmd.node_id))
	return t


# --- Anwesenheit ---------------------------------------------------------------------------------------------

func set_present(peer: int, nation: int, here: bool) -> void:
	if peer <= 0 or not Nations.is_valid(nation):
		return
	if here:
		(_present[nation] as Dictionary)[peer] = true
	else:
		(_present[nation] as Dictionary).erase(peer)


func is_present(peer: int, nation: int) -> bool:
	return Nations.is_valid(nation) and (_present[nation] as Dictionary).has(peer)


## Stimmt für diese Rolle gerade ein Mensch (Inhaber, am Tisch, nicht im Flug)?
func human_votes(nation: int, role: int) -> bool:
	var rs := RoleService.current
	if rs == null:
		return false
	var occ := rs.occupant(nation, role)
	return occ > 0 and is_present(occ, nation) and not rs.is_away(occ)


# --- Vorschlag und Stimme ------------------------------------------------------------------------------------

func session(nation: int) -> Session:
	return open.get(nation, null)


func last_decided(nation: int) -> Session:
	for i in range(history.size() - 1, -1, -1):
		if (history[i] as Session).nation == nation:
			return history[i]
	return null


## Frage stellen. peer 0 = KI. Rückgabe RoleService.Result.
func propose(peer: int, nation: int, topic: int, cmd: Dictionary = {}) -> int:
	if not Authority.is_server():
		return RoleService.Result.NOT_SERVER
	if not Nations.is_valid(nation):
		return RoleService.Result.BAD_NATION
	if topic < 0 or topic >= Topic.size():
		return RoleService.Result.INVALID
	var want: StringName = TOPIC_KINDS[topic]
	if want != &"" and StringName(cmd.get("kind", &"")) != want:
		return RoleService.Result.INVALID
	# M4.11 M2: „Angebot annehmen?“ stellt nur der Server selbst (_ceasefire nach echtem Angebot) – ein Mensch kann
	# keine Annahme ohne Angebot erzwingen.
	if peer > 0 and cmd.has("accept_from"):
		return RoleService.Result.INVALID
	if open.has(nation):
		return RoleService.Result.OCCUPIED
	var rs := RoleService.current
	var role := -1
	if peer > 0:
		for r in VOTERS:
			if rs != null and rs.occupant(nation, r) == peer:
				role = r
				break
		if role < 0:
			return RoleService.Result.NOT_OCCUPANT
	var s := Session.new()
	_next_id += 1
	s.id = _next_id
	s.nation = nation
	s.topic = topic
	s.cmd = _clean(cmd)
	s.proposer_peer = peer
	s.opened_s = SimClock.now_s()
	s.deadline_s = s.opened_s + DEADLINE_S
	open[nation] = s
	if role >= 0:
		s.votes[role] = {choice = YES, peer = peer, ai = false, reason = "stellt die Frage"}
	_fill_ai(s, false)
	called.emit(nation, s.id)
	if RadioReports.current != null:
		RadioReports.current.post(nation, 0, &"council_called", {topic = topic, title = s.title()}, 2)
	return RoleService.Result.OK


## Stimme eines Menschen (Inhaber der Rolle, am Lagetisch). Rückgabe RoleService.Result.
func vote(peer: int, nation: int, role: int, choice: StringName) -> int:
	if not Authority.is_server():
		return RoleService.Result.NOT_SERVER
	if not Nations.is_valid(nation):
		return RoleService.Result.BAD_NATION
	var s := session(nation)
	if s == null or not CHOICES.has(choice):
		return RoleService.Result.INVALID
	if not VOTERS.has(role):
		return RoleService.Result.BAD_ROLE
	var rs := RoleService.current
	if rs == null or peer <= 0 or rs.occupant(nation, role) != peer:
		return RoleService.Result.NOT_OCCUPANT
	if not is_present(peer, nation):
		return RoleService.Result.NOT_ALLOWED
	s.votes[role] = {choice = choice, peer = peer, ai = false, reason = ""}
	return RoleService.Result.OK


## Rollen, auf deren Stimme noch gewartet wird (anwesende Menschen).
func waiting_for(nation: int) -> Array:
	var out: Array = []
	var s := session(nation)
	if s == null:
		return out
	for r in VOTERS:
		if not s.votes.has(r) and human_votes(nation, r):
			out.append(r)
	return out


## KI-Stimmen eintragen: für freie/abwesende Rollen (all = auch für anwesende ohne Stimme, Frist abgelaufen).
func _fill_ai(s: Session, all: bool) -> void:
	var view := NationView.new(s.nation)
	for r in VOTERS:
		if s.votes.has(r):
			continue
		if not all and human_votes(s.nation, r):
			continue
		var v := ai_vote(view, r, s.topic, s.cmd)
		s.votes[r] = {choice = v.choice, peer = 0, ai = true, reason = v.reason}


## Wie stimmt die KI dieser Rolle? Rein aus dem Wissen der Nation (NationView), deterministisch.
## Rückgabe {choice, reason}. Auch als „Vorschlag der KI“ am Tisch.
static func ai_vote(view: NationView, role: int, topic: int, cmd: Dictionary) -> Dictionary:
	var ne := view.own()
	var frac := ne.war_power / ne.war_power_peak if ne != null and ne.war_power_peak > 0.0 else 1.0
	var now := SimClock.now_s()
	match topic:
		Topic.CAPITULATION:
			if frac < MatchRules.capitulation_frac * 1.2:
				return {choice = YES, reason = "Kriegskraft am Ende"}
			return {choice = NO, reason = "wir können noch kämpfen"}
		Topic.CEASEFIRE:
			if frac < 0.5:
				return {choice = YES, reason = "Kriegskraft stark gesunken"}
			return {choice = NO, reason = "Lage hält"}
		Topic.RESEARCH:
			return {choice = YES, reason = "Forschung bringt uns weiter"}
		Topic.MAJOR_RAID, Topic.FOCUS:
			var tid := int(cmd.get("target_id", 0))
			var it := view.intel()
			if it == null or not it.knows(tid):
				return {choice = NO, reason = "Ziel nicht bestätigt"}
			var rec := it.record(tid)
			if rec.state == Structure.State.DESTROYED:
				return {choice = NO, reason = "Ziel schon zerstört"}
			if role == RoleService.Role.RECON and rec.age_s(now) > 1200.0:
				return {choice = NO, reason = "Meldung veraltet – erst aufklären"}
			if topic == Topic.MAJOR_RAID:
				if role == RoleService.Role.COMMAND and RoleDesk.current != null \
						and RoleDesk.current.desk(view.nation_id).command_points < 3:
					return {choice = NO, reason = "zu wenig Befehlspunkte"}
				if role == RoleService.Role.SUPPLY and Briefing._neediest_store(view) != 0:
					return {choice = NO, reason = "Platz-Lager knapp"}
			return {choice = YES, reason = "Ziel bekannt und lohnend"}
	return {choice = ABSTAIN, reason = ""}


## Vorschlag der KI zu einer offenen Frage: Mehrheit der KI-Stimmen aller Rollen (für die Anzeige am Tisch).
static func ai_recommendation(view: NationView, topic: int, cmd: Dictionary) -> Dictionary:
	var yes := 0
	var no := 0
	var reasons := PackedStringArray()
	for r in VOTERS:
		var v := ai_vote(view, r, topic, cmd)
		if v.choice == YES:
			yes += 1
		elif v.choice == NO:
			no += 1
			if not reasons.has(v.reason):
				reasons.append(v.reason)
	return {choice = YES if yes > no else NO, reason = "; ".join(reasons) if no > 0 else "alle Rollen dafür"}


# --- SimClock -------------------------------------------------------------------------------------------------

func tick(_step := 0) -> void:
	if not Authority.is_server():
		return
	var now := SimClock.now_s()
	var ns := open.keys()
	ns.sort()
	for n in ns:
		var s: Session = open[n]
		_fill_ai(s, now >= s.deadline_s)       # wer den Tisch verlässt oder fliegt, wird vertreten
		if waiting_for(n).is_empty():
			_decide(s)
	_flush_offers()


## M4.11 M3: zurückgestellte Waffenstillstand-Angebote vorlegen, sobald die Gegennation nicht mehr tagt.
func _flush_offers() -> void:
	if _pending_offers.is_empty():
		return
	var ns := _pending_offers.keys()
	ns.sort()
	for enemy in ns:
		if open.has(enemy):
			continue
		var from := int(_pending_offers[enemy])
		_pending_offers.erase(enemy)
		if ceasefire_offered.has(from) and not ceasefire_active(enemy):
			propose(0, enemy, Topic.CEASEFIRE, {accept_from = from})


func _decide(s: Session) -> void:
	var yes := s.count(YES)
	var no := s.count(NO)
	var ok := yes > no
	if yes == no:
		s.by_tie = true
		var lead: Dictionary = s.votes.get(RoleService.Role.COMMAND, {})
		ok = StringName(lead.get("choice", NO)) == YES
	s.result = &"angenommen" if ok else &"abgelehnt"
	open.erase(s.nation)
	history.append(s)
	while history.size() > HISTORY:
		history.pop_front()
	if ok:
		s.exec_result = _execute(s)
	else:
		_rejected_s[s.nation][s.topic] = SimClock.now_s()
	if RadioReports.current != null:
		RadioReports.current.post(s.nation, 0, &"council_result", {topic = s.topic, title = s.title(), accepted = ok,
			tie = s.by_tie}, 2)
	decided.emit(s.nation, s.id, ok)


func _execute(s: Session) -> int:
	var n := s.nation
	match s.topic:
		Topic.CAPITULATION:
			var md := MatchDirector.current
			if md == null:
				return RoleService.Result.INVALID
			var winner := Nations.NONE
			for m in Nations.COUNT:
				if m != n and Nations.is_hostile(n, m):
					winner = m
					break
			md.end_match(winner, &"capitulation")
			return RoleService.Result.OK
		Topic.CEASEFIRE:
			return _ceasefire(s)
	var rs := RoleService.current
	if rs == null:
		return RoleService.Result.INVALID
	var cmd := s.cmd.duplicate(true)
	cmd[DECIDED_KEY] = true
	return rs.submit(rs.occupant(n, RoleService.Role.COMMAND), n, RoleService.Role.COMMAND, cmd)


## M4.8: Waffenstillstand. Angebot (ohne accept_from): die Gegennation entscheidet – halten dort Menschen Rollen, als
## eigene Abstimmung („Angebot annehmen?“), sonst die KI sofort (ai_recommendation der Gegennation). Annahme: Angriffs-
## ruhe CEASEFIRE_S für beide (SquadronPlanner plant keine Angriffe, Abwehr bleibt). Funk an beide Seiten.
func _ceasefire(s: Session) -> int:
	var n := s.nation
	var now := SimClock.now_s()
	if s.cmd.has("accept_from"):
		var from := int(s.cmd.accept_from)
		# M4.11 M2: nur ein echtes, offenes Angebot des Gegners lässt sich annehmen.
		if from == n or not Nations.is_valid(from) or not Nations.is_hostile(n, from) or not ceasefire_offered.has(from):
			return RoleService.Result.INVALID
		ceasefire_until_s = now + CEASEFIRE_S
		ceasefire_offered.erase(from)
		for m in [from, n]:
			if RadioReports.current != null:
				RadioReports.current.post(m, 0, &"ceasefire", {accepted = true}, 2)
		return RoleService.Result.OK
	ceasefire_offered[n] = now
	var enemy := Nations.NONE
	for m in Nations.COUNT:
		if m != n and Nations.is_hostile(n, m):
			enemy = m
			break
	if enemy == Nations.NONE:
		return RoleService.Result.INVALID
	if _has_humans(enemy):
		# M4.11 M3: Tagt die Gegennation gerade über etwas anderes, wird das Angebot nach deren Beschluss nachgereicht
		# (tick), statt still verloren zu gehen.
		if propose(0, enemy, Topic.CEASEFIRE, {accept_from = n}) == RoleService.Result.OCCUPIED:
			_pending_offers[enemy] = n
		return RoleService.Result.OK
	var rec := ai_recommendation(NationView.new(enemy), Topic.CEASEFIRE, {})
	if StringName(rec.choice) == YES:
		ceasefire_until_s = now + CEASEFIRE_S
		ceasefire_offered.erase(n)
	if RadioReports.current != null:
		RadioReports.current.post(n, 0, &"ceasefire", {accepted = StringName(rec.choice) == YES, reason = String(rec.reason)}, 2)
	return RoleService.Result.OK


## Herrscht Waffenstillstand (Angriffsruhe) für die Nation?
static func ceasefire_active(_nation: int) -> bool:
	return current != null and SimClock.now_s() < current.ceasefire_until_s


static func _clean(cmd: Dictionary) -> Dictionary:
	var c := cmd.duplicate(true)
	for k in c.keys():
		if String(k).begins_with("_"):
			c.erase(k)
	return c


## Hülle um die großen Befehlsarten: Die KI (Peer 0) entscheidet nicht allein, solange Menschen in der Nation Rollen
## halten – ihr Befehl wird zur Frage an die Lagebesprechung. Beschlossene Befehle (DECIDED_KEY) und Menschen am Tisch
## laufen durch.
func _route(nation: int, role: int, peer: int, cmd: Dictionary, inner: Callable, kind: StringName) -> bool:
	if route_ai and peer == 0 and not bool(cmd.get(DECIDED_KEY, false)) and is_big(kind, cmd) and _has_humans(nation):
		var topic := Topic.FOCUS if kind == RoleCommand.SET_FOCUS else topic_of(kind)
		if SimClock.now_s() - float(_rejected_s[nation][topic]) >= AI_COOLDOWN_S:
			propose(0, nation, topic, cmd)
		return false
	return bool(inner.call(nation, role, peer, cmd)) if inner.is_valid() else false


func _has_humans(nation: int) -> bool:
	var rs := RoleService.current
	if rs == null:
		return false
	for r in VOTERS:
		if rs.occupant(nation, r) > 0:
			return true
	return false


func to_array() -> Array:
	var o := []
	var ns := open.keys()
	ns.sort()
	for n in ns:
		o.append((open[n] as Session).to_array())
	return [o, history.map(func(s: Session) -> Array: return s.to_array()), ceasefire_offered.duplicate(), ceasefire_until_s]
