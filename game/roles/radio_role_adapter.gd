class_name RadioRoleAdapter
extends RefCounted
## M4 (Strang R, Paket R6): Empfänger für die Funkkanäle 5–8 (RadioChannel.role_channels()):
## Funk-Code -> RoleCommand -> RoleService.submit(). „Besetzte Rolle -> Anfrage an den Spieler,
## sonst antwortet die KI“ (entscheidungen 22.11.): Führt die KI die Rolle (unbesetzt bzw. Inhaber
## fliegt), reicht der Adapter den Befehl als KI ein (Peer 0); sitzt ein Mensch am Tisch, geht er als
## Anfrage (RequestBus &"radio", Frist 60 s) an ihn – nimmt er an, wird der Befehl unter seinem Namen
## ausgeführt, sonst nicht. Antworten der Rollen (RadioReports auf Kanal 5–8) landen im Kanal-Log.
## Hook für I: nach dem Anlegen der Kanäle attach(channels, nation, pilot_peer) und je Bild refresh().

const CHANNEL_ROLE := {5: RoleService.Role.WORKSHOP, 6: RoleService.Role.SUPPLY, 7: RoleService.Role.FIELD,
	8: RoleService.Role.COMMAND}
const REQUEST_S := 60.0

var nation_id: int = Nations.BLUE
var pilot_peer := 1
var channels: Array = []
## Werkstatt: zuletzt bestellte Ausrüstung je Maschine (Funk schaltet weiter).
var _loadout := {}
var _connected := false
## Plot-Id -> Eskalation (Priorität 2) schon gehört; Plot-Id vorhanden = erste Meldung gehört
var _plot_heard := {}


func attach(p_channels: Array, nation: int, peer := 1) -> void:
	channels = p_channels
	nation_id = nation
	pilot_peer = peer
	for ch in channels:
		var c := ch as RadioChannel
		if c != null and CHANNEL_ROLE.has(c.number):
			c.receiver = _receive      # M4.9: nicht an c binden – der Kanal hielte sich sonst selbst (Speicherleck)
			if not c.request_sent.is_connected(_on_request_sent):
				c.request_sent.connect(_on_request_sent)
	if not _connected:
		_connected = true
		EconomyEvents.bus().radio_report.connect(_on_report)
		if RequestBus.current != null:
			RequestBus.current.resolved.connect(_on_resolved)
		if ServerRequests.current != null and not ServerRequests.current.result_received.is_connected(_on_server_result):
			ServerRequests.current.result_received.connect(_on_server_result)
	refresh()


## M4.11 M11: Server-seitiger Empfänger für Funksprüche entfernter Piloten (ServerRequests.radio_role) – ohne Kanäle,
## hört nur auf die Antworten der eigenen (remote) Anfragen.
var remote := false


func listen() -> void:
	remote = true
	if not _connected and RequestBus.current != null:
		_connected = true
		RequestBus.current.resolved.connect(_on_resolved)


## Funkspruch eines entfernten Piloten auf dem Server: Mensch am Tisch → Anfrage an ihn, sonst führt die KI aus.
func remote_send(peer: int, number: int, code: int, target: Node) -> int:
	var role: int = CHANNEL_ROLE.get(number, -1)
	var rs := RoleService.current
	var b := build(code, target, role)
	if b.is_empty() or rs == null:
		return RoleService.Result.INVALID
	var occ := rs.occupant(nation_id, role)
	if occ != 0 and occ != peer and not rs.is_away(occ):
		if RequestBus.current == null:
			return RoleService.Result.INVALID
		RequestBus.current.post(nation_id, RoleService.Role.PILOT, int(b.role), &"radio",
			{cmd = b.cmd, channel = number, label = CommandText.verb(b.cmd.kind), from_peer = peer, remote = true},
			REQUEST_S, 0, &"decline")
		return RoleService.Result.OK
	return rs.submit(0, nation_id, int(b.role), b.cmd)


## Client: Funkspruch geht an den Server; die Antwort kommt über ServerRequests.result_received.
var _pending_ch: RadioChannel = null


func _forward(ch: RadioChannel, code: int, target: Node) -> void:
	var aid := int(target.get("entity_id")) if target != null and target.get("entity_id") is int else 0
	_pending_ch = ch
	ServerRequests.radio_role(pilot_peer, nation_id, ch.number, code, aid)


func _on_server_result(tag: String, r: int) -> void:
	if tag != "radio_role" or _pending_ch == null:
		return
	_pending_ch.answer("%s: %s" % [_pending_ch.speaker, "verstanden" if r == RoleService.Result.OK else "nicht möglich"])
	_pending_ch = null


## Wer bedient den Kanal? Mensch am Tisch (nicht im Flug) = Anfrage, sonst KI.
func refresh() -> void:
	var rs := RoleService.current
	for ch in channels:
		var c := ch as RadioChannel
		if c == null or not CHANNEL_ROLE.has(c.number):
			continue
		var occ := rs.occupant(nation_id, CHANNEL_ROLE[c.number]) if rs != null else 0
		c.operator_peer = occ if occ != 0 and occ != pilot_peer and not rs.is_away(occ) else 0


## Befehl aus dem Funk-Code bauen (Argumente aus der Lage des Senders). {} = nicht möglich.
func build(code: int, target: Node, role: int) -> Dictionary:
	var kind := RoleCommand.from_radio_code(code)
	var aid := int(target.get("entity_id")) if target != null and target.get("entity_id") is int else 0
	var view := NationView.new(nation_id)
	match kind:
		RoleCommand.STATUS, RoleCommand.ACCEPT_BRIEFING:
			return {role = role, cmd = RoleCommand.make(RoleCommand.STATUS)}
		RoleCommand.ALARM_START:
			return {role = role, cmd = RoleCommand.make(kind, {count = 2})}
		RoleCommand.VECTOR:
			var best: Plot = null
			var from := _pos_of(target, view)
			for p in view.plots():
				if p.owner_nation != nation_id and (best == null or p.position.distance_to(from) < best.position.distance_to(from)):
					best = p
			return {} if best == null else {role = role, cmd = RoleCommand.make(kind, {aircraft_id = aid, plot_id = best.id})}
		RoleCommand.REQUEST_ESCORT:
			if ConvoyService.current != null:
				for c in ConvoyService.current.convoys(nation_id):
					if c.kind == Convoy.Kind.TRUCKS and c.is_moving() and c.escort_request == 0:
						return {role = role, cmd = RoleCommand.make(kind, {convoy_id = c.id})}
			return {}
		RoleCommand.ORDER_SPECIAL_CONVOY:
			var to := Briefing._neediest_store(view)
			return {} if to == 0 else {role = RoleService.Role.COMMAND, cmd = RoleCommand.make(kind, {to_store = to})}
		RoleCommand.SET_FOCUS:
			var from2 := _pos_of(target, view)
			var r: IntelRecord = null
			for x in view.enemy_known():
				if x.type != &"truck" and (r == null or x.position.distance_to(from2) < r.position.distance_to(from2)):
					r = x
			return {} if r == null else {role = role, cmd = RoleCommand.make(kind, {target_id = r.entity_id, slot = 0})}
		RoleCommand.SET_LOADOUT, RoleCommand.PREORDER:
			if aid == 0:
				return {}
			var l := posmod(int(_loadout.get(aid, StoresState.Loadout.FIGHTER)) + 1, 3) if kind == RoleCommand.SET_LOADOUT \
				else StoresState.Loadout.JABO_HEAVY
			_loadout[aid] = l
			return {role = role, cmd = RoleCommand.make(kind, {aircraft_id = aid, loadout = l})}
	return {}


static func _pos_of(target: Node, view: NationView) -> Vector3:
	if target is Node3D and (target as Node3D).is_inside_tree():
		return WorldOrigin.to_abs((target as Node3D).global_position)
	return Briefing._home(view)


## KI-Empfänger (RadioChannel.receiver): Rückgabe 1 = angenommen.
func _receive(code: int, target: Node, channel_id: StringName) -> int:
	var ch: RadioChannel = null
	for x in channels:
		if (x as RadioChannel).id == channel_id:
			ch = x
	if ch == null:
		return 0
	if ServerRequests._is_client():           # M4.11 M11: nie am Server vorbei
		_forward(ch, code, target)
		return 1
	var role: int = CHANNEL_ROLE.get(ch.number, -1)
	var b := build(code, target, role)
	var rs := RoleService.current
	if b.is_empty() or rs == null:
		return 0
	var r := rs.submit(0, nation_id, int(b.role), b.cmd)
	if r != RoleService.Result.OK:
		return 0
	if b.cmd.kind != RoleCommand.STATUS:
		ch.answer("%s: verstanden – %s" % [ch.speaker, CommandText.verb(b.cmd.kind)])
	return 1


## Mensch am Tisch: Funkspruch als Anfrage an ihn.
func _on_request_sent(ch: RadioChannel, cmd: RadioCommand, target: Node) -> void:
	if ServerRequests._is_client():           # M4.11 M11: der Server stellt die Anfrage
		_forward(ch, cmd.command, target)
		return
	var role: int = CHANNEL_ROLE.get(ch.number, -1)
	var b := build(cmd.command, target, role)
	if b.is_empty() or RequestBus.current == null:
		ch.answer("%s: nicht möglich – %s" % [ch.speaker, cmd.label])
		return
	RequestBus.current.post(nation_id, RoleService.Role.PILOT, int(b.role), &"radio",
		{cmd = b.cmd, channel = ch.number, label = cmd.label}, REQUEST_S, 0, &"decline")


## Antwort des Menschen auf eine Funk-Anfrage: angenommen -> unter seinem Namen ausführen.
func _on_resolved(r: RequestBus.Request, choice: StringName) -> void:
	if r.nation != nation_id or r.kind != &"radio" or bool(r.payload.get("remote", false)) != remote:
		return                               # M4.11 M11: Host-Adapter und Server-Empfänger teilen sich die Anfragen
	var ch := _channel(int(r.payload.get("channel", 0)))
	if choice == &"accept" and r.answered_by > 0 and RoleService.current != null:
		var res := RoleService.current.submit(r.answered_by, nation_id, r.to_role, r.payload.cmd)
		if ch != null:
			ch.answer("%s: %s" % [ch.speaker, "angenommen" if res == RoleService.Result.OK else "nicht möglich"])
	elif ch != null:
		ch.answer("%s: abgelehnt – %s" % [ch.speaker, String(r.payload.get("label", ""))])


func _channel(number: int) -> RadioChannel:
	for ch in channels:
		if ch is RadioChannel and (ch as RadioChannel).number == number:
			return ch
	return null


## Meldungen der Rollen ins Kanal-Log (Text erst hier, beim Empfänger).
func _on_report(nation: int, report_id: int) -> void:
	if RadioReports.current == null or (nation != nation_id and nation >= 0):
		return
	var r := RadioReports.current.get_report(report_id)
	if r == null:
		return
	var ch := _channel(r.channel)
	if ch != null:
		# M4.3 (K10): Plot-Aktualisierungen kommen alle paar Sekunden – ins Protokoll, aber nur die
		# erste Meldung je Plot (und Eskalationen: Priorität 2) macht ein Funkgeräusch.
		var audible := true
		if r.key == &"plot":
			audible = _plot_audible(null, int(r.args.get("plot_id", 0)), r.priority)
		ch.answer("%s: %s" % [ch.speaker, RadioReports.text(r)], audible)


## K10: erste Meldung je Plot und die Eskalation (Priorität 2) sind hörbar, Routine-Updates still.
func _plot_audible(_rr, pid: int, priority: int) -> bool:
	var esc := priority >= 2
	var audible := not _plot_heard.has(pid) or (esc and not bool(_plot_heard[pid]))
	_plot_heard[pid] = esc or bool(_plot_heard.get(pid, false))
	if _plot_heard.size() > 200:
		_plot_heard.clear()
	return audible
