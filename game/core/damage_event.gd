class_name DamageEvent
extends RefCounted
## M4 (Paket 0a, docs/m4_vertrag.md §2.2): gemeinsames Schadensereignis für Bodenziele und –
## später – Flugzeuge. Heute erzeugen es ProjectileSystem (Bordwaffen gegen Bodenziele) und
## OrdnanceSystem (Bomben); GroundTargetRegistry.apply_damage(ev) verteilt es an das Ziel.
## Der Flugzeugschaden (DamageModel.apply_hit) bleibt in M4 unverändert. Das neue Schadensmodell
## (Recherche Bauteil-Abtrennung) soll dieses Format übernehmen: part/part_index = Zone oder
## Bauteil, FLAG_DETACH = Teil abgetrennt, FLAG_FIRE = Brand ausgelöst.
## Nur der Server erzeugt und wendet Ereignisse an. Kompakte Form: to_array()/from_array().

enum TargetKind { AIRCRAFT, STRUCTURE, TRUCK, FLAK, BRIDGE, PARKED_AIRCRAFT, VEHICLE, CREW }
## BULLET = Bordwaffe/Flak-Treffer, BLAST = Sprengwirkung (Abstand), FRAGMENT = Splitter,
## FIRE = Brand (je Takt), IMPACT = Aufprall/Absturz, SECONDARY = Folgeexplosion (Munitions-Lkw).
enum Kind { BULLET, BLAST, FRAGMENT, FIRE, IMPACT, SECONDARY }

const FLAG_FIRE := 1        ## Treffer hat einen Brand ausgelöst
const FLAG_DETACH := 2      ## Bauteil abgetrennt (Flugzeug: Flügel/Leitwerk; Gebäude: Teil eingestürzt)
const FLAG_KILL := 4        ## Ziel durch dieses Ereignis zerstört
const FLAG_FRIENDLY := 8    ## Eigenbeschuss (Schaden nur mit MatchRules.friendly_fire_damage)

## Ziel: entity_id (Flugzeug) bzw. GroundTargetRegistry-Id (≥ GroundTargetRegistry.ID_BASE).
var target_id := 0
var target_kind: int = TargetKind.STRUCTURE
## Zone bzw. Bauteil (z. B. &"wing_l", &"tank_1"; leer = ganzes Ziel) und Index (-1 = keiner).
var part: StringName = &""
var part_index := -1
## Schaden in HP vor Rüstklasse (Nennschaden). applied = tatsächlich abgezogene HP (Empfänger setzt).
var amount := 0.0
var applied := 0.0
var kind: int = Kind.BULLET
## Waffe: WeaponDef.ammo_type bzw. OrdnanceDef.id (&"7.92mm", &"20mm", &"bomb250" …).
var weapon: StringName = &""
## Angreifer (entity_id, 0 = unbekannt) und seine Nation (Nations.NONE = unbekannt).
var attacker_id := 0
var attacker_nation: int = Nations.NONE
## Ort in Weltkoordinaten (Darstellung) und Abstand zum Sprengpunkt (BLAST, sonst 0).
var world_point := Vector3.ZERO
var distance := 0.0
var flags := 0
## SimClock-Tick (Ereignis-Log/Netz).
var tick := 0


static func make(p_target_id: int, p_kind: int, p_amount: float, p_weapon: StringName = &"",
		p_attacker_id := 0, p_attacker_nation: int = Nations.NONE) -> DamageEvent:
	var e := DamageEvent.new()
	e.target_id = p_target_id
	e.kind = p_kind
	e.amount = p_amount
	e.weapon = p_weapon
	e.attacker_id = p_attacker_id
	e.attacker_nation = p_attacker_nation
	e.tick = SimClock.now_tick()
	return e


func has_flag(f: int) -> bool:
	return flags & f != 0


## [target_id, target_kind, part, part_index, amount, applied, kind, weapon, attacker_id,
##  attacker_nation, x, y, z, distance, flags, tick]
func to_array() -> Array:
	return [target_id, target_kind, String(part), part_index, amount, applied, kind, String(weapon),
		attacker_id, attacker_nation, world_point.x, world_point.y, world_point.z, distance, flags, tick]


static func from_array(a: Array) -> DamageEvent:
	var e := DamageEvent.new()
	if a.size() < 16:
		push_error("DamageEvent.from_array: erwartet 16 Werte, bekommen %d" % a.size())
		return e
	e.target_id = int(a[0])
	e.target_kind = int(a[1])
	e.part = StringName(a[2])
	e.part_index = int(a[3])
	e.amount = float(a[4])
	e.applied = float(a[5])
	e.kind = int(a[6])
	e.weapon = StringName(a[7])
	e.attacker_id = int(a[8])
	e.attacker_nation = int(a[9])
	e.world_point = Vector3(a[10], a[11], a[12])
	e.distance = float(a[13])
	e.flags = int(a[14])
	e.tick = int(a[15])
	return e


## Eine Zeile für das Ereignis-Log (gerundet, ohne Weltort: unabhängig vom Floating Origin).
func log_line() -> String:
	return "%d,%d,%s,%d,%.2f,%.2f,%d,%s,%d,%d" % [target_id, target_kind, part, kind,
		snappedf(amount, 0.01), snappedf(applied, 0.01), attacker_id, weapon, flags, attacker_nation]
