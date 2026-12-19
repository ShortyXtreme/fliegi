class_name MapRelief
extends RefCounted
## M4.2 (Vertrag §10 R4 Nr. 2 / §11 Nr. 6, Notbehelf aufgelöst): Gelände-Relief als Hintergrund der
## Strategiekarte – Schummerung (Licht aus Nordwest) über Höhenstufen, Wald dunkler, Wasser blau.
## Das Bild entsteht einmal je Gelände im Hintergrund (WorkerThreadPool, ≈ 0,3 s); die Karte zeichnet
## es, sobald es fertig ist (vorher die einfarbige Fläche wie bisher). Daten nur aus TerrainData.

const RES := 512
const LIGHT := Vector3(-0.55, 0.62, -0.55)    # aus Nordwest, Höhe ≈ 40°
const Z_EXAG := 3.0

static var _terrain: TerrainData = null
static var _image: Image = null
static var _texture: ImageTexture = null
static var _task := -1
static var _mutex := Mutex.new()


## Hintergrund für dieses Gelände anstoßen (Partie-Aufbau). Wiederholte Aufrufe sind billig.
static func prepare(td: TerrainData, threaded := true) -> void:
	if td == null or (td == _terrain and (_task >= 0 or _image != null or _texture != null)):
		return
	_terrain = td
	_texture = null
	_image = null
	if threaded:
		_task = WorkerThreadPool.add_task(_build.bind(td), false, "MapRelief")
	else:
		_build(td)


## Gelände, für das das Relief gebaut wird (Kniekarte: Straßen, Flüsse, Flugplatz).
static func terrain() -> TerrainData:
	return _terrain


## Fertiges Bild als Textur (Hauptthread), sonst null.
static func texture() -> ImageTexture:
	if _texture != null:
		return _texture
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_mutex.lock()
	var img := _image
	_mutex.unlock()
	if img != null and _task < 0:
		_texture = ImageTexture.create_from_image(img)
	return _texture


## Kartenrechteck in Sim-Koordinaten (x, z): Mitte (0, 0), Kantenlänge size_m.
static func world_rect() -> Rect2:
	var s := _terrain.size_m if _terrain != null else 40000.0
	return Rect2(-s * 0.5, -s * 0.5, s, s)


static func reset() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_terrain = null
	_image = null
	_texture = null


static func _build(td: TerrainData) -> void:
	var h := td.decode_heights()
	var n := td.samples
	var mask := td.decode_mask()
	var step := float(n - 1) / float(RES - 1)
	var cell := td.size_m / float(RES - 1)
	var lo := INF
	var hi := -INF
	for i in range(0, td.tile_minmax.size(), 2):
		lo = minf(lo, td.tile_minmax[i])
		hi = maxf(hi, td.tile_minmax[i + 1])
	var span := maxf(hi - lo, 1.0)
	var hs := PackedFloat32Array()
	hs.resize(RES * RES)
	for z in RES:
		var row := mini(roundi(z * step), n - 1) * n
		for x in RES:
			hs[z * RES + x] = h[row + mini(roundi(x * step), n - 1)]
	var img := Image.create(RES, RES, false, Image.FORMAT_RGB8)
	var light := LIGHT.normalized()
	var mw := mask.get_width()
	var mh := mask.get_height()
	for z in RES:
		for x in RES:
			var i := z * RES + x
			var hx := hs[z * RES + mini(x + 1, RES - 1)] - hs[z * RES + maxi(x - 1, 0)]
			var hz := hs[mini(z + 1, RES - 1) * RES + x] - hs[maxi(z - 1, 0) * RES + x]
			var nrm := Vector3(-hx * Z_EXAG, 2.0 * cell, -hz * Z_EXAG).normalized()
			var shade := clampf(nrm.dot(light), 0.0, 1.0)
			var t := (hs[i] - lo) / span
			var base := Color(0.20, 0.27, 0.17).lerp(Color(0.42, 0.40, 0.30), clampf(t * 1.4, 0.0, 1.0))
			var m := mask.get_pixel(mini(int(float(x) / RES * mw), mw - 1), mini(int(float(z) / RES * mh), mh - 1))
			if m.b > 0.5:
				base = Color(0.20, 0.30, 0.42)
			elif m.r > 0.5:
				base = base.darkened(0.28)
			img.set_pixel(x, z, base * (0.55 + 0.75 * shade))
	_mutex.lock()
	_image = img
	_mutex.unlock()
