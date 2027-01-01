class_name ContactShadow
extends RefCounted
## Grafik „Ambient Occlusion“: Kontakt- und Bodenschatten (Flecken unter Dingen, Streifen in Ecken).
## Nur Darstellung; ohne Bildschirm entsteht nichts. Gemeinsame Materialien je Form und Stärke – die
## Einstellung „Umgebungsverdeckung“ schaltet nur deren Uniform (auch zusammengefasste Netze folgen).

const SHADER := preload("res://world/materials/contact_shadow.gdshader")
enum Shape { BOX, ELLIPSE, EDGE }
## Mit Bildschirm-AO (Forward+) liegt in den Ecken schon SSAO: Flächen etwas schwächer (nicht doppelt).
const WITH_SSAO := 0.8
## Höhe der Flecken fahrbarer Dinge über ihrem Fußpunkt (über Hallenboden 7,5 cm und Vorfeld 6 cm).
const FLOOR_CLEARANCE := 0.082

static var on := true
static var with_ssao := false
static var _mats := {}


static func enabled() -> bool:
	return WeatherMaterials.enabled()


## Ist das Netz eine Schattenfläche (zählt nie zu Modellmaßen)?
static func is_shadow(mi: MeshInstance3D) -> bool:
	var m := mi.material_override as ShaderMaterial
	return m != null and m.shader == SHADER


static func material(shape: Shape, strength: float) -> ShaderMaterial:
	var key := "%d_%d" % [shape, roundi(strength * 100.0)]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.render_priority = -2
		m.set_shader_parameter(&"shape", int(shape))
		m.set_meta("base", strength)
		_set_strength(m)
		_mats[key] = m
	return _mats[key]


static func _set_strength(m: ShaderMaterial) -> void:
	var s: float = m.get_meta("base")
	m.set_shader_parameter(&"strength", s * (WITH_SSAO if with_ssao else 1.0) if on else 0.0)


static func set_state(p_on: bool, p_with_ssao: bool) -> void:
	on = p_on
	with_ssao = p_with_ssao
	for m: ShaderMaterial in _mats.values():
		_set_strength(m)


## Waagerechter Fleck (size = Breite x, Tiefe z) mit Mitte pos im Elternraum; null ohne Bildschirm.
static func blob(parent: Node3D, size: Vector2, pos: Vector3, strength := 0.55, shape := Shape.BOX) -> MeshInstance3D:
	if not enabled():
		return null
	var q := PlaneMesh.new()
	q.size = size
	var mi := _instance(q, material(shape, strength))
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _instance(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Kontaktschatten"
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.visibility_range_end = 160.0
	return mi


## Streifen zwischen Kantenlinie (dunkel) und Innenlinie (frei), beide gleich viele Punkte, in st anhängen.
static func add_strip(st: SurfaceTool, edge: PackedVector3Array, inner: PackedVector3Array) -> void:
	for i in edge.size() - 1:
		var p := [edge[i], edge[i + 1], inner[i + 1], inner[i]]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[k])
			st.add_vertex(p[k])


## Gerader Streifen von a nach b, Breite als Vektor w (von der Kante weg ins Freie).
static func add_edge(st: SurfaceTool, a: Vector3, b: Vector3, w: Vector3) -> void:
	add_strip(st, PackedVector3Array([a, b]), PackedVector3Array([a + w, b + w]))


## Rahmen am Boden um ein Rechteck (Mitte c, halbe Maße h, Breite w nach außen): Gebäudesockel.
static func add_ring(st: SurfaceTool, c: Vector3, h: Vector2, w: float) -> void:
	var p := PackedVector3Array()
	var o := PackedVector3Array()
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		p.append(c + Vector3(s.x * h.x, 0, s.y * h.y))
		o.append(c + Vector3(s.x * (h.x + w), 0, s.y * (h.y + w)))
	add_strip(st, p, o)


static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Gesammelte Streifen als ein Netz anhängen.
static func commit(parent: Node3D, st: SurfaceTool, strength := 0.5) -> MeshInstance3D:
	if not enabled():
		return null
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	var mi := _instance(mesh, material(Shape.EDGE, strength))
	parent.add_child(mi)
	return mi
