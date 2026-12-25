class_name HoleSkin
extends Node
## Schadensmodell P5 (docs/recherche_schadensmodell.md §4.7.1/§4.7.2): Ein- und Austrittslöcher
## am Modell, ohne Godot-Decals. Je getroffenem Bauteil-Netz bekommt die Haut (M_Wings,
## M_Fuselage) eine Kopie des Lochshaders (hole_skin.gdshader, Albedo/Normal/ORM aus dem Bake),
## mit Lochliste im Modellraum des Netzes. Löcher kommen aus HitMark (Server: DamageModel.hit_mark,
## Client: Netz P7). Ort: Geschossbahn gegen die Dreiecke des Netzes (TriangleMesh, je Netz
## gecacht) – Eintritt = erste Fläche, Austritt = letzte Fläche in Flugrichtung.
## Obergrenzen: MAX_PER_MESH Löcher je Netz (= Shader-Array), MAX_TOTAL je Flugzeug; darüber
## verschmelzen die zwei nächsten Löcher des Netzes zu einem größeren („Lochfeld“, §4.7.1).
## Stoffruder: ab FLAP_MIN_R Lochradius 1–2 Fetzen (höchstens MAX_FLAPS je Flugzeug).
## Abgetrennte Teile behalten ihre Materialien (Trümmer zeigen ihre Löcher).

const SHADER := preload("res://vehicles/aircraft/damage/hole_skin.gdshader")
const FLAP_SHADER := preload("res://vehicles/aircraft/damage/hole_flap.gdshader")
const MAX_PER_MESH := 24
const MAX_TOTAL := 96
const MAX_FLAPS := 12
const FLAP_MIN_R := 0.02
## Lack-Materialien, die Löcher bekommen (Bake-Namen aus build_game_aircraft.py).
const SKIN_MATERIALS := [&"M_Wings", &"M_Fuselage"]
## Bauteil ohne eigenes Netz -> Netz
const PART_MESH_FALLBACK := {&"fus_front": &"fuselage", &"fus_mid": &"fuselage", &"fus_rear": &"fuselage"}
## Art im Shader
enum HoleKind { ENTRY, EXIT, FABRIC, BLAST }

static var _tri_cache := {}
static var _flap_mesh: PlaneMesh

var damage: DamageModel
var aircraft: Node3D
var model_root: Node3D
## MeshInstance3D -> {"mats": {Fläche: ShaderMaterial}, "orig": {Fläche: Material|null},
##   "holes": PackedVector4Array, "info": PackedVector4Array}
var _meshes := {}
var total := 0
var flaps := 0
## Diagnose/Tests
var merged := 0


func setup(dm: DamageModel, root: Node3D, ac: Node3D) -> void:
	name = "HoleSkin"
	damage = dm
	model_root = root
	aircraft = ac
	dm.hit_mark.connect(add_mark)
	dm.was_reset.connect(clear)


## Alle Löcher entfernen (Respawn/Reparatur): Originalmaterialien zurück.
func clear() -> void:
	for mi in _meshes:
		if not is_instance_valid(mi):
			continue
		var e: Dictionary = _meshes[mi]
		for si in e.orig:
			(mi as MeshInstance3D).set_surface_override_material(si, e.orig[si])
		for c in (mi as Node).get_children():
			if c.is_in_group(&"hole_flap"):
				c.queue_free()
	_meshes.clear()
	total = 0
	flaps = 0


## Netz eines Bauteils (Rig-Knoten aus dem Modellschnitt).
func mesh_for_part(p: int) -> MeshInstance3D:
	if damage == null or p < 0 or p >= damage.layout.parts.size() or model_root == null:
		return null
	var lp := damage.layout.parts[p]
	var names: Array = Array(lp.rig_nodes)
	if names.is_empty() and PART_MESH_FALLBACK.has(lp.id):
		names = [PART_MESH_FALLBACK[lp.id]]
	for nm in names:
		var n := model_root.find_child(String(nm), true, false)
		if n is MeshInstance3D:
			return n
	return null


static func triangles(mesh: Mesh) -> TriangleMesh:
	var k := mesh.get_rid()
	if not _tri_cache.has(k):
		_tri_cache[k] = mesh.generate_triangle_mesh()
	return _tri_cache[k]


## Ein Treffer: Ein- und Austrittsloch auf dem Netz des Bauteils.
func add_mark(m: HitMark) -> void:
	var mi := mesh_for_part(m.part)
	if mi == null or mi.mesh == null or not mi.is_inside_tree() or aircraft == null:
		return
	var to_local := mi.global_transform.affine_inverse() * aircraft.global_transform
	var p := to_local * m.entry
	var d := (to_local.basis * m.dir).normalized()
	var tm := triangles(mi.mesh)
	if tm == null:
		return
	var reach := 6.0
	var hin: Dictionary = tm.intersect_segment(p - d * reach, p + d * reach)
	if hin.is_empty():
		return
	var lp := damage.layout.parts[m.part]
	var fabric := lp.material == DamageLayout.Mat.FABRIC
	var soot := 1.0 if m.kind != HitMark.Kind.KINETIC else 0.15
	var k_in: int = HoleKind.FABRIC if fabric else (HoleKind.BLAST if m.kind == HitMark.Kind.BLAST else HoleKind.ENTRY)
	var seed01 := float(m.seed % 997) / 997.0
	var pin: Vector3 = hin.position
	_add(mi, pin, m.r_in, k_in, seed01, soot)
	if fabric and m.r_in >= FLAP_MIN_R:
		_add_flap(mi, pin, hin.get("normal", Vector3.UP), m.r_in, seed01)
	if m.r_out > 0.0:
		var hout: Dictionary = tm.intersect_segment(p + d * reach, pin + d * 0.005)
		if not hout.is_empty() and (hout.position as Vector3).distance_to(pin) > 0.02:
			_add(mi, hout.position, m.r_out, HoleKind.FABRIC if fabric else HoleKind.EXIT,
					fposmod(seed01 + 0.37, 1.0), 0.0)


func _entry(mi: MeshInstance3D) -> Dictionary:
	if _meshes.has(mi):
		return _meshes[mi]
	var e := {"mats": {}, "orig": {}, "holes": PackedVector4Array(), "info": PackedVector4Array()}
	for si in mi.mesh.get_surface_count():
		var src := mi.get_active_material(si)
		if src == null or not (StringName(src.resource_name) in SKIN_MATERIALS) \
				or not (src is StandardMaterial3D or AircraftPaint.is_paint(src)):
			continue
		var sm := make_material(src)
		e.orig[si] = mi.get_surface_override_material(si)
		e.mats[si] = sm
		mi.set_surface_override_material(si, sm)
	_meshes[mi] = e
	return e


## Lochshader mit den Texturen eines Bake- bzw. Lackmaterials (auch Gegner-Bemalung).
static func make_material(src: Material) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = SHADER
	sm.resource_name = String(src.resource_name) + "_Holes"
	# Grafik G9: ohne Lackmaterial (headless) entsteht es hier aus dem Bake
	var paint: ShaderMaterial = src if AircraftPaint.is_paint(src) else AircraftPaint.build(src as StandardMaterial3D)
	AircraftPaint.copy_params(paint, sm)
	GroundTextures.bind(sm, "paint")
	return sm


func _add(mi: MeshInstance3D, pos: Vector3, r: float, kind: int, seed01: float, soot: float) -> void:
	var e := _entry(mi)
	if e.mats.is_empty():
		return
	var holes: PackedVector4Array = e.holes
	var info: PackedVector4Array = e.info
	if holes.size() >= MAX_PER_MESH or total >= MAX_TOTAL:
		_merge_nearest(holes, info)
		merged += 1
	else:
		total += 1
	holes.append(Vector4(pos.x, pos.y, pos.z, r))
	info.append(Vector4(kind, seed01, soot, 0.0))
	e.holes = holes
	e.info = info
	for si in e.mats:
		var sm: ShaderMaterial = e.mats[si]
		sm.set_shader_parameter(&"holes", holes)
		sm.set_shader_parameter(&"hole_info", info)
		sm.set_shader_parameter(&"hole_count", holes.size())


## Zwei nächste Löcher zu einem Lochfeld verschmelzen (Fläche bleibt, Rand etwas größer).
static func _merge_nearest(holes: PackedVector4Array, info: PackedVector4Array) -> void:
	var n := holes.size()
	if n < 2:
		if n == 1:
			holes.remove_at(0)
			info.remove_at(0)
		return
	var bi := 0
	var bj := 1
	var best := INF
	for i in n:
		for j in range(i + 1, n):
			var a := holes[i]
			var b := holes[j]
			var dd := Vector3(a.x - b.x, a.y - b.y, a.z - b.z).length() + (a.w + b.w) * 2.0
			if dd < best:
				best = dd
				bi = i
				bj = j
	var ha := holes[bi]
	var hb := holes[bj]
	var wa := ha.w * ha.w
	var wb := hb.w * hb.w
	var c := (Vector3(ha.x, ha.y, ha.z) * wa + Vector3(hb.x, hb.y, hb.z) * wb) / maxf(wa + wb, 1e-9)
	var r := sqrt(wa + wb) * 1.1
	var ia := info[bi]
	var ib := info[bj]
	holes[bi] = Vector4(c.x, c.y, c.z, r)
	info[bi] = Vector4(ia.x, ia.y, maxf(ia.z, ib.z), 0.0)
	holes.remove_at(bj)
	info.remove_at(bj)


func _add_flap(mi: MeshInstance3D, pos: Vector3, normal: Vector3, r: float, seed01: float) -> void:
	if flaps >= MAX_FLAPS:
		return
	if _flap_mesh == null:
		_flap_mesh = PlaneMesh.new()
		_flap_mesh.size = Vector2(1.0, 0.35)
	var n := normal.normalized() if normal.length() > 0.1 else Vector3.UP
	# Fahrtwind: Modell-Nase +Z (Rig) -> Fetzen zeigen nach −Z, in der Hautebene
	var x := Vector3(0, 0, -1)
	x = x - n * x.dot(n)
	x = x.normalized() if x.length() > 0.1 else n.cross(Vector3.RIGHT).normalized()
	var z := x.cross(n).normalized()
	var count := 1 if r < FLAP_MIN_R * 2.0 else 2
	for k in count:
		if flaps >= MAX_FLAPS:
			return
		var f := MeshInstance3D.new()
		f.name = "HoleFlap"
		f.mesh = _flap_mesh
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = FLAP_SHADER
		mat.set_shader_parameter(&"seed", fposmod(seed01 + k * 0.41, 1.0))
		f.material_override = mat
		var len := r * 2.2
		var side := z * (r * 0.6 * (1.0 if k == 0 else -1.0))
		f.transform = Transform3D(Basis(x * len, n, z * len * 0.9), pos + x * (r + len * 0.5) + side + n * 0.004)
		f.add_to_group(&"hole_flap")
		mi.add_child(f)
		flaps += 1


## Anzahl Löcher eines Netzes (Tests/Diagnose).
func hole_count(mi: MeshInstance3D) -> int:
	return (_meshes[mi].holes as PackedVector4Array).size() if _meshes.has(mi) else 0


## Ein Lochmaterial für ShaderWarmup (Pipeline vorab kompilieren).
static func warmup_material() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = SHADER
	sm.set_shader_parameter(&"noise_tex", WeatherNoise.texture())
	var h := PackedVector4Array()
	h.append(Vector4(0, 0, 0, 0.02))
	var i := PackedVector4Array()
	i.append(Vector4(0, 0.5, 1, 0))
	sm.set_shader_parameter(&"holes", h)
	sm.set_shader_parameter(&"hole_info", i)
	sm.set_shader_parameter(&"hole_count", 1)
	return sm
