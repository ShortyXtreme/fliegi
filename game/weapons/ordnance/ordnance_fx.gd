class_name OrdnanceFx
extends Node3D
## M4 Paket A2/A3: Darstellung der Abwurfwaffen (nur mit Bildschirm, legt OrdnanceSystem selbst
## an). Fallende Bomben als einfache Modelle längs der Flugbahn, Explosion über CrashFx
## (Feuerball, Krater, Rauch; im Wasser Fontäne und Gischt – CrashFx erkennt den Wasserspiegel),
## Blindgänger nur als Erdspritzer. Hängt an jedes Flugzeug mit Außenlast-Aufhängungen einen
## StoresVisual (Bomben an den Aufhängungen), damit Laden/Abwurf sichtbar sind. Keine Wirkung
## auf die Simulation.

const SCAN_EVERY := 0.5

var system: OrdnanceSystem
var _meshes := {}   # bomb_id -> Node3D
var _scan := 0.0


func _ready() -> void:
	name = "OrdnanceFx"
	system = get_parent() as OrdnanceSystem
	if system != null:
		system.detonated.connect(_on_detonated)
		system.impacted.connect(_on_impacted)
	var cl := CanvasLayer.new()
	cl.name = "BombSightLayer"
	cl.layer = 5
	add_child(cl)
	cl.add_child(BombSight.new())


## Einfaches Bombenmodell (Länge nach Masse): Körper, Spitze, Leitwerkskreuz; Spitze nach -Z.
static func bomb_mesh(def: OrdnanceDef) -> Node3D:
	if def != null and def.model_path != "" and ResourceLoader.exists(def.model_path):
		var ps := load(def.model_path) as PackedScene
		if ps != null:
			return ps.instantiate()
	var heavy := def != null and def.mass_kg > 100.0
	var length := 1.65 if heavy else 1.1
	var radius := 0.185 if heavy else 0.1
	var root := Node3D.new()
	root.name = "Bomb"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.33, 0.36, 0.3)
	mat.roughness = 0.6
	mat.metallic = 0.3
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 0.75
	cyl.height = length * 0.62
	cyl.radial_segments = 12
	cyl.material = mat
	body.mesh = cyl
	body.rotation.x = PI / 2
	root.add_child(body)
	var nose := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.4
	sph.radial_segments = 12
	sph.rings = 6
	sph.material = mat
	nose.mesh = sph
	nose.position = Vector3(0, 0, -length * 0.31)
	root.add_child(nose)
	for k in 2:
		var fin := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(radius * 3.2, 0.015, length * 0.22)
		bx.material = mat
		fin.mesh = bx
		fin.position = Vector3(0, 0, length * 0.38)
		fin.rotation.z = k * PI / 2
		root.add_child(fin)
	return root


func _process(dt: float) -> void:
	if system == null:
		return
	var seen := {}
	for b in system.bombs():
		var id: int = b.id
		seen[id] = true
		if b.state != OrdnanceSystem.State.FALLING:
			continue
		var m: Node3D = _meshes.get(id)
		if m == null:
			m = bomb_mesh(b.def)
			add_child(m)
			_meshes[id] = m
		var v: Vector3 = b.vel
		m.global_position = b.pos
		if v.length_squared() > 1.0:
			var up := Vector3.UP if absf(v.normalized().y) < 0.98 else Vector3.RIGHT
			m.global_basis = Basis.looking_at(v.normalized(), up)
	for id in _meshes.keys():
		if not seen.has(id):
			(_meshes[id] as Node3D).queue_free()
			_meshes.erase(id)
	_scan -= dt
	if _scan <= 0.0:
		_scan = SCAN_EVERY
		_attach_stores()


func _attach_stores() -> void:
	for t in ProjectileSystem.targets():
		var n: Node3D = t.node
		if n == null or not is_instance_valid(n):
			continue
		var st = n.get("stores")
		if st is StoresState and not (st as StoresState).hardpoint_names.is_empty():
			StoresVisual.attach(n, st)


func _on_impacted(id: int, _pos: Vector3, _surface: StringName) -> void:
	var m: Node3D = _meshes.get(id)
	if m != null:
		m.queue_free()
		_meshes.erase(id)


func _on_detonated(_id: int, pos: Vector3, def: OrdnanceDef, _hits: int) -> void:
	var parent := get_parent().get_parent() if get_parent() != null else null
	var life := 40.0 if def != null and def.mass_kg > 100.0 else 25.0
	CrashFx.impact(parent if parent != null else self, pos, false, life)
