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


# --- Bodenfahrzeuge (M4.11, Prüfung 31.12. S4) -------------------------------------------------------------------
## Tank-/Munitionswagen (GroundVehicle in GroundNav.movers) und Schlepper (TowTug.all_tugs) als Rechtecke im Grundriss:
## [Mitte (Vector2, Welt-XZ), Vorn (Vector2), halbe Breite, halbe Länge]. Schleppen, Schieben von Hand und die Wahl
## freier Abstellplätze prüfen damit auch gegen Fahrzeuge (vorher nur gegen Flugzeuge – „Flieger im Munitionswagen“).

static func vehicle_rects(exclude: Array = []) -> Array:
	var out := []
	for m in GroundNav.movers:
		if m is GroundVehicle and is_instance_valid(m) and m.is_inside_tree() and not exclude.has(m):
			var v := m as GroundVehicle
			out.append(_rect(v.global_transform, Vector3.ZERO, maxf(v.body_radius, 1.12), v.body_length * 0.5))
	for t in TowTug.all_tugs:
		if is_instance_valid(t) and (t as Node3D).is_inside_tree() and not exclude.has(t):
			out.append(_rect((t as Node3D).global_transform, Vector3(0, 0, 0.05), TowTug.SIZE.x * 0.5, TowTug.SIZE.z * 0.5))
	return out


static func _rect(xf: Transform3D, c: Vector3, hw: float, hl: float) -> Array:
	var p := xf * c
	var f := -xf.basis.z
	var fv := Vector2(f.x, f.z)
	fv = fv.normalized() if fv.length() > 1e-4 else Vector2(0, -1)
	return [Vector2(p.x, p.z), fv, hw, hl]


## Punkt p (Welt-XZ) im Fahrzeug-Rechteck r (mit Rand margin)?
static func in_vehicle(p: Vector2, r: Array, margin := 0.3) -> bool:
	var d: Vector2 = p - (r[0] as Vector2)
	var f: Vector2 = r[1]
	var side := Vector2(-f.y, f.x)
	return absf(d.dot(f)) <= float(r[3]) + margin and absf(d.dot(side)) <= float(r[2]) + margin


## Berührt der Grundriss einer Maschine (Lage pos/nose) ein Fahrzeug aus rects (Rand margin)?
static func aircraft_vehicle_hit(pos: Vector3, nose: Vector3, rects: Array, margin := 0.3, step := 0.5) -> bool:
	var near := []
	var o := Vector2(pos.x, pos.z)
	for r in rects:
		if ((r[0] as Vector2) - o).length() < 8.0 + float(r[3]) + margin:
			near.append(r)
	if near.is_empty():
		return false
	for p in points(pos, nose, step):
		for r in near:
			if in_vehicle(p, r, margin):
				return true
	return false
