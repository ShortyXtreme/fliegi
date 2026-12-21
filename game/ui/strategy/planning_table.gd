class_name PlanningTable
extends Node3D
## M4 (Paket 0a-Stub, docs/m4_vertrag.md §3.11; Inhalt Strang R, Paket 16): Planungstisch in
## der Flugleitung/Halle. Ein Interactable („E halten: Planungstisch“) öffnet die Strategiekarte
## mit Reitern je Rolle. Nur hier gilt MapAccess.PLAN; die Figur bleibt dabei im Kontext CREW
## stehen (kein Sitz), ESC/Weggehen schließt. Wird in der Integration (Paket 20) an den Marker
## `table_use` des Modells gesetzt.
## Planungstisch 3D (docs/planungstisch_konzept.md): Mit Einstellung „Planungstisch: 3D-Kartentisch“ (Standard)
## schwenkt die Kamera auf den echten Tisch (PlanningTable3D, Figuren aus dem Wissen der Nation) und die Bedienung
## ist TableView (gleiche Logik wie StrategyMap); „Einfach (2D-Karte)“ öffnet die alte Strategiekarte.

const ACTION_ID := &"planning_table"
const HOLD_S := 0.6
## Weiter weg als das schließt der Tisch (m).
const CLOSE_RANGE := 3.0

signal opened(peer: int, character: Node)
signal closed(peer: int)

var nation_id: int = Nations.BLUE
var point: Interactable
## Peer, der gerade am Tisch plant (0 = niemand). Mehrere Spieler: später je Peer.
var user_peer := 0


## Tischmodell (PlanningTable3D) gleich beim Eintritt bauen (Halle). Ohne: erst beim Öffnen im 3D-Modus.
var with_model := false
## -1 = aus der Einstellung „planungstisch“, 0 = einfache 2D-Karte, 1 = 3D-Kartentisch.
var mode_3d := -1
var desk3d: PlanningTable3D = null
## Gefechtsstand: Lagetisch (nur Lagebild + große Entscheidungen, Abstimmung). false = Planungstisch M4.5.
var lagetisch := false


func _ready() -> void:
	if with_model:
		_ensure_desk()
	point = Interactable.new()
	point.name = "TableUse"
	point.marker = "table_use"
	point.target = self
	point.add_action(ACTION_ID, "Planungstisch", HOLD_S)
	point.performed.connect(_on_performed)
	add_child(point)


func _on_performed(action_id: StringName, character: Node) -> void:
	if action_id != ACTION_ID:
		return
	var peer: int = character.get("peer_id") if character != null and character.get("peer_id") is int else 1
	open_for(peer, character)


## R4: Strategiekarte (Vollbild, Zugang PLAN) und die Figur, die am Tisch steht.
var map: StrategyMap = null
var _layer: CanvasLayer = null
var _character: Node3D = null
## false = keine Karte anlegen (Tests der reinen Tisch-Logik).
var show_map := true


## Tisch öffnen: Strategiekarte mit Planungszugang. Die Integration schaltet den Eingabe-Kontext
## (InputBindings „Planungstisch“, eingefroren) über die Signale opened/closed um.
func open_for(peer: int, character: Node = null) -> void:
	if user_peer != 0 and user_peer != peer:
		return
	user_peer = peer
	_character = character as Node3D
	if show_map and map == null:
		_layer = CanvasLayer.new()
		_layer.name = "PlanningTableUI"
		_layer.layer = 20
		add_child(_layer)
		if uses_3d():
			_ensure_desk()
			var tv := TableView.new()
			tv.desk = desk3d
			map = tv
			desk3d.open()
			if _character != null:
				_char_was_visible = _character.visible
				_character.visible = false      # steht sonst im Kamerablick über dem Tisch
		else:
			map = StrategyMap.new()
		map.name = "StrategyMap"
		map.lagetisch = lagetisch
		map.setup(NationView.new(nation_id), MapAccess.Access.PLAN, peer)
		if map is TableView:
			(map as TableView).dist = PlanningTable3D.DIST_MAX * 0.8
			desk3d.set_view(map.center, (map as TableView).dist)
		map.close_requested.connect(close)
		_layer.add_child(map)
		map.grab_focus()
	if Council.current != null:
		Council.current.set_present(peer, nation_id, true)     # am Lagetisch = stimmberechtigt anwesend
	opened.emit(peer, character)


func close() -> void:
	var p := user_peer
	user_peer = 0
	if Council.current != null and p != 0:
		Council.current.set_present(p, nation_id, false)
	if desk3d != null and desk3d.is_open:
		desk3d.close()
	if _character != null and is_instance_valid(_character):
		_character.visible = _char_was_visible
	_character = null
	if _layer != null:
		_layer.queue_free()
	_layer = null
	map = null
	closed.emit(p)


## Weggehen schließt den Tisch.
func _process(_dt: float) -> void:
	if user_peer != 0 and _character != null and is_instance_valid(_character) \
			and _character.global_position.distance_to(global_position) > CLOSE_RANGE + 2.0:
		close()


func is_open() -> bool:
	return user_peer != 0


var _char_was_visible := true


## 3D-Kartentisch oder einfache 2D-Karte (Einstellung „planungstisch“, Rückfall „einfach“).
func uses_3d() -> bool:
	if mode_3d >= 0:
		return mode_3d == 1
	return String(GameSettings.get_value("planungstisch")) != "einfach"


func _ensure_desk() -> void:
	if desk3d != null:
		return
	desk3d = PlanningTable3D.new()
	desk3d.name = "Desk3D"
	desk3d.nation_id = nation_id
	desk3d.tier = TableEpoch.tier_for(Economy.current.nation(nation_id) if Economy.current != null else null)
	add_child(desk3d)
