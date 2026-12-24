class_name ConvoyVisual
extends Node3D
## M4 Paket A6 (docs/m4_vertrag.md §3.2): Darstellung der Kolonnen-Lkw. Folgt der Sim-Position
## (Convoy.Truck.position/yaw, vom ConvoyService je SimClock-Schritt gesetzt) und gleitet zwischen
## zwei Schritten weich nach. Nur Lkw im Umkreis RANGE um die Kamera (bzw. focus) bekommen ein
## Modell; Treffer hängen nie an der Darstellung (Bodenziele rechnet der ConvoyService).
## Verloren = dunkles Wrack (bleibt WRECK_S), Brand = Flamme. Hook für I: anlegen, setup(service).

const RANGE := 6000.0
const WRECK_S := 300.0
const FOLLOW_RATE := 4.0

var service: ConvoyService = null
## Bezugspunkt für den Umkreis (Tests); INF = aktive Kamera.
var focus := Vector3.INF
## Lkw-Id -> Node3D
var trucks := {}
var _headless := true


func setup(cs: ConvoyService) -> void:
	service = cs


func _ready() -> void:
	name = "ConvoyVisual"
	_headless = DisplayServer.get_name() == "headless"


func _center() -> Vector3:
	if focus != Vector3.INF:
		return focus
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else Vector3.ZERO


static func truck_mesh() -> Node3D:
	var root := Node3D.new()
	var col := Color(0.3, 0.33, 0.27)
	for part in [[Vector3(2.2, 1.0, 6.2), Vector3(0, 1.0, 0)], [Vector3(2.1, 1.3, 1.8), Vector3(0, 1.9, -2.1)],
			[Vector3(2.2, 1.6, 4.0), Vector3(0, 2.2, 1.0)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		bm.material = m
		mi.mesh = bm
		mi.position = part[1]
		root.add_child(mi)
	return root


func _process(dt: float) -> void:
	update(dt)


## Öffentlich für Tests: Modelle anlegen/abbauen und nachführen.
func update(dt: float) -> void:
	var cs := service if service != null else ConvoyService.current
	if cs == null or cs.economy == null:
		return
	var c0 := _center()
	var seen := {}
	for ne in cs.economy.nations:
		for c in cs.convoys(ne.nation_id):
			for t in c.trucks:
				var p: Vector3 = t.position
				if Vector2(p.x - c0.x, p.z - c0.z).length() > RANGE:
					continue
				if t.lost and c.lost_s > WRECK_S:
					continue
				seen[t.id] = true
				var n: Node3D = trucks.get(t.id)
				# M4.7: auf Brücken fährt der Lkw auf der Fahrbahn, nicht im Bachbett
				var target := Vector3(p.x, maxf(WorldGround.height_at(p.x, p.z), RoadBridge.surface_y(p.x, p.z)), p.z)
				if n == null:
					n = truck_mesh() if not _headless else Node3D.new()
					n.name = "Truck_%d" % t.id
					add_child(n)
					trucks[t.id] = n
					n.position = target
				else:
					n.position = n.position.lerp(target, clampf(dt * FOLLOW_RATE, 0.0, 1.0)) \
						if n.position.distance_to(target) < 50.0 else target
				n.rotation.y = t.yaw
				n.set_meta(&"lost", t.lost)
				n.set_meta(&"burning", t.is_burning())
				if not _headless:
					_style(n, t)
	for id in trucks.keys():
		if not seen.has(id):
			(trucks[id] as Node).queue_free()
			trucks.erase(id)


func _style(n: Node3D, t: Convoy.Truck) -> void:
	var fl: Node = n.get_node_or_null("Flame")
	if t.is_burning() and fl == null:
		var f := DamageFx.make_flame()
		f.name = "Flame"
		f.emitting = true
		f.position = Vector3(0, 2.0, 0)
		n.add_child(f)
	elif fl != null and not t.is_burning() and not t.lost:
		fl.queue_free()
	if t.lost and not n.get_meta(&"wreck_done", false):
		n.set_meta(&"wreck_done", true)
		for c in n.get_children():
			if c is MeshInstance3D:
				var m := ((c as MeshInstance3D).mesh as BoxMesh).material as StandardMaterial3D
				if m != null:
					m.albedo_color = Color(0.08, 0.07, 0.06)
		n.rotation.z = 0.12
