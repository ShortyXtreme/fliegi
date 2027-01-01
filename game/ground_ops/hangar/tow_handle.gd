class_name TowHandle
extends Node3D
## M4.9 (PO 25.12.2026): Griff am Spornrad einer Maschine – Interaktionen „Am Spornrad anfassen (schieben/ziehen)“,
## „Hinausschleppen lassen“ und „In die Halle schleppen lassen“ (Bodenmannschaft, über ServerRequests.tow).
## Anfassen: die Figur trägt ein CarryItem (Art &"tow") mit diesem Knoten als Leine (tether, Muster Tankschlauch):
## jeder Schritt der Figur (Tastatur WASD, Controller linker Stick) zieht das Spornrad mit; die Maschine dreht wie ein
## Anhänger um das Hauptfahrwerk (Deichsel-Modell). Wand oder andere Maschine im Weg: die Figur bleibt stehen, die
## Maschine rührt sich nicht (HangarService.pose_free). Loslassen: Ablegen (G / Controller) – die Maschine bleibt stehen.
## Gehtempo × HangarService.PUSH_SPEED_MUL, kein Sprint.
## M4.11 (Tester „gelbes Ding“): Beim Anfassen trug die Figur das Standard-Teil eines CarryItem (gelber Zylinder, gedacht
## als Schlauchende) – jetzt ohne eigenes Teil; sichtbar ist eine eiserne Spornrad-Deichsel von der Hand der Figur zum
## Spornrad (mit Quergriff), die Figur nimmt die Zieh-Haltung (wie Schlauch) ein.

const TAIL_Z := 5.84
const GEAR_Z := -0.6
const ACT_GRAB := &"tow_grab"
const ACT_OUT := &"tow_out"
const ACT_IN := &"tow_in"

var service: HangarService = null
var aircraft: Aircraft = null
var item: CarryItem = null
var point: Interactable = null
var _offset := Vector3.ZERO
var _len := TAIL_Z - GEAR_Z
var _last_p := Vector3.ZERO
var _holder: Node = null
## Schritte, die eine Wand/Maschine aufgehalten hat (Tests).
var blocked_steps := 0
## Deichsel (sichtbar, solange jemand hält).
var bar: MeshInstance3D = null
var grip: MeshInstance3D = null


func _ready() -> void:
	name = "Spornrad"
	position = Vector3(0, 0.2, TAIL_Z + 0.35)
	point = Interactable.new()
	point.name = "Griff"
	point.marker = "tow_tail"
	point.target = aircraft
	add_child(point)
	point.add_action(ACT_GRAB, "Am Spornrad anfassen (schieben/ziehen)", 0.3, &"", _can_grab)
	point.add_action(ACT_OUT, "Hinausschleppen lassen (Bodenmannschaft)", 0.4, &"", _can_out)
	point.add_action(ACT_IN, "In die Halle schleppen lassen", 0.6, &"", _can_in)
	point.performed.connect(_on_performed)
	item = CarryItem.make(&"tow")
	item.name = "Schleppgriff"
	item.tether = self
	item.speed_mul = HangarService.PUSH_SPEED_MUL
	item.can_sprint = false
	item.mass_kg = 0.0
	item.pickup.enabled = false
	item.visible = false
	add_child(item)
	item.dropped.connect(_on_dropped)
	var iron := HallProps.mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6)
	bar = MeshInstance3D.new()
	bar.name = "Deichsel"
	var c := CylinderMesh.new()
	c.top_radius = 0.022
	c.bottom_radius = 0.022
	c.height = 1.0
	c.radial_segments = 8
	bar.mesh = c
	bar.material_override = iron
	bar.top_level = true
	bar.visible = false
	add_child(bar)
	grip = MeshInstance3D.new()
	grip.name = "Quergriff"
	var g := CylinderMesh.new()
	g.top_radius = 0.02
	g.bottom_radius = 0.02
	g.height = 0.36
	g.radial_segments = 8
	grip.mesh = g
	grip.material_override = HallProps.mat("griff_holz", Color(0.40, 0.28, 0.16), 0.8)
	grip.top_level = true
	grip.visible = false
	add_child(grip)


func _process(_dt: float) -> void:
	_update_bar()


## Deichsel von der Hand (Trage-Punkt der Figur) zum Spornrad.
func _update_bar() -> void:
	if bar == null:
		return
	var on := held() and item != null and is_instance_valid(item) and item.is_inside_tree() and aircraft != null
	bar.visible = on
	grip.visible = on
	if not on:
		return
	var hand := item.global_position
	var tail := aircraft.global_transform * Vector3(0, -0.55, TAIL_Z)
	var d := tail - hand
	if d.length() < 0.05:
		bar.visible = false
		grip.visible = false
		return
	var up := d.normalized()
	var side := up.cross(Vector3.UP if absf(up.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT).normalized()
	var fwd := side.cross(up).normalized()
	bar.global_transform = Transform3D(Basis(side, up * d.length(), fwd), (hand + tail) * 0.5)
	grip.global_transform = Transform3D(Basis(up, side, -fwd), hand)


func held() -> bool:
	return _holder != null and is_instance_valid(_holder)


func _engine_off() -> bool:
	var ec := EngineControl.find(aircraft)
	return ec == null or not ec.is_running()


func _can_grab(ch: Node) -> bool:
	return service != null and service.enabled and not held() and ch != null and ch.get("carried") == null \
		and not HangarService.is_towing(aircraft) and _engine_off() and not aircraft.pilot_seat.is_human_occupied() \
		and aircraft.seat_on_ground()


func _can_out(_ch: Node) -> bool:
	return service != null and service.enabled and not held() and not HangarService.is_towing(aircraft) \
		and service.hall_of(aircraft) >= 0


func _can_in(_ch: Node) -> bool:
	return service != null and service.enabled and not held() and not HangarService.is_towing(aircraft) \
		and service.hall_of(aircraft) < 0 and service._near_spot(aircraft) >= 0 and _engine_off()


func _on_performed(id: StringName, ch: Node) -> void:
	var peer: int = ch.get("peer_id") if ch != null and ch.get("peer_id") is int else 1
	match id:
		ACT_GRAB:
			grab(ch)
		ACT_OUT:
			ServerRequests.tow(peer, aircraft.entity_id, false)
		ACT_IN:
			ServerRequests.tow(peer, aircraft.entity_id, true)


## Figur fasst an (Server). Rückgabe true = hält jetzt das Spornrad.
func grab(ch: Node) -> bool:
	if ch == null or not ch.has_method("pick_up") or held():
		return false
	if item.get_parent() == self:
		remove_child(item)
	item.visible = true
	if not ch.call("pick_up", item):
		add_child(item)
		item.visible = false
		return false
	_holder = ch
	var cp := (ch as Node3D).global_position
	_last_p = cp
	_offset = _tail_point() - Vector3(cp.x, 0, cp.z)
	_offset.y = 0.0
	if ch is CharacterBody3D:
		(ch as CharacterBody3D).add_collision_exception_with(aircraft)
	service._hold(aircraft, true)
	return true


## Loslassen (Server): Griff zurück ans Spornrad, Maschine steht.
func release() -> void:
	if held() and _holder.get("carried") == item:
		_holder.call("release_item")
	_on_dropped(_holder)


func _on_dropped(ch: Node) -> void:
	if ch is CharacterBody3D and is_instance_valid(aircraft):
		(ch as CharacterBody3D).remove_collision_exception_with(aircraft)
	_holder = null
	call_deferred("_restore_item")
	if is_instance_valid(aircraft) and service != null and not HangarService.is_towing(aircraft):
		service._hold(aircraft, false)


func _restore_item() -> void:
	if item == null or not is_instance_valid(item) or item.holder != null:
		return
	if item.get_parent() != null and item.get_parent() != self:
		item.get_parent().remove_child(item)
	if item.get_parent() == null:
		add_child(item)
	item.position = Vector3.ZERO
	item.visible = false
	item.pickup.enabled = false


func _tail_point() -> Vector3:
	var t := aircraft.global_transform * Vector3(0, 0, TAIL_Z)
	return Vector3(t.x, 0, t.z)


func _gear_point() -> Vector3:
	var g := aircraft.global_transform * Vector3(0, 0, GEAR_Z)
	return Vector3(g.x, 0, g.z)


## Leine (CrewCharacter._constrain_position): Figur bei p – Spornrad folgt, Maschine dreht um das Hauptfahrwerk.
## Rückgabe: erlaubte Position der Figur (alte, wenn die Maschine nicht weiter kann).
func constrain(p: Vector3) -> Vector3:
	if not held() or aircraft == null or not is_instance_valid(aircraft):
		return p
	var t_new := Vector3(p.x, 0, p.z) + _offset
	var m := _gear_point()
	var d := m - t_new
	d.y = 0.0
	if d.length() < 1.0:
		return _last_p
	var m_new := t_new + d.normalized() * _len
	var nose := (m_new - t_new).normalized()
	var o_new := m_new - nose * absf(GEAR_Z)
	if (o_new - Vector3(aircraft.global_position.x, 0, aircraft.global_position.z)).length() < 0.002:
		_last_p = p
		return p
	if not service.pose_free(aircraft, o_new, nose):
		blocked_steps += 1
		return Vector3(_last_p.x, p.y, _last_p.z)
	service._set_pose(aircraft, o_new, nose)
	_last_p = p
	return p
