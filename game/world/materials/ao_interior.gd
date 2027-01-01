class_name AoInterior
extends Node3D
## Grafik „Ambient Occlusion“: merkt, ob die Kamera in einer Halle bzw. im Anbau ist, und blendet die
## Innenraum-Werte (GraphicsQuality.set_interior) weich ein und aus. Nur Darstellung, ohne Bildschirm nichts.

const FADE_S := 0.6

static var _zones: Array = []

var half := Vector3.ONE


static func add(parent: Node3D, center: Vector3, size: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var z := AoInterior.new()
	z.name = "AoInnen"
	z.position = center
	z.half = size * 0.5
	parent.add_child(z)


func _enter_tree() -> void:
	_zones.append(self)


func _exit_tree() -> void:
	_zones.erase(self)
	if _zones.is_empty():
		GraphicsQuality.set_interior(0.0)


func contains(p: Vector3) -> bool:
	var l := to_local(p).abs()
	return l.x <= half.x and l.y <= half.y and l.z <= half.z


## Nur der erste Bereich rechnet für alle.
func _process(dt: float) -> void:
	if _zones[0] != self:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var inside := _zones.any(func(z: AoInterior) -> bool: return z.contains(p))
	GraphicsQuality.set_interior(move_toward(GraphicsQuality.interior, 1.0 if inside else 0.0, dt / FADE_S))
