class_name HangarGeometry
extends RefCounted
## M4.9 (PO 25.12.2026, Flugzeuge in den Hallen): Grundriss-Prüfung für Maschinen an und in den Hallen (headless,
## ohne Physik-Abfragen). Die Maschine ist eine Handvoll Rechtecke im Flugzeug-System (Tragfläche, Rumpf, Leitwerk,
## Luftschraube; x rechts, z nach hinten), die Halle (hangar.glb, AirfieldOps.HANGAR_*) eine Wand rundum mit Toröffnung
## |x| < HANGAR_DOOR_HALF_W vorn. Ein Punkt der Maschine darf innen, draußen oder im Tor liegen – nie in einer Wand.
## Dazu Überlappung mit anderen Maschinen (gleiche Rechtecke). Genutzt von HangarService (Schlepp-Pfade, Prüfung beim
## Schieben von Hand) und den Tests (kein Durchclippen).

## Rechtecke [x0, x1, z0, z1] (Flugzeug-lokal, Meter; Jäger T1: Spannweite 10,7 m, Länge ≈ 8,8 m).
const RECTS := [[-5.35, 5.35, -0.5, 1.7], [-0.55, 0.55, -2.9, 5.5], [-1.9, 1.9, 4.7, 5.9], [-1.5, 1.5, -3.0, -2.8]]
const STEP := 0.25
## Wandflächen der Halle (Hallen-lokal): Innenmaß und Außenmaß mit etwas Luft.
const INNER_X := AirfieldOps.HANGAR_HALF_W - 0.4
const INNER_Z := AirfieldOps.HANGAR_BACK_Z - 0.4
const OUTER_X := AirfieldOps.HANGAR_HALF_W + 0.35
const OUTER_Z := AirfieldOps.HANGAR_BACK_Z + 0.4
const DOOR_X := AirfieldOps.HANGAR_DOOR_HALF_W - 0.1


## Punkte des Grundrisses einer Maschine (Welt-XZ als Vector2) für Lage pos (Welt) und Nasenrichtung nose.
static func points(pos: Vector3, nose: Vector3, step := STEP) -> PackedVector2Array:
	var h := Vector2(nose.x, nose.z).normalized()
	var r := Vector2(-h.y, h.x)            # rechts von der Nase (Draufsicht, y = Welt-z)
	var back := -h
	var out := PackedVector2Array()
	var o := Vector2(pos.x, pos.z)
	for rc in RECTS:
		var nx := maxi(2, int((rc[1] - rc[0]) / step) + 1)
		var nz := maxi(2, int((rc[3] - rc[2]) / step) + 1)
		for i in nx:
			var lx: float = lerpf(rc[0], rc[1], float(i) / (nx - 1))
			for j in nz:
				var lz: float = lerpf(rc[2], rc[3], float(j) / (nz - 1))
				out.append(o + r * lx + back * lz)
	return out


## Liegt ein Welt-Punkt (XZ) in einer Wand der Halle hall_xf (globale Transform des Hallenmodells)?
static func in_wall(hall_inv: Transform3D, p: Vector2) -> bool:
	var l := hall_inv * Vector3(p.x, 0.0, p.y)
	var ax := absf(l.x)
	if ax > OUTER_X or l.z > OUTER_Z or l.z < -OUTER_Z:
		return false                          # draußen
	if ax <= INNER_X and absf(l.z) <= INNER_Z:
		return false                          # innen
	if ax <= DOOR_X and l.z < -INNER_Z:
		return false                          # im Tor
	return true


## Anzahl Grundriss-Punkte in Wänden der Hallen halls (Array[Transform3D] globaler Hallen-Lagen).
static func wall_hits(pos: Vector3, nose: Vector3, halls: Array, step := STEP) -> int:
	var n := 0
	var invs := []
	for xf: Transform3D in halls:
		if Vector2(xf.origin.x - pos.x, xf.origin.z - pos.z).length() < 30.0:
			invs.append(xf.affine_inverse())
	if invs.is_empty():
		return 0
	for p in points(pos, nose, step):
		for inv: Transform3D in invs:
			if in_wall(inv, p):
				n += 1
				break
	return n


## Punkt p (Welt-XZ) im Grundriss einer anderen Maschine (Lage pos/nose), mit Rand margin?
static func inside_aircraft(p: Vector2, pos: Vector3, nose: Vector3, margin := 0.15) -> bool:
	var h := Vector2(nose.x, nose.z).normalized()
	var r := Vector2(-h.y, h.x)
	var d := p - Vector2(pos.x, pos.z)
	var lx := d.dot(r)
	var lz := -d.dot(h)
	for rc in RECTS:
		if lx >= rc[0] - margin and lx <= rc[1] + margin and lz >= rc[2] - margin and lz <= rc[3] + margin:
			return true
	return false


## Überlappen sich zwei Maschinen (Grundriss)? Grob vorab über den Abstand.
static func aircraft_overlap(pos_a: Vector3, nose_a: Vector3, pos_b: Vector3, nose_b: Vector3, step := 0.5) -> bool:
	if Vector2(pos_a.x - pos_b.x, pos_a.z - pos_b.z).length() > 14.0:
		return false
	for p in points(pos_a, nose_a, step):
		if inside_aircraft(p, pos_b, nose_b):
			return true
	return false


## Liegt der Ursprung (Hauptfahrwerk) einer Maschine in der Halle (inkl. Torschwelle)?
static func origin_in_hall(hall_xf: Transform3D, pos: Vector3) -> bool:
	var l := hall_xf.affine_inverse() * pos
	return absf(l.x) <= OUTER_X and l.z <= OUTER_Z and l.z >= -OUTER_Z
