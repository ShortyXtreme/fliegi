class_name PlanningTable3D
extends Node3D
## Planungstisch 3D (docs/planungstisch_konzept.md §4): der echte Kartentisch in der Halle – Holztisch (Bretter-Textur
## Poly Haven), grüner Filz, Papierkarte (PaperMap), Messinggewichte, Lineal, Bankierslampe mit Lichtkegel, eigene
## Kamera und die Figuren (TableFigures). Stufe nach TableEpoch (Tier I Kartentisch, Tier II Plexiglas, Rechen, Telefon).
## Ursprung = Knoten des PlanningTable (1,0 m über dem Hallenboden); Tischoberfläche bei TOP_Y.
## Beim Öffnen schwenkt die Kamera aus dem Spielerblick auf den Tisch; TableView (2D-Bedienung) steuert über
## set_view() Mitte und Abstand („Kamera senkt sich“). Nur Darstellung – keine Spiellogik.

const TOP_Y := -0.06
const TABLE := Vector3(2.4, 0.06, 1.5)
const PAPER_SIDE := 1.30
const PAPER_C := Vector3(-0.30, 0.0, 0.0)
const MAP_Y := TOP_Y + 0.0062
## Kantenlänge der eigentlichen Karte auf dem Papier (ohne Rand).
const MAP_SIDE := PAPER_SIDE * PaperMap.MAP_FRAC
const DIST_MIN := 0.42
const DIST_MAX := 2.1
const FOV := 42.0
## Faktor auf die Papiertextur unter der Lampe: Papier hell, aber nicht ausgebrannt (Schrift/Gitter bleiben lesbar).
const PAPER_TINT := Color(0.9, 0.9, 0.9)
const OPEN_S := 0.9
const WOOD_TEX := "res://assets/textures/polyhaven/bretter_col_1k.webp"
const WOOD_NRM := "res://assets/textures/polyhaven/bretter_nrm_1k.webp"

var tier := 1
var nation_id: int = Nations.BLUE
var camera: Camera3D
var figures: TableFigures
var paper_map: PaperMap
var lamp: SpotLight3D
var _paper_mat: StandardMaterial3D
var _model: Node3D
var _prev_cam: Camera3D = null
var _open_t := -1.0
var _from := Transform3D()
var _want := Transform3D()
var is_open := false
## Weltmitte (Sim x/z) und Kameraabstand (m), gesetzt von TableView.
var view_center := Vector2.ZERO
var view_dist := 1.6
## Bildanteil, um den die Kartenmitte nach links rückt (rechts liegt die Aktenmappe).
var view_shift := 0.0


func _ready() -> void:
	build(tier)


## Tisch (neu) aufbauen – auch beim Wechsel der Epochen-Stufe.
func build(p_tier: int) -> void:
	tier = clampi(p_tier, 1, TableEpoch.BUILT_MAX)
	var st := TableEpoch.style(tier)
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	_model = Node3D.new()
	_model.name = "Model"
	_model.set_meta("tier", tier)
	add_child(_model)
	_build_table(st)
	_build_props(st)
	_build_lamp(st)
	if camera == null:
		camera = Camera3D.new()
		camera.name = "TableCamera"
		camera.fov = FOV
		camera.near = 0.02
		camera.far = 120.0
		add_child(camera)
	if figures == null:
		figures = TableFigures.new()
		figures.name = "Figures"
		figures.desk = self
		add_child(figures)
	figures.set_style(st)
	if paper_map == null:
		paper_map = PaperMap.new()
		paper_map.nation_id = nation_id
		paper_map.ready_texture.connect(_on_paper)
		add_child(paper_map)
	paper_map.paper = st.paper
	if paper_map.texture != null:
		_on_paper(paper_map.texture)
	else:
		paper_map.request()


func _on_paper(tex: Texture2D) -> void:
	if _paper_mat != null:
		_paper_mat.albedo_texture = tex
		_paper_mat.albedo_color = PAPER_TINT


func _mat(col: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _wood(st: Dictionary, uv := Vector3(1.4, 1.4, 1.4)) -> StandardMaterial3D:
	var m := _mat(Color(st.wood).lightened(0.55), 0.72)
	if ResourceLoader.exists(WOOD_TEX):
		m.albedo_texture = load(WOOD_TEX)
		m.albedo_color = Color(1.0, 0.92, 0.84).lerp(Color(st.wood) * 2.2, 0.35)
		if ResourceLoader.exists(WOOD_NRM):
			m.normal_enabled = true
			m.normal_texture = load(WOOD_NRM)
			m.normal_scale = 0.5
		m.uv1_triplanar = true
		m.uv1_scale = uv
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _mi(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(mi)
	return mi


func _box(size: Vector3, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mi(b, mat, pos, rot)


func _build_table(st: Dictionary) -> void:
	var wood := _wood(st)
	var dark := _wood(st, Vector3(3, 3, 3))
	dark.albedo_color = Color(0.62, 0.55, 0.50)
	# Platte mit abgesetzter Kante, Zarge, gedrechselte Beine
	_box(TABLE, wood, Vector3(0, TOP_Y - TABLE.y * 0.5, 0))
	_box(Vector3(TABLE.x + 0.03, 0.025, TABLE.z + 0.03), dark, Vector3(0, TOP_Y - TABLE.y - 0.0125, 0))
	for sz in [-1.0, 1.0]:
		_box(Vector3(TABLE.x - 0.2, 0.12, 0.03), dark, Vector3(0, TOP_Y - 0.15, sz * (TABLE.z * 0.5 - 0.1)))
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.03, 0.12, TABLE.z - 0.2), dark, Vector3(sx * (TABLE.x * 0.5 - 0.1), TOP_Y - 0.15, 0))
	var floor_y := -1.0
	var leg_h := TOP_Y - TABLE.y - floor_y
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var x: float = sx * (TABLE.x * 0.5 - 0.12)
			var z: float = sz * (TABLE.z * 0.5 - 0.12)
			var c := CylinderMesh.new()
			c.top_radius = 0.045
			c.bottom_radius = 0.032
			c.height = leg_h
			c.radial_segments = 14
			_mi(c, dark, Vector3(x, floor_y + leg_h * 0.5, z))
			var k := SphereMesh.new()      # Drechselring
			k.radius = 0.055
			k.height = 0.07
			k.radial_segments = 14
			k.rings = 6
			_mi(k, dark, Vector3(x, TOP_Y - 0.26, z))
	# Kollision wie das alte Modell (Figur läuft nicht durch den Tisch)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(TABLE.x, 1.0, TABLE.z)
	cs.shape = shape
	cs.position = Vector3(0, -0.55, 0)
	body.add_child(cs)
	_model.add_child(body)
	# grüner Filz unter der Karte
	_box(Vector3(PAPER_SIDE + 0.12, 0.003, PAPER_SIDE + 0.08), _mat(Color(0.13, 0.25, 0.16), 1.0),
		Vector3(PAPER_C.x, TOP_Y + 0.0015, 0))
	# Papierkarte (Textur aus PaperMap, sobald gezeichnet)
	_paper_mat = _mat(st.paper, 0.92)
	_paper_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if paper_map != null and paper_map.texture != null:
		_paper_mat.albedo_texture = paper_map.texture
		_paper_mat.albedo_color = PAPER_TINT
	var pm := PlaneMesh.new()
	pm.size = Vector2(PAPER_SIDE, PAPER_SIDE)
	var paper := _mi(pm, _paper_mat, Vector3(PAPER_C.x, MAP_Y - 0.0002, 0), Vector3.ZERO, false)
	paper.name = "Paper"
	# Tier II: Plexiglas-Platte über der Karte
	if bool(st.glass):
		var g := _mat(Color(0.85, 0.92, 0.95, 0.12), 0.04, 0.0)
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		g.metallic_specular = 0.9
		var gm := _box(Vector3(PAPER_SIDE + 0.04, 0.006, PAPER_SIDE + 0.04), g, Vector3(PAPER_C.x, MAP_Y + 0.0035, 0))
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gm.name = "Glass"


func _build_props(st: Dictionary) -> void:
	var brass := _mat(Color(0.78, 0.60, 0.30), 0.35, 0.9)
	var h := PAPER_SIDE * 0.5 - 0.035
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := CylinderMesh.new()
			c.top_radius = 0.026
			c.bottom_radius = 0.03
			c.height = 0.028
			c.radial_segments = 16
			_mi(c, brass, Vector3(PAPER_C.x + sx * h, MAP_Y + 0.014, sz * h))
	# Lineal (helles Holz mit Teilung) quer an der unteren Kartenkante, Bleistift
	var ruler := _box(Vector3(0.55, 0.004, 0.035), _mat(Color(0.82, 0.70, 0.48), 0.6), Vector3(PAPER_C.x + 0.25, MAP_Y + 0.002, PAPER_SIDE * 0.5 + 0.05), Vector3(0, 0.05, 0))
	ruler.name = "Ruler"
	var pencil := CylinderMesh.new()
	pencil.top_radius = 0.004
	pencil.bottom_radius = 0.004
	pencil.height = 0.17
	_mi(pencil, _mat(Color(0.75, 0.55, 0.12), 0.5), Vector3(PAPER_C.x - 0.35, TOP_Y + 0.004, PAPER_SIDE * 0.5 + 0.07), Vector3(0, 0.4, PI * 0.5))
	# rechte Tischseite: Stapel Aktenmappen, Tintenfass, Stempel mit Kissen
	var right := PAPER_C.x + PAPER_SIDE * 0.5 + 0.14
	var folder_cols := [Color(0.80, 0.69, 0.48), Color(0.72, 0.62, 0.42), Color(0.62, 0.42, 0.32), Color(0.58, 0.60, 0.44)]
	for i in 4:
		_box(Vector3(0.34, 0.012, 0.25), _mat(folder_cols[i], 0.9), Vector3(right + 0.22, TOP_Y + 0.006 + i * 0.012, -0.28 + i * 0.004),
			Vector3(0, -0.08 + i * 0.05, 0))
	var ink := CylinderMesh.new()
	ink.top_radius = 0.022
	ink.bottom_radius = 0.032
	ink.height = 0.05
	_mi(ink, _mat(Color(0.08, 0.10, 0.14), 0.15, 0.0), Vector3(right + 0.1, TOP_Y + 0.025, 0.12))
	_box(Vector3(0.1, 0.012, 0.07), _mat(Color(0.45, 0.08, 0.06), 1.0), Vector3(right + 0.28, TOP_Y + 0.006, 0.20))
	var handle := CylinderMesh.new()
	handle.top_radius = 0.012
	handle.bottom_radius = 0.016
	handle.height = 0.07
	_mi(handle, _wood(st, Vector3(6, 6, 6)), Vector3(right + 0.42, TOP_Y + 0.05, 0.20))
	_box(Vector3(0.05, 0.015, 0.03), _mat(Color(0.12, 0.10, 0.09), 0.8), Vector3(right + 0.42, TOP_Y + 0.0075, 0.20))
	# Tier II: Telefon und Plotter-Rechen
	if bool(st.phone):
		var black := _mat(Color(0.04, 0.04, 0.04), 0.25)
		_box(Vector3(0.16, 0.06, 0.2), black, Vector3(right + 0.3, TOP_Y + 0.03, 0.48 - 0.04))
		var hs := CapsuleMesh.new()
		hs.radius = 0.02
		hs.height = 0.2
		_mi(hs, black, Vector3(right + 0.3, TOP_Y + 0.08, 0.44), Vector3(PI * 0.5, 0, 0))
	if bool(st.rake):
		var rw := _wood(st, Vector3(8, 8, 8))
		_box(Vector3(1.2, 0.014, 0.014), rw, Vector3(PAPER_C.x, TOP_Y + 0.007, -PAPER_SIDE * 0.5 - 0.055))
		_box(Vector3(0.025, 0.03, 0.2), rw, Vector3(PAPER_C.x + 0.6, TOP_Y + 0.015, -PAPER_SIDE * 0.5 - 0.055))


func _build_lamp(st: Dictionary) -> void:
	var shade_y := 1.0
	var green := _mat(Color(0.10, 0.28, 0.16), 0.25, 0.2)
	var shade := CylinderMesh.new()
	shade.top_radius = 0.06
	shade.bottom_radius = 0.24
	shade.height = 0.15
	shade.radial_segments = 24
	shade.cap_bottom = false
	var inner := _mat(Color(0.95, 0.92, 0.85), 0.6)
	inner.cull_mode = BaseMaterial3D.CULL_FRONT
	_mi(shade, green, Vector3(PAPER_C.x, shade_y, 0), Vector3.ZERO, false)
	var inside := _mi(shade, inner, Vector3(PAPER_C.x, shade_y - 0.001, 0), Vector3.ZERO, false)
	inside.scale = Vector3(0.98, 1.0, 0.98)
	var bulb := SphereMesh.new()
	bulb.radius = 0.04
	bulb.height = 0.08
	var bm := _mat(Color(1, 0.95, 0.8), 0.3)
	bm.emission_enabled = true
	bm.emission = Color(st.lamp_color)
	bm.emission_energy_multiplier = 4.0
	_mi(bulb, bm, Vector3(PAPER_C.x, shade_y - 0.05, 0), Vector3.ZERO, false)
	var cord := CylinderMesh.new()
	cord.top_radius = 0.004
	cord.bottom_radius = 0.004
	cord.height = 2.0
	_mi(cord, _mat(Color(0.1, 0.1, 0.1), 0.6), Vector3(PAPER_C.x, shade_y + 1.07, 0), Vector3.ZERO, false)
	lamp = SpotLight3D.new()
	lamp.name = "Lamp"
	lamp.light_color = st.lamp_color
	lamp.light_energy = float(st.lamp_energy)
	lamp.spot_range = 3.2
	lamp.spot_angle = 52.0
	lamp.spot_angle_attenuation = 0.8
	lamp.spot_attenuation = 0.6
	lamp.shadow_enabled = is_open
	lamp.shadow_blur = 1.5
	lamp.position = Vector3(PAPER_C.x, shade_y - 0.06, 0)
	lamp.rotation = Vector3(-PI * 0.5, 0, 0)
	_model.add_child(lamp)
	if bool(st.lit_from_below):
		var under := OmniLight3D.new()
		under.light_color = Color(0.7, 0.9, 1.0)
		under.light_energy = 1.2
		under.omni_range = 1.2
		under.position = Vector3(PAPER_C.x, TOP_Y - 0.2, 0)
		_model.add_child(under)


# --- Karte ↔ Tisch ------------------------------------------------------------------------------------

## Weltpunkt (Sim x/z) → Punkt auf der Papierkarte (Tisch-lokal).
func map_to_local(world: Vector3) -> Vector3:
	var wr := MapRelief.world_rect()
	var u := (world.x - wr.position.x) / wr.size.x
	var v := (world.z - wr.position.y) / wr.size.y
	return Vector3(PAPER_C.x - MAP_SIDE * 0.5 + u * MAP_SIDE, MAP_Y, PAPER_C.z - MAP_SIDE * 0.5 + v * MAP_SIDE)


func local_to_map(local: Vector3) -> Vector3:
	var wr := MapRelief.world_rect()
	var u := (local.x - (PAPER_C.x - MAP_SIDE * 0.5)) / MAP_SIDE
	var v := (local.z - (PAPER_C.z - MAP_SIDE * 0.5)) / MAP_SIDE
	return Vector3(wr.position.x + u * wr.size.x, 0.0, wr.position.y + v * wr.size.y)


## Meter Gelände je Meter Tisch.
static func world_per_table_m() -> float:
	return MapRelief.world_rect().size.x / MAP_SIDE


# --- Kamera ---------------------------------------------------------------------------------------------

## Gewünschte Kamera (Tisch-lokal) für Mitte (Welt x/z) und Abstand; je näher, desto flacher der Blick.
func camera_pose(center: Vector2, dist: float) -> Transform3D:
	var target := map_to_local(Vector3(center.x, 0, center.y))
	var f := clampf((dist - DIST_MIN) / (DIST_MAX - DIST_MIN), 0.0, 1.0)
	var pitch := deg_to_rad(lerpf(50.0, 64.0, f))
	var vp := get_viewport()
	var aspect := 16.0 / 9.0
	if vp != null and vp.get_visible_rect().size.y > 0.0:
		aspect = vp.get_visible_rect().size.x / vp.get_visible_rect().size.y
	target.x += view_shift * 2.0 * dist * tan(deg_to_rad(FOV * 0.5)) * aspect
	var pos := target + Vector3(0, sin(pitch), cos(pitch)) * dist
	return Transform3D(Basis(), pos).looking_at(target, Vector3.UP)


func set_view(center: Vector2, dist: float) -> void:
	view_center = center
	view_dist = clampf(dist, DIST_MIN, DIST_MAX)
	_want = camera_pose(view_center, view_dist)


## Kamera sofort auf die gewünschte Lage (Tests, Bilder).
func snap_camera() -> void:
	_open_t = -1.0
	camera.transform = _want


## Tisch öffnen: Kamera schwenkt aus dem bisherigen Blick (falls vorhanden) auf den Tisch.
func open() -> void:
	is_open = true
	var vp := get_viewport()
	_prev_cam = vp.get_camera_3d() if vp != null else null
	if _prev_cam == camera:
		_prev_cam = null
	tier = TableEpoch.tier_for(Economy.current.nation(nation_id) if Economy.current != null else null)
	if _model == null or int(_model.get_meta("tier", 0)) != tier:
		build(tier)
	if _prev_cam != null and _prev_cam.is_inside_tree():
		_from = global_transform.affine_inverse() * _prev_cam.global_transform
		camera.fov = _prev_cam.fov
		_open_t = 0.0
	else:
		_open_t = -1.0
	camera.transform = _from if _open_t >= 0.0 else _want
	camera.make_current()
	if lamp != null:
		lamp.shadow_enabled = true       # Figurenschatten nur bei offenem Tisch (Leistung)


func close() -> void:
	is_open = false
	_open_t = -1.0
	if lamp != null:
		lamp.shadow_enabled = false
	if camera != null:
		camera.clear_current(false)
	if _prev_cam != null and is_instance_valid(_prev_cam) and _prev_cam.is_inside_tree():
		_prev_cam.make_current()
	_prev_cam = null


func _process(dt: float) -> void:
	if not is_open or camera == null:
		return
	if _open_t >= 0.0:
		_open_t = minf(1.0, _open_t + dt / OPEN_S)
		var e := _open_t * _open_t * (3.0 - 2.0 * _open_t)
		camera.transform = _from.interpolate_with(_want, e)
		camera.fov = lerpf(camera.fov, FOV, e)
		if _open_t >= 1.0:
			_open_t = -1.0
	else:
		camera.fov = FOV
		camera.transform = camera.transform.interpolate_with(_want, 1.0 - exp(-dt * 12.0))


func is_animating() -> bool:
	return _open_t >= 0.0


# --- Bildschirm ↔ Karte ---------------------------------------------------------------------------------

func world_to_screen(world: Vector3) -> Vector2:
	if camera == null or not camera.is_inside_tree():
		return Vector2.ZERO
	return camera.unproject_position(to_global(map_to_local(world)))


func screen_to_world(s: Vector2) -> Vector3:
	if camera == null or not camera.is_inside_tree():
		return Vector3.ZERO
	var inv := global_transform.affine_inverse()
	var o := inv * camera.project_ray_origin(s)
	var d := inv.basis * camera.project_ray_normal(s)
	if absf(d.y) < 1e-5:
		return local_to_map(o)
	var t := (MAP_Y - o.y) / d.y
	return local_to_map(o + d * t)
