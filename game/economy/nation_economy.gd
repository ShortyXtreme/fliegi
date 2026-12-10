class_name NationEconomy
extends RefCounted
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.1; gehört Strang W, Paket 1): Wirtschaft einer
## Nation: Gebäude (nach Id sortiert), Lager, Flugzeug-Kontingent, Forschung, Kriegskraft.
## tick() läuft im SimClock (Phase PRODUCTION) und ist deterministisch (feste Reihenfolge,
## kein randf, keine Uhrzeit). Lager sind die M3-Klassen (FuelDepot, AmmoBunker) bzw. GoodsStore.

var nation_id: int = Nations.NONE
var structures: Array[Structure] = []
## Lager je Gebäude-Id: Structure.id -> FuelSource | AmmoStore | GoodsStore.
var stores := {}
var aircraft: AircraftPool
var research := Research.new()
## Letzte Kriegskraft und Höchstwert (Kapitulationsuhr in MatchDirector).
var war_power := 0.0
var war_power_peak := 0.0
## Waren mit Gewicht für den Lager-Anteil der Kriegskraft (Lager am Platz + Depot).
var key_goods: Array[StringName] = [Goods.AVGAS, Goods.AMMO_792, Goods.BOMB50, Goods.TIMBER]


func _init(nation := Nations.NONE) -> void:
	nation_id = nation
	aircraft = AircraftPool.new(nation)
	research.nation_id = nation


func add_structure(s: Structure) -> void:
	structures.append(s)
	structures.sort_custom(func(a: Structure, b: Structure) -> bool: return a.id < b.id)


func structure(id: int) -> Structure:
	for s in structures:
		if s.id == id:
			return s
	return null


func structures_of(def_id: StringName) -> Array[Structure]:
	var out: Array[Structure] = []
	for s in structures:
		if s.def != null and s.def.id == def_id:
			out.append(s)
	return out


func set_store(structure_id: int, store: Object) -> void:
	stores[structure_id] = store


func store(structure_id: int) -> Object:
	return stores.get(structure_id)


## Gesamtbestand einer Ware über alle Lager der Nation (Rollen-Tafeln, Kriegskraft, Tests).
func stock(good: StringName) -> float:
	var t := 0.0
	var keys := stores.keys()
	keys.sort()
	for k in keys:
		t += Goods.available(stores[k], good)
	return t


## Mittlerer Füllstand der Schlüsselwaren (0..1). TODO Paket 1/4: Kapazitäten der M3-Lager.
func stock_fill_fraction() -> float:
	var n := 0
	var f := 0.0
	for k in stores:
		var st = stores[k]
		if st is GoodsStore:
			for g in key_goods:
				if (st as GoodsStore).capacity(g) > 0.0:
					f += (st as GoodsStore).fill_fraction(g)
					n += 1
	return f / n if n > 0 else 0.0


## Genau ein Engpass-Grund (EconomyEvents.STALL_REASONS) für ein Gebäude.
## Reihenfolge: destroyed > damaged > no_crew > output_full > input_missing > ok. TODO Paket 1.
func bottleneck(structure_id: int) -> StringName:
	var s := structure(structure_id)
	if s == null:
		return &"ok"
	if s.state == Structure.State.DESTROYED:
		return &"destroyed"
	if s.state == Structure.State.DAMAGED:
		return &"damaged"
	return s.stall_reason


## Ein Wirtschaftsschritt (1 s Partiezeit) im SimClock. TODO Paket 1: Rezepte, Puffer, Tempo,
## Forschungs-Multiplikatoren, Werksverkehr, Engpässe, Mengen-Erhalt.
func tick(_step_index: int) -> void:
	pass


func to_array() -> Array:
	var a := [nation_id, war_power, war_power_peak]
	for s in structures:
		a.append(s.to_array())
	a.append(aircraft.to_array())
	a.append(research.to_array())
	return a
