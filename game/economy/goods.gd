class_name Goods
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.1): Warenarten der Kette, Einheiten, Paletten und der
## einheitliche Lagerzugriff. Rohstoffe → Zwischenprodukte → Endprodukte:
##   ROUNDWOOD (t) → TIMBER (t)                    Holzfäller → Sägewerk
##   CRUDE (l)     → AVGAS (l) + ERSATZ (l)        Ölfeld → Raffinerie
##   –             → AMMO_792, AMMO_20, BOMB50, BOMB250 (Stück)   Munitionsfabrik (Tier I ohne Eingang)
##   TIMBER        → AIRCRAFT (Stück)              Flugzeugwerk
##   –             → RESEARCH (Punkte)             Institut
## Treibstoff- und Munitionsnamen sind dieselben wie in FuelSystem/WeaponDef (M3-Lager nehmen
## sie unverändert an). Mengen-Erhalt: Jede Bewegung läuft über take()/put() und liefert die
## tatsächlich bewegte Menge zurück; nichts entsteht oder verschwindet außer in Produktion,
## Verbrauch (Bodenbetrieb/Flak/Bau) und Brand (Structure-Folgeschaden, Lkw-Verlust).

const ROUNDWOOD := &"roundwood"
const TIMBER := &"timber"
const CRUDE := &"crude"
const AVGAS := &"aviation"      # = FuelSystem.GRADE_AVIATION
const ERSATZ := &"ersatz"       # = FuelSystem.GRADE_ERSATZ
const AMMO_792 := &"7.92mm"     # = AmmoBunker.AMMO_792 / WeaponDef.ammo_type
const AMMO_20 := &"20mm"
const BOMB50 := &"bomb50"
const BOMB250 := &"bomb250"
const AIRCRAFT := &"aircraft"
const RESEARCH := &"research"

const ALL: Array[StringName] = [ROUNDWOOD, TIMBER, CRUDE, AVGAS, ERSATZ, AMMO_792, AMMO_20,
	BOMB50, BOMB250, AIRCRAFT, RESEARCH]
## Waren, die auf einem Lkw fahren dürfen (Rohstoffe fahren abstrakt im Werksverkehr).
const CARGO: Array[StringName] = [TIMBER, AVGAS, ERSATZ, AMMO_792, AMMO_20, BOMB50, BOMB250]
const FUELS: Array[StringName] = [CRUDE, AVGAS, ERSATZ]
const AMMO: Array[StringName] = [AMMO_792, AMMO_20, BOMB50, BOMB250]
const UNITS := {ROUNDWOOD: "t", TIMBER: "t", CRUDE: "l", AVGAS: "l", ERSATZ: "l",
	AMMO_792: "Schuss", AMMO_20: "Schuss", BOMB50: "Stück", BOMB250: "Stück", AIRCRAFT: "Stück",
	RESEARCH: "FP"}
## Deutsche Anzeigenamen (zentral: Lagerzeilen am Tisch, 2D-Karte, Kniekarte, Meldungen).
const NAMES := {ROUNDWOOD: "Rundholz", TIMBER: "Bauholz", CRUDE: "Rohöl", AVGAS: "Flugbenzin",
	ERSATZ: "Ersatzbenzin", AMMO_792: "Munition 7,92", AMMO_20: "Munition 2 cm",
	BOMB50: "Bomben 50 kg", BOMB250: "Bomben 250 kg", AIRCRAFT: "Flugzeuge", RESEARCH: "Forschungspunkte"}
## Menge je Palette (plan_m4 §6: Lkw 6 Paletten).
const PALLET := {TIMBER: 1.0, AVGAS: 600.0, ERSATZ: 600.0, AMMO_792: 5000.0, AMMO_20: 600.0,
	BOMB50: 4.0, BOMB250: 1.0}
const TRUCK_PALLETS := 6


## Anzeigename einer Ware (unbekannt: Rohname, nie leer).
static func display_name(good: StringName) -> String:
	return String(NAMES.get(good, String(good)))


static func is_cargo(good: StringName) -> bool:
	return CARGO.has(good)


static func pallet_size(good: StringName) -> float:
	return float(PALLET.get(good, 0.0))


## Wie viel der Ware liegt im Lager? store: FuelSource, AmmoStore oder GoodsStore.
static func available(store: Object, good: StringName) -> float:
	if store is GoodsStore:
		return (store as GoodsStore).available(good)
	if store is FuelSource and FUELS.has(good):
		return (store as FuelSource).available(good)
	if store is AmmoStore and AMMO.has(good):
		return float((store as AmmoStore).available(good))
	return 0.0


## Entnehmen (nur Server). Rückgabe: tatsächlich entnommene Menge.
static func take(store: Object, good: StringName, amount: float) -> float:
	if not Authority.is_server() or amount <= 0.0:
		return 0.0
	if store is GoodsStore:
		return (store as GoodsStore).take(good, amount)
	if store is FuelSource and FUELS.has(good):
		return (store as FuelSource).draw(good, amount)
	if store is AmmoStore and AMMO.has(good):
		return float((store as AmmoStore).request(good, int(floor(amount))))
	return 0.0


## Einlagern (nur Server). Rückgabe: tatsächlich angenommene Menge (Rest bleibt beim Absender).
static func put(store: Object, good: StringName, amount: float) -> float:
	if not Authority.is_server() or amount <= 0.0:
		return 0.0
	if store is GoodsStore:
		return (store as GoodsStore).put(good, amount)
	if store is FuelSource and FUELS.has(good):
		return (store as FuelSource).deposit(good, amount)
	if store is AmmoStore and AMMO.has(good):
		return float((store as AmmoStore).give_back(good, int(floor(amount))))
	return 0.0
