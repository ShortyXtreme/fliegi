class_name Structure
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.1, eingefroren): ein Gebäude der Wirtschaft als
## Sim-Daten (kein Node). Abweichung von plan_m4 §3.2 („Node3D“): Die Sim läuft headless und
## deterministisch ohne Szene; die Darstellung (Modell, Rauch, Trümmer, Gerüst) ist ein eigener
## StructureVisual-Node in world/structures/ (Paket 7), der diesen Zustand liest – genau wie
## Convoy (Daten) und ConvoyVisual. Treffer laufen über GroundTargetRegistry (kein Physikkörper).
##
## Zustände (plan_m4 §6): INTACT ≥ 70 % HP (Leistung 100 %), DAMAGED < 70 % (50 %),
## DESTROYED 0 HP (0 %). Behelfsrepariert: 60 %, nächster Treffer zerstört sofort.
## Nur der Server ändert Zustand (take_damage, repair, rebuild, set_makeshift).

enum State { INTACT, DAMAGED, DESTROYED }

const DAMAGED_BELOW := 0.7
const OUTPUT_MUL := [1.0, 0.5, 0.0]
const MAKESHIFT_MUL := 0.6

## (old_state, new_state)
signal state_changed(old_state: int, new_state: int)
## Schaden angewendet (ev.applied gesetzt).
signal damaged(ev: DamageEvent)

## EntityIds.next() (= Id im GroundTargetRegistry und im Intel).
var id := 0
var def: StructureDef
var nation_id: int = Nations.NONE
## Standort aus TerrainData.sites (&"blue_refinery" …) bzw. Bauplatz-Id.
var site_id: StringName = &""
var position := Vector3.ZERO
var yaw := 0.0
var hp := 0.0
var state: int = State.INTACT
var makeshift := false
## Betriebsart (Munitionsfabrik: &"belts", &"mixed", &"bombs"; sonst leer).
var mode: StringName = &""
## Puffer (Werk) bzw. Lager (Depot, Tanklager, Bunker, Bauhof). Strang W befüllt.
var input_store: GoodsStore = null
var output_store: Object = null
## Engpass (Goods/EconomyEvents.STALL_REASONS), von NationEconomy je Schritt gesetzt.
var stall_reason: StringName = &"ok"


static func create(p_def: StructureDef, p_nation: int, p_site: StringName, p_pos: Vector3,
		p_yaw := 0.0) -> Structure:
	var s := Structure.new()
	s.id = EntityIds.next()
	s.def = p_def
	s.nation_id = p_nation
	s.site_id = p_site
	s.position = p_pos
	s.yaw = p_yaw
	s.hp = p_def.hp if p_def != null else 0.0
	return s


func hp_max() -> float:
	return def.hp if def != null else 0.0


func hp_fraction() -> float:
	return hp / hp_max() if hp_max() > 0.0 else 0.0


## Leistungsfaktor 0..1 aus Zustand und Behelf (ohne Forschung/Tempo; die rechnet NationEconomy).
func output_mul() -> float:
	if state == State.INTACT and makeshift:
		return MAKESHIFT_MUL
	return OUTPUT_MUL[state]


static func state_for(hp_frac: float) -> int:
	if hp_frac <= 0.0:
		return State.DESTROYED
	return State.DAMAGED if hp_frac < DAMAGED_BELOW else State.INTACT


## Schaden anwenden (nur Server). Rüstklasse hat GroundTargetRegistry schon eingerechnet.
## Behelf + Treffer = sofort zerstört. Setzt ev.applied und FLAG_KILL.
func take_damage(ev: DamageEvent) -> float:
	if not Authority.is_server() or ev == null or ev.amount <= 0.0 or state == State.DESTROYED:
		return 0.0
	var before := hp
	hp = 0.0 if makeshift else maxf(hp - ev.amount, 0.0)
	ev.applied = before - hp
	_update_state()
	if state == State.DESTROYED:
		ev.flags |= DamageEvent.FLAG_KILL
	damaged.emit(ev)
	EconomyEvents.bus().structure_damaged.emit(id, ev.applied, ev.attacker_id)
	return ev.applied


## Reparatur um hp_amount (Bautrupp, nur Server). Aus DESTROYED nur über rebuild().
func repair(hp_amount: float) -> float:
	if not Authority.is_server() or hp_amount <= 0.0 or state == State.DESTROYED:
		return 0.0
	var before := hp
	hp = minf(hp + hp_amount, hp_max())
	if hp >= hp_max():
		makeshift = false
	_update_state()
	return hp - before


## Wiederaufbau abgeschlossen (Bautrupp): volle HP, intakt.
func rebuild() -> void:
	if not Authority.is_server():
		return
	hp = hp_max()
	makeshift = false
	_update_state()


## Behelfsreparatur abgeschlossen: Zustand INTACT mit 60 % Leistung, nächster Treffer zerstört.
func set_makeshift() -> void:
	if not Authority.is_server():
		return
	hp = maxf(hp, ceilf(hp_max() * DAMAGED_BELOW))
	makeshift = true
	_update_state()


func _update_state() -> void:
	var ns := state_for(hp_fraction())
	if ns == state:
		return
	var old := state
	state = ns
	if ns == State.DESTROYED:
		makeshift = false
	state_changed.emit(old, ns)
	EconomyEvents.bus().structure_state.emit(id, old, ns)


## [id, nation, hp, state, makeshift, mode_hash]
func to_array() -> PackedFloat64Array:
	return PackedFloat64Array([id, nation_id, hp, state, 1 if makeshift else 0, String(mode).hash()])


func from_array(a: PackedFloat64Array) -> void:
	if a.size() < 5:
		push_error("Structure.from_array: zu kurz")
		return
	id = int(a[0])
	nation_id = int(a[1])
	hp = a[2]
	state = int(a[3])
	makeshift = a[4] != 0.0
