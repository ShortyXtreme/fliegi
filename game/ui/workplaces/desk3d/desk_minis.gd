class_name DeskMinis
extends Node3D
## M4.13 Büro 3D: Miniaturen auf dem Lageplan der Flugleitung – dieselben Holzfiguren wie am Lagetisch (TableMeshes),
## blau lackiert; sie stehen auf dem gezeichneten Grundriss der Anlage und folgen Zoom/Verschieben der Karte.
## Beschädigt = blass, zerstört = umgefallen. Nur Anzeige aus den Daten des Blattes (AkteFieldMap.build).

var view: DeskView
var _pool := {}                  # id -> MeshInstance3D
var _mat_ok: StandardMaterial3D
var _mat_hurt: StandardMaterial3D
var _base: StandardMaterial3D


func _ready() -> void:
	name = "Miniaturen"
	_mat_ok = _m(Color(0.24, 0.38, 0.66))
	_mat_hurt = _m(Color(0.52, 0.50, 0.50))
	_base = _m(Color(0.90, 0.88, 0.82))


func _m(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	m.roughness = 0.4
	return m


static func kind_of(def: String) -> StringName:
	if def.contains("hangar"):
		return &"hangar"
	if def.contains("flak"):
		return &"flak"
	if def.contains("store") or def.contains("bunker") or def.contains("depot") or def.contains("tank"):
		return &"store"
	if def.contains("factory") or def.contains("refinery") or def.contains("mine") or def.contains("works") \
			or def.contains("mill") or def.contains("saw"):
		return &"factory"
	return &"building"


## Figuren an die Kartenlage setzen (jedes Bild, billig: nur Transformationen).
func sync() -> void:
	var p := view.panel
	var show := view.level == 2 and p != null and p.has_map() and p.akte._map_view != null and p.akte._map_view.visible
	visible = show
	if not show:
		return
	var mv := p.akte._map_view
	var sec: Dictionary = mv.sec
	var tf := AkteFieldMap.transform(sec, Rect2(Vector2.ZERO, mv.size))
	var seen := {}
	var sc := p.ui_scale
	var off := (p.akte.position + mv.position)
	var clip := Rect2(Vector2.ZERO, mv.size).grow(-6.0)
	var fig_s := clampf(0.55 * sqrt(float(tf.zoom)), 0.55, 1.0)
	for it in sec.get("items", []):
		var id := "i%d" % int(it.id)
		var q: Vector2 = AkteFieldMap.to_screen(tf, Vector2(float(it.x), float(it.z)))
		if not clip.has_point(q):
			continue
		seen[id] = true
		var mi: MeshInstance3D = _pool.get(id, null)
		if mi == null:
			mi = MeshInstance3D.new()
			mi.mesh = TableMeshes.figure(kind_of(String(it.def)))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mi)
			var b := MeshInstance3D.new()
			b.mesh = TableMeshes.figure(&"base_sq")
			b.material_override = _base
			mi.add_child(b)
			_pool[id] = mi
		var hurt := int(it.state) != Structure.State.INTACT
		mi.material_override = _mat_hurt if hurt else _mat_ok
		var loc := view.paper_to_local((off + q) * sc)
		mi.position = loc
		mi.scale = Vector3.ONE * fig_s
		mi.rotation = Vector3(0, 0, PI * 0.5 if int(it.state) == Structure.State.DESTROYED else 0.0)
		mi.visible = true
	for id in _pool.keys():
		if not seen.has(id):
			(_pool[id] as Node3D).visible = false
