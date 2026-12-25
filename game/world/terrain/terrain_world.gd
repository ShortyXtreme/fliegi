class_name TerrainWorld
extends Node3D
## Höhenkarten-Gelände 40 × 40 km (Paket 12). Szene: world/terrain/terrain_world.tscn,
## geht aber auch mit TerrainWorld.new(). Schnittstelle wie TestWorld: runway_spawn(index),
## RUNWAY_DIR, dazu height_at(x, z), runway_start(), airfield_count(), targets().
## Meldet sich bei WorldGround als Höhen-Provider an (Geschosse, KI-Bodenschutz).
##
## Aufbau: 16 × 16 Kacheln à 2,5 km, je StaticBody3D (Layers.WORLD) mit HeightMapShape3D
## (129² Punkte, ~19,5 m) und drei Mesh-LODs (Schritt 1/4/16) mit Sichtweiten-Umschaltung.
## Alle Kacheln hängen unter dem Knoten "Terrain"; dessen globale Lage ist der Bezug für
## height_at (so bleibt height_at bei Floating-Origin-Verschiebungen richtig).
##
## height_at() rechnet mit derselben Dreiecksteilung wie die Physik (Jolt-Höhenfeld):
## je Zelle zwei Dreiecke mit der Diagonale (i+1, j)–(i, j+1). Auf den Gitterlinien ist das
## gleich der bilinearen Interpolation, innerhalb der Zelle weicht die Bilineare um wenige
## Zentimeter ab; gemessen gegen Raycasts < 1 mm (Test world/test_terrain).

const RUNWAY_DIR := Vector3(0, 0, -1)
const DATA_PATH := "res://world/terrain/data/terrain_main.res"
## M3.4: 1.300 × 60 m (M3.3: 900 × 40 m); die geglättete Platzfläche ist 1.560 × 340 m.
const RUNWAY_LENGTH := 1300.0
const RUNWAY_WIDTH := 60.0
## Sichtweite: Ende des fernsten LODs; Nebel ist darauf abgestimmt.
## M3.16 (K3): 19 -> 60 km – mit dem Außenring läuft das Land im Nebel aus statt an einer Kante.
const VIEW_DISTANCE := 60000.0
const LOD_STEPS := [1, 4, 16]
const LOD_RANGES := [[0.0, 3200.0], [3200.0, 9000.0], [9000.0, VIEW_DISTANCE]]

@export var data_path := DATA_PATH
## Optik bauen (Meshes, Himmel, Platz-Ausstattung). Headless standardmäßig aus.
@export var build_visuals := true
## Standard-Flugplatz für runway_spawn().
@export var default_airfield := 0

var data: TerrainData
var terrain_root: Node3D
var sun: DirectionalLight3D
var heights := PackedFloat32Array()

var vegetation: Vegetation
## Prüfung Boden: Baum-Abfrage (Kollision ohne Physikkörper, siehe TreeObstacles)
var trees: TreeObstacles
## M3.8: Gewässernetz (Hauptfluss + Bäche), Wasserflächen (nur Optik) und Brücken
var water_net: RiverNet
var water: RiverWater
var bridges: Array[Node3D] = []
var _materials: Array[ShaderMaterial] = []
var _shader_origin := Vector3.ZERO
var _n := 0
var _sp := 1.0
var _inv_sp := 1.0
var _half := 0.0

static var _cache := {}   # Pfad -> {data, heights, shapes, tex, noise_img, warp_imgs}
## M3.7: Kantenlängen der Verzerrungs-Texturen (warp_lo, warp_mid), siehe terrain.gdshader
const WARP_SIZES := [24, 64]


func _init() -> void:
	if DisplayServer.get_name() == "headless":
		build_visuals = false


func _enter_tree() -> void:
	WorldGround.set_provider(self)
	if data == null:
		_load()
	# M3.9: Gelände-Windgitter (Hangwind, Lee, Tal, Rauigkeit, Thermik)
	Weather.set_terrain(WindTerrain.for_terrain(self), self)


func _exit_tree() -> void:
	WorldGround.clear_provider(self)
	Weather.clear_terrain(self)
	GraphicsQuality.remove_cloud_listener(_on_clouds_setting)


func _ready() -> void:
	_build_tiles()
	_build_airfields()
	_build_targets()
	# M3.8: Brücken (mit Kollision, Gruppe "bridge") und Wasserflächen
	bridges = Bridges.build_all(self)
	# Prüfung Boden: Baumkollision für Flugzeuge überall (auch headless/Server), ohne Körper
	trees = TreeObstacles.new()
	trees.name = "TreeObstacles"
	trees.setup(self)
	add_child(trees)
	if build_visuals:
		_build_environment()
		_build_bake()
		water = RiverWater.create(self)
		terrain_root.add_child(water)
		if far_ring_enabled and OS.get_environment("FAR_RING") != "0":
			far_ring = build_far_ring()   # M3.16 (K3): kein harter Kartenrand
		# M3.7: Bäume, Büsche, Gras (nur mit Optik; Stufe aus den Einstellungen)
		vegetation = Vegetation.new()
		vegetation.setup(self)
		add_child(vegetation)


func _process(_dt: float) -> void:
	_sync_shader_origin()
	_update_sky()


## Gelände-Bezug an die Shader geben (nach Floating-Origin-Verschiebung).
func _sync_shader_origin() -> void:
	var o := origin()
	if o == _shader_origin or _materials.is_empty():
		return
	_shader_origin = o
	for m in _materials:
		m.set_shader_parameter("terrain_origin", o)


# --- Daten ------------------------------------------------------------------------

func _load() -> void:
	var c: Dictionary = _cache.get(data_path, {})
	if c.is_empty():
		var td: TerrainData = load(data_path)
		c = {"data": td, "heights": td.decode_heights(), "shapes": [], "tex": null, "noise_img": null, "warp_imgs": [],
			"net": RiverNet.from_data(td.waters, td.size_m)}
		_cache[data_path] = c
	data = c.data
	heights = c.heights
	water_net = c.net
	_n = data.samples
	_sp = data.spacing()
	_inv_sp = 1.0 / _sp
	_half = data.size_m * 0.5


func _cells() -> int:
	return (_n - 1) / data.tiles


func _tile_shape(tx: int, tz: int) -> HeightMapShape3D:
	var c: Dictionary = _cache[data_path]
	var shapes: Array = c.shapes
	if shapes.is_empty():
		shapes.resize(data.tiles * data.tiles)
	var k := tz * data.tiles + tx
	if shapes[k] == null:
		var cells := _cells()
		var w := cells + 1
		var md := PackedFloat32Array()
		for j in w:
			var row := (tz * cells + j) * _n + tx * cells
			md.append_array(heights.slice(row, row + w))
		var s := HeightMapShape3D.new()
		s.map_width = w
		s.map_depth = w
		s.map_data = md
		shapes[k] = s
	return shapes[k]


# --- Abfragen ---------------------------------------------------------------------

## Bezug der Gelände-Koordinaten in der Szene (verschiebt sich mit Floating Origin).
func origin() -> Vector3:
	return terrain_root.global_position if terrain_root and terrain_root.is_inside_tree() else Vector3.ZERO


## Bodenhöhe an Szenen-Koordinaten (x, z), identisch zum Physik-Höhenfeld.
func height_at(x: float, z: float) -> float:
	var o := origin()
	return height_at_terrain(x - o.x, z - o.z) + o.y


## Bodenhöhe in Gelände-Koordinaten (absolut, Kartenmitte = 0).
func height_at_terrain(x: float, z: float) -> float:
	var fx := clampf((x + _half) * _inv_sp, 0.0, _n - 1.0)
	var fz := clampf((z + _half) * _inv_sp, 0.0, _n - 1.0)
	var i := mini(int(fx), _n - 2)
	var j := mini(int(fz), _n - 2)
	var u := fx - i
	var v := fz - j
	var k := j * _n + i
	var h10 := heights[k + 1]
	var h01 := heights[k + _n]
	if u + v <= 1.0:
		var h00 := heights[k]
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	var h11 := heights[k + _n + 1]
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)


## Bilineare Höhe (glatt, z. B. für Kamera/Optik). Weicht innerhalb einer Zelle um
## wenige Zentimeter von height_at ab.
func height_at_bilinear(x: float, z: float) -> float:
	var o := origin()
	var fx := clampf((x - o.x + _half) * _inv_sp, 0.0, _n - 1.0)
	var fz := clampf((z - o.z + _half) * _inv_sp, 0.0, _n - 1.0)
	var i := mini(int(fx), _n - 2)
	var j := mini(int(fz), _n - 2)
	var u := fx - i
	var v := fz - j
	var k := j * _n + i
	var a := lerpf(heights[k], heights[k + 1], u)
	var b := lerpf(heights[k + _n], heights[k + _n + 1], u)
	return lerpf(a, b, v) + o.y


## M3.8: Wasserspiegel (Szenen-y) an (x, z), wenn dort Wasser steht (im Wasserlauf und Boden
## unter dem Spiegel), sonst NAN.
func water_level_at(x: float, z: float) -> float:
	if water_net == null:
		return NAN
	var o := origin()
	var lv := water_net.level_at(x - o.x, z - o.z)
	if is_nan(lv) or height_at_terrain(x - o.x, z - o.z) >= lv:
		return NAN
	return lv + o.y


## M3.8: Abstand zur Wasserkante (m, < 0 im Wasser, INF = kein Gewässer in der Nähe), Szenen-Koord.
func water_edge_dist(x: float, z: float) -> float:
	if water_net == null:
		return INF
	var o := origin()
	return water_net.edge_dist(x - o.x, z - o.z)


func normal_at(x: float, z: float) -> Vector3:
	var d := _sp
	return Vector3(height_at(x - d, z) - height_at(x + d, z), 2.0 * d, height_at(x, z - d) - height_at(x, z + d)).normalized()


func airfield_count() -> int:
	return data.airfields.size()


## Flugplatz-Daten {name, center (Gelände-Koord.), length, width, nation}.
func airfield(i: int) -> Dictionary:
	return data.airfields[i]


## Südliche Pistenschwelle in Szenen-Koordinaten (gestartet wird Richtung -Z).
func runway_start(airfield_index: int = -1) -> Vector3:
	if airfield_index < 0:
		airfield_index = default_airfield
	var c: Vector3 = data.airfields[airfield_index].center
	var p := c + Vector3(0, 0, RUNWAY_LENGTH * 0.5 - 20.0) + origin()
	p.y = height_at(p.x, p.z)
	return p


## Startpunkt auf der Piste (Index für Versatz), wie TestWorld.runway_spawn.
func runway_spawn(index: int = 0, airfield_index: int = -1) -> Vector3:
	var p := runway_start(airfield_index) + RUNWAY_DIR * (10.0 + index * 40.0) + Vector3(index * 12.0, 0, 0)
	p.y = height_at(p.x, p.z)
	return p


## M3 (Paket 0b): Bodenplan des Platzes i (AirfieldLayout, Punkte lokal, center in
## Szenenkoordinaten). Lädt res://ground_ops/airfield/data/airfield_<i>.tres (Paket 8),
## sonst Ersatzplan passend zu den Gebäuden aus _build_airfields().
const AIRFIELD_LAYOUT_PATH := "res://ground_ops/airfield/data/airfield_%d.tres"
var _layouts := {}


func airfield_layout(i: int = -1) -> AirfieldLayout:
	if i < 0:
		i = default_airfield
	if not _layouts.has(i):
		var af: Dictionary = data.airfields[i]
		var l: AirfieldLayout = null
		var p := AIRFIELD_LAYOUT_PATH % i
		if ResourceLoader.exists(p):
			l = (load(p) as AirfieldLayout).duplicate()
		if l == null:
			l = AirfieldLayout.make_default(i, RUNWAY_LENGTH, RUNWAY_WIDTH, int(af.get("nation", Nations.NONE)))
		_layouts[i] = l
	var lay: AirfieldLayout = _layouts[i]
	lay.center = to_scene(data.airfields[i].center)   # folgt dem Floating Origin
	return lay


## Ziel-Marker (Daten aus der Ressource, Positionen in Gelände-Koordinaten).
func targets(type: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in data.targets:
		if type == "" or t.type == type:
			out.append(t)
	return out


func to_scene(terrain_pos: Vector3) -> Vector3:
	return terrain_pos + origin()


# --- Aufbau -----------------------------------------------------------------------

func _build_tiles() -> void:
	terrain_root = Node3D.new()
	terrain_root.name = "Terrain"
	add_child(terrain_root)
	var cells := _cells()
	var tile_m := cells * _sp
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	var meshes := []
	if build_visuals:
		for s in LOD_STEPS:
			meshes.append(_lod_mesh(cells, s))
			var m := _material()
			m.set_shader_parameter("lod_step", float(s))
			_materials.append(m)
	for tz in data.tiles:
		for tx in data.tiles:
			var body := StaticBody3D.new()
			body.name = "Tile_%d_%d" % [tx, tz]
			body.collision_layer = Layers.WORLD
			body.collision_mask = 0
			body.physics_material_override = pm
			body.position = Vector3(-_half + (tx + 0.5) * tile_m, 0, -_half + (tz + 0.5) * tile_m)
			var cs := CollisionShape3D.new()
			cs.shape = _tile_shape(tx, tz)
			cs.scale = Vector3(_sp, 1.0, _sp)
			body.add_child(cs)
			if build_visuals:
				var k := (tz * data.tiles + tx) * 2
				var mn := data.tile_minmax[k] - 45.0
				var mx := data.tile_minmax[k + 1] + 1.0
				var aabb := AABB(Vector3(-tile_m * 0.5, mn, -tile_m * 0.5), Vector3(tile_m, mx - mn, tile_m))
				for l in LOD_STEPS.size():
					var mi := MeshInstance3D.new()
					mi.name = "LOD%d" % l
					mi.mesh = meshes[l]
					mi.material_override = _materials[l]
					mi.custom_aabb = aabb
					mi.visibility_range_begin = LOD_RANGES[l][0]
					mi.visibility_range_end = LOD_RANGES[l][1]
					# ohne Margins: mit Margins (Hysterese) blieben einzelne Kacheln leer
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					body.add_child(mi)
			terrain_root.add_child(body)


## Gitter-Mesh einer Kachel: VERTEX.xz = Gitterindex (0..cells), VERTEX.y = 1 für Schürze.
## Dreiecksteilung wie das Physik-Höhenfeld (Diagonale (i+1, j)–(i, j+1)).
static func _lod_mesh(cells: int, step: int) -> ArrayMesh:
	var n := cells / step
	var w := n + 1
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in w:
		for i in w:
			verts.append(Vector3(i * step, 0, j * step))
	for j in n:
		for i in n:
			var a := j * w + i
			var b := a + 1
			var c := a + w
			var d := c + 1
			# Dreiecke (a, b, c) und (b, d, c), Diagonale b–c wie Jolt
			idx.append_array([a, b, c, b, d, c])
	# Schürzen an den vier Rändern gegen Risse zwischen LODs
	var edges := [[], [], [], []]
	for k in w:
		edges[0].append(k)                  # z = 0
		edges[1].append((w - 1) * w + k)    # z = max
		edges[2].append(k * w)              # x = 0
		edges[3].append(k * w + w - 1)      # x = max
	for e in 4:
		var base := verts.size()
		for k in w:
			var v := verts[edges[e][k]]
			verts.append(Vector3(v.x, 1.0, v.z))
		for k in n:
			var t0: int = edges[e][k]
			var t1: int = edges[e][k + 1]
			var b0 := base + k
			var b1 := base + k + 1
			# beidseitig, damit die Orientierung egal ist
			idx.append_array([t0, t1, b1, t0, b1, b0, t0, b1, t1, t0, b0, b1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = normals
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _material() -> ShaderMaterial:
	var c: Dictionary = _cache[data_path]
	if not c.has("creek"):
		var cl := water_net.creek_lookup(_n, data.size_m)
		c["creek"] = [ImageTexture.create_from_image(cl.idx), ImageTexture.create_from_image(cl.seg)]
	if c.tex == null:
		var himg := Image.create_from_data(_n, _n, false, Image.FORMAT_RF, heights.to_byte_array())
		var mimg := data.decode_mask()
		mimg.generate_mipmaps()
		var nn := FastNoiseLite.new()
		nn.seed = data.seed
		nn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		nn.frequency = 4.0 / 512.0
		nn.fractal_octaves = 4
		var nimg := nn.get_seamless_image(512, 512)
		nimg.convert(Image.FORMAT_L8)
		nimg.generate_mipmaps()
		c.tex = [ImageTexture.create_from_image(himg), ImageTexture.create_from_image(mimg), ImageTexture.create_from_image(nimg)]
		c.tex.append_array(_detail_textures(data.seed))
		# M3.7: Verzerrungs-Texturen (grobe Oktaven) – Bilder bleiben für VegetationGen im Cache
		c.noise_img = nimg
		c.warp_imgs = []
		for sz in WARP_SIZES:
			var w := nimg.duplicate() as Image
			w.clear_mipmaps()
			w.resize(sz, sz, Image.INTERPOLATE_LANCZOS)
			c.warp_imgs.append(w)
			c.tex.append(ImageTexture.create_from_image(w))
		# M3.8: Uferabstand/Wasserspiegel (tex[8])
		var simg := data.decode_shore()
		if simg.is_empty():
			simg = Image.create(_n, _n, false, Image.FORMAT_RGBA8)
			simg.fill(Color8(255, 0, 0, 0))
		c.tex.append(ImageTexture.create_from_image(simg))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/terrain/terrain.gdshader")
	mat.set_shader_parameter("heightmap", c.tex[0])
	mat.set_shader_parameter("mask_tex", c.tex[1])
	mat.set_shader_parameter("noise_tex", c.tex[2])
	mat.set_shader_parameter("detail_tex", c.tex[3])
	mat.set_shader_parameter("cell_tex", c.tex[4])
	mat.set_shader_parameter("detail_nrm", c.tex[5])
	mat.set_shader_parameter("warp_lo", c.tex[6])
	mat.set_shader_parameter("warp_mid", c.tex[7])
	mat.set_shader_parameter("shore_tex", c.tex[8])
	mat.set_shader_parameter("spacing", _sp)
	mat.set_shader_parameter("half_size", _half)
	mat.set_shader_parameter("samples", _n)
	mat.set_shader_parameter("tile_cells", _cells())
	# M3.13: echte Boden-Texturen je Qualitätsstufe (Niedrig: prozedurale Kacheln)
	mat.set_shader_parameter("creek_idx", c.creek[0])
	mat.set_shader_parameter("creek_seg", c.creek[1])
	mat.set_shader_parameter("creek_on", 1.0)
	GroundTextures.bind(mat, "terrain")
	return mat


## M3.16 (PO-Wunsch K3): Außenring ohne Kollision bis FAR_RING_M über den Kartenrand hinaus.
## Gitter FAR_CELL m; innen FAR_OVERLAP m unter das echte Gelände geschoben (25 m tiefer, verdeckt),
## am Rand 3 m unter der Randhöhe (Kachel-Schürzen decken den Spalt), nach außen über FAR_BLEND m in
## Rausch-Hügel um die mittlere Randhöhe. Großfarbe: terrain_far.gdshader, Dunst: Godots Nebel.
const FAR_RING_M := 60000.0
const FAR_CELL := 600.0
const FAR_OVERLAP := 600.0
const FAR_BLEND := 9000.0
const FAR_HILLS := 160.0
var far_ring: MeshInstance3D
## Tests/Vergleichsbilder: Außenring abschalten (auch per Umgebung FAR_RING=0).
static var far_ring_enabled := true


func far_height(x: float, z: float, mean: float, n: FastNoiseLite) -> float:
	var out := maxf(absf(x), absf(z)) - _half
	var edge := height_at_terrain(clampf(x, -_half, _half), clampf(z, -_half, _half))
	if out < 0.0:
		return edge - 25.0
	var far := mean + n.get_noise_2d(x, z) * FAR_HILLS + n.get_noise_2d(x * 3.1 + 500.0, z * 3.1) * FAR_HILLS * 0.25
	return lerpf(edge - 3.0, far, smoothstep(0.0, FAR_BLEND, out))


func build_far_ring() -> MeshInstance3D:
	var r := _half + FAR_RING_M
	var inner := _half - FAR_OVERLAP
	var cnt := int(ceil(2.0 * r / FAR_CELL)) + 1
	var n := FastNoiseLite.new()
	n.seed = data.seed + 41
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 1.0 / 9000.0
	n.fractal_octaves = 3
	var mean := 0.0
	var k := 0
	for i in 41:
		var t := -_half + 2.0 * _half * i / 40.0
		for e in [Vector2(t, -_half), Vector2(t, _half), Vector2(-_half, t), Vector2(_half, t)]:
			mean += height_at_terrain(e.x, e.y)
			k += 1
	mean /= maxf(k, 1)
	var hs := PackedFloat32Array()
	hs.resize(cnt * cnt)
	for j in cnt:
		for i in cnt:
			var x := -r + i * FAR_CELL
			var z := -r + j * FAR_CELL
			hs[j * cnt + i] = far_height(x, z, mean, n)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var vid := PackedInt32Array()
	vid.resize(cnt * cnt)
	vid.fill(-1)
	var used := func(i: int, j: int) -> bool:
		# Zelle (i, j) – (i+1, j+1) wird gebraucht, wenn sie nicht ganz im inneren Bereich liegt
		var x0 := -r + i * FAR_CELL
		var z0 := -r + j * FAR_CELL
		return not (x0 >= -inner and x0 + FAR_CELL <= inner and z0 >= -inner and z0 + FAR_CELL <= inner)
	for j in cnt - 1:
		for i in cnt - 1:
			if not used.call(i, j):
				continue
			var q := [j * cnt + i, j * cnt + i + 1, (j + 1) * cnt + i, (j + 1) * cnt + i + 1]
			for c in q:
				if vid[c] < 0:
					var ci: int = c % cnt
					var cj: int = c / cnt
					vid[c] = verts.size()
					verts.append(Vector3(-r + ci * FAR_CELL, hs[c], -r + cj * FAR_CELL))
					var hl := hs[cj * cnt + maxi(ci - 1, 0)]
					var hr := hs[cj * cnt + mini(ci + 1, cnt - 1)]
					var hd := hs[maxi(cj - 1, 0) * cnt + ci]
					var hu := hs[mini(cj + 1, cnt - 1) * cnt + ci]
					norms.append(Vector3(hl - hr, 2.0 * FAR_CELL, hd - hu).normalized())
			idx.append_array([vid[q[0]], vid[q[1]], vid[q[2]], vid[q[1]], vid[q[3]], vid[q[2]]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/terrain/terrain_far.gdshader")
	var c: Dictionary = _cache[data_path]
	if c.tex != null:
		mat.set_shader_parameter("noise_tex", c.tex[2])
		mat.set_shader_parameter("warp_lo", c.tex[6])
		mat.set_shader_parameter("warp_mid", c.tex[7])
	mat.set_shader_parameter("half_size", _half)
	var mi := MeshInstance3D.new()
	mi.name = "FarRing"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(mi)
	return mi


## M3.7: kleine kachelbare Detail-Texturen (je 512², zur Laufzeit, keine Bilddateien):
## fBm (Grasbüschel/Krume), Zellen (Schollen, Steine, Felsrisse), Normal-Detail aus beidem.
static func _detail_textures(seed_: int) -> Array:
	var fb := FastNoiseLite.new()
	fb.seed = seed_ + 11
	fb.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fb.frequency = 8.0 / 512.0
	fb.fractal_octaves = 5
	fb.fractal_gain = 0.55
	var fimg := fb.get_seamless_image(512, 512)
	fimg.convert(Image.FORMAT_L8)
	var ce := FastNoiseLite.new()
	ce.seed = seed_ + 23
	ce.noise_type = FastNoiseLite.TYPE_CELLULAR
	ce.frequency = 12.0 / 512.0
	ce.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	ce.fractal_type = FastNoiseLite.FRACTAL_NONE
	ce.domain_warp_enabled = true
	ce.domain_warp_amplitude = 6.0
	var cimg := ce.get_seamless_image(512, 512)
	cimg.convert(Image.FORMAT_L8)
	# Normal-Detail: Höhe = fBm + Zellränder
	var fa := fimg.get_data()
	var ca := cimg.get_data()
	for i in fa.size():
		fa[i] = (fa[i] * 5 + ca[i] * 3) >> 3
	var bimg := Image.create_from_data(512, 512, false, Image.FORMAT_L8, fa)
	bimg.convert(Image.FORMAT_RGBA8)
	bimg.bump_map_to_normal_map(3.0)
	var out := []
	for img in [fimg, cimg, bimg]:
		img.generate_mipmaps()
		out.append(ImageTexture.create_from_image(img))
	return out


## M3.7: Bilder für die CPU-Nachrechnung der Felder (VegetationGen): [Rauschen 512², warp_lo, warp_mid].
## Baut die Gelände-Texturen bei Bedarf (auch ohne Optik nutzbar).
func field_images() -> Array:
	var c: Dictionary = _cache[data_path]
	if c.tex == null:
		_material()
	return [c.noise_img, c.warp_imgs[0], c.warp_imgs[1]]


## M3.7: Gelände-Texturen [Höhen, Maske, Rauschen, Detail, Zellen, Normal-Detail, warp_lo,
## warp_mid, M3.8 Ufer] (für Gras-, Wasser-Shader).
func terrain_textures() -> Array:
	var c: Dictionary = _cache[data_path]
	if c.tex == null:
		_material()
	return c.tex


## G3: vorberechnete Geländeschatten (TerrainBake) für die feste Sonne; per Umgebung BAKE=0 abschaltbar
## (Vergleichsbilder). Ergebnis als bake_tex an alle Gelände-LODs.
var bake: TerrainBake
static var bake_enabled := true


func _build_bake() -> void:
	if not bake_enabled or OS.get_environment("BAKE") == "0" or _materials.is_empty():
		return
	var c: Dictionary = _cache[data_path]
	bake = TerrainBake.create(c.tex[0], _n, _sp, sun.global_basis.z.normalized() if sun != null \
		else Basis.from_euler(sun_rotation() * (PI / 180.0)).z)
	add_child(bake)
	var t := bake.result()
	for m in _materials:
		m.set_shader_parameter("bake_tex", t)
		m.set_shader_parameter("bake_on", 1.0)
	Atmosphere.status["bake"] = true


## M3.7: Radius der Baum-Modelle (Vegetation) an den Gelände-Shader (Waldboden statt Kronen).
func set_tree_radius(r: float) -> void:
	for m in _materials:
		m.set_shader_parameter("tree_radius", r)


## M3.13: Himmel aus HDRI-Panoramen (Poly Haven, CC0): kloofendal_48d_partly_cloudy (Standard) und
## quarry_cloudy (bedeckt, wenn Weather.overcast_at() es meldet – um eine Kaltfront). Beide im
## Shader world/terrain/sky_hdri.gdshader überblendet; Umgebungslicht und Reflexionen kommen aus
## demselben Himmel. Die Sonne steht wie im HDRI (Azimut 216°, Höhe 48°, Nachmittag).
## Fehlen die Dateien (Paket), bleibt der prozedurale Himmel aus M3.x.
const SKY_CLEAR := "res://assets/textures/polyhaven/himmel_klar_2k.hdr"
const SKY_OVERCAST := "res://assets/textures/polyhaven/himmel_bedeckt_2k.hdr"
## Helligkeit der Panoramen (bedeckt ist im Original heller als der klare Himmel ohne Sonne)
const SKY_ENERGY := [1.0, 0.5]
## Sonnen- und Umgebungslicht, Tonemapping, Glow, SSAO: GraphicsQuality (Grafik-Schritt 1; bis M3.18
## Sonne 0,75/0,24, Umgebung 0,55, Filmic Weiß 6).
## Grafik-Schritt 2 (G5): Dichte und Farbe des Nebels kommen aus dem Atmosphärenmodell (Atmosphere,
## world/sky/atmosphere.gdshaderinc); bis M4.1 Godot-Tiefennebel 7 · 10⁻⁵ … 1,1 · 10⁻⁴/m. FOG_COLOR bleibt
## die Horizontfarbe des Himmelsverlaufs.
const FOG_COLOR := [Color(0.68, 0.75, 0.83), Color(0.62, 0.65, 0.68)]
## Screenshots/Tests: Bedeckung erzwingen (0..1), < 0 = Wetter
static var overcast_override := -1.0

var env: Environment
var sky_mat: Material
var overcast := 0.0
## M3.16 (S5): Wolkenzug (m, Weltlage) und Windvektor; Kamera/Zug als globale Uniforms (sky_view,
## sky_cloud_ofs), damit die Radiance nicht jedes Bild neu entsteht.
var _cloud_ofs := Vector2.ZERO
## Zuletzt an sky_view übergebene Kamera (Weltlage, Tests/Diagnose).
var sky_view_pos := Vector3.ZERO
var _sky_level := -1
## Wolken-Prototyp: WorldEnvironment (Compositor) und volumetrische Wolken (null = einfacher Himmel)
var world_env: WorldEnvironment
var vol_clouds: VolumetricClouds
## Himmel je Texturqualität: [Auflösung des Wolkendurchgangs, Raymarch-Schritte]
const SKY_QUALITY := [["viertel", 28], ["halb", 48], ["halb", 64]]
const SKY_SHADER := "res://world/terrain/sky_hdri.gdshader"
static var _sky_shaders := {}


func _build_environment() -> void:
	var sky := Sky.new()
	sky.sky_material = _make_sky()
	# M3.16 (S5): der Shader nutzt weder TIME noch POSITION, die Radiance entsteht nur bei einer
	# Änderung (Bedeckung in 1/32-Schritten) neu – dann verteilt über mehrere Bilder
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# G5: Godots Nebel nur noch für Materialien ohne Atmosphären-Include (Flugzeuge, Hallen, Fahrzeuge)
	env.fog_enabled = true
	Atmosphere.apply_environment_fog(env, 200.0, 0.0, Vector3(-0.39, 0.74, 0.54).normalized(), Color(1, 0.9, 0.75), 0.0)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	world_env = we
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	# M3.13: Richtung wie die Sonne im HDRI (vorher -30°/-35°: gleiches Azimut, flacher)
	sun.rotation_degrees = sun_rotation()
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.05
	setup_sun_shadows(sun)
	add_child(sun)
	GraphicsQuality.register(env, sun)   # Tonemapping, Umgebungslicht, Glow, SSAO je Stufe
	GraphicsQuality.add_cloud_listener(_on_clouds_setting)
	_setup_cloud_shadow()
	overcast = -1.0
	_update_sky()
	_on_clouds_setting()


## Wolken-Prototyp: Einstellung „Wolken“ umsetzen. Volumetrisch nur mit Forward+/RenderingDevice
## (VolumetricClouds.supported); dann zeichnet der Himmels-Shader keine eigenen Wolken (cloud_steps 0).
func _on_clouds_setting() -> void:
	var want := GraphicsQuality.clouds == "volumetrisch" and VolumetricClouds.supported()
	if want and vol_clouds == null:
		vol_clouds = VolumetricClouds.create(self, world_env, sun)
		if vol_clouds != null:
			add_child(vol_clouds)
	elif not want and vol_clouds != null:
		vol_clouds.queue_free()
		vol_clouds = null
	if sky_mat is ShaderMaterial:
		(sky_mat as ShaderMaterial).set_shader_parameter("cloud_steps", 0 if vol_clouds != null else sky_steps(_sky_level))


## Sonnenschatten. M3.17 (F2 „Strich am Boden“, wandert mit der Kamera): Kaskaden-Übergänge überblendet
## statt hart umgeschaltet, Schatten laufen ab 60 % der Distanz aus. Grafik-Schritt 2 (G3): Reichweite und
## Aufteilung je Lage und Stufe (GraphicsQuality.apply_sun_shadows; bis M4.1 fest 800 m, 4 Kaskaden).
static func setup_sun_shadows(l: DirectionalLight3D, agl: float = 0.0) -> void:
	l.shadow_enabled = true
	l.directional_shadow_blend_splits = true
	l.directional_shadow_fade_start = 0.6
	GraphicsQuality.apply_sun_shadows(l, agl)


## Euler-Winkel der Sonne passend zum HDRI (polyhaven_meta.gd, HIMMEL_KLAR.sun = Richtung zur Sonne).
static func sun_rotation() -> Vector3:
	var d: Vector3 = GroundTextures.META.HIMMEL_KLAR.sun
	var b := Basis.looking_at(-d, Vector3.UP)
	return b.get_euler() * (180.0 / PI)


func _make_sky() -> Material:
	var m := ShaderMaterial.new()
	_sky_level = GroundTextures.level
	m.shader = sky_shader(_sky_level)
	m.set_shader_parameter("cloud_steps", sky_steps(_sky_level))
	var hdri := ResourceLoader.exists(SKY_CLEAR) and ResourceLoader.exists(SKY_OVERCAST)
	m.set_shader_parameter("has_hdri", 1.0 if hdri else 0.0)
	if hdri:
		m.set_shader_parameter("sky_clear", load(SKY_CLEAR))
		m.set_shader_parameter("sky_overcast", load(SKY_OVERCAST))
		m.set_shader_parameter("energy_clear", SKY_ENERGY[0])
		m.set_shader_parameter("energy_overcast", SKY_ENERGY[1])
		# bedeckter Himmel: hellste Stelle (Sonne hinter Wolken) zur Sonne drehen
		var az_c: float = GroundTextures.META.HIMMEL_KLAR.az
		var az_o: float = GroundTextures.META.HIMMEL_BEDECKT.az
		m.set_shader_parameter("u_offset_overcast", (az_o - az_c) / 360.0)
	# Horizont = Nebelfarbe (linear), damit Gelände und Himmel ineinander übergehen
	var fc := (FOG_COLOR[0] as Color).srgb_to_linear()
	m.set_shader_parameter("horizon_color", Vector3(fc.r, fc.g, fc.b))
	m.set_shader_parameter("cloud_noise", _cloud_noise())
	sky_mat = m
	return m


## M3.16 (S5): Himmels-Shader je Texturqualität (Niedrig: Wolken in Viertel-, sonst halber Auflösung).
static func sky_shader(level: int) -> Shader:
	var res: String = SKY_QUALITY[clampi(level, 0, 2)][0]
	if not _sky_shaders.has(res):
		var base: Shader = load(SKY_SHADER)
		if res == "halb":
			_sky_shaders[res] = base
		else:
			var sh := Shader.new()
			sh.code = base.code.replace("use_half_res_pass", "use_quarter_res_pass") \
				.replace("AT_HALF_RES_PASS", "AT_QUARTER_RES_PASS").replace("HALF_RES_COLOR", "QUARTER_RES_COLOR")
			_sky_shaders[res] = sh
	return _sky_shaders[res]


static func sky_steps(level: int) -> int:
	return int(SKY_QUALITY[clampi(level, 0, 2)][1])


## Kachelbares Wolken-Rauschen (512², fBm, zur Laufzeit – keine Bilddatei).
static func _cloud_noise() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 1937
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 6.0 / 512.0
	n.fractal_octaves = 4
	n.fractal_gain = 0.5
	var img := n.get_seamless_image(512, 512)
	img.convert(Image.FORMAT_L8)
	# Kontrast strecken (fBm bleibt sonst nahe 0,5): 1 %- und 99 %-Perzentil auf 0..1
	var d := img.get_data()
	var hist := PackedInt32Array()
	hist.resize(256)
	for v in d:
		hist[v] += 1
	var lo := 0
	var hi := 255
	var acc := 0
	for i in 256:
		acc += hist[i]
		if acc < d.size() / 100:
			lo = i
		if acc < d.size() * 99 / 100:
			hi = i + 1
	for i in d.size():
		d[i] = clampi((d[i] - lo) * 255 / maxi(hi - lo, 1), 0, 255)
	img = Image.create_from_data(512, 512, false, Image.FORMAT_L8, d)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## M3.13: Bedeckung aus dem Wetter (in 1/32-Schritten, damit die Radiance nicht jedes Bild neu
## gerechnet wird) auf Himmel, Sonne und Nebel.
func _update_sky() -> void:
	if env == null or sun == null:
		return
	var dt := get_process_delta_time()
	var oc := overcast_override if overcast_override >= 0.0 else Weather.overcast_at(Weather.time)
	oc = roundf(clampf(oc, 0.0, 1.0) * 32.0) / 32.0
	# Wolken ziehen mit dem Wind in Wolkenhöhe (ohne Wind langsam aus Westen). G6: Versatz deterministisch
	# aus Weather.time wie die Wetterkarte (CloudWeatherMap.drift) – Himmel, Wolkenschatten und volumetrische
	# Wolken laufen gleich, auf jedem Rechner (bis M4.1 je Bild aufsummiert).
	_cloud_ofs = CloudWeatherMap.drift(Weather.time)
	_update_cloud_shadow()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := WorldOrigin.to_abs(cam.global_position) if cam != null else Vector3(0, 100, 0)
	sky_view_pos = cp
	RenderingServer.global_shader_parameter_set(&"sky_view", Vector4(cp.x, cp.y, cp.z, 0.0))
	_update_atmosphere(cp, oc)
	RenderingServer.global_shader_parameter_set(&"sky_cloud_ofs", _cloud_ofs)
	if GroundTextures.level != _sky_level and sky_mat is ShaderMaterial:
		_sky_level = GroundTextures.level
		(sky_mat as ShaderMaterial).shader = sky_shader(_sky_level)
		(sky_mat as ShaderMaterial).set_shader_parameter("cloud_steps", 0 if vol_clouds != null else sky_steps(_sky_level))
	SkyStats.sample(cam, dt, _sky_level)
	if oc == overcast:
		return
	overcast = oc
	if sky_mat is ShaderMaterial:
		(sky_mat as ShaderMaterial).set_shader_parameter("overcast", oc)
	sun.light_energy = GraphicsQuality.sun_energy(oc)
	env.ambient_light_energy = GraphicsQuality.ambient_energy(oc)
	sun.light_color = Color(1.0, 0.95, 0.86).lerp(Color(0.92, 0.94, 1.0), oc)
	sun.shadow_opacity = lerpf(1.0, 0.45, oc)
	_atmo_key = Vector3.INF   # Nebel neu ableiten
	if sky_mat is ShaderMaterial:
		# M3.16 (K3/S12) → G5: Das Land läuft bis 60 km in den Dunst aus; der Himmel unter dem Horizont zeigt
		# dasselbe Land (mittlere Geländefarbe im Licht) durch dieselbe Atmosphäre – ohne Streifen.
		var gf := Atmosphere.ground_far(GraphicsQuality.sun_energy(oc) / GraphicsQuality.sun_energy(0.0), oc)
		(sky_mat as ShaderMaterial).set_shader_parameter("ground_far", Vector3(gf.r, gf.g, gf.b))
		(sky_mat as ShaderMaterial).set_shader_parameter("ground_haze", Vector3(gf.r, gf.g, gf.b) * 2.5)
		(sky_mat as ShaderMaterial).set_shader_parameter("land_height", _mean_height())
		# Grafik-Reste: dieselben Werte für den Übergang des fernen Lands in den Horizont (atmosphere.gdshaderinc)
		var hc := (FOG_COLOR[0] as Color).srgb_to_linear()
		var hv := Vector3(hc.r, hc.g, hc.b).lerp(Vector3(0.36, 0.39, 0.42) * 0.85, oc * 0.9)
		RenderingServer.global_shader_parameter_set(&"atmo_horizon", Vector4(hv.x, hv.y, hv.z, FAR_FADE_M))
		RenderingServer.global_shader_parameter_set(&"atmo_ground", Vector4(gf.r, gf.g, gf.b, _mean_height()))
		# Land läuft unter dem Horizont weiter (flache Welt bis 400 km): Blicke knapp unter den Horizont tauchen aus
		# der Höhe in die Dunstschicht am Boden ein und werden hell wie das ferne Gelände (kein dunkles Band)
		(sky_mat as ShaderMaterial).set_shader_parameter("land_far", SKY_LAND_FAR)


## G6: Wolkenschatten (cloud_shadow.gdshaderinc) – Wetterkarte und Schicht wie der Himmel.
## Stärke: Anteil des direkten Sonnenlichts, den eine dichte Wolke wegnimmt.
const CLOUD_SHADOW_STRENGTH := 0.85
const CLOUD_MAP_INFLUENCE := 0.25
var cloud_map: CloudWeatherMap
## Screenshots/Vergleich: Bedeckung der einfachen Wolkenschicht erzwingen (≥ 0; Standard 0,22)
static var cloud_cover_override := -1.0


func _setup_cloud_shadow() -> void:
	cloud_map = CloudWeatherMap.new(Weather.seed_value)
	RenderingServer.global_shader_parameter_set(&"cloud_weather_tex", cloud_map.texture)
	if sky_mat is ShaderMaterial:
		RenderingServer.global_shader_parameter_set(&"cloud_noise_tex",
			(sky_mat as ShaderMaterial).get_shader_parameter("cloud_noise"))


func _update_cloud_shadow() -> void:
	if cloud_map == null:
		return
	RenderingServer.global_shader_parameter_set(&"cloud_map", Vector4(_cloud_ofs.x, _cloud_ofs.y,
		CloudWeatherMap.WIDTH, CLOUD_MAP_INFLUENCE))
	var cov := 0.22   # coverage im Himmels-Shader (Standardwert)
	if cloud_cover_override >= 0.0 and sky_mat is ShaderMaterial:
		(sky_mat as ShaderMaterial).set_shader_parameter("coverage", cloud_cover_override)
	if sky_mat is ShaderMaterial and (sky_mat as ShaderMaterial).get_shader_parameter("coverage") != null:
		cov = float((sky_mat as ShaderMaterial).get_shader_parameter("coverage"))
	var mid := (VolumetricClouds.FLOOR + 600.0) if vol_clouds != null else 2150.0
	RenderingServer.global_shader_parameter_set(&"cloud_shadow", Vector4(1.0, cov, CLOUD_SHADOW_STRENGTH, mid))
	Atmosphere.status["clouds"] = "an (%s)" % ("volumetrisch, Wetterkarte" if vol_clouds != null else "einfach, Wetterkarte × Schicht")
	Atmosphere.status["hex"] = ["aus", "Maßstab B", "A + B"][clampi(GroundTextures.effective_level(), 0, 2)] \
		if GroundTextures.effective_level() > 0 else "aus"


const SKY_LAND_FAR := 400000.0
## Grafik-Reste: ab hier läuft das Land in den Horizont aus (bis 57 km, vor der Sichtweite 60 km).
const FAR_FADE_M := 24000.0


## G5: Atmosphäre je Bild (Kamera absolut, Sonne, Bedeckung); Godots Nebel (Flugzeuge, Gebäude) nur bei
## spürbarer Änderung der Kamerahöhe neu (25-m-Stufen).
var _atmo_key := Vector3.INF
var _mean_h := NAN


func _update_atmosphere(cp: Vector3, oc: float) -> void:
	var sd := sun.global_basis.z.normalized()
	var lc := sun.light_color.srgb_to_linear() * sun.light_energy
	Atmosphere.update(cp, sd, lc, oc)
	var agl := cp.y - height_at_terrain(cp.x, cp.z) if data != null else cp.y
	var key := Vector3(roundf(cp.y / 25.0), roundf(agl / 25.0), oc)
	if key != _atmo_key:
		_atmo_key = key
		Atmosphere.apply_environment_fog(env, cp.y, agl, sd, lc, oc)
	_update_shadows(agl)


## G3: Schattenkaskaden folgen der Höhe über Grund – geglättet (Zeitkonstante ≈ 1 s) und erst bei > 4 %
## Änderung der Reichweite gesetzt (kein Flimmern durch ständiges Neuverteilen der Kaskaden).
var _shadow_agl := 0.0
var shadow_dist_applied := 0.0
var _shadow_level := ""


func _update_shadows(agl: float) -> void:
	var dt := get_process_delta_time()
	_shadow_agl = lerpf(_shadow_agl, maxf(agl, 0.0), clampf(dt * 1.0, 0.0, 1.0)) if shadow_dist_applied > 0.0 \
		else maxf(agl, 0.0)
	var want := GraphicsQuality.shadow_distance(_shadow_agl)
	if _shadow_level != GraphicsQuality.shadows or absf(want - shadow_dist_applied) > 0.04 * maxf(shadow_dist_applied, 1.0):
		_shadow_level = GraphicsQuality.shadows
		GraphicsQuality.apply_sun_shadows(sun, _shadow_agl)
		shadow_dist_applied = sun.directional_shadow_max_distance
		Atmosphere.status["shadow_dist"] = shadow_dist_applied


func _mean_height() -> float:
	if is_nan(_mean_h):
		var acc := 0.0
		var k := 0
		if data != null:
			for j in range(0, _n, 64):
				for i in range(0, _n, 64):
					acc += heights[j * _n + i]
					k += 1
		_mean_h = acc / k if k > 0 else 150.0
	return _mean_h



## Pisten, Markierungen, Windsack; Hallen/Turm-Platzhalter nur ohne Gebäudemodelle (M3.1).
func _build_airfields() -> void:
	for ai in data.airfields.size():
		var af: Dictionary = data.airfields[ai]
		var node := Node3D.new()
		node.name = "Airfield%d" % ai
		node.position = af.center
		terrain_root.add_child(node)
		var start := Vector3(0, 0, RUNWAY_LENGTH * 0.5 - 20.0)
		# M3.1: Hallen, Tanklager und Bunker sind Modelle (AirfieldOps, AirfieldLayout); die grauen
		# Platzhalter-Klötze (Hallen, Turm) gibt es nur noch ohne Modelle.
		if not ResourceLoader.exists("res://assets/ground/hangar.glb"):
			var mat_hangar := _mat(Color(0.55, 0.52, 0.45))
			var mat_roof := _mat(Color(0.33, 0.29, 0.27))
			for i in 3:
				_static_box(node, start + Vector3(-90, 0, -120 - i * 48), Vector3(24, 8, 30), mat_hangar)
				_static_box(node, start + Vector3(-90, 8, -120 - i * 48), Vector3(25, 1, 31), mat_roof)
		# M3.4: Piste 1.300 × 60 m, Rollwege, Markierungen, Windsäcke, Platzrand, Gebäude
		AirfieldDressing.build(node, airfield_layout(ai), build_visuals)


## Ziel-Marker als Marker3D (Gruppe "terrain_targets", Metadaten type/name/radius/nation).
func _build_targets() -> void:
	var root := Node3D.new()
	root.name = "Targets"
	terrain_root.add_child(root)
	for t in data.targets:
		var m := Marker3D.new()
		m.name = String(t.name).validate_node_name()
		m.position = t.pos
		for key in ["type", "name", "radius", "nation"]:
			m.set_meta(key, t[key])
		m.add_to_group("terrain_targets")
		root.add_child(m)


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _static_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = pos + Vector3.UP * size.y * 0.5
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	if build_visuals:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		b.add_child(mi)
	parent.add_child(b)
