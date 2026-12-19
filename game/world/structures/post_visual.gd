class_name PostVisual
extends Node3D
## M4.2: Beobachtungsposten (IntelService.posts) als kleine Sandsack-Stellung mit Fernglas-Dreibein,
## damit man ihn im Tiefflug finden und bekämpfen kann. Außer Gefecht: eingesunken, dunkel.
## Platzhalter aus Boxen wie StructureVisual (keine Gelände-/Himmel-Shader).

var target_id := 0
var down := false
var _ring: Node3D


static func create(id: int, pos: Vector3, yaw: float) -> PostVisual:
	var v := PostVisual.new()
	v.target_id = id
	v.name = "Post_%d" % id
	v.position = Vector3(pos.x, WorldGround.height_at(pos.x, pos.z), pos.z)
	v.rotation.y = yaw
	return v


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ring = Node3D.new()
	add_child(_ring)
	var sand := Color(0.55, 0.50, 0.36)
	for i in 10:
		var a := TAU * i / 10.0
		if i == 7:
			continue    # Zugang
		var b := _box(Vector3(1.3, 0.7, 0.6), Vector3(cos(a) * 2.1, 0.35, sin(a) * 2.1), sand)
		b.rotation.y = -a + PI * 0.5
	var wood := Color(0.30, 0.22, 0.14)
	for i in 3:
		var a := TAU * i / 3.0
		var leg := _box(Vector3(0.08, 1.5, 0.08), Vector3(cos(a) * 0.3, 0.7, sin(a) * 0.3), wood)
		leg.rotation = Vector3(sin(a) * 0.2, 0.0, -cos(a) * 0.2)
	_box(Vector3(0.5, 0.18, 0.18), Vector3(0, 1.5, 0), Color(0.12, 0.12, 0.12))
	refresh()


func set_down(on: bool) -> void:
	if down == on:
		return
	down = on
	refresh()


func refresh() -> void:
	if _ring == null:
		return
	_ring.scale = Vector3(1.0, 0.45 if down else 1.0, 1.0)
	for c in _ring.get_children():
		if c is MeshInstance3D and c.mesh != null and c.mesh.material is StandardMaterial3D:
			var m: StandardMaterial3D = c.mesh.material
			var base: Color = m.get_meta(&"base", m.albedo_color)
			m.set_meta(&"base", base)
			m.albedo_color = base.darkened(0.5) if down else base


func _box(size: Vector3, pos: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	_ring.add_child(mi)
	return mi
