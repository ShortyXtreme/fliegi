class_name SkyStats
extends RefCounted
## M3.16 (Durchsicht S5): Was kostet der Himmel auf dem PC des Testers? TerrainWorld meldet je Bild
## die gemessene GPU-Zeit des Viewports und den Himmelsanteil im Bild (Raster aus Kamerastrahlen).
## Getrennt gemittelt (gleitend, ~20 s): viel Himmel (≥ HIGH) und wenig Himmel (≤ LOW). Die
## Differenz schätzt die Kosten von Wolken/Himmel. Steht im F8-Bericht (Abschnitt „Himmel“).

const LOW := 0.25
const HIGH := 0.6
const TAU_S := 20.0

static var level := 1
static var _rid := RID()
static var gpu_all := -1.0
static var gpu_low := -1.0
static var gpu_high := -1.0
static var cpu_all := -1.0
static var t_low := 0.0
static var t_high := 0.0
static var frames := 0


static func reset() -> void:
	gpu_all = -1.0
	gpu_low = -1.0
	gpu_high = -1.0
	cpu_all = -1.0
	t_low = 0.0
	t_high = 0.0
	frames = 0


## Anteil des Bildes mit Himmel (Strahl nach oben), 4×3 Strahlen.
static func sky_fraction(cam: Camera3D) -> float:
	if cam == null or not cam.is_inside_tree():
		return 0.0
	var vs := cam.get_viewport().get_visible_rect().size
	var n := 0
	for iy in 3:
		for ix in 4:
			var p := Vector2((ix + 0.5) / 4.0 * vs.x, (iy + 0.5) / 3.0 * vs.y)
			if cam.project_ray_normal(p).y > 0.0:
				n += 1
	return n / 12.0


## Je Bild aus TerrainWorld._update_sky.
static func sample(cam: Camera3D, dt: float, lvl: int) -> void:
	level = lvl
	if cam == null or not cam.is_inside_tree() or dt <= 0.0:
		return
	var rid := cam.get_viewport().get_viewport_rid()
	if rid != _rid:
		_rid = rid
		RenderingServer.viewport_set_measure_render_time(rid, true)
		return
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
	add_sample(gpu, cpu, sky_fraction(cam), dt)


## Messwert eintragen (gpu/cpu in ms; gpu ≤ 0 = nicht messbar).
static func add_sample(gpu: float, cpu: float, frac: float, dt: float) -> void:
	frames += 1
	var k := 1.0 - exp(-dt / TAU_S)
	cpu_all = cpu if cpu_all < 0.0 else lerpf(cpu_all, cpu, k)
	if gpu <= 0.0:
		return
	gpu_all = gpu if gpu_all < 0.0 else lerpf(gpu_all, gpu, k)
	if frac <= LOW:
		gpu_low = gpu if gpu_low < 0.0 else lerpf(gpu_low, gpu, k)
		t_low += dt
	elif frac >= HIGH:
		gpu_high = gpu if gpu_high < 0.0 else lerpf(gpu_high, gpu, k)
		t_high += dt


static func quality_text(lvl: int) -> String:
	var q: Array = TerrainWorld.SKY_QUALITY[clampi(lvl, 0, 2)]
	return "Stufe %s: Wolken in %s Auflösung, %d Schritte" % [GroundTextures.LABELS[clampi(lvl, 0, 2)], q[0], q[1]]


static func report_lines() -> PackedStringArray:
	var L := PackedStringArray([quality_text(level)])
	if gpu_all < 0.0:
		L.append("GPU-Bildzeit: nicht messbar (Renderer ohne Zeitstempel), CPU-Renderzeit %s" % _ms(cpu_all))
		return L
	L.append("GPU-Bildzeit gleitend: %s (CPU-Renderzeit %s)" % [_ms(gpu_all), _ms(cpu_all)])
	L.append("viel Himmel im Bild (≥ %d %%): %s über %.0f s" % [int(HIGH * 100), _ms(gpu_high), t_high])
	L.append("wenig Himmel im Bild (≤ %d %%): %s über %.0f s" % [int(LOW * 100), _ms(gpu_low), t_low])
	if gpu_high > 0.0 and gpu_low > 0.0:
		L.append("geschätzte Himmelskosten (Differenz): %+.2f ms" % (gpu_high - gpu_low))
	return L


static func _ms(v: float) -> String:
	return "–" if v < 0.0 else "%.2f ms" % v
