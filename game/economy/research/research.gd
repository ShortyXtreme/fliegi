class_name Research
extends RefCounted
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.6; gehört Strang W, Paket 4): Forschung light einer
## Nation. Das Institut liefert Punkte (add_points im SimClock-Schritt), der Einsatzleiter
## (Mensch oder CommandBrain) wählt über RoleService den nächsten Knoten (choose).
## Technologiefluss: Ein Knoten, den eine andere Nation schon hat, kostet 30 % weniger.
## Tier-II-Meilenstein: EconomyEvents.tier_reached + Kriegskraft-Bonus (WarPower.TIER2_BONUS).

const TECH_FLOW_DISCOUNT := 0.3

var nation_id: int = Nations.NONE
var nodes: Array[ResearchNodeDef] = []
## Gesammelte, noch nicht verbrauchte Punkte und Punkte im aktuellen Knoten.
var points := 0.0
var current: StringName = &""
var progress := 0.0
var done: Array[StringName] = []
var tier := 1
## Summe aller verbrauchten Punkte (Kriegskraft-Anteil Forschung).
var spent := 0.0


func node(id: StringName) -> ResearchNodeDef:
	for n in nodes:
		if n.id == id:
			return n
	return null


func is_done(id: StringName) -> bool:
	return done.has(id)


## Voraussetzungen erfüllt und noch nicht erforscht?
func can_choose(id: StringName) -> bool:
	var n := node(id)
	if n == null or is_done(id):
		return false
	var have := 0
	for r in n.requires_any:
		if is_done(r):
			have += 1
	return have >= n.requires_count


## Kosten mit Technologiefluss (other_has = eine andere Nation hat den Knoten schon).
func cost_of(id: StringName, other_has := false) -> float:
	var n := node(id)
	if n == null:
		return INF
	return n.cost * (1.0 - TECH_FLOW_DISCOUNT if other_has else 1.0)


## Nächsten Knoten wählen (nur über RoleService-Befehl choose_research). Rückgabe: angenommen.
func choose(id: StringName) -> bool:
	if not Authority.is_server() or not can_choose(id):
		return false
	current = id
	return true


## Punkte gutschreiben und ggf. Knoten abschließen. TODO Paket 4 (Technologiefluss, Wirkungen).
func add_points(p: float) -> void:
	if not Authority.is_server() or p <= 0.0:
		return
	points += p
	push_error("Research.add_points: TODO M4 Paket 4")


func to_array() -> Array:
	return [nation_id, points, String(current), progress, done.map(func(x): return String(x)), tier, spent]


func from_array(a: Array) -> void:
	if a.size() < 7:
		return
	nation_id = a[0]
	points = a[1]
	current = StringName(a[2])
	progress = a[3]
	done.assign((a[4] as Array).map(func(x): return StringName(x)))
	tier = a[5]
	spent = a[6]
