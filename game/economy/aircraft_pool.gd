class_name AircraftPool
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.3; gehört Strang W): Flugzeug-Kontingent einer Nation
## (PO-Antwort 3: für alle gleich). Neue Maschinen kommen aus dem Flugzeugwerk, der Tieflader
## bringt sie zum Hangar, erst dort sind sie startbereit. Mensch und KI holen eine Maschine
## über claim(); ohne freie Maschine kann ein Spieler einem KI-Piloten seine Maschine abnehmen
## (take_over_from_ai, der KI-Pilot wartet dann am Boden). Verlust: lose().
## SpawnManager fragt in der Integration (Paket 20) vor jedem Neustart claim().
## Nur der Server ändert Zustand.

const HANGAR_MAX := 10

## Startbereit im Hangar.
var ready := 0
## Unterwegs auf dem Tieflader (Konvoi) bzw. fertig im Werk, noch nicht geliefert.
var in_transit := 0
## Maschinen im Einsatz (entity_id -> Halter-Peer, 0 = KI).
var in_use := {}
var nation_id: int = Nations.NONE
## Verlust-Zähler (Dienstbilanz, Kriegskraft).
var lost := 0


func _init(nation := Nations.NONE, start_ready := 0) -> void:
	nation_id = nation
	ready = start_ready


## Einsatzbereite Maschinen (Hangar + in der Luft/am Platz) – Grundlage für die Kriegskraft.
func operational() -> int:
	return ready + in_use.size()


## Maschine aus dem Hangar holen (nur Server). aircraft_id = entity_id der gespawnten Maschine.
func claim(aircraft_id: int, peer := 0) -> bool:
	if not Authority.is_server() or ready <= 0 or in_use.has(aircraft_id):
		return false
	ready -= 1
	in_use[aircraft_id] = peer
	_changed()
	return true


## Maschine zurück in den Hangar (gelandet und abgestellt, Partieende).
func release(aircraft_id: int) -> bool:
	if not Authority.is_server() or not in_use.has(aircraft_id):
		return false
	in_use.erase(aircraft_id)
	ready = mini(ready + 1, HANGAR_MAX)
	_changed()
	return true


## Spieler übernimmt eine Maschine, die gerade ein KI-Pilot hält (PO-Antwort 3).
func take_over_from_ai(aircraft_id: int, peer: int) -> bool:
	if not Authority.is_server() or peer == 0 or int(in_use.get(aircraft_id, -1)) != 0:
		return false
	in_use[aircraft_id] = peer
	_changed()
	return true


## Maschine verloren (Abschuss, Absturz, Notausstieg).
func lose(aircraft_id: int) -> void:
	if not Authority.is_server() or not in_use.has(aircraft_id):
		return
	in_use.erase(aircraft_id)
	lost += 1
	_changed()


## Werk hat eine Maschine fertig (wartet auf den Tieflader).
func add_built(n := 1) -> void:
	if Authority.is_server():
		in_transit += n
		_changed()


## Tieflader hat am Hangar entladen. Rückgabe: angenommen (Hangar voll = Rest bleibt auf dem Tieflader).
func deliver(n: int) -> int:
	if not Authority.is_server() or n <= 0:
		return 0
	var acc := mini(n, maxi(HANGAR_MAX - ready, 0))
	ready += acc
	in_transit = maxi(in_transit - acc, 0)
	_changed()
	return acc


## M4 W2: Tieflader mit Maschinen verloren (sie waren fertig, aber noch nicht im Hangar).
func lose_in_transit(n: int) -> void:
	if not Authority.is_server() or n <= 0:
		return
	in_transit = maxi(in_transit - n, 0)
	lost += n
	_changed()


func _changed() -> void:
	EconomyEvents.bus().aircraft_pool_changed.emit(nation_id, ready, in_transit)


func to_array() -> PackedInt32Array:
	var a := PackedInt32Array([nation_id, ready, in_transit, lost, in_use.size()])
	var keys := in_use.keys()
	keys.sort()
	for k in keys:
		a.append_array([k, in_use[k]])
	return a


func from_array(a: PackedInt32Array) -> void:
	if a.size() < 5:
		return
	nation_id = a[0]
	ready = a[1]
	in_transit = a[2]
	lost = a[3]
	in_use.clear()
	for i in a[4]:
		in_use[a[5 + i * 2]] = a[6 + i * 2]
