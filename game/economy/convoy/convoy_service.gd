class_name ConvoyService
extends Node
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.2; gehört Strang W, Paket 2a): bewegt alle Kolonnen
## im SimClock (Phase CONVOY), lädt/entlädt automatisch (60 s je Lkw), plant bei gesperrter
## Kante um (≤ 5 s) oder kehrt um, Wald-Halt (2 min, Erkennung ×0,3). Lkw sind Bodenziele
## (GroundTargetRegistry, weich, 80 HP); Treffer -> Lkw-HP, Verlust -> Ladung brennt oder liegt
## als Kisten (Mengen-Erhalt: verbrannt wird über EconomyEvents protokolliert).
## Aufträge nur über RoleService-Befehle (Nachschub) bzw. SupplyBrain mit Peer 0.

static var current: ConvoyService = null

var net: RoadNet = null
var _convoys: Array[Convoy] = []


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Kolonne losschicken (nur Server). cargo: {ware: menge}. Rückgabe: Convoy.id oder 0.
## TODO Paket 2a: Lkw wählen, Route planen, Laden beginnen, Bodenziele anmelden.
func dispatch(nation: int, from_store: int, to_store: int, cargo: Dictionary, escort := false) -> int:
	if not Authority.is_server():
		return 0
	push_error("ConvoyService.dispatch: TODO M4 Paket 2a (%d -> %d, %s, Schutz %s, Nation %d)" % [
		from_store, to_store, cargo, escort, nation])
	return 0


## Kolonnen einer Nation in Id-Reihenfolge (eigene Tafel; fremde nur über Intel).
func convoys(nation: int) -> Array[Convoy]:
	var out: Array[Convoy] = []
	for c in _convoys:
		if c.nation_id == nation:
			out.append(c)
	return out


func get_convoy(id: int) -> Convoy:
	for c in _convoys:
		if c.id == id:
			return c
	return null


## Ankunftszeit (s Partiezeit ab jetzt), INF ohne Route.
func eta(id: int) -> float:
	var c := get_convoy(id)
	if c == null or c.route == null or net == null:
		return INF
	return maxf(net.eta(c.route) - c.progress_m / (30.0 / 3.6), 0.0)


## Wald-Halt bzw. Anhalten (Nachschub-Befehl). TODO Paket 2a.
func halt(id: int, forest := true) -> bool:
	if not Authority.is_server():
		return false
	push_error("ConvoyService.halt: TODO M4 Paket 2a (%d, Wald %s)" % [id, forest])
	return false


func resume(id: int) -> bool:
	if not Authority.is_server():
		return false
	push_error("ConvoyService.resume: TODO M4 Paket 2a (%d)" % id)
	return false


## Brücke zerstört/repariert (Economy hört auf structure_state). TODO Paket 2a: Umplanung ≤ 5 s.
func on_bridge_state(bridge_site: StringName, passable: bool) -> void:
	if net != null:
		net.block_bridge(bridge_site, not passable)


## Ein Schritt (SimClock Phase CONVOY). TODO Paket 2a.
func tick(_step_index: int) -> void:
	pass


func to_array() -> Array:
	return _convoys.map(func(c: Convoy) -> Array: return c.to_array())
