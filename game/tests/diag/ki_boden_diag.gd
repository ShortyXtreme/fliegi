extends SceneTree
## M4.13 Boden-KI: Vorfeld-Stresslage in der echten Hauptszene (Partie, Wälle, Hallen, Schlepper). Gleichzeitig:
## zwei KI-Maschinen auf Abstellplätzen (leer, Automatik-Abfertigung: Tankwagen, Munitionswagen, 2 Mechaniker),
## Spieler-Maschine in der Halle (wird hinausgeschleppt, dann per Funk voll abgefertigt), eine weitere Maschine in
## einer Halle (Schlepp-Auftrag in der Warteschlange). Gemessen je Physik-Bild:
##  - Fahrzeuge (Tankwagen, Munitionswagen, Schlepper): Eindringen in Gebäude/Wälle/Hecken, Flugzeuge, andere Wagen
##    (Grundriss-Punkte), Sprünge (> 0,6 m bzw. > 0,25 rad je Bild), Stillstand mit Fahrer und Ziel (> 8 s am Stück)
##  - Personal: Eindringen in Flugzeug/Wagen/Gebäude, Leerlauf bei offenen Aufträgen, Arbeitszeit je Mechaniker
##  - Aufträge: Abfertigungszeit je Maschine, offene/hängende Aufträge am Ende; Wegsuche (Aufrufe, längster Aufruf)
##   godot --headless --path . --fixed-fps 60 --script res://tests/diag/ki_boden_diag.gd -- [sekunden] [--csv=datei]

var g: Game
var lay: AirfieldLayout
var ops: AirfieldOps
var stats := {}


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _aircraft(spot: int, nm: String) -> Aircraft:
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"), false)
	a.nation_id = Nations.BLUE
	a.name = nm
	a.set_meta("display_name", nm)
	g.add_child(a)
	var xf := lay.parking_transform(spot)
	a.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
	g.spawn_manager.register(a, null, func(): pass)      # belegt den Platz wie jede Maschine der Partie
	return a


## Grundriss-Punkte eines Fahrzeugs (Welt) – Ecken, Kantenmitten, Mitte.
static func foot(v: Node3D) -> Array:
	var hw := 1.12
	var hl := 3.0
	var c := Vector3.ZERO
	if v is GroundVehicle:
		hw = maxf((v as GroundVehicle).body_radius, 1.12)
		hl = (v as GroundVehicle).body_length * 0.5
	elif v is TowTug:
		hw = TowTug.SIZE.x * 0.5
		hl = TowTug.SIZE.z * 0.5
		c = Vector3(0, 0, 0.05)
	var out := []
	for ix in [-1.0, 0.0, 1.0]:
		for iz in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			out.append(v.global_transform * (c + Vector3(ix * hw, 0, iz * hl)))
	return out


func _static_boxes(for_tug: bool) -> Array:
	var out := []
	for s in GroundNav._statics:
		if not is_instance_valid(s.node) or not (s.node as Node3D).is_inside_tree():
			continue
		if s.node is TowTug:
			continue
		if for_tug and (s.node as Node).name.begins_with("hangar"):
			continue            # Schlepper fährt in die Hallen: dort gelten die Wände (HangarGeometry)
		out.append({n = String((s.node as Node).name), o = GroundNav._box((s.node as Node3D).global_transform * s.xf, Vector3.ZERO, s.h)})
	return out


func _stat(key: String) -> Dictionary:
	if not stats.has(key):
		stats[key] = {min_static = INF, min_static_at = "", min_air = INF, min_air_at = "", min_veh = INF, min_veh_at = "",
			pen_frames = 0, jumps = 0, snaps = 0, stuck_events = 0, stuck_s = 0.0, moved_m = 0.0, _still = 0.0,
			_last = Vector3.INF, _yaw = INF}
	return stats[key]


func _run() -> void:
	var secs := 420.0
	var csv := ""
	for a in OS.get_cmdline_user_args():
		if a.is_valid_float():
			secs = float(a)
		elif a.begins_with("--csv="):
			csv = a.substr(6)
	Game.scenario_kind = Game.SCENARIO_MATCH
	MatchSetup.zeitraffer = false
	g = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(90)
	ops = g.blue_ops
	lay = ops.layout
	var hs: HangarService = ops.hangars
	var pl: Aircraft = g.player_aircraft
	print("Hallenstart %s, Spieler in Halle %s, Schlepper %s" % [hs.enabled, HangarService.in_hall(pl), hs.tug != null])
	var a1 := _aircraft(1, "Blau 11")
	var a2 := _aircraft(3, "Blau 13")
	var a3: Aircraft = null
	if hs.enabled:
		a3 = Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"), false)
		a3.nation_id = Nations.BLUE
		a3.name = "Blau 14"
		a3.set_meta("display_name", "Blau 14")
		g.add_child(a3)
		g.spawn_manager.register(a3, null, func(): pass)
		hs.place_in_hall(a3, ServiceState.make(1.0, 1.0))
	# Kamera/Spieler nah: volle Darstellung (kein Sim-LOD)
	GroundCrewBrain.player_probe = func(): return [lay.to_scene(lay.parking_positions[2])]
	await _frames(10)
	if hs.enabled and HangarService.in_hall(pl):
		hs.request_tow(pl, false)
	var tow2_at := 30.0
	var player_cmd := false
	var planes := [pl, a1, a2]
	var done_at := {}
	var statics_v := _static_boxes(false)
	var statics_t := _static_boxes(true)
	var vehicles: Array = [ops.truck, ops.cart]
	if hs.tug != null:
		vehicles.append(hs.tug)
	var crew_min := {}
	var crew_idle := {}
	var path_max_frame_us := 0
	var phys_max := 0.0
	var phys_sum := 0.0
	GroundNav.stat_paths = 0
	GroundNav.stat_path_us = 0
	GroundNav.stat_path_max_us = 0
	var n := int(secs * 60.0)
	var last_print := -100.0
	var rows := PackedStringArray()
	var dt := 1.0 / 60.0
	var sec_max := {}
	VehicleNav.stat_max_frame_us = 0
	NavField.stat_tiles = 0
	NavField.stat_tile_us = 0
	for i in n:
		var us0 := GroundNav.stat_path_us
		FrameProbe._sections.clear()
		await physics_frame
		for k in FrameProbe._sections.keys():
			sec_max[k] = maxi(int(sec_max.get(k, 0)), int(FrameProbe._sections[k]))
		var t := i * dt
		path_max_frame_us = maxi(path_max_frame_us, GroundNav.stat_path_us - us0)
		var pm := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		phys_max = maxf(phys_max, pm)
		phys_sum += pm
		if a3 != null and t >= tow2_at and tow2_at > 0.0:
			tow2_at = -1.0
			hs.request_tow(a3, false)
		if not player_cmd and not HangarService.is_pending(pl) and not HangarService.in_hall(pl):
			player_cmd = true
			ops.dispatch.command(GroundCrewBrain.Command.FULL_SERVICE, pl)
			print("%5.1f s  Spieler-Maschine draußen – Funk: Voll abfertigen" % t)
		var air_boxes := []
		for a in planes + ([a3] if a3 != null else []):
			if is_instance_valid(a):
				air_boxes.append({a = a, b = GroundNav.aircraft_boxes(a)})
		for v: Node3D in vehicles:
			var key := String(v.name)
			var st := _stat(key)
			var p := v.global_position
			var yaw := atan2(-v.global_transform.basis.z.x, -v.global_transform.basis.z.z)
			var spd_k := 0.0
			if st._last != Vector3.INF:
				spd_k = Vector2(p.x - st._last.x, p.z - st._last.z).length() / dt
				var step := Vector2(p.x - st._last.x, p.z - st._last.z).length()
				st.moved_m += step
				if step > 0.6:
					st.jumps += 1
				if absf(wrapf(yaw - st._yaw, -PI, PI)) > 0.25:
					st.snaps += 1
			st._last = p
			st._yaw = yaw
			var pts := foot(v)
			var pen := false
			var sts: Array = statics_t if v is TowTug else statics_v
			for q: Vector3 in pts:
				for s in sts:
					var d := GroundNav.dist_to(s.o, q.x, q.z)
					if d < st.min_static:
						st.min_static = d
						st.min_static_at = "%s %.0f s" % [s.n, t]
					pen = pen or d < 0.0
				if v is TowTug:
					for xf: Transform3D in hs.hall_xforms():
						if HangarGeometry.in_wall(xf.affine_inverse(), Vector2(q.x, q.z)):
							pen = true
							st.min_static = minf(st.min_static, -0.01)
							st.min_static_at = "Hallenwand %.0f s" % t
				for ab in air_boxes:
					if v is TowTug and (v as TowTug).towed == ab.a:
						continue
					var d := GroundNav.min_dist(ab.b, q.x, q.z)
					if d < st.min_air:
						st.min_air = d
						st.min_air_at = "%s %.0f s" % [ab.a.name, t]
					pen = pen or d < 0.0
				for o: Node3D in vehicles:
					if o == v:
						continue
					var ob: PackedFloat32Array
					if o is GroundVehicle:
						ob = GroundNav._box(o.global_transform, Vector3.ZERO, Vector2(maxf((o as GroundVehicle).body_radius, 1.12), (o as GroundVehicle).body_length * 0.5))
					else:
						ob = GroundNav._box(o.global_transform, Vector3(0, 0, 0.05), Vector2(TowTug.SIZE.x * 0.5, TowTug.SIZE.z * 0.5))
					var d := GroundNav.dist_to(ob, q.x, q.z)
					if d < st.min_veh:
						st.min_veh = d
						st.min_veh_at = "%s %.0f s" % [o.name, t]
					pen = pen or d < 0.0
			if pen:
				st.pen_frames += 1
			# Stillstand mit Fahrer und Ziel
			var wants := false
			var spd := 0.0
			if v is GroundVehicle:
				var gv := v as GroundVehicle
				spd = absf(gv.speed)
				var c = gv.driver_seat.controller
				wants = c is GroundCrewBrain and (c as GroundCrewBrain)._drive_goal != null and not gv.drive_locked()
			elif v is TowTug:
				var tt := v as TowTug
				wants = tt.state == TowTug.State.TO_HOOK or tt.state == TowTug.State.RETURNING or (tt.state == TowTug.State.TOWING)
				spd = spd_k
			if wants and spd < 0.1:
				st._still += dt
				if st._still >= 8.0 and st._still - dt < 8.0:
					st.stuck_events += 1
				if st._still >= 8.0:
					st.stuck_s += dt
			else:
				st._still = 0.0
		# Personal
		for br: GroundCrewBrain in ops.brains:
			var nm := br.crew_name()
			if not crew_min.has(nm):
				crew_min[nm] = {d = INF, at = ""}
				crew_idle[nm] = 0.0
			if br.in_vehicle() == null and not br.abstract_mode:
				var p := br.position_now()
				for ab in air_boxes:
					var d := GroundNav.min_dist(ab.b, p.x, p.z) - 0.3
					if d < crew_min[nm].d:
						crew_min[nm] = {d = d, at = "%s %.0f s" % [ab.a.name, t]}
				for v: Node3D in vehicles:
					var ob: PackedFloat32Array
					if v is GroundVehicle:
						ob = GroundNav._box(v.global_transform, Vector3.ZERO, Vector2(maxf((v as GroundVehicle).body_radius, 1.12), (v as GroundVehicle).body_length * 0.5))
					else:
						ob = GroundNav._box(v.global_transform, Vector3(0, 0, 0.05), Vector2(TowTug.SIZE.x * 0.5, TowTug.SIZE.z * 0.5))
					var d := GroundNav.dist_to(ob, p.x, p.z) - 0.3
					if d < crew_min[nm].d:
						crew_min[nm] = {d = d, at = "%s %.0f s" % [v.name, t]}
				for s in statics_v:
					var d := GroundNav.dist_to(s.o, p.x, p.z) - 0.3
					if d < crew_min[nm].d and not s.n.begins_with("hangar"):
						crew_min[nm] = {d = d, at = "%s %.0f s" % [s.n, t]}
			if br.state == GroundCrewBrain.State.IDLE and br.job_id == 0:
				var open := 0
				for j: GroundJob in g.job_board.open_jobs():
					if not j.reserved and j.worker == null:
						open += 1
				if open > 0:
					crew_idle[nm] += dt
		for a: Aircraft in planes:
			if not done_at.has(a.name) and g.job_board.is_serviced(a) and a.damage.fuel.fraction() > 0.97 and a.weapons.ammo() == a.weapons.ammo_max() and t > 5.0:
				done_at[a.name] = t
		if t - last_print >= 10.0:
			last_print = t
			var tug_s := ""
			if hs.tug != null:
				tug_s = " Schlepper %s %s wartet %d" % [TowTug.State.keys()[hs.tug.state], lay.to_local(hs.tug.global_position).snapped(Vector3.ONE * 0.1), hs.tug.waited]
				for ja in hs.jobs.keys():
					var jj = hs.jobs[ja]
					tug_s += " [%s -> Platz %d, %.0f/%.0f m, blockiert %d]" % [ja.name, jj.spot, jj.s, jj.length, jj.blocked]
			print("%5.1f s  Tankwagen %s v %.1f  Mun.wagen %s v %.1f%s  Personal %s  offen %d" % [t,
				lay.to_local(ops.truck.global_position).snapped(Vector3.ONE * 0.1), ops.truck.speed,
				lay.to_local(ops.cart.global_position).snapped(Vector3.ONE * 0.1), ops.cart.speed, tug_s,
				str(ops.brains.map(func(b): return "%s:%s" % [b.crew_name(), b.status().get("text", "")])), g.job_board.open_jobs().size()])
		if csv != "":
			rows.append("%.2f,%.2f,%.2f,%.2f,%.2f" % [t, ops.truck.global_position.x, ops.truck.global_position.z, ops.cart.global_position.x, ops.cart.global_position.z])
	print("=== Ergebnis nach %.0f s ===" % secs)
	for k in stats.keys():
		var s: Dictionary = stats[k]
		print("%s: Weg %.0f m; min. Abstand Bau %.2f m (%s), Flugzeug %.2f m (%s), Wagen %.2f m (%s); Bilder mit Eindringen %d; Sprünge %d, Drehsprünge %d; Stillstand > 8 s: %d× / %.0f s" % [
			k, s.moved_m, s.min_static, s.min_static_at, s.min_air, s.min_air_at, s.min_veh, s.min_veh_at, s.pen_frames, s.jumps, s.snaps, s.stuck_events, s.stuck_s])
	for nm in crew_min.keys():
		print("%s: min. Abstand (Kapsel) %.2f m (%s), Leerlauf bei offenen Aufträgen %.0f s" % [nm, crew_min[nm].d, crew_min[nm].at, crew_idle[nm]])
	for br: GroundCrewBrain in ops.brains:
		print("%s: Arbeit %.0f s, unterwegs %.0f s, Befreien %s" % [br.crew_name(), br.work_time, br.travel_time, str(br.unstick_count)])
	for a: Aircraft in planes:
		print("%s: abgefertigt %s" % [a.name, ("nach %.0f s" % done_at[a.name]) if done_at.has(a.name) else "NEIN"])
	var open := g.job_board.open_jobs()
	print("Offene Aufträge am Ende: %d %s" % [open.size(), str(open.map(func(j): return "%s@%s:%s" % [j.kind, j.target.name if is_instance_valid(j.target) else "?", j.current_step()]))])
	if hs.tug != null:
		print("Schlepper: Zustand %s, Wartezyklen %d, Rückfälle %d, Aufträge offen %d, Schlange %d" % [TowTug.State.keys()[hs.tug.state], hs.tug.waited, hs.tug.fallbacks, hs.jobs.size(), hs.queue.size()])
	print("Wegsuche: %d Aufrufe, %.1f ms gesamt, längster %.2f ms, meiste Zeit in einem Bild %.2f ms" % [
		GroundNav.stat_paths, GroundNav.stat_path_us / 1000.0, GroundNav.stat_path_max_us / 1000.0, path_max_frame_us / 1000.0])
	print("Physik-Bild: Mittel %.2f ms, max %.2f ms" % [phys_sum / n, phys_max])
	print("FrameProbe je Bild höchstens: %s" % str(sec_max.keys().map(func(k): return "%s %.2f ms" % [k, sec_max[k] / 1000.0])))
	print("Fahrzeug-Wegsuche: %d Pläne, %d gescheitert, %d Einheiten, %.0f ms gesamt, höchstens %.2f ms je Bild; Abstandsfeld %d Kacheln in %.0f ms" % [
		VehicleNav.stat_plans, VehicleNav.stat_failed, VehicleNav.stat_work, VehicleNav.stat_us / 1000.0, VehicleNav.stat_max_frame_us / 1000.0,
		NavField.stat_tiles, NavField.stat_tile_us / 1000.0])
	for br: GroundCrewBrain in ops.brains:
		print("%s: Fahrten %s" % [br.crew_name(), str(br.vnav_stats)])
	if hs.tug != null:
		print("Schlepper Wegsuche: %s" % str(hs.tug.nav_stats))
	if csv != "":
		var f := FileAccess.open(csv, FileAccess.WRITE)
		if f != null:
			f.store_string("t,tx,tz,cx,cz\n" + "\n".join(rows))
	GroundCrewBrain.player_probe = Callable()
	g.queue_free()
	await _frames(5)
	quit(0)
