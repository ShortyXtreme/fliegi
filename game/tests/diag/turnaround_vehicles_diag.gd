extends SceneTree
## M3.17 (Feedback F6/F7/F9/F11): Hauptszene, Spieler steigt am Abstellplatz aus und fordert
## „Kompletter Ablauf“ an. Protokolliert Tankwagen/Munitionswagen (Lage, Abstand zueinander,
## Stillstand vor dem Flugzeug, Befreien), Schlauch durch das Flugzeug, Sprint des Personals.
##   godot --headless --path . --script res://tests/diag/turnaround_vehicles_diag.gd [-- sekunden] [platz] [partie]

var g: Game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Abstand zweier Wagen (Rechtecke, waagerecht), negativ = Überlappung.
static func vehicle_gap(a: GroundVehicle, b: GroundVehicle) -> float:
	var ob := GroundNav._box(b.global_transform, Vector3.ZERO, Vector2(maxf(b.body_radius, 1.12), b.body_length * 0.5))
	var best := INF
	var hw := maxf(a.body_radius, 1.12)
	var hl := a.body_length * 0.5
	for ix in 5:
		for iz in 9:
			var p := a.global_transform * Vector3(-hw + 2.0 * hw * ix / 4.0, 0, -hl + 2.0 * hl * iz / 8.0)
			best = minf(best, GroundNav.dist_to(ob, p.x, p.z))
	return best


## Schlauchpunkte im Flugzeug (Rumpf-/Flügelbox, Propellerkreis), Anzahl.
static func hose_hits(h: FuelHose, a: Aircraft) -> int:
	var d := a.data
	var inv := a.global_transform.affine_inverse()
	var n := 0
	var pts := h.points()
	for i in range(1, pts.size() - 1):
		for k in 4:
			var p := inv * pts[i].lerp(pts[i + 1], k / 4.0)
			var fc := d.fuselage_box_center
			var fs := d.fuselage_box_size * 0.5
			var in_fus := absf(p.x - fc.x) < fs.x and absf(p.y - fc.y) < fs.y and absf(p.z - fc.z) < fs.z
			var wc := d.wing_box_center
			var ws := d.wing_box_size * 0.5
			var in_wing := absf(p.x - wc.x) < ws.x and absf(p.y - wc.y) < ws.y and absf(p.z - wc.z) < ws.z
			var pc := ServiceMarkers.aircraft_point(a, "pivot_propeller")
			var in_prop := Vector2(p.x - pc.x, p.y - pc.y).length() < 1.55 and absf(p.z - pc.z) < 0.4
			if in_fus or in_wing or in_prop:
				n += 1
	return n


func _run() -> void:
	var secs := 240.0
	var spot_i := -1
	var ua := OS.get_cmdline_user_args()
	if not ua.is_empty() and ua[0].is_valid_float():
		secs = float(ua[0])
	if ua.size() > 1 and ua[1].is_valid_int():
		spot_i = int(ua[1])
	# M4.1: „partie“ = Partie gegen Rot (Splitterschutzwälle an den Wagen-Stellplätzen)
	if "partie" in ua:
		Game.scenario_kind = Game.SCENARIO_MATCH
	g = (load("res://world/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(60)
	var pl: Aircraft = g.player_aircraft
	var ops: AirfieldOps = g.blue_ops
	var lay: AirfieldLayout = ops.layout
	var spot: int = spot_i if spot_i >= 0 else g.spawn_manager.free_spot(lay, pl)
	var xf := lay.parking_transform(maxi(spot, 0))
	pl.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
	await _frames(120)
	Input.action_press("eject_hold")
	await _frames(84)
	Input.action_release("eject_hold")
	await _frames(30)
	print("Platz %d, Kontext: %s" % [spot, InputBindings.CONTEXT_NAMES.get(g.session.context, "?")])
	var truck := ops.truck
	var cart := ops.cart
	print("Lage lokal: Flugzeug %s, Tankwagen %s, Munitionswagen %s" % [lay.to_local(pl.global_position).snapped(Vector3.ONE * 0.1),
		lay.to_local(truck.global_position).snapped(Vector3.ONE * 0.1), lay.to_local(cart.global_position).snapped(Vector3.ONE * 0.1)])
	g.blue_ops.dispatch.command(GroundCrewBrain.Command.FULL_SERVICE, pl)
	var n := int(secs * 60.0)
	var min_gap := INF
	var hits_max := 0
	var hose_frames := 0
	var stand_near := 0.0
	var sprint_t := 0.0
	var walk_job_t := 0.0
	var done_t := -1.0
	var last_print := -10.0
	for i in n:
		await physics_frame
		var t := i / 60.0
		var gap := vehicle_gap(truck, cart)
		min_gap = minf(min_gap, gap)
		if not truck.hose.stowed:
			hose_frames += 1
			hits_max = maxi(hits_max, hose_hits(truck.hose, pl))
		for v in [truck, cart]:
			if v.driver_seat.controller != null and absf(v.speed) < 0.2:
				var d := GroundNav.min_dist(GroundNav.aircraft_boxes(pl), v.global_position.x, v.global_position.z)
				if d < 8.0:
					stand_near += 1.0 / 60.0
		for b in ops.brains:
			var bd := b.body()
			if b.in_vehicle() == null and bd is CrewCharacter and (bd as CrewCharacter).anim_speed > 0.5 and b._leg_for != "":
				if (bd as CrewCharacter).anim_speed > CrewCharacter.RUN_THRESHOLD:
					sprint_t += 1.0 / 60.0
				else:
					walk_job_t += 1.0 / 60.0
		if t - last_print >= 5.0:
			last_print = t
			print("%5.1f s  Tankwagen %s v %.1f  Wagen %s v %.1f  Abstand %.1f m  Personal %s" % [t,
				lay.to_local(truck.global_position).snapped(Vector3.ONE * 0.1), truck.speed,
				lay.to_local(cart.global_position).snapped(Vector3.ONE * 0.1), cart.speed, gap,
				str(ops.brains.map(func(b): return "%s:%s" % [b.crew_name(), b.status().get("text", "")]))])
			if OS.has_environment("DIAG_LEGS"):
				for b in ops.brains:
					print("     %s abstrakt %s Figur %s Beine %s" % [b.crew_name(), b.abstract_mode, lay.to_local(b.position_now()).snapped(Vector3.ONE * 0.1),
						str(b._legs.slice(0, 4).map(func(l): return [lay.to_local(l.pos).snapped(Vector3.ONE * 0.1), l.has("drive"), l.get("via", false)]))])
		if done_t < 0.0 and not g.turnaround.running:
			done_t = t
		if done_t >= 0.0 and t > done_t + 60.0:
			break
	var unst := ops.brains.map(func(b): return b.unstick_count)
	print("Fertig nach %.0f s; min. Abstand Wagen %.2f m; Schlauch-Punkte im Flugzeug max %d (%d Bilder Schlauch draußen)" % [
		done_t, min_gap, hits_max, hose_frames])
	print("Wagen stehend < 8 m vor Flugzeug (mit Fahrer): %.1f s; Befreien %s" % [stand_near, str(unst)])
	print("Personal unterwegs: rennt %.1f s, geht %.1f s" % [sprint_t, walk_job_t])
	print("Endlage lokal: Tankwagen %s, Munitionswagen %s" % [lay.to_local(truck.global_position).snapped(Vector3.ONE * 0.1),
		lay.to_local(cart.global_position).snapped(Vector3.ONE * 0.1)])
	quit(0)
