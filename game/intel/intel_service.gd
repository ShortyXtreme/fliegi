class_name IntelService
extends Node
## M4 (Paket 0b, docs/m4_vertrag.md §3.8; gehört Strang R, Paket 14): Entdeckung und Alterung.
## Hält je Nation ein Intel. Quellen (Source): Sichtmeldung beim Überflug (Pilot, Mensch oder
## KI: ≤ SIGHT_RANGE_M und ≤ SIGHT_MAX_AGL über Grund), Beobachtungsposten (Flugzeuge bis 8 km
## -> Plots), Aufklärungsflug, Kolonnenverfolgung, Startwissen (TerrainData.sites[].known_at_start).
## Die Wahrheit (Zustand) liest nur dieser Dienst aus GroundTargetRegistry/Structure; alle
## anderen bekommen nur das Intel. Nur der Server meldet. Läuft im SimClock (Phase INTEL).

enum Source { START, PILOT_SIGHT, POST, RECON_FLIGHT, CONVOY_TRACE, PRISONER, RADIO_INTERCEPT }

## Sichtmeldung beim Überflug (plan_m4 §4.3 Paket 14).
const SIGHT_RANGE_M := 3000.0
const SIGHT_MAX_AGL := 1500.0
## Beobachtungsposten: Flugzeuge bis 8 km, Meldung nach 20–40 s, Anzahl ±50 %.
const POST_RANGE_M := 8000.0

static var current: IntelService = null

var intel_by_nation: Array[Intel] = []


func _init() -> void:
	for n in Nations.COUNT:
		intel_by_nation.append(Intel.new(n))


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func intel(nation: int) -> Intel:
	return intel_by_nation[nation] if nation >= 0 and nation < intel_by_nation.size() else null


## Kennt nation die Entität? Eigene immer; fremde nur nach Entdeckung.
func knows(nation: int, entity_id: int) -> bool:
	var reg := GroundTargetRegistry.current
	if reg != null:
		var t := reg.get_target(entity_id)
		if t != null and t.nation == nation:
			return true
	var i := intel(nation)
	return i != null and i.knows(entity_id)


## Sichtweite für ein Bodenziel aus Höhe über Grund (m). 0 = zu hoch.
static func sight_range(agl_m: float, visibility := 1.0) -> float:
	if agl_m > SIGHT_MAX_AGL:
		return 0.0
	return SIGHT_RANGE_M * clampf(visibility, 0.0, 2.0)


## Beobachter der Nation sieht vom Punkt pos (agl = Höhe über Grund) aus. Neue und aufgefrischte
## fremde Bodenziele gehen ins Intel (mit Zustand, wenn Structure). Rückgabe: neu entdeckte Ids.
func observe(nation: int, pos: Vector3, agl_m: float, source: int = Source.PILOT_SIGHT,
		quality := 1.0) -> PackedInt64Array:
	var found := PackedInt64Array()
	var reg := GroundTargetRegistry.current
	var i := intel(nation)
	if not Authority.is_server() or reg == null or i == null:
		return found
	var r_max := sight_range(agl_m, 2.0)
	if r_max <= 0.0:
		return found
	var now := SimClock.now_s()
	for id in reg.query_radius(pos, r_max):
		var t := reg.get_target(id)
		if t.nation == nation or t.nation < 0:
			continue
		if Vector2(t.position.x - pos.x, t.position.z - pos.z).length() > sight_range(agl_m, t.visibility):
			continue
		var st := -1
		var type: StringName = &""
		if t.owner is Structure:
			st = (t.owner as Structure).state
			type = (t.owner as Structure).def.id if (t.owner as Structure).def != null else &""
		if i.report(id, t.kind, t.nation, type, t.position, source, quality, now, st):
			found.append(id)
			EconomyEvents.bus().entity_discovered.emit(nation, id, source)
		else:
			EconomyEvents.bus().intel_updated.emit(nation, id, source)
	return found


## Startwissen aus TerrainData.sites[].known_at_start (nur Standort, kein Zustand). TODO Paket 14.
func seed_start(_terrain: TerrainData) -> void:
	push_error("IntelService.seed_start: TODO M4 Paket 14")


## Ein Schritt (SimClock Phase INTEL): Posten, Sichtmeldungen aller Flugzeuge, Alterung der Plots.
## TODO Paket 14.
func tick(_step_index: int) -> void:
	pass


func to_array() -> Array:
	return intel_by_nation.map(func(x: Intel) -> Array: return x.to_array())
