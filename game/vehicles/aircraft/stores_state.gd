class_name StoresState
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.5, eingefroren): Belegung der Außenlast-Aufhängungen
## (hardpoint_* aus AircraftMarkers: Rumpf 250 kg, Flügel je 50 kg). Aircraft liest
## stores_mass_kg() (Masse) und stores_drag_area() (FlightModel.external_drag_area) jeden Tick.
## Leer = 0 kg / 0 m² = Flugverhalten bitgenau wie M3.
## Laden nur über mount() (LoadOrdnanceJob, nur Server); Abwurf über die Sekundärwaffe
## (WeaponSystem.trigger_changed SECONDARY) -> release_next() -> OrdnanceSystem.release().
## Gehört Strang A (Paket 9b): darf Logik ergänzen, Signaturen bleiben.

enum Loadout { FIGHTER, JABO_LIGHT, JABO_HEAVY }
const LOADOUT_NAMES := ["Jäger", "Jabo leicht", "Jabo schwer"]
## Ausrüstung -> [[hardpoint_name, ordnance_id], …] (plan_m4 §4.3 Paket 9b).
const LOADOUTS := {
	Loadout.FIGHTER: [],
	Loadout.JABO_LIGHT: [["hardpoint_wing_L", &"bomb50"], ["hardpoint_wing_R", &"bomb50"]],
	Loadout.JABO_HEAVY: [["hardpoint_center", &"bomb250"]],
}
const ORDNANCE_DIR := "res://weapons/ordnance/data/"

## Belegung geändert (Laden, Abwurf, Notabwurf, Reset).
signal changed
## Eine Last hat die Aufhängung verlassen (Server; OrdnanceSystem übernimmt).
signal released(hardpoint: int, def: OrdnanceDef)

var aircraft: Node3D
var hardpoint_names: PackedStringArray = []
var hardpoint_positions: PackedVector3Array = []
var hardpoint_max_kg: PackedFloat32Array = []
## Je Aufhängung: OrdnanceDef oder null.
var slots: Array = []
## Je Aufhängung: Träger montiert (bleibt nach dem Abwurf, Masse rack_mass_kg).
var racks: Array = []
## Zünder scharf (LoadOrdnanceJob, Stufe Authentisch: vergessen = Blindgänger).
var armed := PackedByteArray()


func _init(a: Node3D = null) -> void:
	aircraft = a
	var d = a.get("data") if a != null else null
	if d != null:
		setup(AircraftMarkers.load_for(d))


func setup(m: AircraftMarkers) -> void:
	hardpoint_names = m.hardpoint_names if m != null else PackedStringArray()
	hardpoint_positions = m.hardpoint_positions if m != null else PackedVector3Array()
	hardpoint_max_kg = m.hardpoint_max_kg if m != null else PackedFloat32Array()
	slots.resize(hardpoint_names.size())
	slots.fill(null)
	racks.resize(hardpoint_names.size())
	racks.fill(null)
	armed.resize(hardpoint_names.size())
	armed.fill(0)


func hardpoint_index(name: String) -> int:
	return hardpoint_names.find(name)


static func ordnance(id: StringName) -> OrdnanceDef:
	var p := ORDNANCE_DIR + String(id) + ".tres"
	return load(p) as OrdnanceDef if ResourceLoader.exists(p) else null


## Last einhängen (nur Server). false: Aufhängung belegt, zu schwer oder kein Server.
func mount(hp_index: int, def: OrdnanceDef, arm := true) -> bool:
	if not Authority.is_server() or def == null or hp_index < 0 or hp_index >= slots.size():
		return false
	if slots[hp_index] != null or def.mass_kg > hardpoint_max_kg[hp_index] + 0.01:
		return false
	slots[hp_index] = def
	racks[hp_index] = def
	armed[hp_index] = 1 if arm else 0
	changed.emit()
	return true


## Last abnehmen (Umrüsten am Boden, nur Server). Rückgabe: die Last (zurück ins Lager) oder null.
func unmount(hp_index: int) -> OrdnanceDef:
	if not Authority.is_server() or hp_index < 0 or hp_index >= slots.size() or slots[hp_index] == null:
		return null
	var d: OrdnanceDef = slots[hp_index]
	slots[hp_index] = null
	armed[hp_index] = 0
	changed.emit()
	return d


## Träger abbauen (Ausrüstung „Jäger“): Masse und Widerstand der Träger entfallen.
func clear_racks() -> void:
	if not Authority.is_server():
		return
	for i in racks.size():
		if slots[i] == null:
			racks[i] = null
	changed.emit()


func count() -> int:
	var n := 0
	for s in slots:
		if s != null:
			n += 1
	return n


func is_empty() -> bool:
	return count() == 0


## Masse aller Lasten und Träger (kg).
func stores_mass_kg() -> float:
	var m := 0.0
	for i in slots.size():
		if slots[i] != null:
			m += (slots[i] as OrdnanceDef).mass_kg
		if racks[i] != null:
			m += (racks[i] as OrdnanceDef).rack_mass_kg
	return m


## Paket A3 (Hook für I, Aircraft._current_inertia): Trägheitszuwachs der Außenlasten und Träger
## je Achse (kg·m², Punktmassen an den Aufhängungen, Schwerpunkt = Ursprung). Leer = 0.
func stores_inertia() -> Vector3:
	var di := Vector3.ZERO
	for i in slots.size():
		var m := 0.0
		if slots[i] != null:
			m += (slots[i] as OrdnanceDef).mass_kg
		if racks[i] != null:
			m += (racks[i] as OrdnanceDef).rack_mass_kg
		if m <= 0.0:
			continue
		var p := hardpoint_positions[i]
		di += m * Vector3(p.y * p.y + p.z * p.z, p.x * p.x + p.z * p.z, p.x * p.x + p.y * p.y)
	return di


## Zusatzwiderstand Cd·A (m²) aller hängenden Lasten.
func stores_drag_area() -> float:
	var a := 0.0
	for s in slots:
		if s != null:
			a += (s as OrdnanceDef).drag_area
	return a


## Welche Aufhängungen gehen beim nächsten Druck auf die Sekundärwaffe? Flügel paarweise
## (symmetrisch), danach Rumpf einzeln. Leer = nichts mehr dran.
func next_release() -> PackedInt32Array:
	var out := PackedInt32Array()
	var wl := hardpoint_index("hardpoint_wing_L")
	var wr := hardpoint_index("hardpoint_wing_R")
	for i in [wl, wr]:
		if i >= 0 and slots[i] != null:
			out.append(i)
	if out.is_empty():
		for i in slots.size():
			if slots[i] != null:
				out.append(i)
				break
	return out


## Abwurf (nur Server): nimmt die Lasten aus next_release() ab und meldet released().
## Rückgabe: [{hardpoint, def, local_pos, armed}] für OrdnanceSystem.release().
func release_next() -> Array:
	var out := []
	if not Authority.is_server():
		return out
	for i in next_release():
		var d: OrdnanceDef = slots[i]
		slots[i] = null
		out.append({hardpoint = i, def = d, local_pos = hardpoint_positions[i], armed = armed[i] != 0})
		armed[i] = 0
		released.emit(i, d)
	if not out.is_empty():
		changed.emit()
	return out


## Sekundärabzug (WeaponSystem.trigger_changed): release_next() an OrdnanceSystem.release_from().
## Paket A3: am Boden (Rollen, Abstellen) kein Abwurf – Sicherung gegen versehentliches Auslösen.
func on_trigger(group: int, pressed: bool) -> void:
	if group != WeaponSystem.Group.SECONDARY or not pressed or is_empty() or not Authority.is_server():
		return
	if OrdnanceSystem.current == null:
		return
	if aircraft != null and aircraft.has_method("seat_on_ground") and aircraft.seat_on_ground():
		return
	for r in release_next():
		OrdnanceSystem.current.release_from(aircraft, r.def, r.local_pos, r.armed)


## [Last je Aufhängung (-1 leer, 0 bomb50, 1 bomb250) …, Träger je Aufhängung (gleiche Codes) …,
##  Scharf-Bits]
func to_array() -> PackedInt32Array:
	var a := PackedInt32Array()
	var arm_bits := 0
	for i in slots.size():
		a.append(_ord_index(slots[i]))
	for i in racks.size():
		a.append(_ord_index(racks[i]))
		if armed[i] != 0:
			arm_bits |= 1 << i
	a.append(arm_bits)
	return a


func from_array(a: PackedInt32Array) -> void:
	var n := slots.size()
	if a.size() < 2 * n + 1:
		push_error("StoresState.from_array: zu kurz")
		return
	for i in n:
		slots[i] = _ord_from(a[i])
		racks[i] = _ord_from(a[n + i])
		armed[i] = 1 if a[2 * n] & (1 << i) else 0
	changed.emit()


const _ORD_IDS: Array[StringName] = [&"bomb50", &"bomb250"]


static func _ord_index(d) -> int:
	return _ORD_IDS.find((d as OrdnanceDef).id) if d != null else -1


static func _ord_from(i: int) -> OrdnanceDef:
	return ordnance(_ORD_IDS[i]) if i >= 0 and i < _ORD_IDS.size() else null
