class_name WreckLook
extends RefCounted
## Grafik G9 (K11 „zerstörtes Flugzeug sieht intakt aus“): Aussehen eines Wracks – verkohlter,
## abgeplatzter Lack (Lack-Shader mit burn/crumple), geknickte Flächen und Ruder, herabhängende
## Luftschraube, gebrochene Haube; dazu Blechfetzen um die Aufschlagstelle. Nur Darstellung,
## Kollision und Physik des Wracks bleiben unverändert.

## Knoten -> [Drehachse, größter Winkel (Grad), Vorzeichen fest (0 = Zufall)]
const BENDS := {
	"wing_L": [Vector3.BACK, 6.0, -1.0], "wing_R": [Vector3.BACK, 6.0, 1.0],
	"wing_outer_L": [Vector3.BACK, 9.0, 0.0], "wing_outer_R": [Vector3.BACK, 9.0, 0.0],
	"aileron_L": [Vector3.RIGHT, 30.0, 0.0], "aileron_R": [Vector3.RIGHT, 30.0, 0.0],
	"flap_L": [Vector3.RIGHT, 25.0, 1.0], "flap_R": [Vector3.RIGHT, 25.0, 1.0],
	"rudder": [Vector3.UP, 28.0, 0.0], "elevator": [Vector3.RIGHT, 22.0, 0.0],
	"stabilizer": [Vector3.BACK, 7.0, 0.0], "propeller": [Vector3.UP, 16.0, 0.0],
}

static var _flat: StandardMaterial3D


## model = Kopie des Rig-Modells (Wurzel wie AircraftVisual.model_root).
static func apply(model: Node3D, burning: bool, seed_v: int) -> void:
	if model == null or model.has_meta(&"wreck_look"):
		return
	model.set_meta(&"wreck_look", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var burn := 1.0 if burning else 0.3
	var crumple := 1.0 if burning else 0.7
	_bend(model, rng)
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var nm := String(mi.name)
		if burning and (nm.begins_with("decal_") or nm == "pilot"):
			mi.visible = false
			continue
		mi.material_overlay = null
		var painted := false
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si)
			var sm: ShaderMaterial = null
			if AircraftPaint.is_glass(src):
				if burning:
					mi.set_surface_override_material(si, _sooty_glass())
				continue
			if src is ShaderMaterial and (AircraftPaint.is_paint(src) or (src as ShaderMaterial).shader == HoleSkin.SHADER):
				sm = (src as ShaderMaterial).duplicate() as ShaderMaterial
			elif src is StandardMaterial3D:
				var std := src as StandardMaterial3D
				if std.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					if burning:
						mi.set_surface_override_material(si, _sooty_glass())
					continue
				if std.albedo_texture != null:
					sm = AircraftPaint.build(std)
				else:
					mi.set_surface_override_material(si, _flat_burnt())
					continue
			if sm == null:
				continue
			sm.set_shader_parameter(&"burn", burn)
			sm.set_shader_parameter(&"crumple", crumple)
			mi.set_surface_override_material(si, sm)
			painted = true
		if painted:
			var keep_fabric: Variant = mi.get_instance_shader_parameter(&"fabric")
			AircraftPaint.set_pose(mi, model)
			# verbrannte Bespannung ist weg: Ruder wie Blechgerippe
			if burning and keep_fabric != null:
				mi.set_instance_shader_parameter(&"fabric", 0.0)


static func _bend(model: Node3D, rng: RandomNumberGenerator) -> void:
	for nm in BENDS:
		var n := model.find_child(nm, true, false) as Node3D
		if n == null:
			continue
		var b: Array = BENDS[nm]
		var sgn: float = b[2]
		if sgn == 0.0:
			sgn = -1.0 if rng.randf() < 0.5 else 1.0
		var a := deg_to_rad(float(b[1]) * sgn * rng.randf_range(0.45, 1.0))
		var rot := Basis(b[0] as Vector3, a)
		# Knickstelle: Außenflügel an der Trennstelle (|x| = 2,9), sonst um den Knotenursprung
		var pivot := n.position
		if nm == "wing_outer_L":
			pivot = Vector3(2.9, 0.0, 0.0)
		elif nm == "wing_outer_R":
			pivot = Vector3(-2.9, 0.0, 0.0)
		n.transform = Transform3D(Basis.IDENTITY, pivot) * Transform3D(rot, Vector3.ZERO) \
				* Transform3D(Basis.IDENTITY, -pivot) * n.transform
	var canopy := model.find_child("canopy", true, false) as Node3D
	if canopy != null:
		canopy.position += Vector3(0.0, 0.02, -0.35)
		canopy.rotation.z += rng.randf_range(-0.5, 0.5)


static func _flat_burnt() -> StandardMaterial3D:
	if _flat == null:
		_flat = StandardMaterial3D.new()
		_flat.albedo_color = Color(0.05, 0.035, 0.028)
		_flat.roughness = 0.85
		_flat.metallic = 0.3
	return _flat


static func _sooty_glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.028, 0.025, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.35
	return m


## Blechfetzen rund um die Aufschlagstelle (center in Weltkoordinaten, Kinder von parent).
static func scatter(parent: Node3D, center: Vector3, burning: bool, seed_v: int, count := 16) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var meshes: Array[ArrayMesh] = []
	for v in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		var ring: Array[Vector3] = []
		for i in 6:
			var a := TAU * i / 6.0 + rng.randf_range(-0.4, 0.4)
			var r := rng.randf_range(0.2, 0.55)
			ring.append(Vector3(cos(a) * r, rng.randf_range(-0.02, 0.16), sin(a) * r * 0.6))
		for i in 6:
			for p in [Vector3(0, 0.05, 0), ring[i], ring[(i + 1) % 6]]:
				st.add_vertex(p)
		st.generate_normals()
		meshes.append(st.commit())
	var mats: Array[StandardMaterial3D] = []
	for c in [Color(0.035, 0.03, 0.027), Color(0.17, 0.08, 0.035), Color(0.3, 0.31, 0.3) if burning else Color(0.2, 0.24, 0.13)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.7
		m.metallic = 0.35
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats.append(m)
	for i in count:
		var mi := MeshInstance3D.new()
		mi.name = "Scrap"
		mi.mesh = meshes[i % 3]
		mi.material_override = mats[0 if rng.randf() < 0.6 else rng.randi_range(1, 2)]
		var a := rng.randf() * TAU
		var d := rng.randf_range(2.0, 11.0)
		var o := Vector3(cos(a) * d, 0.0, sin(a) * d)
		o.y = WorldGround.height_at(center.x + o.x, center.z + o.z) + 0.04 - center.y
		mi.transform = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU,
				rng.randf_range(-0.3, 0.3))) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.5, 1.3)), o)
		mi.visibility_range_end = 250.0
		parent.add_child(mi)
