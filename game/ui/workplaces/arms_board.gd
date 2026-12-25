class_name ArmsBoard
extends Node3D
## M4.9 (PO-Zusatzauftrag 25.12.2026): Bewaffnungstafel mit Wunschliste an der Rückwand des Büro-Anbaus. Je Spalte
## eine Bewaffnung (Flügelwaffen aus WeaponCatalog, Bombenlast aus StoresState): Name, Stand (frei / in Forschung /
## gesperrt, Kreide), darunter die angehefteten Zettel der Piloten (Maschine, Name, Stand: offen ? / bestätigt ✓ /
## geändert ~ / abgelehnt ✗ / eingerüstet ★). Je Spalte ein Interactable „Zettel anheften: … für meine Maschine“
## (ServerRequests.arms_wish → ArmsWishes). Spalten liegen nebeneinander, damit der Blick (waagerecht) sie trennt.
## Ursprung = Boden an der Wand, Vorderseite +Z.

const W := 2.6
const H := 1.35
const Y := 1.62
const ACT := &"arms_wish"
const REFRESH_S := 1.0
const SLIPS := 3

var nation_id: int = Nations.BLUE
var interactive := true
## key -> {status: Label3D, slips: Array[Node3D], point: Interactable}
var columns := {}
var _t := 0.0


func _ready() -> void:
	name = "Bewaffnungstafel"
	var b := HallProps.board(self, W, H, Color(0.14, 0.20, 0.17), "BEWAFFNUNG – WUNSCHLISTE", Vector3(0, Y, 0))
	HallProps.board_cleats(b, W, H, 0.04)
	var n := ArmsWishes.COLUMNS.size()
	var cw := (W - 0.1) / n
	var cm := HallProps.mat("kreide", Color(0.85, 0.85, 0.80), 1.0)
	var slip_m := HallProps.mat("wunschzettel", Color(0.96, 0.92, 0.80), 0.9)
	for i in n:
		var key: StringName = ArmsWishes.COLUMNS[i][0]
		var x := -W * 0.5 + 0.05 + cw * (i + 0.5)
		if i > 0:
			HallProps.box(b, Vector3(0.006, H * 0.72, 0.002), cm, Vector3(x - cw * 0.5, -0.08, 0.017))
		if i == 4:
			HallProps.box(b, Vector3(0.012, H * 0.8, 0.002), cm, Vector3(x - cw * 0.5, -0.06, 0.018))
		var t := HallProps.label(b, String(ArmsWishes.COLUMN_TITLES[key]), Vector3(x, H * 0.5 - 0.24, 0.02), 0.0021, 30, Color(0.93, 0.93, 0.88))
		t.width = cw / 0.0021
		t.autowrap_mode = TextServer.AUTOWRAP_WORD
		var st := HallProps.label(b, "", Vector3(x, H * 0.5 - 0.36, 0.02), 0.0019, 26, Color(0.80, 0.86, 0.70))
		st.name = "Stand_%s" % key
		st.set_meta("keep", true)
		var slips: Array = []
		for k in SLIPS:
			var s := Node3D.new()
			s.name = "Zettel_%s_%d" % [key, k]
			b.add_child(s)
			s.position = Vector3(x + 0.01 * (k % 2), H * 0.5 - 0.56 - k * 0.2, 0.022)
			s.rotation.z = 0.06 * float((i + k) % 3 - 1)
			var pm := HallProps.box(s, Vector3(cw - 0.06, 0.16, 0.003), slip_m, Vector3.ZERO)
			pm.set_meta("keep", true)
			var pin := HallProps.cyl(s, 0.012, 0.012, 0.01, HallProps.mat("reisszwecke", Color(0.7, 0.12, 0.1), 0.4, 0.5), Vector3(0, 0.06, 0.005), Vector3(PI * 0.5, 0, 0))
			pin.set_meta("keep", true)
			var l := HallProps.label(s, "", Vector3(0, -0.005, 0.004), 0.0016, 26, Color(0.15, 0.10, 0.06))
			l.name = "Text"
			l.set_meta("keep", true)
			s.visible = false
			slips.append(s)
		var col := {status = st, slips = slips, point = null}
		if interactive:
			var p := Interactable.new()
			p.name = "Wunsch_%s" % key
			p.marker = "arms_%s" % key
			p.target = self
			var a := p.add_action(ACT, "Zettel anheften: %s für meine Maschine" % ArmsWishes.COLUMN_TITLES[key], 0.4)
			a["can"] = func(_ch: Node) -> bool: return ArmsWishes.current != null
			p.position = Vector3(x, Y - 0.1, 0.25)
			p.front = Vector3.BACK
			p.performed.connect(_on_performed.bind(key))
			add_child(p)
			col.point = p
		columns[key] = col
	refresh()


func _on_performed(id: StringName, character: Node, key: StringName) -> void:
	if id != ACT:
		return
	var peer: int = character.get("peer_id") if character != null and character.get("peer_id") is int else 1
	var r := ServerRequests.arms_wish(peer, nation_id, key)
	if r != RoleService.Result.OK and r != ServerRequests.PENDING:
		_say("Bewaffnungstafel: kein Zettel – %s" % ("keine eigene Maschine" if r == RoleService.Result.NOT_ALLOWED else "nicht möglich"))
	refresh()


## Hinweis an den Spieler (MatchSetup hängt das Meldungsfeld an).
signal message(text: String)


func _say(t: String) -> void:
	message.emit(t)


func _process(dt: float) -> void:
	_t += dt
	if _t >= REFRESH_S:
		_t = 0.0
		refresh()


const MARK := ["?", "✓", "~", "✗", "★"]


func refresh() -> void:
	var by_key := {}
	var aw := ArmsWishes.current
	if aw != null:
		for w in aw.list(nation_id):
			for key in [w.gun if int(w.state) in [ArmsWishes.State.OPEN, ArmsWishes.State.REJECTED] else w.gun_out,
					_load_key(int(w.loadout if int(w.state) in [ArmsWishes.State.OPEN, ArmsWishes.State.REJECTED] else w.loadout_out))]:
				if key == &"":
					continue
				if not by_key.has(key):
					by_key[key] = []
				by_key[key].append(w)
	for key in columns:
		var c: Dictionary = columns[key]
		var stv := ArmsWishes.column_status(nation_id, key)
		(c.status as Label3D).text = {&"frei": "frei", &"in_forschung": "in Forschung", &"gesperrt": "gesperrt"}[stv]
		(c.status as Label3D).modulate = Color(0.80, 0.90, 0.70) if stv == &"frei" else (Color(0.95, 0.85, 0.45) if stv == &"in_forschung" else Color(0.85, 0.55, 0.50))
		var ws: Array = by_key.get(key, [])
		for k in (c.slips as Array).size():
			var s: Node3D = c.slips[k]
			s.visible = k < ws.size()
			if s.visible:
				var w: Dictionary = ws[k]
				var nm := _aircraft_name(int(w.aircraft_id))
				(s.get_node("Text") as Label3D).text = "%s %s\n%s" % [MARK[int(w.state)], nm, ServerRequests.name_of(int(w.peer))]


## Sichtbare Zettel einer Spalte (Tests).
func slip_texts(key: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	for s: Node3D in (columns.get(key, {}).get("slips", []) as Array):
		if s.visible:
			out.append((s.get_node("Text") as Label3D).text)
	return out


static func _load_key(lo: int) -> StringName:
	for k in ArmsWishes.LOAD_OF:
		if int(ArmsWishes.LOAD_OF[k]) == lo:
			return k
	return &""


static func _aircraft_name(id: int) -> String:
	var a := OrdnancePlanner.find_aircraft(id)
	if a != null and a.has_meta("display_name"):
		return String(a.get_meta("display_name"))
	return "Maschine %d" % id
