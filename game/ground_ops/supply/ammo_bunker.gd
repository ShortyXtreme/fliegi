class_name AmmoBunker
extends AmmoStore
## M3 (Strang G / Paket 1): Munitionsbunker mit endlichem Bestand
## (Start: 7,92 mm 40.000 Schuss; M3.11: vorher 20.000. Mit Kadenz 1.150/min und der
## neuen Trefferverteilung kostet ein Abschuss ≈ 2,5-mal so viel Munition, die Maschinen
## kommen öfter leer zurück -> Bestand verdoppelt, ≈ 40 volle Ladungen à 1.000 Schuss). Auch Munitionswagen und die getragene Kiste nutzen diese
## Klasse als Vorrat. HP und Signal destroyed: Haken für M4. Zustand kompakt über to_array().
## Typname wie WeaponDef.ammo_type (&"7.92mm").

signal destroyed
signal changed

const AMMO_792 := &"7.92mm"
const START_792 := 40000

var stock := {}
var hp := 400.0
var hp_max := 400.0
var nation_id: int = Nations.NONE
var position := Vector3.ZERO
var label := "Munitionsbunker"
## M4 (Paket W1): Kapazität je Typ (&"7.92mm", &"20mm", &"bomb50", &"bomb250"). Ohne Eintrag
## unbegrenzt (M3-Verhalten für Wagen, Kiste und alte Platz-Bunker).
var caps := {}
## Typen in fester Reihenfolge für to_array() (M3-Format vorn, M4-Typen angehängt).
const TYPES: Array[StringName] = [&"7.92mm", &"20mm", &"bomb50", &"bomb250"]


func _init(start: Dictionary = {}) -> void:
	stock = start.duplicate() if not start.is_empty() else {AMMO_792: START_792}


func request(type: StringName, n: int) -> int:
	if not Authority.is_server() or n <= 0:
		return 0
	var got := mini(n, available(type))
	if got > 0:
		stock[type] = available(type) - got
		_changed()
	return got


func available(type: StringName) -> int:
	return int(stock.get(type, 0))


func give_back(type: StringName, n: int) -> int:
	if not Authority.is_server() or n <= 0:
		return 0
	var acc := n
	if caps.has(type):
		acc = clampi(int(caps[type]) - available(type), 0, n)
	if acc <= 0:
		return 0
	stock[type] = available(type) + acc
	_changed()
	return acc


## M4: Kapazität je Typ (INF = unbegrenzt).
func capacity(type: StringName) -> float:
	return float(caps[type]) if caps.has(type) else INF


func total() -> int:
	var t := 0
	for k in stock:
		t += int(stock[k])
	return t


func is_empty(type: StringName = AMMO_792) -> bool:
	return available(type) <= 0


## Haken für M4. In M3 ohne Wirkung auf den Bestand.
func take_damage(amount: float) -> void:
	if not Authority.is_server() or amount <= 0.0 or hp <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	if hp <= 0.0:
		destroyed.emit()
	_changed()


## [7,92 mm, hp, 2 cm, 50 kg, 250 kg] (M3-Format vorn, M4 angehängt).
func to_array() -> PackedInt32Array:
	return PackedInt32Array([available(AMMO_792), int(hp), available(TYPES[1]), available(TYPES[2]),
		available(TYPES[3])])


func from_array(a: PackedInt32Array) -> void:
	if a.size() >= 2:
		stock[AMMO_792] = a[0]
		hp = a[1]
		for i in range(2, mini(a.size(), 5)):
			if a[i] > 0 or stock.has(TYPES[i - 1]):
				stock[TYPES[i - 1]] = a[i]
		changed.emit()


func _changed() -> void:
	changed.emit()
	GroundEvents.bus().depot_changed.emit(self)
