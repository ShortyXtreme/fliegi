class_name Intel
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.8, eingefroren): Wissensmodell EINER Nation über fremde
## Boden-Entitäten und die Luftlage. PO-Antwort 5 (B): Alles muss erst entdeckt werden, auch der
## Standort – für Spieler UND KI. Rollen-KIs, Strategiekarte und Auftragstafel lesen fremde Ziele
## ausschließlich hier (über NationView). Eigene Entitäten stehen nicht im Intel (die kennt die
## Nation über ihre Wirtschaft). Nur IntelService (Server) schreibt; später bekommt jeder Client
## nur das Intel seiner Nation repliziert (MP-Regel 4).

var nation_id: int = Nations.NONE
## entity_id -> IntelRecord
var records := {}
var plots: Array[Plot] = []
var _next_plot := 0


func _init(nation := Nations.NONE) -> void:
	nation_id = nation


func knows(entity_id: int) -> bool:
	return records.has(entity_id)


func record(entity_id: int) -> IntelRecord:
	return records.get(entity_id)


## Meldung einarbeiten (nur IntelService). Rückgabe: true = neu entdeckt.
## state/stock < 0 = keine Zustandsinfo in dieser Meldung (Standort-Hinweis).
func report(entity_id: int, kind: int, owner: int, type: StringName, pos: Vector3, source: int,
		quality: float, now_s: float, state := -1, stock := IntelRecord.Stock.UNKNOWN) -> bool:
	var r: IntelRecord = records.get(entity_id)
	var is_new := r == null
	if is_new:
		r = IntelRecord.new()
		r.entity_id = entity_id
		r.discovered_s = now_s
		records[entity_id] = r
	r.kind = kind
	r.owner_nation = owner
	if type != &"":
		r.type = type
	r.position = pos
	r.seen_s = now_s
	r.source = source
	r.quality = clampf(quality, 0.0, 1.0)
	if state >= 0:
		r.state = state
		r.state_seen_s = now_s
	if stock >= 0:
		r.stock = stock
	return is_new


## Bekannte Ids (aufsteigend), optional nach Besitzer-Nation und Art gefiltert.
func known_ids(owner: int = Nations.NONE, kind := -1) -> PackedInt64Array:
	var out := PackedInt64Array()
	for id in records:
		var r: IntelRecord = records[id]
		if (owner < 0 or r.owner_nation == owner) and (kind < 0 or r.kind == kind):
			out.append(id)
	out.sort()
	return out


func age_s(entity_id: int, now_s: float) -> float:
	var r: IntelRecord = records.get(entity_id)
	return r.age_s(now_s) if r != null else INF


## Ziel vergessen (Kolonne angekommen/zerstört; Gebäude bleiben bekannt).
func forget(entity_id: int) -> void:
	records.erase(entity_id)


func add_plot(p: Plot) -> int:
	_next_plot += 1
	p.id = _next_plot
	plots.append(p)
	return p.id


## Alte Plots entfernen (älter als max_age_s).
func prune_plots(now_s: float, max_age_s: float) -> void:
	for i in range(plots.size() - 1, -1, -1):
		if now_s - plots[i].seen_s > max_age_s:
			plots.remove_at(i)


func to_array() -> Array:
	var rs := []
	for id in known_ids():
		rs.append((records[id] as IntelRecord).to_array())
	var ps := []
	for p in plots:
		ps.append(p.to_array())
	return [nation_id, rs, ps, _next_plot]


func from_array(a: Array) -> void:
	if a.size() < 4:
		return
	nation_id = a[0]
	records.clear()
	for ra in a[1]:
		var r := IntelRecord.from_array(ra)
		records[r.entity_id] = r
	plots.clear()
	_next_plot = a[3]
	# Plots: TODO Paket 14 (Plot.from_array), in M4 nicht gespeichert.
