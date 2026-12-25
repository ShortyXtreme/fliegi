class_name RoleService
extends Node
## M4 (Paket 0a, docs/m4_vertrag.md §3.9, eingefroren; Inhalt Strang R, Paket 15): Rollen-Sitze
## je Nation. Jede Rollenaktion ist ein Befehl: submit(peer, nation, role, cmd) prüft Server,
## Besetzung und Recht und legt den Befehl in die Warteschlange des nächsten SimClock-Schritts
## (Phase COMMANDS, drain()). Rollen-KIs rufen dieselbe Funktion mit Peer 0 – nur für
## unbesetzte Rollen. Offline ein direkter Aufruf, später ein RPC (wie JobBoard.request_step).
## Ausführende Systeme melden sich je Befehlsart mit register_handler() an.

enum Role { COMMAND, SUPPLY, FIELD, WORKSHOP, RECON, PILOT }
## Rollen-Schlüssel (StockView, Funk-Kanäle, Konfig --rolle=).
const ROLE_KEYS: Array[StringName] = [&"command", &"supply", &"field", &"workshop", &"recon", &"pilot"]
const ROLE_NAMES := ["Einsatzleiter", "Nachschub", "Platzleitung", "Werkstatt", "Aufklärung", "Pilot"]
## In M4 von Menschen übernehmbar (plan_m4 §2.1); RECON nur KI, PILOT ist kein Tisch-Sitz.
const HUMAN_ROLES: Array[int] = [Role.COMMAND, Role.SUPPLY, Role.FIELD, Role.WORKSHOP]
## Gefechtsstand (docs/arbeitsplaetze_konzept.md): zusätzlich von Menschen übernehmbare Rollen (Steckbrett).
## Leer = Vertragsstand M4 (nur HUMAN_ROLES); die Partie hängt hier RECON an (Aufklärung steckt Ziele).
var extra_human_roles: Array[int] = []
## Automatik-Stufen, wenn ein Mensch die Rolle hält, aber gerade fliegt (GDD §5.2).
enum Automation { SUGGEST, ROUTINE, FULL }
## Übergabezettel beim Einsteigen ins Cockpit (Recherche 3.0 D).
enum Policy { AS_BEFORE, SPARING, AGGRESSIVE }
enum Result { OK, NOT_SERVER, BAD_NATION, BAD_ROLE, NOT_OCCUPANT, OCCUPIED, NOT_ALLOWED, INVALID, NO_AIRCRAFT }
const RESULT_TEXT := ["ok", "nur Server", "falsche Nation", "unbekannte Rolle", "Rolle nicht besetzt von dir",
	"Rolle besetzt", "Befehl nicht erlaubt", "ungültig", "keine Maschine frei"]

## Befehl angenommen und eingereiht (seq = laufende Nummer, Aktionsprotokoll/Rückgängig).
signal command_queued(seq: int, nation: int, role: int, peer: int, cmd: Dictionary)
signal command_applied(seq: int, ok: bool)

static var current: RoleService = null

## [nation][role] -> Peer (0 = KI)
var _occupant: Array = []
var _automation: Array = []
var _policy: Array = []
## Wartende Befehle: [{seq, nation, role, peer, cmd, t}]
var _queue: Array = []
var _seq := 0
## kind -> func(nation: int, role: int, peer: int, cmd: Dictionary) -> bool
var _handlers := {}
## Aktionsprotokoll (neueste zuletzt): [{seq, nation, role, peer, kind, t, ok}]
var action_log: Array = []
const LOG_MAX := 200
## Peer -> true, solange er fliegt (Grundregel: dann führt die KI seine Rollen mit Automatik).
var _away := {}


func _init() -> void:
	for n in Nations.COUNT:
		var occ := []
		var aut := []
		var pol := []
		for r in Role.size():
			occ.append(0)
			aut.append(Automation.ROUTINE)
			pol.append(Policy.AS_BEFORE)
		_occupant.append(occ)
		_automation.append(aut)
		_policy.append(pol)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


static func result_text(r: int) -> String:
	return RESULT_TEXT[r] if r >= 0 and r < RESULT_TEXT.size() else "?"


func _valid(nation: int, role: int) -> int:
	if not Nations.is_valid(nation):
		return Result.BAD_NATION
	if role < 0 or role >= Role.size():
		return Result.BAD_ROLE
	return Result.OK


func occupant(nation: int, role: int) -> int:
	return _occupant[nation][role] if _valid(nation, role) == Result.OK else 0


func is_ai(nation: int, role: int) -> bool:
	return occupant(nation, role) == 0


## Rolle übernehmen (Planungstisch „Übernehmen“). Nur menschliche Peers, nur HUMAN_ROLES.
func request_take(peer: int, nation: int, role: int) -> int:
	if not Authority.is_server():
		return Result.NOT_SERVER
	var v := _valid(nation, role)
	if v != Result.OK:
		return v
	if peer <= 0 or not human_roles().has(role):
		return Result.NOT_ALLOWED
	var cur: int = _occupant[nation][role]
	if cur != 0 and cur != peer:
		return Result.OCCUPIED
	_occupant[nation][role] = peer
	EconomyEvents.bus().role_changed.emit(nation, role, peer)
	return Result.OK


## Von Menschen übernehmbare Rollen dieser Partie (HUMAN_ROLES + extra_human_roles).
func human_roles() -> Array[int]:
	var out: Array[int] = HUMAN_ROLES.duplicate()
	for r in extra_human_roles:
		if not out.has(r):
			out.append(r)
	return out


## Rolle an die KI zurückgeben.
func release(peer: int, nation: int, role: int) -> int:
	if not Authority.is_server():
		return Result.NOT_SERVER
	var v := _valid(nation, role)
	if v != Result.OK:
		return v
	if _occupant[nation][role] != peer or peer == 0:
		return Result.NOT_OCCUPANT
	_occupant[nation][role] = 0
	EconomyEvents.bus().role_changed.emit(nation, role, 0)
	return Result.OK


## Alle Rollen eines Peers freigeben (Spieler verlässt Partie, GDD-Entscheidung 11).
func release_all(peer: int) -> void:
	for n in Nations.COUNT:
		for r in Role.size():
			if _occupant[n][r] == peer:
				release(peer, n, r)


func automation(nation: int, role: int) -> int:
	return _automation[nation][role] if _valid(nation, role) == Result.OK else Automation.FULL


func set_automation(peer: int, nation: int, role: int, level: int) -> int:
	if not Authority.is_server():
		return Result.NOT_SERVER
	if _valid(nation, role) != Result.OK or _occupant[nation][role] != peer:
		return Result.NOT_OCCUPANT
	_automation[nation][role] = clampi(level, 0, Automation.size() - 1)
	return Result.OK


## Übergabezettel (beim Einsteigen ins Cockpit) für alle Rollen des Peers.
func handover(peer: int, policy: int) -> void:
	if not Authority.is_server():
		return
	for n in Nations.COUNT:
		for r in Role.size():
			if _occupant[n][r] == peer:
				_policy[n][r] = clampi(policy, 0, Policy.size() - 1)


## Peer steigt ins Cockpit (away = true) bzw. ist zurück am Boden (Integration: PlayerSession).
func set_away(peer: int, away: bool) -> void:
	if Authority.is_server() and peer > 0:
		_away[peer] = away


func is_away(peer: int) -> bool:
	return _away.get(peer, false)


## Führt gerade die KI diese Rolle? Unbesetzt, oder Inhaber fliegt und Automatik ≥ ROUTINE.
func ai_drives(nation: int, role: int) -> bool:
	if _valid(nation, role) != Result.OK:
		return false
	var occ: int = _occupant[nation][role]
	return occ == 0 or (is_away(occ) and _automation[nation][role] != Automation.SUGGEST)


func policy(nation: int, role: int) -> int:
	return _policy[nation][role] if _valid(nation, role) == Result.OK else Policy.AS_BEFORE


## Befehl einreichen. peer 0 = Rollen-KI (nur wenn ai_drives(): Rolle unbesetzt ODER der
## Inhaber fliegt und Automatik ≥ ROUTINE). Rückgabe: Result.
func submit(peer: int, nation: int, role: int, cmd: Dictionary) -> int:
	if not Authority.is_server():
		return Result.NOT_SERVER
	var v := _valid(nation, role)
	if v != Result.OK:
		return v
	var kind: StringName = cmd.get("kind", &"")
	if kind == &"":
		return Result.INVALID
	if not RoleCommand.is_allowed(role, kind):
		return Result.NOT_ALLOWED
	var occ: int = _occupant[nation][role]
	if peer != 0 and occ != peer:
		return Result.NOT_OCCUPANT
	if peer == 0 and not ai_drives(nation, role):
		return Result.OCCUPIED
	_seq += 1
	_queue.append({seq = _seq, nation = nation, role = role, peer = peer, cmd = cmd.duplicate(true),
		t = SimClock.now_s()})
	command_queued.emit(_seq, nation, role, peer, cmd)
	EconomyEvents.bus().role_command.emit(nation, role, peer, kind)
	return Result.OK


func pending() -> int:
	return _queue.size()


## Ausführendes System für eine Befehlsart anmelden (ConvoyService, BuildService, Research …).
func register_handler(kind: StringName, handler: Callable) -> void:
	_handlers[kind] = handler


## M4 (Integration, Wunsch §10 R2): angemeldeter Handler einer Befehlsart (leer = keiner).
func handler_of(kind: StringName) -> Callable:
	return _handlers.get(kind, Callable())


## M4 (Integration, Wunsch §10 R2): vorhandenen Handler einhüllen. wrapper wird aufgerufen als
## wrapper(nation, role, peer, cmd, inner) -> bool; inner ist der bisherige Handler (ggf. leer).
func wrap_handler(kind: StringName, wrapper: Callable) -> void:
	var inner: Callable = handler_of(kind)
	_handlers[kind] = func(nation: int, role: int, peer: int, cmd: Dictionary) -> bool:
		return bool(wrapper.call(nation, role, peer, cmd, inner))


## Warteschlange abarbeiten (SimClock Phase COMMANDS), in Eingangsreihenfolge.
func drain(_step_index := 0) -> void:
	if not Authority.is_server():
		return
	var q := _queue
	_queue = []
	for e in q:
		var h: Callable = _handlers.get(e.cmd.kind, Callable())
		var ok := false
		if h.is_valid():
			ok = bool(h.call(e.nation, e.role, e.peer, e.cmd))
		action_log.append({seq = e.seq, nation = e.nation, role = e.role, peer = e.peer,
			kind = e.cmd.kind, t = e.t, ok = ok})
		while action_log.size() > LOG_MAX:
			action_log.pop_front()
		command_applied.emit(e.seq, ok)


func to_array() -> Array:
	return [_occupant.duplicate(true), _automation.duplicate(true), _policy.duplicate(true), _seq]
