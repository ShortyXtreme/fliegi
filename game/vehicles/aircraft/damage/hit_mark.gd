class_name HitMark
extends RefCounted
## Schadensmodell P5/P7: sichtbare Spur eines Geschosstreffers am Flugzeug (Ein- und Austrittsloch).
## Der Server erzeugt sie in DamageModel.apply_projectile (Signal hit_mark), die Darstellung
## (HoleSkin) stanzt daraus Löcher; im Netz geht sie als kleines Ereignis (16 Byte, unzuverlässig
## genügt: ein verlorenes Loch ist kosmetisch) an die Clients (§4.9 HitEvent).
## Koordinaten im Flugzeug-System (Nase −Z, Ursprung Schwerpunkt).

enum Kind { KINETIC, BLAST, INCENDIARY }

## Bauteil-Index (DamageLayout.parts), -1 = unbekannt.
var part := -1
## Eintrittspunkt (Trefferbox) und Flugrichtung des Geschosses, lokal.
var entry := Vector3.ZERO
var dir := Vector3.BACK
## Lochradien (m); r_out = 0: kein Austritt (Geschoss steckt/zerlegt).
var r_in := 0.005
var r_out := 0.0
var kind: int = Kind.KINETIC
## Zufall für die Lochform (Zacken, Fetzen).
var seed := 0


static func make(p_part: int, p_entry: Vector3, p_dir: Vector3, p_r_in: float, p_r_out: float,
		p_kind: int, p_seed: int) -> HitMark:
	var m := HitMark.new()
	m.part = p_part
	m.entry = p_entry
	m.dir = p_dir.normalized() if p_dir.length() > 1e-6 else Vector3.BACK
	m.r_in = p_r_in
	m.r_out = p_r_out
	m.kind = p_kind
	m.seed = p_seed & 0xffff
	return m


## Radius (m) eines Lochs der Fläche a (m²).
static func radius_of(area: float) -> float:
	return sqrt(maxf(area, 0.0) / PI)


## 16 Byte: Teil u8, Ort 3 × i16 (mm, ±32 m), Richtung Oktaeder 2 × i8, Radien 2 × u8 (2 mm),
## Art u8, Seed u16, Reserve 3 Byte (Ausrichtung).
func to_bytes() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(16)
	b.encode_u8(0, clampi(part + 1, 0, 255))
	for k in 3:
		b.encode_s16(1 + k * 2, clampi(roundi(entry[k] * 1000.0), -32767, 32767))
	var o := _oct_encode(dir)
	b.encode_s8(7, clampi(roundi(o.x * 127.0), -127, 127))
	b.encode_s8(8, clampi(roundi(o.y * 127.0), -127, 127))
	b.encode_u8(9, clampi(roundi(r_in * 500.0), 0, 255))
	b.encode_u8(10, clampi(roundi(r_out * 500.0), 0, 255))
	b.encode_u8(11, kind)
	b.encode_u16(12, seed & 0xffff)
	return b


static func from_bytes(b: PackedByteArray) -> HitMark:
	var m := HitMark.new()
	if b.size() < 14:
		return m
	m.part = b.decode_u8(0) - 1
	m.entry = Vector3(b.decode_s16(1), b.decode_s16(3), b.decode_s16(5)) * 0.001
	m.dir = _oct_decode(Vector2(b.decode_s8(7), b.decode_s8(8)) / 127.0)
	m.r_in = b.decode_u8(9) / 500.0
	m.r_out = b.decode_u8(10) / 500.0
	m.kind = b.decode_u8(11)
	m.seed = b.decode_u16(12)
	return m


## Oktaeder-Kodierung einer Einheitsrichtung (2 Werte in −1..1).
static func _oct_encode(n: Vector3) -> Vector2:
	var s := absf(n.x) + absf(n.y) + absf(n.z)
	var p := Vector2(n.x, n.y) / maxf(s, 1e-6)
	if n.z < 0.0:
		p = Vector2((1.0 - absf(p.y)) * signf(p.x if p.x != 0.0 else 1.0),
				(1.0 - absf(p.x)) * signf(p.y if p.y != 0.0 else 1.0))
	return p


static func _oct_decode(e: Vector2) -> Vector3:
	var v := Vector3(e.x, e.y, 1.0 - absf(e.x) - absf(e.y))
	if v.z < 0.0:
		var x := (1.0 - absf(v.y)) * signf(v.x if v.x != 0.0 else 1.0)
		var y := (1.0 - absf(v.x)) * signf(v.y if v.y != 0.0 else 1.0)
		v.x = x
		v.y = y
	return v.normalized()
