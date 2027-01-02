extends SceneTree
## M4.13 Boden-KI: Wege der Wagen auf dem echten Platz (Partie) vorher/nachher als Draufsicht-PNG (ohne Grafik, headless).
##   godot --headless --path . --script res://tools/ki_boden_wege.gd -- <bild.png> [abstellplatz]
## Schwarz: Bauten/Wälle, blaugrau: Hallen (für Wagen gesperrt), Maschine; hellbraun: 1,5-m-Saum. Nachher: rot Tankwagen
## hin, rosa zurück, grün Munitionswagen hin, hellgrün zurück, orange rückwärts; blaue Punkte: untersuchte Lagen.
## Vorher (alte Fahrspur-Zwischenpunkte): violett Tankwagen, türkis Munitionswagen.
var g: Game
func _initialize() -> void:
	_go.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var spot := int(args[1]) if args.size() > 1 else 1
	Game.scenario_kind = Game.SCENARIO_MATCH
	g = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(60)
	var ops: AirfieldOps = g.blue_ops
	var lay := ops.layout
	var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"), false)
	a.nation_id = Nations.BLUE
	g.add_child(a)
	var xf := lay.parking_transform(spot)
	a.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
	await _frames(5)
	var plans := []
	var olds := []
	for cart in [false, true]:
		var v: GroundVehicle = ops.cart if cart else ops.truck
		var goal: Vector3 = ops.dispatch.vehicle_spot(a, cart)
		var br := ops.brains[0]
		var leg := br._spot_leg(v, a, goal, cart)
		var gy := br._goal_yaw_for(leg)
		var old := [v.global_position]
		VehicleNav.enabled = false
		for q in br.drive_vias(v, v.global_position, v.forward(), leg):
			old.append(q.pos)
		old.append(leg.pos)
		VehicleNav.enabled = true
		olds.append(old)
		var p := VehicleNav.plan_for(v, leg.pos, gy, [v], "test")
		var t0 := Time.get_ticks_usec()
		VehicleNav.solve_now(p)
		print("%s: %s, %d Knoten, %.1f m, %d Einheiten, %.1f ms %s  Start %s Ziel %s Richtung %.0f°" % ["Munitionswagen" if cart else "Tankwagen", p.ok(), p.expanded, p.length, p.work,
			(Time.get_ticks_usec() - t0) / 1000.0, p.fail_reason, lay.to_local(v.global_position).snapped(Vector3.ONE * 0.1), lay.to_local(leg.pos).snapped(Vector3.ONE * 0.1), rad_to_deg(gy)])
		plans.append(p)
		# zurück zum Stellplatz (von der Lage am Ziel aus)
		var back := VehiclePlanner.new()
		back.start_p = leg.pos
		back.start_yaw = gy if not is_nan(gy) else 0.0
		back.goal_p = v.global_position
		back.goal_yaw = v.heading
		back.hw = p.hw
		back.hl = p.hl
		back.radius = p.radius
		back.goal_tol = 1.5
		back.yaw_tol = deg_to_rad(25.0)
		back.dyn = VehicleNav.dyn_obstacles([v]) + VehicleNav.hall_blocks()
		t0 = Time.get_ticks_usec()
		VehicleNav.solve_now(back)
		print("  zurück: %s, %d Knoten, %.1f m, %d Einheiten, %.1f ms %s" % [back.ok(), back.expanded, back.length, back.work, (Time.get_ticks_usec() - t0) / 1000.0, back.fail_reason])
		plans.append(back)
	# Bild: Platz-lokal x -130..-30, z um Abstellplatz
	var c := lay.to_scene(Vector3(-80, 0, lay.parking_positions[spot].z + 10))
	var sc := 4.0
	var w := 120.0
	var h := 160.0
	var img := Image.create(int(w * sc), int(h * sc), false, Image.FORMAT_RGB8)
	var dyn := VehicleNav.dyn_obstacles([ops.truck, ops.cart]) + VehicleNav.hall_blocks()
	for y in img.get_height():
		for x in img.get_width():
			var wx := c.x - w * 0.5 + x / sc
			var wz := c.z - h * 0.5 + y / sc
			var dd := NavField.dist(wx, wz)
			var dy := INF
			for o in dyn:
				dy = minf(dy, GroundNav.dist_to(o, wx, wz))
			var col := Color(0.9, 0.9, 0.9)
			if dd < 0.0:
				col = Color(0.1, 0.1, 0.1)
			elif dy < 0.0:
				col = Color(0.35, 0.35, 0.55)
			elif minf(dd, dy) < 1.5:
				col = Color(0.6, 0.55, 0.45)
			img.set_pixel(x, y, col)
	var cols := [Color(0.9, 0, 0), Color(0.9, 0.5, 0.5), Color(0, 0.6, 0), Color(0.5, 0.8, 0.5)]
	for pi in plans.size():
		var p: VehiclePlanner = plans[pi]
		for k in p._nx.size():
			var x := int((p._nx[k] - c.x + w * 0.5) * sc)
			var y := int((p._nz[k] - c.z + h * 0.5) * sc)
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, Color(0.2, 0.4, 1.0))
		for k in p.path_p.size():
			var q := p.path_p[k]
			var x := int((q.x - c.x + w * 0.5) * sc)
			var y := int((q.z - c.z + h * 0.5) * sc)
			if x >= 1 and y >= 1 and x < img.get_width() - 1 and y < img.get_height() - 1:
				for ox in [-1, 0, 1]:
					for oy in [-1, 0, 1]:
						img.set_pixel(x + ox, y + oy, cols[pi] if p.path_rev[k] == 0 else Color(1, 0.6, 0))
	for oi in olds.size():
		var pts: Array = olds[oi]
		var col := Color(0.55, 0.1, 0.75) if oi == 0 else Color(0.0, 0.65, 0.75)
		for k in pts.size() - 1:
			var a0: Vector3 = pts[k]
			var b0: Vector3 = pts[k + 1]
			var n := int(a0.distance_to(b0) * sc) + 1
			for m in n:
				if (m / 4) % 2 == 1:
					continue
				var q := a0.lerp(b0, float(m) / n)
				var x := int((q.x - c.x + w * 0.5) * sc)
				var y := int((q.z - c.z + h * 0.5) * sc)
				if x >= 1 and y >= 1 and x < img.get_width() - 1 and y < img.get_height() - 1:
					img.set_pixel(x, y, col)
					img.set_pixel(x + 1, y, col)
	img.save_png(args[0] if args.size() > 0 else "/tmp/field.png")
	g.queue_free()
	await _frames(3)
	quit()
