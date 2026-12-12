class_name PilotAssignment
extends RefCounted
## M4 (Strang R, Paket R2; PO 05.12. Antwort 3): Welche Maschine bekommt ein Spieler, der fliegen
## will? 1. eine freie aus dem Hangar (AircraftPool.ready), 2. sonst löst er einen KI-Piloten ab
## (bevorzugt eine Maschine am Boden, dann die mit der kleinsten Id), 3. sonst wartet er am Boden und
## spielt eine Rolle (freie Tisch-Rollen). Für Mensch und KI dasselbe Kontingent.
## Integration (SpawnManager): decide() vor dem Spawn, apply() für die Ablösung.

const NEW := &"new"
const TAKE_OVER := &"take_over"
const GROUND_ROLE := &"ground_role"


## on_ground: entity_ids von KI-Maschinen, die gerade am Boden stehen (vom SpawnManager).
static func decide(nation: int, peer: int, on_ground: PackedInt64Array = PackedInt64Array()) -> Dictionary:
	var ne: NationEconomy = Economy.current.nation(nation) if Economy.current != null else null
	if ne == null or peer <= 0:
		return {action = GROUND_ROLE, roles = free_roles(nation)}
	var pool := ne.aircraft
	if pool.ready > 0:
		return {action = NEW}
	var ai_ids: Array = []
	for id in pool.in_use:
		if int(pool.in_use[id]) == 0:
			ai_ids.append(int(id))
	ai_ids.sort()
	if not ai_ids.is_empty():
		for id in ai_ids:
			if on_ground.has(id):
				return {action = TAKE_OVER, aircraft_id = id, on_ground = true}
		return {action = TAKE_OVER, aircraft_id = ai_ids[0], on_ground = false}
	return {action = GROUND_ROLE, roles = free_roles(nation)}


## Ablösung ausführen (nur Server): Maschine geht vom KI-Piloten an den Spieler.
static func apply(nation: int, peer: int, decision: Dictionary) -> bool:
	if decision.get("action", &"") != TAKE_OVER or Economy.current == null:
		return false
	return Economy.current.nation(nation).aircraft.take_over_from_ai(int(decision.aircraft_id), peer)


## Tisch-Rollen, die gerade die KI führt (der Spieler kann sie übernehmen).
static func free_roles(nation: int) -> Array[int]:
	var out: Array[int] = []
	var rs := RoleService.current
	for r in RoleService.HUMAN_ROLES:
		if rs == null or rs.occupant(nation, r) == 0:
			out.append(r)
	return out
