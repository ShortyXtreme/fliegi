class_name GoodsStore
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.1): allgemeines Lager für beliebige Waren (Depot,
## Werks-Ein-/Ausgangspuffer, Bauhof = TimberStore, Reservelager). Die Platz-Lager aus M3
## (FuelDepot, AmmoBunker) bleiben eigene Klassen; Goods.take()/put() greift auf alle gleich zu.
## Mengen-Erhalt: take() liefert nie mehr als available(), put() nie mehr als Platz ist.
## Nur der Server ändert Bestände. Gehört Strang W (darf Felder/Methoden ergänzen).

signal changed(good: StringName)

## Ware -> Menge (float, Einheit siehe Goods.UNITS).
var amounts := {}
## Ware -> Kapazität (fehlt = 0, d. h. die Ware passt nicht hinein).
var caps := {}
var label := "Lager"
## Besitzer-Gebäude (Structure.id) bzw. 0.
var structure_id := 0


func _init(capacities: Dictionary = {}, start: Dictionary = {}) -> void:
	for g in capacities:
		caps[g] = float(capacities[g])
	for g in start:
		amounts[g] = minf(float(start[g]), capacity(g))


func available(good: StringName) -> float:
	return float(amounts.get(good, 0.0))


func capacity(good: StringName) -> float:
	return float(caps.get(good, 0.0))


func space(good: StringName) -> float:
	return maxf(capacity(good) - available(good), 0.0)


func fill_fraction(good: StringName) -> float:
	var c := capacity(good)
	return available(good) / c if c > 0.0 else 0.0


func take(good: StringName, amount: float) -> float:
	if not Authority.is_server() or amount <= 0.0:
		return 0.0
	var got := minf(amount, available(good))
	if got > 0.0:
		amounts[good] = available(good) - got
		changed.emit(good)
	return got


func put(good: StringName, amount: float) -> float:
	if not Authority.is_server() or amount <= 0.0:
		return 0.0
	var acc := minf(amount, space(good))
	if acc > 0.0:
		amounts[good] = available(good) + acc
		changed.emit(good)
	return acc


## Ohne Autoritätsprüfung – nur innerhalb eines Server-Schritts (NationEconomy.tick prüft
## Authority.is_server() einmal je Schritt; die Prüfung je Aufruf kostet im Heißpfad zu viel).
func take_raw(good: StringName, amount: float) -> float:
	var got := minf(amount, available(good))
	if got > 0.0:
		amounts[good] = available(good) - got
		changed.emit(good)
	return got


func put_raw(good: StringName, amount: float) -> float:
	var acc := minf(amount, space(good))
	if acc > 0.0:
		amounts[good] = available(good) + acc
		changed.emit(good)
	return acc


## Folgeschaden (zerstörtes Lager): Anteil frac jeder Ware verbrennt. Rückgabe: {ware: verloren}.
func burn(frac: float) -> Dictionary:
	var lost := {}
	if not Authority.is_server():
		return lost
	for g in amounts.keys():
		var l := float(amounts[g]) * clampf(frac, 0.0, 1.0)
		if l > 0.0:
			amounts[g] = float(amounts[g]) - l
			lost[g] = l
			changed.emit(g)
	return lost


## Summe einer Ware über alle Lager-Einträge (für Mengen-Erhalt-Tests).
func total(good: StringName) -> float:
	return available(good)


## [ware_index, menge, kapazität, …] nach Goods.ALL (feste Reihenfolge).
func to_array() -> PackedFloat64Array:
	var a := PackedFloat64Array()
	for i in Goods.ALL.size():
		var g: StringName = Goods.ALL[i]
		if caps.has(g) or amounts.has(g):
			a.append_array([i, available(g), capacity(g)])
	return a


func from_array(a: PackedFloat64Array) -> void:
	amounts.clear()
	caps.clear()
	var i := 0
	while i + 2 < a.size():
		var g: StringName = Goods.ALL[int(a[i])]
		amounts[g] = a[i + 1]
		caps[g] = a[i + 2]
		i += 3
