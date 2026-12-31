class_name ServerRequests
extends Node
## M4.8 (Teil B Punkt 8, Mehrspieler-Vorbereitung): EINE Stelle, über die die Oberfläche des Gefechtsstands den Server
## bittet – Steckbrett (Schild aufhängen/abnehmen), Arbeitsplatz-Befehle und Laufzettel (Workplace.request), Lagetisch
## (Befehle, Frage stellen, Stimme), Anwesenheit am Lagetisch, Spielernamen auf den Schildern.
##  * Server/offline (Authority.is_server): direkter Aufruf wie bisher, Rückgabe RoleService.Result.
##  * Client: RPC an den Server (Peer 1), Rückgabe PENDING; der Server prüft mit dem echten Absender
##    (multiplayer.get_remote_sender_id(), nie einem mitgeschickten Peer) und meldet das Ergebnis per RPC zurück
##    (result_received, last_result). Alle Prüfungen (Besetzung, Recht, Server) bleiben in den Diensten.
## Die Dienste selbst (RoleService, Council, Laufzettel, PegBoard) sind unverändert server-autoritativ; diese Klasse ist
## nur der Transport. Arbeitsplätze melden sich mit register_workplace() an (Gefechtsstand).

const PENDING := -2
signal result_received(tag: String, result: int)

static var current: ServerRequests = null

## [nation][place] -> Workplace
var _workplaces := {}
## Peer -> Anzeigename (Steam folgt; Standard „Spieler n“).
var names := {}
## Letztes Ergebnis je Auftrag (Client: nach der RPC-Antwort).
var last_result := {}


func _enter_tree() -> void:
	current = self
	name = "ServerRequests"


func _exit_tree() -> void:
	if current == self:
		current = null


static func _is_client() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	return tree != null and tree.root.multiplayer.has_multiplayer_peer() and not tree.root.multiplayer.is_server()


func register_workplace(w: Node) -> void:
	if w == null or not w.get("place_id") is StringName:
		return
	var n := int(w.get("nation_id"))
	if not _workplaces.has(n):
		_workplaces[n] = {}
	_workplaces[n][w.get("place_id")] = w


func workplace(nation: int, place: StringName) -> Node:
	var w = (_workplaces.get(nation, {}) as Dictionary).get(place, null)
	return w if w != null and is_instance_valid(w) else null


## Anzeigename eines Peers (Schilder am Steckbrett, Stimmkarten).
static func name_of(peer: int) -> String:
	if peer <= 0:
		return PegBoard.AI_PLATE
	var c := current
	if c != null and c.names.has(peer):
		return String(c.names[peer])
	return "Spieler %d" % peer


func set_player_name(peer: int, nm: String) -> void:
	if Authority.is_server() and peer > 0:
		names[peer] = nm.strip_edges().left(24)


# --- Anfragen (Aufrufer: Oberfläche) -------------------------------------------------------------------------

## Steckbrett: Schild aufhängen (hang = true) bzw. abnehmen.
static func peg(peer: int, nation: int, role: int, hang: bool) -> int:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_peg", nation, role, hang)
		return PENDING
	return PegBoard.hang(RoleService.current, peer, nation, role) if hang else PegBoard.unhang(RoleService.current, peer, nation, role)


## Arbeitsplatz-Befehl (Tagesarbeit, Akte, Laufzettel, Rolle holen …).
static func workplace_request(w: Node, peer: int, cmd: Dictionary) -> int:
	if w == null:
		return RoleService.Result.INVALID
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_workplace", int(w.get("nation_id")), String(w.get("place_id")), _wire(cmd))
		return PENDING
	return int(w.call("request", peer, cmd))


## Lagetisch: Rollenbefehl über RoleService.submit.
static func submit(peer: int, nation: int, role: int, cmd: Dictionary) -> int:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_submit", nation, role, _wire(cmd))
		return PENDING
	return RoleService.current.submit(peer, nation, role, cmd) if RoleService.current != null else RoleService.Result.INVALID


## Lagebesprechung: Frage stellen.
static func council_propose(peer: int, nation: int, topic: int, cmd: Dictionary) -> int:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_propose", nation, topic, _wire(cmd))
		return PENDING
	return Council.current.propose(peer, nation, topic, cmd) if Council.current != null else RoleService.Result.INVALID


## Lagebesprechung: Stimme.
static func council_vote(peer: int, nation: int, role: int, choice: StringName) -> int:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_vote", nation, role, String(choice))
		return PENDING
	return Council.current.vote(peer, nation, role, choice) if Council.current != null else RoleService.Result.INVALID


## Anwesenheit am Lagetisch (je Peer).
static func presence(peer: int, nation: int, here: bool) -> void:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_presence", nation, here)
		return
	if Council.current != null:
		Council.current.set_present(peer, nation, here)


## M4.9: Bewaffnungstafel – Pilot heftet einen Wunsch für seine Maschine an (ArmsWishes.wish).
static func arms_wish(peer: int, nation: int, key: StringName) -> int:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_arms_wish", nation, String(key))
		return PENDING
	return ArmsWishes.current.wish(peer, nation, key) if ArmsWishes.current != null else RoleService.Result.INVALID


## M4.9: Werkstatt entscheidet über einen Wunsch (bestätigen/ändern/ablehnen).
static func arms_decide(peer: int, nation: int, aircraft_id: int, choice: StringName, cmd: Dictionary = {}) -> int:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_arms_decide", nation, aircraft_id, String(choice), _wire(cmd))
		return PENDING
	return ArmsWishes.current.decide(peer, nation, aircraft_id, choice, cmd) if ArmsWishes.current != null else RoleService.Result.INVALID


## M4.9: Flugzeug aus der Halle schleppen lassen bzw. hinein (HangarService.request_tow) – Bodenmannschaft per Funk,
## Flugleitung oder Interaktion an der Maschine. into_hall = true: zurück in die Halle.
static func tow(peer: int, aircraft_id: int, into_hall: bool) -> int:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_tow", aircraft_id, into_hall)
		return PENDING
	return HangarService.request_tow_id(aircraft_id, into_hall, peer)


## Befehle über das Netz: StringName/Vector3 bleiben in Variant erhalten; nur Callables und Objekte fliegen raus.
static func _wire(cmd: Dictionary) -> Dictionary:
	var out := {}
	for k in cmd:
		var v = cmd[k]
		if v is Object or v is Callable:
			continue
		out[k] = _wire(v) if v is Dictionary else v
	return out


# --- Server-Seite (RPC) ---------------------------------------------------------------------------------------

func _sender() -> int:
	if _test_sender != 0:
		return _test_sender
	var s := multiplayer.get_remote_sender_id() if multiplayer.has_multiplayer_peer() else 0
	return s if s > 0 else 1


func _reply(tag: String, r: int) -> void:
	var s := _sender()
	last_result[tag] = r
	if s > 1 and _test_sender == 0 and multiplayer.has_multiplayer_peer() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		rpc_id(s, "_rpc_result", tag, r)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_peg(nation: int, role: int, hang: bool) -> void:
	if not Authority.is_server():
		return
	_reply("peg", PegBoard.hang(RoleService.current, _sender(), nation, role) if hang else PegBoard.unhang(RoleService.current, _sender(), nation, role))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_workplace(nation: int, place: String, cmd: Dictionary) -> void:
	if not Authority.is_server():
		return
	var w := workplace(nation, StringName(place))
	_reply("workplace", int(w.call("request", _sender(), cmd)) if w != null else RoleService.Result.INVALID)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_submit(nation: int, role: int, cmd: Dictionary) -> void:
	if Authority.is_server() and RoleService.current != null:
		_reply("submit", RoleService.current.submit(_sender(), nation, role, cmd))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_propose(nation: int, topic: int, cmd: Dictionary) -> void:
	if Authority.is_server() and Council.current != null:
		_reply("propose", Council.current.propose(_sender(), nation, topic, cmd))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_vote(nation: int, role: int, choice: String) -> void:
	if Authority.is_server() and Council.current != null:
		_reply("vote", Council.current.vote(_sender(), nation, role, StringName(choice)))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_presence(nation: int, here: bool) -> void:
	if Authority.is_server() and Council.current != null:
		Council.current.set_present(_sender(), nation, here)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_arms_wish(nation: int, key: String) -> void:
	if Authority.is_server() and ArmsWishes.current != null:
		_reply("arms_wish", ArmsWishes.current.wish(_sender(), nation, StringName(key)))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_arms_decide(nation: int, aircraft_id: int, choice: String, cmd: Dictionary) -> void:
	if Authority.is_server() and ArmsWishes.current != null:
		_reply("arms_decide", ArmsWishes.current.decide(_sender(), nation, aircraft_id, StringName(choice), cmd))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_tow(aircraft_id: int, into_hall: bool) -> void:
	if not Authority.is_server():
		return
	# M4.11 (Prüfung 31.12. M1): nur Maschinen der eigenen Nation, nicht unter einem anderen Menschen im Pilotensitz
	var a := HangarService.find(aircraft_id)
	var perm := HangarService.tow_permission(_sender(), a)
	if perm != RoleService.Result.OK:
		_reply("tow", perm)
		return
	_reply("tow", HangarService.request_tow_id(aircraft_id, into_hall, _sender()))


## KI-Mitspieler (PO F11): eine Person ansprechen – „Komm mit“, „Hilf hier“, „Vertritt mich“, „Vertretung beenden“
## (CrewRoster.talk_to prüft).
static func crew_talk(peer: int, nation: int, persona_id: int, kind: StringName) -> int:
	if _is_client() and current != null:
		current.rpc_id(1, "_rpc_crew_talk", nation, persona_id, String(kind))
		return PENDING
	return CrewRoster.current.talk_to(peer, nation, persona_id, kind) if CrewRoster.current != null else RoleService.Result.INVALID


@rpc("any_peer", "call_remote", "reliable")
func _rpc_crew_talk(nation: int, persona_id: int, kind: String) -> void:
	if Authority.is_server():
		_reply("crew_talk", CrewRoster.current.talk_to(_sender(), nation, persona_id, StringName(kind)) \
			if CrewRoster.current != null else RoleService.Result.INVALID)


@rpc("authority", "call_remote", "reliable")
func _rpc_result(tag: String, r: int) -> void:
	last_result[tag] = r
	result_received.emit(tag, r)


## Für Tests: einen RPC so ausführen, als käme er von peer (ohne Netz). Nur auf dem Server.
func simulate_rpc(method: String, peer: int, args: Array) -> void:
	_test_sender = peer
	callv(method, args)
	_test_sender = 0


var _test_sender := 0
