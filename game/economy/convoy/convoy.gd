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
	## Brand (Paket A1-Haken): brennt seit burn_s Sekunden (−1 = kein Brand), Trefferzähler.
	var burn_s := -1.0
	var hits := 0

	func is_burning() -> bool:
		return burn_s >= 0.0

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

## M4 W2: Fahrtabschnitt. APPROACH = leer zum Ladelager, OUT = beladen zum Ziel, BACK = zurück
## zum Heimatlager (Depot bzw. Flugzeugwerk).
enum Leg { NONE, APPROACH, OUT, BACK }
var leg: int = Leg.NONE
var home_store := 0
## Straßenknoten, an dem die Kolonne steht (IDLE) bzw. zuletzt stand.
var at_node := -1
## Lager, an dem die Kolonne steht (IDLE), 0 = unterwegs.
var at_store := 0
## Bestellte Ladung {ware: menge} (wird beim Laden aus from_store genommen).
var order := {}
## Restzeit Laden/Entladen (s).
var wait_s := 0.0
## Wald-Halt (Erkennung ×0,3) bzw. Anhalten ohne Wald.
var forest := false
## Zustand vor dem Halt (zum Weiterfahren).
var state_before_halt: int = State.IDLE
## M4.2: Wald-Halt – Fahrstrecke (progress_m) des nächsten Waldrands auf der Route, bis zu dem die
## Kolonne noch fährt, bevor sie hält (−1 = keiner gesucht).
var seek_m := -1.0
## Kolonne verloren: Ersatz nach EconomyRules.convoy_replace_s.
var lost_s := 0.0
## M4.11 K1: Kante, von der die Kolonne gerade trotz Sperre herunterfährt (Umkehr auf zerstörter Brücke),
## sonst −1. Nur Laufzeit (nicht in to_array/Hash): verhindert endloses Umplanen und Hin-und-her-Pendeln.
var escape_edge := -1
## Letzter Schritt mit Ereignis „attacked“ (höchstens eines je Schritt).
var attacked_step := -1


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


## Alle Waren auf allen Lkw (auch verlorenen, solange die Ladung nicht abgebucht ist).
func cargo_dict() -> Dictionary:
	var d := {}
	for t in trucks:
		if t.lost:
			continue
		for c in t.cargo:
			d[c.good] = float(d.get(c.good, 0.0)) + float(c.amount)
	return d


func is_moving() -> bool:
	return state == State.DRIVING or state == State.RETURNING


func to_array() -> Array:
	var ts := []
	for t in trucks:
		var c := []
		for x in t.cargo:
			c.append([String(x.good), x.amount])
		ts.append([t.id, t.hp, 1 if t.lost else 0, c, t.burn_s])
	return [id, nation_id, kind, number, state, from_store, to_store, progress_m, halt_left_s,
		route.to_array() if route != null else PackedInt32Array(), ts, leg, home_store, at_node, wait_s]
