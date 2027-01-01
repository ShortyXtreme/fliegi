class_name AircraftContact
extends Node3D
## Grafik „Ambient Occlusion“: Kontaktschatten unter einem Flugzeug am Boden – Fleck unter jedem Rad, weiche
## Flecken unter Rumpf und Flügeln. Bodenhöhe aus der Radunterkante (gilt auch auf dem Hallenboden), in der Luft
## aus. Nur Darstellung: liest Lage und Netze, ändert nichts.

## Radunterkante höchstens so weit über dem Boden (m): darüber blendet der Fleck aus.
const LIFT_FULL := 0.15
const LIFT_NONE := 1.2
const MAX_DISTANCE := 150.0
## Über dem Gelände: Hallenboden und Vorfeld liegen sichtbar bis 7,5 cm höher als das Gelände, auf dem die
## Räder rechnen – darunter wäre der Fleck dort unsichtbar.
const Y := ContactShadow.FLOOR_CLEARANCE

var aircraft: Node3D
var _wheels: Array = []     # [MeshInstance3D, Fleck]
var _body: MeshInstance3D
var _wings: MeshInstance3D


func setup(ac: Node3D, model_root: Node3D) -> void:
	aircraft = ac
	name = "Kontaktschatten_Flugzeug"
	top_level = true
	for n in model_root.find_children("wheel_*", "MeshInstance3D", true, false):
		var b := ContactShadow.blob(self, Vector2(1.1, 1.4) if String(n.name).contains("main") else Vector2(0.45, 0.55),
				Vector3.ZERO, 0.72, ContactShadow.Shape.ELLIPSE)
		_wheels.append([n, b])
	_body = ContactShadow.blob(self, Vector2(2.4, 8.5), Vector3.ZERO, 0.36, ContactShadow.Shape.ELLIPSE)
	_wings = ContactShadow.blob(self, Vector2(11.5, 2.8), Vector3.ZERO, 0.28, ContactShadow.Shape.ELLIPSE)


func _process(_dt: float) -> void:
	update()


func update() -> void:
	if aircraft == null or not is_inside_tree() or _wheels.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	var pos := aircraft.global_position
	if not ContactShadow.on or (cam != null and cam.global_position.distance_to(pos) > MAX_DISTANCE):
		visible = false
		return
	# tiefste Radunterkante = Aufstandsfläche
	var bottoms: Array = []
	var ground := INF
	for w in _wheels:
		var mi := w[0] as MeshInstance3D
		var bb := mi.global_transform * mi.get_aabb()
		var c := bb.get_center()
		bottoms.append(Vector3(c.x, bb.position.y, c.z))
		if mi.is_visible_in_tree():
			ground = minf(ground, bb.position.y)
	var terrain := WorldGround.height_at(pos.x, pos.z)
	# Bauchlandung/Fahrwerk ein: Rumpfunterseite statt Räder
	ground = minf(ground, maxf(terrain, pos.y - 1.9))
	ground = maxf(ground, terrain)   # Federung: Räder dürfen optisch etwas einsinken
	var lift := ground - terrain
	var k := 1.0 - smoothstep(LIFT_FULL, LIFT_NONE, lift)
	visible = k > 0.01
	if not visible:
		return
	var fwd := -aircraft.global_basis.z
	var flat := Basis(Vector3.UP, atan2(-fwd.x, -fwd.z))
	for i in _wheels.size():
		var b: MeshInstance3D = _wheels[i][1]
		var p: Vector3 = bottoms[i]
		# Fleck schrumpft und verschwindet, wenn das Rad abhebt (Heck angehoben, Einfahren)
		var up := clampf((p.y - ground) / 0.35, 0.0, 1.0)
		b.visible = up < 0.99 and (_wheels[i][0] as MeshInstance3D).is_visible_in_tree()
		b.global_transform = Transform3D(flat.scaled_local(Vector3.ONE * (1.0 - 0.6 * up) * k),
				Vector3(p.x, ground + Y + 0.004, p.z))
	var at := Vector3(pos.x, ground + Y, pos.z)
	_body.global_transform = Transform3D(flat.scaled_local(Vector3.ONE * k), at - fwd.slide(Vector3.UP) * 1.4)
	_wings.global_transform = Transform3D(flat.scaled_local(Vector3.ONE * k), at - fwd.slide(Vector3.UP) * 0.3)
