class_name BuildService
extends Node
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.2; gehört Strang W, Paket 3; plan_m4: „BuildCrew“):
## Bau-Warteschlange und 2 Bautrupps je Nation. Ein Trupp fährt echt über das RoadNet (als
## Convoy der Art BUILD_CREW, angreifbar), arbeitet nur am Ort, verbraucht Bauholz aus dem
## Bauhof/Depot und meldet sich über EconomyEvents.crew_event. Läuft im SimClock (Phase BUILD).

const CREWS_PER_NATION := 2
const CREW_REPLACE_S := 300.0

static var current: BuildService = null

## Nation -> Array[BuildOrder] in Bearbeitungsreihenfolge.
var queues := {}


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func queue_of(nation: int) -> Array:
	return queues.get(nation, [])


## Auftrag anhängen (nur Server). Rückgabe: BuildOrder.id oder 0.
func queue(nation: int, order: BuildOrder) -> int:
	if not Authority.is_server() or order == null:
		return 0
	if not queues.has(nation):
		queues[nation] = []
	(queues[nation] as Array).append(order)
	EconomyEvents.bus().crew_event.emit(0, &"queued", order.target_id)
	return order.id


## Reihenfolge setzen (Platzleitung zieht in der Liste). ids = vollständige neue Reihenfolge.
func reorder(nation: int, ids: PackedInt64Array) -> bool:
	if not Authority.is_server():
		return false
	var q: Array = queue_of(nation)
	if ids.size() != q.size():
		return false
	var by_id := {}
	for o in q:
		by_id[o.id] = o
	var out := []
	for i in ids:
		if not by_id.has(i):
			return false
		out.append(by_id[i])
	queues[nation] = out
	return true


func cancel(nation: int, order_id: int) -> bool:
	if not Authority.is_server():
		return false
	var q: Array = queue_of(nation)
	for i in q.size():
		if q[i].id == order_id:
			q.remove_at(i)
			return true
	return false


## Bautrupps einer Nation: [{id, state, position, order_id}]. TODO Paket 3.
func crews(_nation: int) -> Array:
	return []


## Ein Schritt (SimClock Phase BUILD). TODO Paket 3.
func tick(_step_index: int) -> void:
	pass
