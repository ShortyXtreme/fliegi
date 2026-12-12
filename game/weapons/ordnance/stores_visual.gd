class_name StoresVisual
extends Node3D
## M4 Paket A3: Außenlasten am Flugzeug sichtbar – Träger (Schloss) und Bombe je Aufhängung aus
## StoresState (hardpoint_positions im Flugzeug-System). Baut sich bei StoresState.changed neu.
## Reine Darstellung (OrdnanceFx hängt ihn an); headless ohne Modelle.

var stores: StoresState
var _built := []


static func attach(aircraft: Node3D, st: StoresState) -> StoresVisual:
	for c in aircraft.get_children():
		if c is StoresVisual:
			return c
	var v := StoresVisual.new()
	v.name = "StoresVisual"
	v.stores = st
	aircraft.add_child(v)
	return v


func _ready() -> void:
	if stores != null:
		stores.changed.connect(rebuild)
	rebuild()


func rebuild() -> void:
	for n in _built:
		if is_instance_valid(n):
			n.queue_free()
	_built.clear()
	if stores == null or DisplayServer.get_name() == "headless":
		return
	for i in stores.slots.size():
		var p: Vector3 = stores.hardpoint_positions[i]
		if stores.racks[i] != null:
			var rack := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(0.08, 0.1, 0.5 if (stores.racks[i] as OrdnanceDef).mass_kg > 100.0 else 0.32)
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.25, 0.27, 0.24)
			bx.material = m
			rack.mesh = bx
			rack.position = p + Vector3(0, 0.03, 0)
			add_child(rack)
			_built.append(rack)
		if stores.slots[i] != null:
			var d: OrdnanceDef = stores.slots[i]
			var b := OrdnanceFx.bomb_mesh(d)
			var r := 0.185 if d.mass_kg > 100.0 else 0.1
			b.position = p - Vector3(0, r + 0.05, 0)
			add_child(b)
			_built.append(b)
