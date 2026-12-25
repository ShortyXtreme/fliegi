class_name Research
extends RefCounted
## M4 (Paket W4, docs/m4_vertrag.md §3.6): Forschung light einer Nation. Das Institut liefert
## Punkte (add_points im SimClock-Schritt, Tempo schon eingerechnet), der Einsatzleiter (Mensch
## oder CommandBrain) wählt über RoleService den nächsten Knoten (choose, Befehl CHOOSE_RESEARCH).
## Punkte ohne gewählten Knoten werden gesammelt und fließen in den nächsten Knoten.
## Technologiefluss: Ein Knoten, den eine andere Nation schon hat, kostet 30 % weniger.
## Tier-II-Meilenstein: EconomyEvents.tier_reached + Kriegskraft-Bonus (WarPower.TIER2_BONUS).
## Wirkungen liegen als Multiplikatoren in den Knoten-.tres (mul()/add_of()), nie als Sonderfall.

const TECH_FLOW_DISCOUNT := 0.3
const NODE_DIR := "res://economy/data/research/"
## Reihenfolge der Knoten (Dateinamen); bestimmt die Ids und die KI-Vorschlagsliste.
const NODE_IDS: Array[StringName] = [&"high_octane", &"belt_production", &"convoy_command",
	&"flak_director", &"rapid_build", &"weapon_127", &"weapon_20", &"tier2",
	# Piloten-Karriere (PO 25.12.): ohne Verlängerung des Wegs zu Tier II (nicht in tier2.requires_any)
	&"flight_school", &"medical"]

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
## Forschung der anderen Nationen (Technologiefluss) als WeakRef (keine Referenz-Zyklen),
## von Economy gesetzt: set_peers().
var peers: Array = []
## Partie-s, zu der der Meilenstein erreicht wurde (−1 = noch nicht).
var tier2_at_s := -1.0


## Knoten aus economy/data/research/ laden (Economy.setup, Tests).
func load_nodes() -> void:
	nodes.clear()
	for nid in NODE_IDS:
		var p := NODE_DIR + String(nid) + ".tres"
		if ResourceLoader.exists(p):
			var n := load(p) as ResearchNodeDef
			if n != null:
				nodes.append(n)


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


## Wählbare Knoten in fester Reihenfolge (Tafel, KI).
func choosable() -> Array[StringName]:
	var out: Array[StringName] = []
	for n in nodes:
		if can_choose(n.id):
			out.append(n.id)
	return out


func set_peers(all: Array) -> void:
	peers.clear()
	for r in all:
		if r != self and r is Research:
			peers.append(weakref(r))


## Hat eine andere Nation den Knoten schon?
func other_has(id: StringName) -> bool:
	for w in peers:
		var p = (w as WeakRef).get_ref()
		if p is Research and (p as Research).is_done(id):
			return true
	return false


## Kosten mit Technologiefluss (other_has = eine andere Nation hat den Knoten schon).
func cost_of(id: StringName, other_has := false) -> float:
	var n := node(id)
	if n == null:
		return INF
	return n.cost * (1.0 - TECH_FLOW_DISCOUNT if other_has else 1.0)


## Kosten des Knotens jetzt (Technologiefluss automatisch).
func current_cost(id: StringName) -> float:
	return cost_of(id, other_has(id))


## Nächsten Knoten wählen (nur über RoleService-Befehl choose_research). Rückgabe: angenommen.
## Ein Wechsel mitten im Knoten gibt den Fortschritt als Punkte zurück (nichts geht verloren).
func choose(id: StringName) -> bool:
	if not Authority.is_server() or not can_choose(id):
		return false
	if current != &"" and current != id:
		points += progress
		spent -= progress
		progress = 0.0
	current = id
	_advance()
	return true


## Punkte gutschreiben und ggf. Knoten abschließen.
func add_points(p: float) -> void:
	if not Authority.is_server():
		return
	add_points_raw(p)


## Ohne Autoritätsprüfung (Institut im Server-Schritt, NationEconomy.tick prüft einmal).
func add_points_raw(p: float) -> void:
	if p <= 0.0:
		return
	points += p
	_advance()


func _advance() -> void:
	while current != &"" and points > 0.0:
		var cost := current_cost(current)
		var mv := minf(points, maxf(cost - progress, 0.0))
		points -= mv
		progress += mv
		spent += mv
		if progress < cost - 1e-6:
			return
		var fin := current
		done.append(fin)
		current = &""
		progress = 0.0
		EconomyEvents.bus().research_done.emit(nation_id, fin)
		var n := node(fin)
		if n != null and n.grants_tier > tier:
			tier = n.grants_tier
			tier2_at_s = SimClock.now_s()
			EconomyEvents.bus().tier_reached.emit(nation_id, tier)
			# PO-Antwort 8: Meldung an alle (Kanal 0), auch an den Gegner
			if RadioReports.current != null:
				for rcv in Nations.COUNT:
					RadioReports.current.post(rcv, RadioReports.CHANNEL_ALL, &"tier_reached", {nation = nation_id}, 1)


## Produkt aller mul-Wirkungen erforschter Knoten auf (target, field) (1 = keine).
func mul(target: StringName, field: StringName) -> float:
	var m := 1.0
	for id in done:
		var n := node(id)
		if n == null:
			continue
		for e in n.effects:
			if e.get("target", &"") == target and e.get("field", &"") == field:
				m *= float(e.get("mul", 1.0))
	return m


## Summe aller add-Wirkungen erforschter Knoten auf (target, field) (0 = keine).
func add_of(target: StringName, field: StringName) -> float:
	var a := 0.0
	for id in done:
		var n := node(id)
		if n == null:
			continue
		for e in n.effects:
			if e.get("target", &"") == target and e.get("field", &"") == field:
				a += float(e.get("add", 0.0))
	return a


## Freigeschaltete Bordwaffen (Platzhalter-Haken für das Schadensmodell, Branch schaden-1):
## Knoten mit Wirkung {target: &"aircraft_weapons", field: &"unlock", weapon: &"12.7mm"|&"20mm"}.
func unlocked_weapons() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in done:
		var n := node(id)
		if n == null:
			continue
		for e in n.effects:
			if e.get("target", &"") == &"aircraft_weapons" and e.get("field", &"") == &"unlock":
				out.append(StringName(e.get("weapon", &"")))
	return out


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
