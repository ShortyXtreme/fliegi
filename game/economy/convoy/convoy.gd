class_name Convoy
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.2; gehört Strang W, Paket 2a): eine Lkw-Kolonne als
## Sim-Daten (kein Node, keine Physik). ConvoyService bewegt sie im SimClock entlang der Route
## (Abstand TRUCK_GAP_M je Lkw, Tempo je Kante), unabhängig von Kamera und Grafikstufe.
## Jeder Lkw ist ein Bodenziel im GroundTargetRegistry (Kind TRUCK, weich, 80 HP).
## Modelle (ConvoyVisual, Paket 2b) erscheinen nur im 6-km-Umkreis und folgen der Sim-Position.

enum State { LOADING, DRIVING, HALT, UNLOADING, RETURNING, LOST, IDLE }
## Art der Kolonne: Lkw (Paletten) oder Tieflader (zerlegte Jäger).
enum Kind { TRUCKS, LOWLOADER, BUILD_CREW }

const TRUCK_GAP_M := 25.0
const TRUCK_HP := 80.0
const LOAD_S_PER_TRUCK := 60.0
const FOREST_HALT_S := 120.0
const FOREST_VISIBILITY := 0.3


class Truck:
	## EntityIds-Id = Id im GroundTargetRegistry.
	var id := 0
	var hp := TRUCK_HP
	## Ladung: [{good, amount}] höchstens Goods.TRUCK_PALLETS Paletten.
	var cargo: Array = []
	var lost := false
	## Lkw fährt gerade ein Spieler (SeatService/GroundVehicle, Paket 2b).
	var driver_peer := 0
	## Sim-Position (Welt) und Gierwinkel – vom ConvoyService gesetzt.
	var position := Vector3.ZERO
	var yaw := 0.0

	func pallets() -> int:
		var n := 0
		for c in cargo:
			n += ceili(float(c.amount) / maxf(Goods.pallet_size(c.good), 1e-6) - 1e-6)
		return n

	func amount(good: StringName) -> float:
		var t := 0.0
		for c in cargo:
			if c.good == good:
				t += float(c.amount)
		return t


var id := 0
var nation_id: int = Nations.NONE
var kind: int = Kind.TRUCKS
var number := 1                 ## „Kolonne 2“ in Funk und Tafel
var trucks: Array[Truck] = []
var state: int = State.IDLE
## Lager-Gebäude (Structure.id) von/zu.
var from_store := 0
var to_store := 0
var route: Route = null
var progress_m := 0.0
var halt_left_s := 0.0
var escort_request := 0         ## RequestBus-Id oder 0
## Wer die Fahrt veranlasst hat (Kettenkredit): Rolle und Peer (0 = KI).
var ordered_by_role := 0
var ordered_by_peer := 0


func alive_trucks() -> Array[Truck]:
	var out: Array[Truck] = []
	for t in trucks:
		if not t.lost:
			out.append(t)
	return out


## Summe einer Ware auf allen Lkw (Mengen-Erhalt-Tests).
func cargo_amount(good: StringName) -> float:
	var s := 0.0
	for t in trucks:
		if not t.lost:
			s += t.amount(good)
	return s


func to_array() -> Array:
	var ts := []
	for t in trucks:
		var c := []
		for x in t.cargo:
			c.append([String(x.good), x.amount])
		ts.append([t.id, t.hp, 1 if t.lost else 0, c])
	return [id, nation_id, kind, number, state, from_store, to_store, progress_m, halt_left_s,
		route.to_array() if route != null else PackedInt32Array(), ts]
