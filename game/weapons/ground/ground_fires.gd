class_name GroundFires
extends Node
## M4 Paket A1 (docs/m4_vertrag.md §3.4/§6 A1): Brand an Fässern. Bordwaffen-Treffer auf ein
## brennbares Gebäude (Tanklager mit Fässern, Reservelager) zünden mit FIRE_CHANCE je Treffer
## (SimRng.unit, deterministisch: Tick, Ziel, Trefferzahl). Ein Brand frisst BURN_DPS HP je
## SimClock-Schritt (DamageEvent.Kind.FIRE über GroundTargetRegistry.apply_damage, also mit
## Rüstklasse ×1 und Eigenbeschuss-Regel) für BURN_S Sekunden und ist dann aus. Ist das Gebäude
## zerstört, endet der Brand sofort (den Lagerverlust rechnet die Wirtschaft: 50 % Folgeschaden).
## Lkw-Brände rechnet ConvoyService (Strang W), Platzfahrzeuge VehicleTarget (A1).
##
## Nur der Server zündet und schreitet fort. Takt: SimClock (Phase CONVOY, nach den Kolonnen) oder
## step(step_index) von Hand (Tests). Darstellung (A6) liest is_burning()/burning_ids().
## Genau eine Instanz unter Game (GroundFires.current); Hook für die Integration: anlegen und
## setup(clock) aufrufen.

## Brennbare Gebäudetypen (StructureDef.id) -> Zündchance je Bordwaffen-Treffer.
const FLAMMABLE := {&"fuel_store": 0.08, &"reserve_store": 0.05, &"oil_field": 0.03}
const BURN_DPS := 8.0
const BURN_S := 30
## Id im SimClock (Phase CONVOY), damit der Brand nach den Kolonnen rechnet.
const CLOCK_ID := 900

static var current: GroundFires = null

## Gebäude-Id -> verbleibende Brandsekunden (Schritte).
var fires := {}
## Gebäude-Id -> Bordwaffen-Treffer (für den Zufallsschlüssel).
var hits := {}
var fires_started := 0

var _bus: EconomyEvents = null


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	_connect()


## Am SimClock anmelden (Integration). Ohne Uhr: step() von Hand.
func setup(clock: SimClock) -> void:
	_connect()
	if clock != null:
		clock.register(SimClock.Phase.CONVOY, Nations.NONE, CLOCK_ID, step)


func _connect() -> void:
	var b := EconomyEvents.bus()
	if b != _bus:
		_bus = b
		b.damage_applied.connect(_on_damage)


func _physics_process(_dt: float) -> void:
	# Bus wird in Tests neu angelegt: neu verbinden.
	_connect()


static func flammable_chance(def_id: StringName) -> float:
	return float(FLAMMABLE.get(def_id, 0.0))


func is_burning(id: int) -> bool:
	return fires.has(id)


func burning_ids() -> Array:
	var a := fires.keys()
	a.sort()
	return a


func _structure_of(id: int) -> Structure:
	var reg := GroundTargetRegistry.current
	var t := reg.get_target(id) if reg != null else null
	return t.owner as Structure if t != null and t.owner is Structure else null


func _on_damage(ev: DamageEvent) -> void:
	if ev.kind != DamageEvent.Kind.BULLET or ev.applied <= 0.0 or not Authority.is_server():
		return
	var s := _structure_of(ev.target_id)
	if s == null or s.def == null or s.state == Structure.State.DESTROYED:
		return
	var ch := flammable_chance(s.def.id)
	if ch <= 0.0:
		return
	var n: int = int(hits.get(s.id, 0)) + 1
	hits[s.id] = n
	if fires.has(s.id):
		return
	if SimRng.unit(&"drum_fire", ev.tick, s.id, n) < ch:
		ignite(s.id)
		ev.flags |= DamageEvent.FLAG_FIRE


## Brand setzen (Server; auch Folgeexplosionen, Tests). false: kein Server oder brennt schon.
func ignite(id: int, seconds: int = BURN_S) -> bool:
	if not Authority.is_server() or fires.has(id):
		return false
	fires[id] = seconds
	fires_started += 1
	return true


func extinguish(id: int) -> void:
	fires.erase(id)


## Ein Schritt (1 s): jeder Brand frisst BURN_DPS HP. Feste Reihenfolge (aufsteigende Ids).
func step(_step_index: int = 0) -> void:
	if not Authority.is_server() or fires.is_empty():
		return
	var reg := GroundTargetRegistry.current
	for id in burning_ids():
		var s := _structure_of(id)
		if reg == null or s == null or s.state == Structure.State.DESTROYED:
			fires.erase(id)
			continue
		var ev := DamageEvent.make(id, DamageEvent.Kind.FIRE, BURN_DPS, &"fire")
		ev.world_point = s.position
		reg.apply_damage(ev)
		var left: int = int(fires[id]) - 1
		if left <= 0 or s.state == Structure.State.DESTROYED:
			fires.erase(id)
		else:
			fires[id] = left


## [id, Restsekunden, …] aufsteigend.
func to_array() -> PackedInt64Array:
	var a := PackedInt64Array()
	for id in burning_ids():
		a.append(id)
		a.append(int(fires[id]))
	return a


func from_array(a: PackedInt64Array) -> void:
	fires.clear()
	for i in range(0, a.size() - 1, 2):
		fires[int(a[i])] = int(a[i + 1])
