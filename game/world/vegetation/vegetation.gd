class_name Vegetation
extends Node3D
## M3.7: Vegetation um die Kamera – Bäume, Büsche, Hecken (MultiMesh je Zelle à 256 m, im
## Hintergrund erzeugt von VegetationGen) und Gras-Büschel (GPU, grass.gdshader).
## Nur mit Optik (TerrainWorld.build_visuals); headless gibt es keine Vegetation.
##
## Detailstufen je Instanz (tree.gdshader, tree_far.gdshader): LOD0 bis near_r um die Kamera (die CPU
## wählt die Instanzen bis near_r + NEAR_PAD um einen Bezugspunkt aus, neu ab 25 m Kamera-Weg), LOD1 bis
## lod_r, Bildkarten (Grafik G8) bis zur Sichtweite.
## M3.18 (G4 „Bäume springen“): die Wechsel LOD0↔LOD1 und LOD1↔LOD2 blenden über FADE_NEAR bzw.
## FADE_LOD Meter per Bildschirm-Dither über (beide Stufen zeichnen komplementäre Pixel, Gewicht
## aus der Instanz-Lage – kein hartes Umschalten); die MultiMesh-Gruppen einer Zelle entstehen und
## verschwinden mit Hysterese außerhalb des Blendbereichs. Plätze je Zelle sind fest (Seed aus der
## Zellnummer), ein Neuaufbau setzt jeden Baum wieder an dieselbe Stelle.
## Kollision: einfache Zylinder (Stamm + Krone) für Bäume in Zellen bis COLLIDE_R um die
## Kamera (Layers.WORLD) – tief fliegende Flugzeuge zerschellen daran. Büsche ohne Kollision.
## Platzflächen, Roll-/Fahrwege und die An-/Abflugschneisen bleiben frei (VegetationGen.keepout).
##
## M3.18 (G5 Ruckler „Vegetation 8–13 ms“ alle 0,2 s, auch auf 3.000 m und zu Fuß): kein Takt mehr,
## der alle ~500 Zellen auf einmal prüft. Je Bild läuft ein Zeiger über die Zellen (nächste
## zuerst) bis FRAME_BUDGET_US; Aufbauarbeit (MultiMesh je Art, Kollision je 64-m-Block als
## eigener Körper) zählt in dasselbe Budget, was nicht passt, folgt im nächsten Bild. Zellhöhen für
## den Abstand kommen aus einem Raster (einmal im Hintergrund gerechnet). Gemessen mit
## tests/diag/vegetation_perf_diag.gd (siehe Changelog M3.18).
##
## Einstellung "Vegetation" (GameSettings): Aus / Niedrig / Mittel / Hoch, Standard Mittel;
## im Selbsttest aus (Software-Darstellung, Laufzeit wie bisher).

const LEVELS := ["aus", "niedrig", "mittel", "hoch"]
const LABELS := ["Aus", "Niedrig", "Mittel", "Hoch"]
## Grafik G8: Werte je Stufe (Sichtweite, Gras, Detailradien, Schatten) stehen in GraphicsQuality.VEG.
## M3.18 (G4): Die CPU wählt LOD0-Instanzen bis NEAR_SEL_R um den Bezugspunkt (neu ab NEAR_MOVE
## Kamera-Weg); der sichtbare Nahring (NEAR_R, Blende FADE_NEAR) folgt im Shader stetig der Kamera.
## Vorher lag der Ring auf dem Bezugspunkt und sprang alle 25 m – ein ganzer Kranz Bäume wechselte
## auf einmal das Modell (der eigentliche „Bäume springen“-Effekt im Tiefflug).
## Auswahlradius = Nahradius + NEAR_PAD.
const NEAR_PAD := 45.0
const NEAR_MOVE := 25.0
const NEAR_MAX_AGL := 260.0
const COLLIDE_R := 700.0
const TREE_RADIUS := 0.45
## Gleichzeitige Zell-Aufgaben im WorkerThreadPool (M3.18: nach Kernen, 16 Kerne -> 3).
var max_tasks := clampi(OS.get_processor_count() / 4, 1, 3)
const CELL := VegetationGen.CELL
## M3.18 (G4): Blendbreite (m) LOD1↔Bildkarte um lod_r und LOD0↔LOD1 innen an near_r.
const FADE_LOD := 70.0
const FADE_NEAR := 25.0
## Hysterese der MultiMesh-Gruppen (m) über den Blendbereich hinaus: anlegen ab, abbauen erst ab.
const HYST_ON := 20.0
const HYST_OFF := 70.0
const COLLIDE_HYST := 60.0
## M3.18 (G5): Hauptthread-Budget je Bild (µs) für Zellprüfung und Aufbau;
## fertige Zellen je Bild übernehmen; Zellen je Bild auf Abbau prüfen.
const FRAME_BUDGET_US := 900
## Kollision: Blöcke je Zellkante (4 -> 64 m, ein Körper je Block).
const BODY_BLOCKS := 4
const COLLECT_MAX := 2
const NO_CELL := Vector2i(-1048576, -1048576)
const FREE_STEP := 32

## Aktive Stufe (Index in LEVELS); override_level >= 0 (Screenshots) hat Vorrang vor der Einstellung.
static var level := 2
static var override_level := -1

var tw: TerrainWorld
var gen: VegetationGen
var meshes := []          # je Art [lod0, lod1, Bildkarte]
var mats: Array[ShaderMaterial] = []      # nah, mittel
var far_mats: Array[ShaderMaterial] = []  # Bildkarten je Art
## Radien der Stufe (m): LOD1 → Bildkarte, Nahring
var lod_r := 330.0
var near_r := 95.0
## Vector2i -> {node, data, mmi1: [], mmi2: [], body (Halter der Block-Körper), body_g (nächster
## Block), body_done}
var cells := {}
var pending := {}         # Vector2i -> Task-ID
var near_mmis: Array[MultiMeshInstance3D] = []
var near_center := Vector3(INF, 0, INF)   # Gelände-Koordinaten
var grass: MultiMeshInstance3D
var grass_mat: ShaderMaterial
var af_masks: Array[ImageTexture] = []
var _results := {}
var _mutex := Mutex.new()
var _shapes := {}
var _lvl := -1
## M3.17 (Ruckler): Nah-Auswahl im Hintergrund (vorher bis ~10 ms GDScript im Hauptthread je 25 m
## Kamera-Weg unter 260 m über Grund), Ergebnis im nächsten Bild übernommen.
var _near_task := -1
var _near_result: Array = []
var _near_gen := 0
## Grafik G8: seit der letzten Nah-Auswahl kamen Zellen im Nahbereich dazu – neu wählen, auch ohne Kamera-Weg
## (sonst blendet die Mittelstufe Bäume aus, für die es kein volles Modell gibt: gepunktete „Geisterbäume“).
var _near_dirty := false
## M3.18: Zeiger über die Zell-Versätze (nach Abstand sortiert) um die Kamerazelle.
var _offsets: Array[Vector2i] = []
var _scan_i := 0
var _scan_center := NO_CELL
var _pass_want := false
var _pass_pos := Vector3.ZERO
## Neuer Umlauf nach einem fertigen erst ab so viel Kamera-Weg (m).
const RESCAN_MOVE := 12.0
var _settled := false
var _free_keys: Array = []
var _free_i := 0
var _deadline_us := 0
var _unbudgeted := false
## M3.18: Geländehöhe je Zellmitte (Raster _ncell²), im Hintergrund gerechnet.
var _ncell := 0
var _hcache := PackedFloat32Array()
var _hcache_task := -1
var _hcache_tmp := PackedFloat32Array()
## Messung: Hauptthread-Zeit des letzten Bildes (µs) und Marke für FrameProbe ab NOTE_MS.
const NOTE_MS := 3.0
var frame_us := 0
var max_frame_us := 0


static func set_level(l: int) -> void:
	if override_level >= 0:
		l = override_level
	if Selbsttest.requested():
		l = 0
	level = clampi(l, 0, LEVELS.size() - 1)
	var st := Engine.get_main_loop() as SceneTree
	if st != null:
		st.call_group("vegetation", "_apply_level")


func setup(t: TerrainWorld) -> void:
	tw = t


func _ready() -> void:
	name = "Vegetation"
	add_to_group("vegetation")
	var l := override_level
	if l < 0:
		l = LEVELS.find(String(GameSettings.get_value("vegetation")))
		if l < 0:
			l = 2
	if Selbsttest.requested():
		l = 0
	level = l
	gen = VegetationGen.create(tw)
	_ncell = int(ceil(gen.size / CELL))
	_hcache_task = WorkerThreadPool.add_task(_hcache_build.bind(_ncell), false, "Vegetation Höhen")
	_load_meshes()
	var leaf: Texture2D = load(VegetationMeshes.LEAF_TEX)
	for m in 2:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://world/vegetation/tree.gdshader")
		sm.set_shader_parameter("mode", m)
		sm.set_shader_parameter("fade_lod", FADE_LOD)
		sm.set_shader_parameter("fade_near", FADE_NEAR)
		sm.set_shader_parameter("leaf_tex", leaf)
		# M3.13: Rinde (bark_platanus) an den Stämmen, nur nah
		GroundTextures.bind(sm, "bark")
		mats.append(sm)
	for sp in VegetationGen.SPECIES.size():
		var sm := ShaderMaterial.new()
		sm.shader = load("res://world/vegetation/tree_far.gdshader")
		var f := VegetationMeshes.impostor_frame(sp)
		sm.set_shader_parameter("atlas", load(VegetationMeshes.IMPOSTOR_TEX))
		sm.set_shader_parameter("frame_size", f.x)
		sm.set_shader_parameter("frame_mid", f.y)
		sm.set_shader_parameter("row", float(sp))
		sm.set_shader_parameter("rows", float(VegetationGen.SPECIES.size()))
		sm.set_shader_parameter("fade_lod", FADE_LOD)
		far_mats.append(sm)
	for s in VegetationGen.SPECIES.size():
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Nah_" + VegetationGen.SPECIES[s]
		mmi.material_override = mats[0]
		mmi.multimesh = _mm(meshes[s][0])
		tw.terrain_root.add_child(mmi)
		near_mmis.append(mmi)
		_add_foot_shadow(s)
	for i in tw.airfield_count():
		af_masks.append(ImageTexture.create_from_image(airfield_mask(tw.airfield_layout(i))))
	_apply_level()


func _exit_tree() -> void:
	if _hcache_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_hcache_task)
		_hcache_task = -1
	if _near_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_near_task)
		_near_task = -1
	for k in pending:
		if pending[k] >= 0:
			WorkerThreadPool.wait_for_task_completion(pending[k])
	pending.clear()


func _load_meshes() -> void:
	for sp in VegetationGen.SPECIES.size():
		var f := VegetationMeshes.impostor_frame(sp)
		var quad := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0), Vector3(-1, 0, 0)])
		arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		# der Shader richtet die Ecken aus: Hülle = Bildkarte in alle Richtungen
		quad.custom_aabb = AABB(Vector3(-f.x * 0.5, f.y - f.x * 0.5, -f.x * 0.5), Vector3.ONE * f.x)
		meshes.append([VegetationMeshes.mesh(sp, 0), VegetationMeshes.mesh(sp, 1), quad])


func _mm(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	return mm


## Stufe übernehmen: alles abbauen, Gras neu, Gelände-Shader (Waldboden-Radius).
func _apply_level() -> void:
	if _lvl == level:
		return
	_lvl = level
	for k in cells.keys():
		_free_cell(k)
	near_center = Vector3(INF, 0, INF)
	_near_gen += 1
	for m in near_mmis:
		m.multimesh.instance_count = 0
	for m in foot_mmis:
		m.multimesh.instance_count = 0
	var p: Dictionary = GraphicsQuality.VEG[level]
	lod_r = p.lod_r
	near_r = p.near_r
	for m in mats:
		m.set_shader_parameter("near_r", 0.0)
		m.set_shader_parameter("lod_r", lod_r)
	for m in far_mats:
		m.set_shader_parameter("lod_r", lod_r)
		m.set_shader_parameter("far_r", p.sight)
	tw.set_tree_radius(p.sight * 0.9)
	if grass:
		grass.queue_free()
		grass = null
	if p.grass_r > 0.0:
		_build_grass(p.grass_r, p.grass_grid)
	_build_offsets(p.sight)


## M3.18: Zell-Versätze um die Kamerazelle bis zur Sichtweite, nächste zuerst.
func _build_offsets(r: float) -> void:
	_offsets.clear()
	_scan_i = 0
	_scan_center = NO_CELL
	_settled = false
	if r <= 0.0:
		return
	var k := int(ceil(r / CELL)) + 1
	var l := []
	for dj in range(-k, k + 1):
		for di in range(-k, k + 1):
			# kleinster möglicher Abstand einer Zelle mit diesem Versatz (Kamera irgendwo in der Mitte)
			var dx := maxf(absf(di) - 1.0, 0.0) * CELL
			var dz := maxf(absf(dj) - 1.0, 0.0) * CELL
			if Vector2(dx, dz).length() < r:
				l.append([Vector2(di, dj).length(), Vector2i(di, dj)])
	l.sort_custom(func(a, b): return a[0] < b[0])
	for e in l:
		_offsets.append(e[1])


## Alle Zellen in Sichtweite um die Kamera sofort erzeugen (blockierend, parallel) und ohne
## Zeitbudget aufbauen (MultiMesh, Kollision) – für Screenshots und den Ladebildschirm.
func warm_up() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or level == 0:
		return
	if _hcache_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_hcache_task)
		_take_hcache()
	var p := cam.global_position - tw.origin()
	var r: float = float(GraphicsQuality.VEG[level].sight)
	var n := _ncell
	var k := int(ceil(r / CELL)) + 1
	var ci := int(floor((p.x + gen.half) / CELL))
	var cj := int(floor((p.z + gen.half) / CELL))
	var keys: Array[Vector2i] = []
	for j in range(maxi(cj - k, 0), mini(cj + k + 1, n)):
		for i in range(maxi(ci - k, 0), mini(ci + k + 1, n)):
			var key := Vector2i(i, j)
			if _cell_dist(key, p).x < r and not cells.has(key) and not pending.has(key):
				keys.append(key)
	var gid := WorkerThreadPool.add_group_task(func(i: int): _task(keys[i]), keys.size(), -1, true, "Vegetation")
	WorkerThreadPool.wait_for_group_task_completion(gid)
	for key in keys:
		pending[key] = -1
	for key in pending.keys():
		if pending[key] >= 0:
			WorkerThreadPool.wait_for_task_completion(pending[key])
			pending[key] = -1
	_collect(1 << 30)
	_unbudgeted = true
	_scan_center = NO_CELL
	_scan(p, r, 1 << 62)
	_unbudgeted = false


## Alle Zellen in Sichtweite fertig (für Screenshots/Tests).
func settled() -> bool:
	return level == 0 or (_settled and pending.is_empty())


func tree_radius() -> float:
	return float(GraphicsQuality.VEG[level].sight)


func cell_count() -> int:
	return cells.size()


func instance_count() -> int:
	var n := 0
	for k in cells:
		for c in cells[k].data.counts:
			n += c
	return n


# --- Laufzeit ----------------------------------------------------------------------------------

func _process(dt: float) -> void:
	var f0 := Time.get_ticks_usec()
	_process_inner(dt)
	frame_us = Time.get_ticks_usec() - f0
	max_frame_us = maxi(max_frame_us, frame_us)
	if frame_us >= NOTE_MS * 1000.0:
		FrameProbe.note("Vegetation %.1f ms" % (frame_us * 0.001))


func _process_inner(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or tw == null:
		return
	var t0 := Time.get_ticks_usec()
	var o := tw.origin()
	var p := cam.global_position - o
	var gh := gen.height(p.x, p.z)
	var agl := p.y - gh
	_update_grass(p, agl, o)
	_apply_near()
	if _hcache_task >= 0 and WorkerThreadPool.is_task_completed(_hcache_task):
		WorkerThreadPool.wait_for_task_completion(_hcache_task)
		_take_hcache()
	var r: float = float(GraphicsQuality.VEG[level].sight)
	if r <= 0.0:
		return
	_deadline_us = t0 + FRAME_BUDGET_US
	_collect(COLLECT_MAX)
	_free_step(p, r)
	_scan(p, r, _deadline_us)
	_update_near(p, agl)


## Ein Stück des Zellumlaufs: fehlende Zellen anstoßen (nächste zuerst), vorhandene auf
## Detailstufen und Kollision bringen. Bricht am Budget ab und macht im nächsten Bild an derselben
## Zelle weiter; ein vollständiger Umlauf ohne offene Arbeit setzt _settled.
func _scan(p: Vector3, r: float, deadline: int) -> void:
	var cc := Vector2i(int(floor((p.x + gen.half) / CELL)), int(floor((p.z + gen.half) / CELL)))
	if cc != _scan_center:
		_scan_center = cc
		_scan_i = 0
		_pass_want = false
		_settled = false
	# fertig und kaum bewegt: kein neuer Umlauf (spart das Budget im Stand/zu Fuß)
	if _scan_i == 0 and _settled and p.distance_to(_pass_pos) < RESCAN_MOVE:
		return
	if _scan_i == 0:
		_pass_pos = p
	var n := _ncell
	while _scan_i < _offsets.size():
		if Time.get_ticks_usec() > deadline:
			return
		var key := cc + _offsets[_scan_i]
		if key.x >= 0 and key.y >= 0 and key.x < n and key.y < n:
			var d := _cell_dist(key, p)
			if cells.has(key):
				if not _update_cell(key, d):
					_pass_want = true
					return    # Aufbau verschoben: im nächsten Bild hier weiter
			elif d.x < r:
				_pass_want = true
				if not pending.has(key) and pending.size() < max_tasks:
					pending[key] = WorkerThreadPool.add_task(_task.bind(key), false, "Vegetation")
		_scan_i += 1
	_settled = not _pass_want and pending.is_empty()
	_scan_i = 0
	_pass_want = false


## Zellen weit hinter der Sichtweite abbauen (einige je Bild).
func _free_step(p: Vector3, r: float) -> void:
	if _free_i >= _free_keys.size():
		_free_keys = cells.keys()
		_free_i = 0
	var k := 0
	while _free_i < _free_keys.size() and k < FREE_STEP:
		var key: Vector2i = _free_keys[_free_i]
		_free_i += 1
		k += 1
		if cells.has(key) and _cell_dist(key, p).x > r + CELL * 0.5:
			_free_cell(key)


func _task(key: Vector2i) -> void:
	var res := gen.build_cell(key.x, key.y)
	res["col_groups"] = col_groups(res.col)
	_mutex.lock()
	_results[key] = res
	_mutex.unlock()


## M3.18: Kollisionsliste (x, y, z, h lokal zur Zellecke) nach 64-m-Blöcken (4 × 4) aufteilen.
static func col_groups(col: PackedFloat32Array) -> Array:
	var tmp := []
	for g in BODY_BLOCKS * BODY_BLOCKS:
		tmp.append([])
	var bs := CELL / BODY_BLOCKS
	for i in range(0, col.size(), 4):
		var bx := clampi(int(col[i] / bs), 0, BODY_BLOCKS - 1)
		var bz := clampi(int(col[i + 2] / bs), 0, BODY_BLOCKS - 1)
		(tmp[bz * BODY_BLOCKS + bx] as Array).append_array([col[i], col[i + 1], col[i + 2], col[i + 3]])
	var out := []
	for a in tmp:
		out.append(PackedFloat32Array(a))
	return out


## Fertige Zellen übernehmen (höchstens max_n je Aufruf).
func _collect(max_n: int) -> void:
	var got := 0
	for key in pending.keys():
		if got >= max_n:
			return
		var tid: int = pending[key]
		if tid < 0 or WorkerThreadPool.is_task_completed(tid):
			if tid >= 0:
				WorkerThreadPool.wait_for_task_completion(tid)
			pending.erase(key)
			got += 1
			_mutex.lock()
			var res: Dictionary = _results.get(key, {})
			_results.erase(key)
			_mutex.unlock()
			if not res.is_empty() and _lvl > 0:
				var node := Node3D.new()
				node.name = "Zelle_%d_%d" % [key.x, key.y]
				node.position = Vector3(key.x * CELL - gen.half, 0, key.y * CELL - gen.half)
				tw.terrain_root.add_child(node)
				cells[key] = {"node": node, "data": res, "mmi1": [], "mmi2": [], "body": null, "body_g": 0, "body_done": false}
				if near_center.x != INF and _flat_dist(key, near_center) < near_r + NEAR_PAD:
					_near_dirty = true


## Hintergrund: Geländehöhe je Zellmitte.
func _hcache_build(n: int) -> void:
	var a := PackedFloat32Array()
	a.resize(n * n)
	for j in n:
		for i in n:
			a[j * n + i] = gen.height(i * CELL - gen.half + CELL * 0.5, j * CELL - gen.half + CELL * 0.5)
	_mutex.lock()
	_hcache_tmp = a
	_mutex.unlock()


func _take_hcache() -> void:
	_hcache_task = -1
	_mutex.lock()
	_hcache = _hcache_tmp
	_hcache_tmp = PackedFloat32Array()
	_mutex.unlock()


## Waagerechter Abstand der Zelle zum Punkt (Gelände-Koordinaten).
func _flat_dist(key: Vector2i, p: Vector3) -> float:
	var x0 := key.x * CELL - gen.half
	var z0 := key.y * CELL - gen.half
	return Vector2(maxf(maxf(x0 - p.x, p.x - x0 - CELL), 0.0), maxf(maxf(z0 - p.z, p.z - z0 - CELL), 0.0)).length()


## (kleinster, größter) Abstand der Zelle zum Punkt (Gelände-Koordinaten, mit Höhe)
func _cell_dist(key: Vector2i, p: Vector3) -> Vector2:
	var x0 := key.x * CELL - gen.half
	var z0 := key.y * CELL - gen.half
	var dx := maxf(maxf(x0 - p.x, p.x - x0 - CELL), 0.0)
	var dz := maxf(maxf(z0 - p.z, p.z - z0 - CELL), 0.0)
	var fx := maxf(absf(p.x - x0), absf(p.x - x0 - CELL))
	var fz := maxf(absf(p.z - z0), absf(p.z - z0 - CELL))
	var hk := key.y * _ncell + key.x
	var h := _hcache[hk] if hk >= 0 and hk < _hcache.size() else gen.height(x0 + CELL * 0.5, z0 + CELL * 0.5)
	var dy := maxf(p.y - h - 20.0, 0.0)
	return Vector2(Vector3(dx, dy, dz).length(), Vector3(fx, dy, fz).length())


## Detailstufen und Kollision einer Zelle nachführen. false = Aufbau wegen des Budgets verschoben.
## Mit Hysterese: LOD1 ab nächstem Punkt < lod_r + Blende + HYST_ON, weg erst ab + HYST_OFF;
## Bildkarten ab fernstem Punkt > lod_r − Blende − HYST_ON, weg erst ab − HYST_OFF.
func _update_cell(key: Vector2i, d: Vector2) -> bool:
	var c: Dictionary = cells[key]
	var edge1 := lod_r + FADE_LOD * 0.5
	var edge2 := lod_r - FADE_LOD * 0.5
	var ok := true
	if d.x < edge1 + HYST_ON:
		ok = _ensure_mmis(c, "mmi1", 1) and ok
	elif d.x > edge1 + HYST_OFF:
		_drop_mmis(c, "mmi1")
	if ok and d.y > edge2 - HYST_ON:
		ok = _ensure_mmis(c, "mmi2", 2) and ok
	elif d.y < edge2 - HYST_OFF:
		_drop_mmis(c, "mmi2")
	if ok and d.x < COLLIDE_R:
		ok = _ensure_body(c) and ok
	elif d.x > COLLIDE_R + COLLIDE_HYST and c.body != null:
		_drop_body(c)
	return ok


## MultiMesh-Gruppen einer Stufe anlegen, eine Art je Budget-Schritt. true = vollständig.
func _ensure_mmis(c: Dictionary, key: String, lod: int) -> bool:
	var l: Array = c[key]
	var done_key := key + "_n"
	var s: int = c.get(done_key, 0)
	var ns := VegetationGen.SPECIES.size()
	while s < ns:
		var cnt: int = c.data.counts[s]
		if cnt > 0:
			if not _may_build():
				c[done_key] = s
				return false
			var mm := _mm(meshes[s][lod])
			mm.instance_count = cnt
			mm.buffer = c.data.bufs[s]
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mats[lod] if lod < 2 else far_mats[s]
			if lod == 2 or s == VegetationGen.BUSCH or (lod == 1 and not GraphicsQuality.VEG[level].shadow_mid):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.node.add_child(mmi)
			l.append(mmi)
		s += 1
	c[done_key] = s
	return true


func _drop_mmis(c: Dictionary, key: String) -> void:
	var l: Array = c[key]
	for m in l:
		m.queue_free()
	l.clear()
	c[key + "_n"] = 0


## Kollisionskörper je 64-m-Block (Gruppen aus _task, im Hintergrund sortiert): ein Block je
## Budget-Schritt (≤ ~100 Zylinder, Jolt baut die kleine Form beim Einhängen schnell). Erst wenn alle
## Blöcke hängen, gilt die Zelle als „body_done“ (TreeObstacles prüft bis dahin selbst). true = fertig.
func _ensure_body(c: Dictionary) -> bool:
	if c.body_done:
		return true
	var groups: Array = c.data.col_groups
	if c.body == null:
		var holder := Node3D.new()
		holder.name = "Baeume"
		c.node.add_child(holder)
		c.body = holder
		c.body_g = 0
	var g: int = c.body_g
	while g < groups.size():
		var col: PackedFloat32Array = groups[g]
		if col.is_empty():
			g += 1
			continue
		if not _may_build():
			c.body_g = g
			return false
		var b := StaticBody3D.new()
		b.collision_layer = Layers.WORLD
		b.collision_mask = 0
		for i in range(0, col.size(), 4):
			var h := snappedf(col[i + 3] * 0.9, 2.0)
			var cs: CylinderShape3D = _shapes.get(h)
			if cs == null:
				cs = CylinderShape3D.new()
				cs.radius = TREE_RADIUS
				cs.height = h
				_shapes[h] = cs
			var ow := b.create_shape_owner(b)
			b.shape_owner_add_shape(ow, cs)
			b.shape_owner_set_transform(ow, Transform3D(Basis(), Vector3(col[i], col[i + 1] + h * 0.5 - 0.3, col[i + 2])))
		(c.body as Node).add_child(b)
		g += 1
	c.body_g = g
	c.body_done = true
	return true


func _drop_body(c: Dictionary) -> void:
	(c.body as Node).queue_free()
	c.body = null
	c.body_g = 0
	c.body_done = false


## Zeitbudget des Bildes: true = jetzt bauen, false = auf das nächste Bild verschieben.
func _may_build() -> bool:
	return _unbudgeted or Time.get_ticks_usec() < _deadline_us


func _free_cell(key: Vector2i) -> void:
	var c: Dictionary = cells[key]
	c.node.queue_free()
	cells.erase(key)


## Nah-Instanzen (LOD0) um den Bezugspunkt neu auswählen (M3.17: Auswahl im Hintergrund;
## M3.18: nur die Zellen im Umkreis, nicht alle durchsuchen).
func _update_near(p: Vector3, agl: float) -> void:
	if agl > NEAR_MAX_AGL or level == 0:
		if near_center.x != INF:
			near_center = Vector3(INF, 0, INF)
			_near_gen += 1
			for m in [mats[0], mats[1]]:
				m.set_shader_parameter("near_r", 0.0)
			for m in near_mmis + foot_mmis:
				m.multimesh.instance_count = 0
		return
	if _near_task >= 0 or (not _near_dirty and Vector2(p.x - near_center.x, p.z - near_center.z).length() < NEAR_MOVE):
		return
	_near_dirty = false
	var center := Vector3(p.x, 0, p.z)
	var src := []
	var sel_r := near_r + NEAR_PAD
	var i0 := int(floor((p.x - sel_r + gen.half) / CELL))
	var i1 := int(floor((p.x + sel_r + gen.half) / CELL))
	var j0 := int(floor((p.z - sel_r + gen.half) / CELL))
	var j1 := int(floor((p.z + sel_r + gen.half) / CELL))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var key := Vector2i(i, j)
			if cells.has(key):
				src.append([key.x * CELL - gen.half, key.y * CELL - gen.half, cells[key].data.bufs])
	var g := _near_gen
	_near_task = WorkerThreadPool.add_task(func(): _near_select(src, center, g), false, "Vegetation nah")


## Hintergrund: Instanzen im Umkreis near_r + NEAR_PAD um center je Art (Puffer mit absoluten Lagen).
func _near_select(src: Array, center: Vector3, g: int) -> void:
	var arrs := []
	var r2 := (near_r + NEAR_PAD) * (near_r + NEAR_PAD)
	var nf := VegetationGen.FLOATS
	for s in VegetationGen.SPECIES.size():
		var out := PackedFloat32Array()
		for e in src:
			var x0: float = e[0]
			var z0: float = e[1]
			var b: PackedFloat32Array = e[2][s]
			for i in range(0, b.size(), nf):
				var dx: float = b[i + 3] + x0 - center.x
				var dz: float = b[i + 11] + z0 - center.z
				if dx * dx + dz * dz < r2:
					var at := out.size()
					out.append_array(b.slice(i, i + nf))
					out[at + 3] += x0
					out[at + 11] += z0
		arrs.append(out)
	_mutex.lock()
	_near_result = [g, center, arrs]
	_mutex.unlock()


## Fertige Nah-Auswahl übernehmen (Hauptthread).
func _apply_near() -> void:
	if _near_task < 0 or not WorkerThreadPool.is_task_completed(_near_task):
		if tw != null and near_center.x != INF:
			for m in [mats[0], mats[1]]:
				m.set_shader_parameter("near_center", near_center + tw.origin())
		return
	WorkerThreadPool.wait_for_task_completion(_near_task)
	_near_task = -1
	_mutex.lock()
	var res := _near_result
	_near_result = []
	_mutex.unlock()
	if res.is_empty() or int(res[0]) != _near_gen or level == 0:
		return
	near_center = res[1]
	var arrs: Array = res[2]
	for s in VegetationGen.SPECIES.size():
		var a: PackedFloat32Array = arrs[s]
		var mm := near_mmis[s].multimesh
		mm.instance_count = a.size() / VegetationGen.FLOATS
		if mm.instance_count > 0:
			mm.buffer = a
		if s < foot_mmis.size():
			var fm := foot_mmis[s].multimesh
			fm.instance_count = mm.instance_count
			if fm.instance_count > 0:
				fm.buffer = a
		if s == VegetationGen.BUSCH:
			near_mmis[s].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# LOD0 und LOD1 bekommen Bezugspunkt und Radius im selben Bild wie die neue Auswahl (Überblendung)
	for m in [mats[0], mats[1]]:
		m.set_shader_parameter("near_r", near_r)
		m.set_shader_parameter("near_sel_r", near_r + NEAR_PAD)
		m.set_shader_parameter("near_center", near_center + tw.origin())


# --- Baumfuß-Schatten (Grafik „Ambient Occlusion“) ---------------------------------------------

## Durchmesser (m) des Flecks am Stammfuß je Art (VegetationGen.SPECIES).
const FOOT_D := [3.6, 2.4, 3.6, 2.6, 3.0]
var foot_mmis: Array[MultiMeshInstance3D] = []


## Je Art ein zweites MultiMesh mit einem flachen Fleck, gleiche Lagen wie die nahen Bäume.
func _add_foot_shadow(s: int) -> void:
	if not ContactShadow.enabled():
		return
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * FOOT_D[s]
	q.center_offset = Vector3(0, 0.07, 0)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Fuss_" + VegetationGen.SPECIES[s]
	mmi.material_override = ContactShadow.material(ContactShadow.Shape.ELLIPSE, 0.42)
	mmi.multimesh = _mm(q)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tw.terrain_root.add_child(mmi)
	foot_mmis.append(mmi)


# --- Gras --------------------------------------------------------------------------------------

func _build_grass(radius: float, grid: float) -> void:
	var n := int(radius * 2.0 / grid)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _clump_mesh()
	mm.instance_count = n * n
	var buf := PackedFloat32Array()
	buf.resize(n * n * 12)
	var k := 0
	for j in n:
		for i in n:
			buf[k] = 1.0
			buf[k + 3] = (i - n * 0.5) * grid
			buf[k + 5] = 1.0
			buf[k + 10] = 1.0
			buf[k + 11] = (j - n * 0.5) * grid
			k += 12
	mm.buffer = buf
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://world/vegetation/grass.gdshader")
	GroundTextures.bind(grass_mat, "ao")   # Grafik „Ambient Occlusion“: Wurzel dunkler
	var tex: Array = tw.terrain_textures()
	grass_mat.set_shader_parameter("heightmap", tex[0])
	grass_mat.set_shader_parameter("mask_tex", tex[1])
	grass_mat.set_shader_parameter("noise_tex", tex[2])
	grass_mat.set_shader_parameter("shore_tex", tex[8])
	grass_mat.set_shader_parameter("warp_lo", tex[6])
	grass_mat.set_shader_parameter("warp_mid", tex[7])
	grass_mat.set_shader_parameter("spacing", tw.data.spacing())
	grass_mat.set_shader_parameter("half_size", gen.half)
	grass_mat.set_shader_parameter("samples", tw.data.samples)
	grass_mat.set_shader_parameter("grid", grid)
	grass_mat.set_shader_parameter("radius", radius)
	grass_mat.set_shader_parameter("af_half", AF_HALF)
	grass = MultiMeshInstance3D.new()
	grass.name = "Gras"
	grass.multimesh = mm
	grass.material_override = grass_mat
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass.custom_aabb = AABB(Vector3(-radius - 2.0, -200.0, -radius - 2.0), Vector3(radius * 2.0 + 4.0, 1400.0, radius * 2.0 + 4.0))
	tw.terrain_root.add_child(grass)


func _update_grass(p: Vector3, agl: float, o: Vector3) -> void:
	if grass == null:
		return
	var radius: float = float(GraphicsQuality.VEG[level].grass_r)
	var grid: float = float(GraphicsQuality.VEG[level].grass_grid)
	grass.visible = agl < radius + 40.0
	if not grass.visible:
		return
	grass.position = Vector3(snappedf(p.x, grid), 0, snappedf(p.z, grid))
	grass_mat.set_shader_parameter("terrain_origin", o)
	# nächster Platz für die Platzmaske
	var best := -1
	var bd := INF
	for i in tw.airfield_count():
		var c: Vector3 = tw.airfield(i).center
		var d := Vector2(c.x - p.x, c.z - p.z).length()
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		grass_mat.set_shader_parameter("af_mask", af_masks[best])
		grass_mat.set_shader_parameter("af_center", tw.airfield(best).center + o)


## Büschel aus 13 schmalen Halmen (je 2 Segmente: Viereck + Spitze), UV.y = Höhe 0..1, Höhe 1 m
## (Shader skaliert). Grafik G8: dichter und weicher bei fast gleicher Dreieckszahl (39 statt 40).
static func _clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for b in 13:
		var a := rng.randf() * TAU
		var off := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		var side := Vector3(cos(a), 0, sin(a))
		var fwd := Vector3(-side.z, 0, side.x)
		var bend := rng.randf_range(0.12, 0.45)
		var hgt := rng.randf_range(0.55, 1.0)
		var w := rng.randf_range(0.022, 0.034)
		var mid := off + Vector3(0, 0.55 * hgt, 0) + fwd * bend * 0.3
		var tip := off + Vector3(0, hgt, 0) + fwd * bend
		var q := [[off - side * w, 0.0], [off + side * w, 0.0], [mid + side * w * 0.65, 0.55],
			[off - side * w, 0.0], [mid + side * w * 0.65, 0.55], [mid - side * w * 0.65, 0.55],
			[mid - side * w * 0.65, 0.55], [mid + side * w * 0.65, 0.55], [tip, 1.0]]
		for e in q:
			st.set_normal(fwd)
			st.set_uv(Vector2(0.5, e[1]))
			st.add_vertex(e[0])
	return st.commit()


# --- Platzmaske --------------------------------------------------------------------------------

## Halbgröße der Platzmaske (x, z) in m, Auflösung 1 m.
const AF_HALF := Vector2(200.0, 820.0)


## Platzmaske (RG8, 400 × 1640 px, lokal zur Pistenmitte): R = Grashöhe (1 = Wiese),
## G = Abnutzung. Piste kurz, Aufsetzzonen und Mittelbahn platt gefahren, Rollwege,
## Abstellplätze, Gebäude und Fahrwege der Fahrzeuge (Halle, Lager, Bunker, Plätze) grasfrei
## bzw. fast. Kanten weich (verkleinert und wieder vergrößert).
static func airfield_mask(l: AirfieldLayout) -> Image:
	var w := int(AF_HALF.x * 2.0)
	var h := int(AF_HALF.y * 2.0)
	var img := Image.create(w, h, false, Image.FORMAT_RG8)
	img.fill(Color(1, 0, 0))
	var rw := l.runway_width
	var s0 := l.runway_start.z
	var s1 := l.runway_end.z
	# Piste: kurz gemäht, leicht abgenutzt
	_rect(img, 0, (s0 + s1) * 0.5, rw * 0.5, (s0 - s1) * 0.5 + 20.0, 0.38, 0.12)
	# Mittelbahn (Startlauf) und Aufsetzzonen: platt gefahrene Bahnen, Rand weicher
	_rect(img, 0, (s0 + s1) * 0.5, 9.0, (s0 - s1) * 0.5 - 40.0, 0.3, 0.45)
	for zone in [[s0 - 30.0, s0 - 340.0], [s1 + 30.0, s1 + 340.0]]:
		var zc: float = (zone[0] + zone[1]) * 0.5
		var hz: float = absf(zone[0] - zone[1]) * 0.5
		_rect(img, 0, zc, 13.0, hz + 20.0, 0.28, 0.55)
		_rect(img, 0, zc, 8.0, hz, 0.16, 0.85)
		for sx in [-1.0, 1.0]:
			_rect(img, sx * 1.9, zc, 1.3, hz - 30.0, 0.06, 1.0)   # Radspuren
	# Rollwege (12 m, fast grasfrei, Mitte ohne)
	for k in range(0, l.taxi_edges.size() - 1, 2):
		_line(img, l.taxi_nodes[l.taxi_edges[k]], l.taxi_nodes[l.taxi_edges[k + 1]], 7.5, 0.18, 0.9)
		_line(img, l.taxi_nodes[l.taxi_edges[k]], l.taxi_nodes[l.taxi_edges[k + 1]], 4.0, 0.0, 1.0)
	# Fahrwege der Fahrzeuge: Abstellplätze, Halle, Lager, Bunker, Fahrzeug-Plätze
	var hubs := [l.fuel_depot, l.ammo_bunker, l.hangar, l.crew_spawn]
	for v in l.vehicle_spawns:
		hubs.append(v)
	for i in hubs.size():
		for j in range(i + 1, hubs.size()):
			_line(img, hubs[i], hubs[j], 4.0, 0.12, 0.8)
	for pp in l.parking_positions:
		_line(img, l.crew_spawn, pp, 4.0, 0.12, 0.8)
		_line(img, l.fuel_depot, pp, 4.0, 0.12, 0.8)
		_rect(img, pp.x, pp.z, 14.0, 16.0, 0.0, 1.0)   # Abstellplatz
	# Gebäude und Lager (mit Vorplatz)
	for k in 3:
		_rect(img, l.hangar.x, l.hangar.z - 48.0 * k, 24.0, 22.0, 0.0, 1.0)
	_rect(img, l.fuel_depot.x, l.fuel_depot.z, 22.0, 22.0, 0.0, 1.0)
	_rect(img, l.ammo_bunker.x, l.ammo_bunker.z, 18.0, 18.0, 0.0, 1.0)
	for b in AirfieldDressing.building_positions(l):
		_rect(img, b.x, b.z, 12.0, 10.0, 0.0, 1.0)
	for v in l.vehicle_spawns:
		_rect(img, v.x, v.z, 8.0, 8.0, 0.0, 1.0)
	# weiche Kanten
	img.resize(w / 3, h / 3, Image.INTERPOLATE_BILINEAR)
	img.resize(w, h, Image.INTERPOLATE_CUBIC)
	return img


static func _rect(img: Image, cx: float, cz: float, hx: float, hz: float, r: float, g: float) -> void:
	var x0 := int(cx - hx + AF_HALF.x)
	var z0 := int(cz - hz + AF_HALF.y)
	var rc := Rect2i(x0, z0, int(hx * 2.0), int(hz * 2.0)).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if rc.size.x > 0 and rc.size.y > 0:
		img.fill_rect(rc, Color(r, g, 0))


static func _line(img: Image, a: Vector3, b: Vector3, hw: float, r: float, g: float) -> void:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var n := maxi(int(d.length()), 1)
	for i in n + 1:
		var p := Vector2(a.x, a.z) + d * (float(i) / n)
		_rect(img, p.x, p.y, hw, hw, r, g)
