extends SceneTree
## M3.18 (G5 Ruckler „Vegetation 8–13 ms“): Hauptthread-Kosten der Vegetation headless messen.
## Gelände mit Optik (build_visuals erzwungen, Dummy-Renderer), Stufe Hoch, Kamera fliegt die
## Pfade der Testberichte ab; je Bild Hauptthread-Zeit von Vegetation._process (frame_us) und die
## Bild-Wandzeit (inkl. Jolt-Schritt mit neuen Baum-Körpern; 2-Kern-Container, Arbeiter-Threads konkurrieren). Bild-Takt wie beim Tester (144 Hz, Engine.max_fps).
##   godot --headless --path . --script res://tests/diag/vegetation_perf_diag.gd [-- sekunden]
## Der Container hat oft nur 2 Kerne: die Zell-Aufgaben verdrängen dann den Hauptthread, die
## Wandzeit von _process misst das Betriebssystem mit. Darum ruft die Messung Vegetation._process
## selbst auf und zählt die CPU-Zeit des Hauptthreads (/proc/thread-self/schedstat, Linux). Die
## schedstat-Summe wird nur bei Scheduler-Ereignissen nachgeführt (Raster ~4 ms), die Wandzeit
## enthält Verdrängung – gewertet wird das Kleinere von beiden.
## Ausgabe je Pfad: Mittel, p99, Maximum, Bilder > 1,5 ms, Spitzen ≥ 3 ms (Feedback-Marke).

const HZ := 144

var tw: TerrainWorld
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var secs := 30.0
	var ua := OS.get_cmdline_user_args()
	if not ua.is_empty() and ua[0].is_valid_float():
		secs = float(ua[0])
	Engine.max_fps = HZ
	Vegetation.override_level = 3
	tw = TerrainWorld.new()
	tw.build_visuals = true
	root.add_child(tw)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	await process_frame
	var veg := tw.vegetation
	if veg == null:
		print("FEHLER: keine Vegetation")
		quit(1)
		return
	veg.set_process(false)
	print("schedstat: %s, Kerne %d, Zell-Aufgaben %d" % [_cpu_ns() > 0, OS.get_processor_count(), veg.get("max_tasks") if veg.get("max_tasks") != null else 2])
	# Startphase: Kamera am Platz, ohne Vorwärmen (wie M3.17-Spielstart) – erste 10 s
	var af: Vector3 = tw.airfield(0).center
	var gh := func(x: float, z: float) -> float: return tw.height_at(x, z) if tw.has_method("height_at") else veg.gen.height(x, z)
	_place(Vector3(af.x + 60.0, gh.call(af.x + 60.0, af.z) + 3.0, af.z), 0.0)
	var t0 := Time.get_ticks_msec()
	var r0 := await _measure(10.0, func(_t: float): pass)
	_report("Start (Platz, 10 s, ohne Vorwärmen)", r0)
	print("  Zellen %d, Instanzen %d, fertig %s nach %.1f s" % [veg.cell_count(), veg.instance_count(), veg.settled(), (Time.get_ticks_msec() - t0) / 1000.0])
	# Pfad A: Tiefflug 30 m über Grund, 300 km/h, Kurs 116° (Bericht „bäume springen“)
	var pa := Vector3(-8113.0, 0.0, 10273.5) - tw.origin()
	# Start mit Ladebildschirm (LoadCover): am neuen Ort blockierend aufbauen, dann 10 s im Stand
	if veg.has_method("max_tasks") or veg.get("max_tasks") != null:
		_place(pa + Vector3(0, gh.call(pa.x, pa.z) + 30.0, 0), 116.0)
		await process_frame
		var w0 := Time.get_ticks_usec()
		veg.warm_up()
		var wms := (Time.get_ticks_usec() - w0) * 0.001
		var rw := await _measure(10.0, func(_t: float): pass)
		_report("Start mit Ladebildschirm (warm_up %.0f ms, %d Zellen)" % [wms, veg.cell_count()], rw)
	await _settle(veg, pa + Vector3(0, gh.call(pa.x, pa.z) + 30.0, 0))
	var dir_a := Vector3(sin(deg_to_rad(116.0)), 0, -cos(deg_to_rad(116.0)))
	var ra := await _measure(secs, func(t: float):
		var p := pa + dir_a * 83.0 * t
		_place(Vector3(p.x, gh.call(p.x, p.z) + 30.0, p.z), 116.0))
	_report("Tiefflug 30 m AGL, 300 km/h", ra)
	# Pfad B: 3.000 m, 280 km/h, Kurs 29° (Bericht „3000m“)
	var pb := Vector3(-5088.0, 3055.0, 10597.0) - tw.origin()
	await _settle(veg, pb)
	var dir_b := Vector3(sin(deg_to_rad(29.0)), 0, -cos(deg_to_rad(29.0)))
	var rb := await _measure(secs, func(t: float): _place(pb + dir_b * 78.0 * t, 29.0))
	_report("3.000 m, 280 km/h", rb)
	# Pfad C: zu Fuß am Platz, 1,5 m/s
	var pc := Vector3(af.x + 230.0, 0.0, af.z - 300.0)
	await _settle(veg, Vector3(pc.x, gh.call(pc.x, pc.z) + 1.7, pc.z))
	var rc := await _measure(secs, func(t: float):
		var p := pc + Vector3(0, 0, 1.5 * t)
		_place(Vector3(p.x, gh.call(p.x, p.z) + 1.7, p.z), 0.0))
	_report("zu Fuß am Platz, 1,5 m/s", rc)
	quit(0)


## CPU-Zeit des aufrufenden Threads (ns), 0 ohne /proc.
func _cpu_ns() -> int:
	var f := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	if f == null:
		return 0
	return int(f.get_line().split(" ")[0])


func _place(p: Vector3, heading_deg: float) -> void:
	cam.global_position = p
	cam.rotation = Vector3(-0.05, -deg_to_rad(heading_deg), 0.0)


## Vegetation am Ort aufbauen lassen (Teleport), bis fertig oder 40 s.
func _settle(veg: Vegetation, p: Vector3) -> void:
	_place(p, 0.0)
	var t0 := Time.get_ticks_msec()
	await process_frame
	while not veg.settled() and Time.get_ticks_msec() - t0 < 40000:
		veg._process(1.0 / HZ)
		await process_frame
	for i in 30:
		veg._process(1.0 / HZ)
		await process_frame


## secs Sekunden (Echtzeit-Takt 144 Hz) messen; step(t) setzt die Kamera.
func _measure(secs: float, step: Callable) -> Dictionary:
	var proc := PackedFloat32Array()
	var vwall := PackedFloat32Array()
	var phys := PackedFloat32Array()
	var t := 0.0
	var n := int(secs * HZ)
	var last := Time.get_ticks_usec()
	for i in n:
		step.call(t)
		var c0 := _cpu_ns()
		var w0 := Time.get_ticks_usec()
		tw.vegetation._process(1.0 / HZ)
		var w1 := Time.get_ticks_usec()
		var c1 := _cpu_ns()
		await process_frame
		t += 1.0 / HZ
		proc.append(minf(maxf(c1 - c0, 0) * 1e-6, (w1 - w0) * 1e-3))
		vwall.append((w1 - w0) * 1e-3)
		var now := Time.get_ticks_usec()
		phys.append((now - last) * 0.001)
		last = now
	return {"proc": proc, "vwall": vwall, "phys": phys}


func _stats(a: PackedFloat32Array, lim1: float, lim2: float) -> Dictionary:
	var b := Array(a)
	b.sort()
	var s := 0.0
	var over := 0
	var spikes := 0
	for v in b:
		s += v
		if v > lim1:
			over += 1
		if v >= lim2:
			spikes += 1
	return {"mean": s / maxf(b.size(), 1), "p99": b[int(b.size() * 0.99)] if not b.is_empty() else 0.0,
		"max": b.back() if not b.is_empty() else 0.0, "over": over, "spikes": spikes, "n": b.size()}


func _report(title: String, r: Dictionary) -> void:
	var p := _stats(r.proc, 1.5, 3.0)
	var f := _stats(r.phys, 1000.0 / HZ * 1.5, 1000.0 / HZ * 2.2)
	var v := _stats(r.vwall, 1.5, 3.0)
	print("%s (%d Bilder):" % [title, p.n])
	print("  Vegetation (CPU):     Mittel %.2f ms, p99 %.2f ms, max %.2f ms, > 1,5 ms: %d, ≥ 3 ms: %d" % [
		p.mean, p.p99, p.max, p.over, p.spikes])
	print("  Vegetation (Wand):   Mittel %.2f ms, p99 %.2f ms, max %.2f ms, > 1,5 ms: %d, ≥ 3 ms: %d" % [
		v.mean, v.p99, v.max, v.over, v.spikes])
	print("  Bildzeit (Wand):     Mittel %.2f ms, p99 %.2f ms, max %.2f ms, > 1,5× Takt: %d, ≥ 2,2× Takt: %d" % [
		f.mean, f.p99, f.max, f.over, f.spikes])
