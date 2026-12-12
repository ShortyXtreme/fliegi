class_name DamageNet
extends Node
## Schadensmodell P7 (docs/recherche_schadensmodell.md §4.9, docs/architektur.md „Netzwerk“):
## Server-autoritativer Schadenszustand fürs Netz, ohne eigenen Transport (der kommt mit
## NetBootstrap; bis dahin hängen Tests/Werkzeuge die Signale direkt an einen Client).
##   - Zustand (zuverlässig, nur bei Änderung, höchstens STATE_HZ): Zonen-, Bauteil- und System-HP
##     als u8, Abtrenn-Bits, Lecks, Brand-Bits, Pilot/Ausgang ≈ 80 Byte (encode_state/apply_state).
##     Neue Abtrenn-Bits lösen auf dem Client dieselbe Abtrennung aus (AircraftBreakup liest part_off).
##   - Treffer-Spur (HitMark, 16 Byte, unzuverlässig genügt): Löcher an denselben Stellen.
##   - Spätes Beitreten: late_join_payload() = Zustand + die letzten MARK_HISTORY Spuren.
## Offline ist der Server lokal (Authority): dann sendet der Knoten nur, wenn jemand zuhört.

signal state_out(entity_id: int, data: PackedByteArray)
signal mark_out(entity_id: int, data: PackedByteArray)

const STATE_HZ := 10.0
const MARK_HISTORY := 64
const VERSION := 1

var damage: DamageModel
var aircraft: Node
var _last := PackedByteArray()
var _t := 0.0
var _marks: Array[PackedByteArray] = []


func setup(dm: DamageModel, ac: Node) -> void:
	name = "DamageNet"
	damage = dm
	aircraft = ac
	dm.hit_mark.connect(_on_mark)
	dm.was_reset.connect(func(): _marks.clear(); _last = PackedByteArray())


func entity_id() -> int:
	var e = aircraft.get("entity_id") if aircraft != null else null
	return e if e is int else 0


func _on_mark(m: HitMark) -> void:
	var b := m.to_bytes()
	_marks.append(b)
	if _marks.size() > MARK_HISTORY:
		_marks.pop_front()
	mark_out.emit(entity_id(), b)


func _physics_process(dt: float) -> void:
	if damage == null or not Authority.is_server():
		return
	_t += dt
	if _t < 1.0 / STATE_HZ:
		return
	_t = 0.0
	flush()


## Zustand senden, falls er sich geändert hat (true = gesendet).
func flush() -> bool:
	var b := encode_state(damage)
	if b == _last:
		return false
	_last = b
	state_out.emit(entity_id(), b)
	return true


## Zustand und Spur-Verlauf für einen spät beitretenden Client.
func late_join_payload() -> Array:
	return [encode_state(damage), _marks.duplicate()]


## Client: Nachholpaket anwenden (Zustand, dann Löcher über HoleSkin, falls vorhanden).
static func apply_late_join(dm: DamageModel, payload: Array, holes: HoleSkin = null) -> void:
	apply_state(dm, payload[0])
	if holes != null:
		for b in payload[1]:
			holes.add_mark(HitMark.from_bytes(b))


# --- Kodierung -------------------------------------------------------------------

static func _u8(f: float) -> int:
	return clampi(roundi(clampf(f, 0.0, 1.0) * 255.0), 0, 255)


## Kompakter Zustand: [Version, Zonen-HP u8 ×7, Teile Haut u8 ×n, Holm u8 ×n, Abtrenn-Bits u32,
## Systeme u8 ×14, Kühlmittel u8, Kühlmittelleck u8 (cl/s), Öl u8, Ölleck u8 (cl/s), Brand-Bits u8,
## Pilot u8, Ausgang u8, zerstört/Ursache u8, Motor fest u8, Klemm-Bits u16 + Klemmwerte i8].
static func encode_state(dm: DamageModel) -> PackedByteArray:
	var b := PackedByteArray()
	b.append(VERSION)
	for z in DamageModel.Zone.COUNT:
		b.append(_u8(dm.hp_fraction(z)))
	var n := dm.layout.parts.size()
	var off := 0
	for p in n:
		b.append(_u8(dm.part_skin[p]))
	for p in n:
		b.append(_u8(dm.spar_fraction(p)))
		if dm.part_off[p] != 0:
			off |= 1 << p
	var o := b.size()
	b.resize(o + 4)
	b.encode_u32(o, off)
	for k in DamageLayout.Sys.COUNT:
		var mx := dm.layout.systems[k].hp if k < dm.layout.systems.size() else 1.0
		b.append(_u8(dm.sys_hp[k] / maxf(mx, 1e-3)) if mx > 0.0 else 255)
	b.append(_u8(dm.coolant_fraction()))
	b.append(clampi(roundi(dm.coolant_leak * 100.0), 0, 255))
	b.append(_u8(dm.oil_fraction()))
	b.append(clampi(roundi(dm.oil_leak * 100.0), 0, 255))
	var fire := 0
	for z in DamageModel.Zone.COUNT:
		if dm.fire_time[z] >= 0.0:
			fire |= 1 << z
	b.append(fire)
	b.append(dm.pilot_state)
	b.append(dm.outcome)
	b.append((1 if dm.is_destroyed else 0) | (dm.destroy_cause << 1))
	b.append(1 if dm.engine_dead else 0)
	var stuck := 0
	var st := dm.modifiers.stuck
	for i in mini(st.size(), 16):
		if st[i] != 0:
			stuck |= 1 << i
	o = b.size()
	b.resize(o + 2)
	b.encode_u16(o, stuck)
	for i in mini(st.size(), 16):
		if st[i] != 0:
			b.append(clampi(roundi(dm.modifiers.stuck_value[i] * 127.0), -127, 127) & 0xff)
	return b


## Client: Zustand übernehmen. Neue Abtrennungen melden (part_detached), Modifier neu rechnen.
static func apply_state(dm: DamageModel, b: PackedByteArray) -> void:
	if b.is_empty() or b[0] != VERSION:
		return
	var i := 1
	for z in DamageModel.Zone.COUNT:
		dm.hp[z] = b[i] / 255.0 * dm.hp_max[z]
		i += 1
	var n := dm.layout.parts.size()
	for p in n:
		dm.part_skin[p] = b[i] / 255.0
		i += 1
	for p in n:
		dm.part_spar[p] = b[i] / 255.0 * dm.layout.parts[p].spar_hp
		i += 1
	var off := b.decode_u32(i)
	i += 4
	for p in n:
		var now := 1 if off & (1 << p) else 0
		if now != dm.part_off[p]:
			dm.part_off[p] = now
			if now != 0:
				dm.part_detached.emit(dm.layout.parts[p].id)
	for k in DamageLayout.Sys.COUNT:
		var mx := dm.layout.systems[k].hp
		if mx > 0.0:
			dm.sys_hp[k] = b[i] / 255.0 * mx
		i += 1
	dm.coolant = b[i] / 255.0 * dm.profile.coolant_l
	dm.coolant_leak = b[i + 1] / 100.0
	dm.oil = b[i + 2] / 255.0 * dm.profile.oil_l
	dm.oil_leak = b[i + 3] / 100.0
	var fire := b[i + 4]
	for z in DamageModel.Zone.COUNT:
		var burning := fire & (1 << z) != 0
		if burning and dm.fire_time[z] < 0.0:
			dm.fire_time[z] = 0.0
		elif not burning:
			dm.fire_time[z] = -1.0
	dm.pilot_state = b[i + 5]
	dm.outcome = b[i + 6]
	dm.is_destroyed = b[i + 7] & 1 != 0
	dm.destroy_cause = b[i + 7] >> 1
	dm.engine_dead = b[i + 8] != 0
	i += 9
	var stuck := b.decode_u16(i)
	i += 2
	var st := dm.modifiers.stuck
	for s in mini(st.size(), 16):
		if stuck & (1 << s):
			var v := b[i] if b[i] < 128 else b[i] - 256
			dm.modifiers.set_stuck(s, v / 127.0)
			i += 1
		elif st[s] != 0:
			st[s] = 0
	dm._apply_modifiers()
