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


## Tisch öffnen. TODO Paket 16: StrategyMap anzeigen, Kontext/Eingabe umschalten.
func open_for(peer: int, character: Node = null) -> void:
	user_peer = peer
	opened.emit(peer, character)


func close() -> void:
	var p := user_peer
	user_peer = 0
	closed.emit(p)


func is_open() -> bool:
	return user_peer != 0
