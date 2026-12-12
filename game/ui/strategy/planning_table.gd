class_name PlanningTable
extends Node3D
## M4 (Paket 0a-Stub, docs/m4_vertrag.md §3.11; Inhalt Strang R, Paket 16): Planungstisch in
## der Flugleitung/Halle. Ein Interactable („E halten: Planungstisch“) öffnet die Strategiekarte
## mit Reitern je Rolle. Nur hier gilt MapAccess.PLAN; die Figur bleibt dabei im Kontext CREW
## stehen (kein Sitz), ESC/Weggehen schließt. Wird in der Integration (Paket 20) an den Marker
## `table_use` des Modells gesetzt.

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


func _ready() -> void:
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
		map = StrategyMap.new()
		map.name = "StrategyMap"
		map.setup(NationView.new(nation_id), MapAccess.Access.PLAN, peer)
		map.close_requested.connect(close)
		_layer.add_child(map)
		map.grab_focus()
	opened.emit(peer, character)


func close() -> void:
	var p := user_peer
	user_peer = 0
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
