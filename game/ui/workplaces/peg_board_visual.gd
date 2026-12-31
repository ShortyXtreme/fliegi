class_name PegBoardVisual
extends Node3D
## Gefechtsstand: Steckbrett am Eingang (Holzbrett auf zwei Pfosten). Je Rolle eine Zeile: Rollenname (gemalt), Haken,
## Namensschild – „KI“ (weißes Emailleschild) bei freien Rollen, „Spieler n“ (Messingschild) bei besetzten. Jede Zeile
## hat ein Interactable mit „Namensschild aufhängen“ (übernehmen) bzw. „Namensschild abnehmen“ (abgeben); beides geht
## über PegBoard → RoleService (server-autoritativ). Ursprung = Boden Mitte, Vorderseite +Z.

const W := 1.8
const ROW_H := 0.3
const TOP := 2.05
const ACT_HANG := &"peg_hang"
const ACT_TAKE_OFF := &"peg_take_off"
## M4.7 (L5): Übergabezettel unter den Haken (nur wer eine Rolle hält): „Während ich fliege: wie bisher“.
const ACT_HANDOVER := &"peg_handover"

## Übergabezettel geändert (MatchSetup übernimmt die Anweisung für das nächste Einsteigen).
signal handover_changed(peer: int, policy: int)

var nation_id: int = Nations.BLUE
var interactive := true
## role -> {plate: MeshInstance3D, text: Label3D, point: Interactable}
var rows := {}
## Peer -> RoleService.Policy (Übergabezettel; ohne Eintrag „wie bisher“).
var handover := {}
var handover_slip: MeshInstance3D
var handover_label: Label3D
var handover_point: Interactable
## Lokaler Peer (wessen Zettel das Brett zeigt).
var local_peer := 1


func _ready() -> void:
	name = "Steckbrett"
	var wm := HallProps.mat("steckbrett_farbe", Color(0.17, 0.24, 0.20), 0.9)      # dunkelgrün gestrichen, helle Schrift
	var post := HallProps.wood("pfosten", Color(0.42, 0.29, 0.17), 2.0)
	var h := PegBoard.ROLES.size() * ROW_H + 0.45 + SLIP_H
	HallProps.box(self, Vector3(W, h, 0.04), wm, Vector3(0, TOP - h * 0.5 + 0.2, 0), Vector3.ZERO, true)
	for sx in [-W * 0.5 - 0.04, W * 0.5 + 0.04]:
		HallProps.box(self, Vector3(0.08, TOP + 0.3, 0.08), post, Vector3(sx, (TOP + 0.3) * 0.5, 0))
	HallProps.label(self, "STECKBRETT", Vector3(0, TOP + 0.08, 0.025), 0.004, 48, Color(0.95, 0.90, 0.74))
	HallProps.lamp(self, Vector3(0, TOP + 0.55, 0.55), 0.9, 3.5, Workplaces.CEILING_Y)   # M4.9: hängt an der Decke des Anbaus
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(W + 0.2, TOP + 0.3, 0.12)
	cs.shape = bs
	cs.position = Vector3(0, (TOP + 0.3) * 0.5, 0)
	body.add_child(cs)
	add_child(body)
	var brass := HallProps.mat("messing", Color(0.72, 0.56, 0.26), 0.35, 0.8)
	for i in PegBoard.ROLES.size():
		var r: int = PegBoard.ROLES[i]
		var y := TOP - 0.18 - i * ROW_H
		var rl := HallProps.label(self, PegBoard.role_title(r), Vector3(-W * 0.5 + 0.08, y, 0.025), 0.0022, 40, Color(0.95, 0.90, 0.74))
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		HallProps.cyl(self, 0.008, 0.008, 0.05, brass, Vector3(0.50, y + 0.07, 0.045), Vector3(PI * 0.5, 0, 0))
		var plate := HallProps.box(self, Vector3(0.42, 0.13, 0.012), HallProps.mat("schild_ki", Color(0.92, 0.92, 0.90), 0.3), Vector3(0.62, y, 0.035))
		plate.set_meta("keep", true)        # Material wechselt mit der Besetzung
		var tx := HallProps.label(self, PegBoard.AI_PLATE, Vector3(0.62, y, 0.043), 0.0025, 44, Color(0.08, 0.08, 0.10))
		var row := {plate = plate, text = tx, point = null}
		if interactive:
			var p := Interactable.new()
			p.name = "Haken_%s" % RoleService.ROLE_KEYS[r]
			p.marker = "peg_%s" % RoleService.ROLE_KEYS[r]
			p.target = self
			p.add_action(ACT_HANG, "Namensschild aufhängen: %s" % PegBoard.role_title(r), 0.4)
			p.add_action(ACT_TAKE_OFF, "Namensschild abnehmen: %s" % PegBoard.role_title(r), 0.4)
			var ah := p.get_action(ACT_HANG)
			ah["can"] = func(ch: Node) -> bool: return not PegBoard.is_mine(RoleService.current, _peer_of(ch), nation_id, r)
			var at := p.get_action(ACT_TAKE_OFF)
			at["can"] = func(ch: Node) -> bool: return PegBoard.is_mine(RoleService.current, _peer_of(ch), nation_id, r)
			p.position = Vector3(0.2, y, 0.25)
			p.front = Vector3.BACK               # M4.7 (L4): nur von der Vorderseite (+Z, Schrift)
			p.performed.connect(_on_performed.bind(r))
			add_child(p)
			row.point = p
		rows[r] = row
	_build_handover()
	var bus := EconomyEvents.bus()
	if not bus.role_changed.is_connected(_on_role_changed):
		bus.role_changed.connect(_on_role_changed)
	refresh()


const SLIP_H := 0.26


## Übergabezettel: Papierzettel mit Reißzwecke unter den Haken, Interaktion „Übergabezettel: … → …“.
func _build_handover() -> void:
	var y := TOP - 0.18 - PegBoard.ROLES.size() * ROW_H - 0.06
	handover_slip = HallProps.box(self, Vector3(1.5, 0.21, 0.006), HallProps.mat("zettel", Color(0.95, 0.92, 0.82), 0.95),
		Vector3(0.0, y, 0.026), Vector3(0, 0, deg_to_rad(-1.2)))
	handover_slip.set_meta("keep", true)
	for px in [-0.7, 0.7]:
		HallProps.cyl(self, 0.012, 0.012, 0.012, HallProps.mat("zwecke", Color(0.75, 0.12, 0.10), 0.4, 0.3),
			Vector3(px, y + 0.08 - px * 0.02, 0.032), Vector3(PI * 0.5, 0, 0)).set_meta("keep", true)
	handover_label = HallProps.label(self, "", Vector3(0.0, y - 0.01, 0.031), 0.0016, 40, Color(0.12, 0.09, 0.06))
	if not interactive:
		return
	var p := Interactable.new()
	p.name = "Uebergabezettel"
	p.marker = "peg_handover"
	p.target = self
	p.add_action(ACT_HANDOVER, "Übergabezettel", 0.3)
	p.get_action(ACT_HANDOVER)["can"] = func(ch: Node) -> bool: return PegBoard.holds_any(RoleService.current, _peer_of(ch), nation_id)
	p.position = Vector3(0.2, y, 0.25)
	p.front = Vector3.BACK
	p.performed.connect(_on_handover)
	add_child(p)
	handover_point = p


func handover_of(peer: int) -> int:
	return int(handover.get(peer, RoleService.Policy.AS_BEFORE))


## Übergabezettel auf die nächste Anweisung umschreiben (rundum). Rückgabe RoleService.Result.
func cycle_handover(peer: int) -> int:
	var nxt := PegBoard.next_handover(handover_of(peer))
	var r := ServerRequests.handover(peer, nation_id, nxt)    # M4.11 M12: offline direkt, Client per RPC
	if r == RoleService.Result.OK or r == ServerRequests.PENDING:
		handover[peer] = nxt
		handover_changed.emit(peer, nxt)
	refresh()
	return r


func _on_handover(action_id: StringName, character: Node) -> void:
	if action_id == ACT_HANDOVER:
		cycle_handover(_peer_of(character))


## Text des Zettels (für alle lesbar, zeigt den lokalen Spieler).
func handover_slip_text(peer: int) -> String:
	return "ÜBERGABE · Während ich fliege: %s\n%s" % [PegBoard.handover_text(handover_of(peer)),
		PegBoard.HANDOVER_HINT[clampi(handover_of(peer), 0, 2)]]


func _exit_tree() -> void:
	var bus := EconomyEvents.bus()
	if bus.role_changed.is_connected(_on_role_changed):
		bus.role_changed.disconnect(_on_role_changed)


static func _peer_of(ch: Node) -> int:
	return ch.get("peer_id") if ch != null and ch.get("peer_id") is int else 1


func _on_role_changed(nation: int, _role: int, _peer: int) -> void:
	if nation == nation_id:
		refresh()


func _on_performed(action_id: StringName, character: Node, role: int) -> void:
	var peer := _peer_of(character)
	if action_id == ACT_HANG:
		ServerRequests.peg(peer, nation_id, role, true)          # M4.8: offline direkt, Client per RPC
	elif action_id == ACT_TAKE_OFF:
		ServerRequests.peg(peer, nation_id, role, false)
	refresh()


## Schilder nach RoleService (für alle gleich).
func refresh() -> void:
	for p in PegBoard.plates(RoleService.current, nation_id):
		var row: Dictionary = rows.get(p.role, {})
		if row.is_empty():
			continue
		var txt: String = p.plate
		var px := 0.0025
		# KI-Mitspieler: Nachname der Person, die die Rolle führt (Inhaber oder Vertreter), kleiner, passt aufs Schild
		if p.ai and CrewRoster.current != null and CrewRoster.current.role_name(nation_id, p.role) != "":
			var nm := CrewRoster.current.role_name(nation_id, p.role)
			txt = "%s (KI)" % nm.substr(nm.find(" ") + 1)
			px = minf(0.0025, 0.36 / maxf(txt.length() * 0.55 * 44.0, 1.0))
		(row.text as Label3D).text = txt
		(row.text as Label3D).pixel_size = px
		(row.plate as MeshInstance3D).material_override = HallProps.mat("schild_ki", Color(0.92, 0.92, 0.90), 0.3) if p.ai \
			else HallProps.mat("schild_name", Color(0.80, 0.64, 0.30), 0.35, 0.6)
	# Übergabezettel: nur sichtbar, wenn der lokale Spieler eine Rolle hält
	var holds := PegBoard.holds_any(RoleService.current, local_peer, nation_id)
	if handover_slip != null:
		handover_slip.visible = holds
		handover_label.visible = holds
		handover_label.text = handover_slip_text(local_peer)
	if handover_point != null:
		var nxt := PegBoard.handover_text(PegBoard.next_handover(handover_of(local_peer)))
		handover_point.get_action(ACT_HANDOVER)["label"] = "Übergabezettel: „%s“ → „%s“" % [
			PegBoard.handover_text(handover_of(local_peer)), nxt]


## Text des Schildes einer Rolle (Tests).
func plate_of(role: int) -> String:
	var row: Dictionary = rows.get(role, {})
	return (row.text as Label3D).text if not row.is_empty() else ""
