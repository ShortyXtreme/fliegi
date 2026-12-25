class_name RequestBus
extends Node
## M4 (Paket 0a, docs/m4_vertrag.md §3.9; Inhalt Strang R, Paket 15): Anfragen zwischen Rollen
## (Recherche 3.0 C) – Mensch oder KI, z. B. Nachschub -> Pilot „Begleitschutz Kolonne 2“.
## Jede Anfrage hat eine Frist; läuft sie ab, entscheidet die KI (ai_choice). Im Flug kommen
## Anfragen über den Funk mit Kurzbefehl (Annehmen / Ablehnen / KI entscheidet).
## Läuft im SimClock (tick, Phase COMMANDS nach RoleService.drain). Nur der Server ändert.

const CHOICES: Array[StringName] = [&"accept", &"decline", &"ai"]

static var current: RequestBus = null

## R3: Anfrage entschieden (vor dem Entfernen) – Staffelplaner/Platzleitung reagieren darauf.
signal resolved(request: Request, choice: StringName)


class Request:
	var id := 0
	var nation: int = Nations.NONE
	var from_role := 0
	var to_role := 0
	var kind: StringName = &""          ## &"escort", &"alarm_start", &"bounty", &"repair_priority" …
	var payload := {}
	var deadline_s := 0.0               ## absolute Partiezeit
	var reward := 0                     ## XP/Dienst-XP-Hinweis
	var ai_choice: StringName = &"ai"   ## was die KI bei Fristablauf entscheidet
	var answered: StringName = &""      ## leer = offen
	var answered_by := 0                ## Peer (0 = KI)


var _open: Array[Request] = []
## M4.9: Prüfung vor der Entscheidung (Laufzettel: keine Maschine frei). (request, choice, peer) -> gültige
## Wahl; &"" = Anfrage bleibt offen.
var gate := Callable()
var _next_id := 0


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Anfrage stellen (nur Server). Rückgabe: Request.id oder 0.
func post(nation: int, from_role: int, to_role: int, kind: StringName, payload: Dictionary,
		deadline_s: float, reward := 0, ai_choice: StringName = &"accept") -> int:
	if not Authority.is_server():
		return 0
	_next_id += 1
	var r := Request.new()
	r.id = _next_id
	r.nation = nation
	r.from_role = from_role
	r.to_role = to_role
	r.kind = kind
	r.payload = payload.duplicate(true)
	r.deadline_s = SimClock.now_s() + deadline_s
	r.reward = reward
	r.ai_choice = ai_choice
	_open.append(r)
	EconomyEvents.bus().request_posted.emit(r.id)
	return r.id


func get_request(id: int) -> Request:
	for r in _open:
		if r.id == id:
			return r
	return null


## Offene Anfragen an eine Rolle (Funk-Kurzbefehl, Tafel).
func open_for(nation: int, to_role: int) -> Array[Request]:
	var out: Array[Request] = []
	for r in _open:
		if r.nation == nation and r.to_role == to_role:
			out.append(r)
	return out


## Offene Anfragen einer Art (KI-Rollen prüfen, ob sie schon gefragt haben).
func open_of_kind(nation: int, kind: StringName) -> Array[Request]:
	var out: Array[Request] = []
	for r in _open:
		if r.nation == nation and r.kind == kind:
			out.append(r)
	return out


func to_array() -> Array:
	return _open.map(func(r: Request) -> Array: return [r.id, r.nation, r.from_role, r.to_role, String(r.kind),
		r.payload.duplicate(true), r.deadline_s, r.reward, String(r.ai_choice)])


## Offene Anfragen einer Art, alle Nationen (Anfrage-Ids sind eindeutig).
func open_for_all(kind: StringName) -> Array[Request]:
	var out: Array[Request] = []
	for r in _open:
		if r.kind == kind:
			out.append(r)
	return out


## Antwort (Mensch am Funk/Tisch oder KI). choice aus CHOICES; &"ai" = KI entscheidet sofort.
func answer(id: int, choice: StringName, peer := 0) -> bool:
	if not Authority.is_server() or not CHOICES.has(choice):
		return false
	var r := get_request(id)
	if r == null:
		return false
	var decided: StringName = r.ai_choice if choice == &"ai" else choice
	if gate.is_valid():
		decided = gate.call(r, decided, peer)
		if decided == &"":
			return false
	r.answered = decided
	r.answered_by = peer if choice != &"ai" else 0
	_open.erase(r)
	resolved.emit(r, r.answered)
	EconomyEvents.bus().request_answered.emit(id, r.answered)
	return true


## Fristen prüfen (SimClock). Abgelaufene entscheidet die KI (request_expired + answered).
func tick(_step_index := 0) -> void:
	if not Authority.is_server():
		return
	var now := SimClock.now_s()
	for r in _open.duplicate():
		if now >= r.deadline_s:
			EconomyEvents.bus().request_expired.emit(r.id)
			answer(r.id, &"ai")
