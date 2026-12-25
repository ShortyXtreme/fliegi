class_name TowTug
extends Node3D
## M4.9: Schlepper des Platzes (kleiner Zugwagen der späten 1930er, im Code gebaut) – fährt zur Maschine, zieht sie am
## Seil (Hinausschleppen) bzw. schiebt sie (Hineinschleppen) und fährt zurück an seinen Stellplatz neben der ersten
## Halle. Nur Darstellung (keine Kollision); die Maschine bewegt HangarService auf dem geprüften Weg.

enum State { PARKED, TO_HOOK, TOWING, RETURNING }

var state := State.PARKED
var home := Vector3.ZERO
var _way: Array = []
var rope: MeshInstance3D
var _rope_to: Node3D = null
var driver: DeskFigure = null


func _ready() -> void:
	var paint := HallProps.mat("schlepper", Color(0.30, 0.34, 0.24), 0.7, 0.2)
	var iron := HallProps.mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6)
	var tyre := HallProps.mat("reifen", Color(0.06, 0.06, 0.06), 0.9)
	HallProps.box(self, Vector3(1.3, 0.7, 1.6), paint, Vector3(0, 0.75, -0.6), Vector3.ZERO, true)     # Motorhaube vorn (−Z)
	HallProps.box(self, Vector3(1.4, 0.15, 2.8), iron, Vector3(0, 0.42, 0.0), Vector3.ZERO, true)       # Rahmen
	HallProps.box(self, Vector3(0.5, 0.12, 0.45), HallProps.mat("leder", Color(0.30, 0.20, 0.12), 0.7), Vector3(0, 0.95, 0.75))
	HallProps.box(self, Vector3(0.5, 0.5, 0.08), HallProps.mat("leder", Color(0.30, 0.20, 0.12), 0.7), Vector3(0, 1.2, 1.0))
	HallProps.cyl(self, 0.18, 0.18, 0.04, iron, Vector3(0, 1.25, 0.25), Vector3(-0.9, 0, 0))            # Lenkrad
	HallProps.cyl(self, 0.06, 0.06, 0.9, iron, Vector3(0.45, 1.4, -0.9))                                  # Auspuff
	for w in [[-0.75, -0.9, 0.36], [0.75, -0.9, 0.36], [-0.8, 0.9, 0.48], [0.8, 0.9, 0.48]]:
		HallProps.cyl(self, w[2], w[2], 0.3, tyre, Vector3(w[0], w[2], w[1]), Vector3(0, 0, PI * 0.5))
	HallProps.box(self, Vector3(0.12, 0.12, 0.5), iron, Vector3(0, 0.45, 1.55))                          # Zughaken hinten
	var m := MeshInstance3D.new()
	m.name = "Seil"
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = 0.02
	c.height = 1.0
	c.radial_segments = 6
	m.mesh = c
	m.material_override = HallProps.mat("seil", Color(0.45, 0.38, 0.25), 0.9)
	m.top_level = true
	m.visible = false
	add_child(m)
	rope = m
	driver = DeskFigure.new()
	driver.name = "Fahrer"
	add_child(driver)
	driver.position = Vector3(0, 0.45, 0.72)


func busy() -> bool:
	return state == State.TO_HOOK or state == State.TOWING


func arrived() -> bool:
	return state == State.TOWING or (state == State.TO_HOOK and _way.is_empty())


func park() -> void:
	state = State.PARKED
	_place_at(home, Vector3(1, 0, 0))


## Zur Maschine fahren: Wegpunkte (letzter = Haken vor der Nase).
func go_to(points: Array) -> void:
	_way = points.duplicate()
	state = State.TO_HOOK


func go_home() -> void:
	_way = [home]
	state = State.RETURNING


## Während des Schleppens: Lage vorgeben (Position, Fahrtrichtung) und Seil zur Maschine.
func hold_at(p: Vector3, dir: Vector3, a: Node3D) -> void:
	state = State.TOWING
	_way.clear()
	_place_at(p, dir)
	_rope_to = a
	_update_rope()


func release_rope() -> void:
	_rope_to = null
	if rope != null:
		rope.visible = false


func tick(dt: float) -> void:
	if state == State.TOWING:
		_update_rope()
		return
	if _way.is_empty():
		if state == State.RETURNING:
			park()
		return
	var to: Vector3 = _way[0]
	var cur := Vector3(global_position.x, 0, global_position.z)
	var d := Vector3(to.x, 0, to.z) - cur
	var step := HangarService.TUG_SPEED * dt
	if d.length() <= step:
		_place_at(to, d if d.length() > 0.05 else -global_transform.basis.z)
		_way.pop_front()
	else:
		_place_at(cur + d.normalized() * step, d)



func _place_at(p: Vector3, dir: Vector3) -> void:
	var g := Vector3(p.x, WorldGround.height_at(p.x, p.z), p.z)
	var f := Vector3(dir.x, 0, dir.z)
	if f.length() < 1e-4:
		f = Vector3.FORWARD
	if is_inside_tree():
		global_transform = Transform3D(Basis.looking_at(f.normalized(), Vector3.UP), g)
	else:
		transform = Transform3D(Basis.looking_at(f.normalized(), Vector3.UP), g)


func _update_rope() -> void:
	if rope == null or _rope_to == null or not is_instance_valid(_rope_to) or not is_inside_tree():
		if rope != null:
			rope.visible = false
		return
	var a := global_transform * Vector3(0, 0.45, 1.75)
	var b := _rope_to.global_transform * Vector3(0, -0.75, -0.6)
	var d := b - a
	if d.length() < 0.1:
		rope.visible = false
		return
	rope.visible = true
	var up := d.normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
	var fwd := side.cross(up).normalized()
	rope.global_transform = Transform3D(Basis(side, up * d.length(), fwd), (a + b) * 0.5)
