extends TestSuite
## M4.13 Boden-KI, Dauerlauf (slow): echte Hauptszene (Partie, Hallenstart, Wälle, Schlepper) mit Abfertigungs-Wellen.
## Drei Maschinen auf dem Vorfeld werden leer gesetzt, sobald sie versorgt sind (10 Spielminuten, etwa 5 Wellen), dazu
## zwei Schlepp-Aufträge aus den Hallen. Geprüft: kein Auftrag hängt (jeder offene Auftrag wird innerhalb
## JOB_LIMIT_S fertig), keine Umsetzung von Wagen, kein Sprung, kein Eindringen eines Wagens in Maschine oder Bau, der
## Schlepper ohne Rückfall. Die 75-min-Partie (Sim-LOD, Zeitraffer) prüft tools/match_selftest.gd.

const SUITE := "slow"
var SOAK_S := float(OS.get_environment("SOAK_S")) if OS.has_environment("SOAK_S") else 600.0
## Ein Tankwagen und ein Munitionswagen für drei Maschinen: die dritte wartet in der Schlange (≈ 2 Abfertigungen).
const JOB_LIMIT_S := 420.0
## Stillstand des ganzen Platzes: kein Auftrag kommt voran, obwohl welche offen sind.
const STALL_LIMIT_S := 60.0


func before_each() -> void:
	super()
	Game.scenario_kind = Game.SCENARIO_MATCH
	MatchSetup.zeitraffer = false
	HangarService.start_in_hall = true
	Game.match_start_in_hall = true


func after_each() -> void:
	Game.scenario_kind = &""
	HangarService.start_in_hall = false
	Game.match_start_in_hall = false
	GroundCrewBrain.player_probe = Callable()
	super()


func test_apron_soak_no_hanging_jobs() -> Array:
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	await _step(90)
	var ops: AirfieldOps = g.blue_ops
	var lay := ops.layout
	var hs: HangarService = ops.hangars
	var planes := []
	for sp in [1, 3, 5]:
		var a := Aircraft.create(load(FIGHTER), false)
		a.nation_id = Nations.BLUE
		a.name = "Blau %d" % (10 + sp)
		a.set_meta("display_name", a.name)
		g.add_child(a)
		var xf := lay.parking_transform(sp)
		a.place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.make(0.15, 0.0))
		g.spawn_manager.register(a, null, func(): pass)
		planes.append(a)
	GroundCrewBrain.player_probe = func(): return [lay.to_scene(lay.parking_positions[2])]
	var pl: Aircraft = g.player_aircraft
	if hs.enabled and HangarService.in_hall(pl):
		hs.request_tow(pl, false)
	var first_seen := {}
	var sig_last := ""
	var still := 0.0
	var stall_max := 0.0
	var oldest := 0.0
	var waves := 0
	var pen := 0
	var jumps := 0
	var last := {}
	var statics := []
	for e in GroundNav._statics:
		if is_instance_valid(e.node) and not (e.node is TowTug) and e.get("kind", &"") != &"hall":
			statics.append(GroundNav._box((e.node as Node3D).global_transform * e.xf, Vector3.ZERO, e.h))
	var t := 0.0
	while t < SOAK_S:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		var f := Engine.get_physics_frames()
		if OS.has_environment("SOAKDBG") and f % 600 == 0:
			print("SOAK %.0f s jobs %s" % [t, str(g.job_board.open_jobs().map(func(j): return "%s@%s:%s:%s:%s%s" % [j.kind, j.target.name if is_instance_valid(j.target) else "?", j.current_step(), j.worker.name if j.worker != null and is_instance_valid(j.worker) else "-", j.blocked_reason, " R" if j.reserved else ""]))])
			print("SOAK    Maschinen %s" % str(g.spawn_manager.entries.keys().filter(func(x): return is_instance_valid(x)).map(func(x): return "%s %s v%.1f %s" % [x.name, lay.to_local(x.global_position).snapped(Vector3.ONE * 0.1), x.seat_speed(), ("%s spot %d pfad %s" % [x.get_meta("airfield_phases").phase_name(), x.get_meta("airfield_phases").parking_index, str(Array(x.get_meta("airfield_phases")._path).map(func(q): return Vector2(q.x, q.z).snapped(Vector2.ONE)))]) if x.has_meta("airfield_phases") else ""])))
			for b: GroundCrewBrain in ops.brains:
				print("SOAK      %s bei %s Fahrzeug %s Wege %s vdrv %s vplan %s intent %s st %d" % [b.crew_name(), lay.to_local(b.position_now()).snapped(Vector3.ONE * 0.1), b.in_vehicle() != null,
					str(b._legs.slice(0, 3).map(func(l): return [l.keys(), lay.to_local(l.pos).snapped(Vector3.ONE * 0.1) if l.has("pos") else null])), b._vdrv != null, b._vplan != null, b._intent.move, b.state])
				print("SOAK        Befehl %d Ziel %s Neben %s erlaubt %s" % [b.command_kind, b.command_target.name if b.command_target != null and is_instance_valid(b.command_target) else "-", b._side_job_id, str(g.job_board.open_jobs().map(func(j): return "%d:%s:h%.0f:p%d:park%s:prop%s" % [j.id, int(b._job_allowed(j)), j.hold_until - g.job_board.clock_s, j.priority, b.dispatch.is_parked(j.aircraft()) if j.aircraft() != null else "-", GroundCrewBrain.prop_danger(j.aircraft())]))])
				for da: Aircraft in b._danger_aircraft():
					var e := da.service_point(ServiceMarkers.SVC_ENGINE)
					print("SOAK        Gefahr %s Motor %s Gas %.2f v %.1f Sitz %s Ziel-Abstand %s" % [da.name, lay.to_local(e).snapped(Vector3.ONE * 0.1), da.flight.engine.throttle_actual, da.seat_speed(), da.pilot_seat.is_human_occupied(), str(b._legs.slice(0, 1).map(func(l): return GroundCrewBrain._flat_dist(l.pos, e) if l.has("pos") else -1.0))])
				var hp := b.position_now()
				print("SOAK        Schub Prop %s Menge %s Verkehr %s Gefahr %s" % [b._prop_push(hp).snapped(Vector3.ONE * 0.1), b._crowd_push(hp).snapped(Vector3.ONE * 0.1), b._traffic_push(hp).snapped(Vector3.ONE * 0.1), str(b._danger_aircraft().map(func(x): return x.name))])
				if b._vdrv != null:
					print("SOAK        Fahrer fertig %s Rest %.1f Halt %.1f Soll %.2f v %.2f rückzug %s warte %.1f %s" % [b._vdrv.finished, b._vdrv.remaining(), b._vdrv.stop_at, b._vdrv.v_target, b._vdrv.v.speed, b._vretreat_from, b._vwait_t, b.vnav_block])
			if hs.tug != null:
				print("SOAK    Schlepper %s bei %s v %.1f wartet %d %s" % [TowTug.State.keys()[hs.tug.state], lay.to_local(hs.tug.global_position).snapped(Vector3.ONE * 0.1), hs.tug.speed, hs.tug.waited, str(hs.jobs.values().map(func(j): return "%s s %.0f/%.0f bl %d ph %d" % [j.aircraft.name, j.s, j.length, j.blocked, j.phase]))])
			print("SOAK    Personal %s, Wagen %s %s" % [str(ops.brains.map(func(b): return "%s:%s abstr %s" % [b.crew_name(), b.status().get("text", ""), b.abstract_mode])), lay.to_local(ops.truck.global_position).snapped(Vector3.ONE), lay.to_local(ops.cart.global_position).snapped(Vector3.ONE)])
		# Nachschub von außen (die KI füllt den Munitionswagen nicht am Bunker nach – offen, siehe Analyse §5): leerer
		# Wagen wird aufgefüllt, damit der Lauf die Fahr- und Gehlogik prüft, nicht den Vorrat
		if ops.cart.store.available(AmmoCart.AMMO) < AmmoCart.ROUNDS_PER_CRATE:
			ops.cart.store.give_back(AmmoCart.AMMO, AmmoCart.CAPACITY - ops.cart.store.available(AmmoCart.AMMO))
		for j: GroundJob in g.job_board.open_jobs():
			if j.reserved:
				continue
			if not first_seen.has(j.id):
				first_seen[j.id] = t
			oldest = maxf(oldest, t - float(first_seen[j.id]))
		var sig := ""
		var open_n := 0
		for j: GroundJob in g.job_board.open_jobs():
			if not j.reserved:
				open_n += 1
				sig += "%d:%d:%.2f;" % [j.id, j.step_index, j.progress]
		if open_n > 0 and sig == sig_last:
			still += 1.0 / 60.0
			stall_max = maxf(stall_max, still)
		else:
			still = 0.0
		sig_last = sig
		for a: Aircraft in planes:
			if g.job_board.is_serviced(a) and a.damage.fuel.fraction() > 0.97 and a.weapons.ammo() == a.weapons.ammo_max() \
					and g.job_board.open_jobs(a).is_empty():
				a.damage.fuel.set_fraction(0.15)
				a.weapons.set_ammo_fraction(0.0)
				waves += 1
		if f % 6 == 0:
			for v: GroundVehicle in [ops.truck, ops.cart]:
				var hw := maxf(v.body_radius, 1.12)
				var hl := v.body_length * 0.5
				var boxes := statics.duplicate()
				for a: Aircraft in planes + [pl]:
					boxes.append_array(GroundNav.aircraft_boxes(a))
				for q in [Vector3(-hw, 0, -hl), Vector3(hw, 0, -hl), Vector3(-hw, 0, hl), Vector3(hw, 0, hl), Vector3.ZERO]:
					var p: Vector3 = v.global_transform * q
					if GroundNav.min_dist(boxes, p.x, p.z) < -0.05:
						pen += 1
						break
		for v: Node3D in [ops.truck, ops.cart, hs.tug]:
			if v == null:
				continue
			var p := v.global_position
			if last.has(v) and Vector2(p.x - last[v].x, p.z - last[v].z).length() > 0.6:
				jumps += 1
			last[v] = p
	var tele := 0
	for br: GroundCrewBrain in ops.brains:
		tele += br.unstick_count[1]
	var tug_fb: int = hs.tug.fallbacks + hs.tug.nav_stats.fallbacks if hs.tug != null else 0
	var ok: bool = oldest <= JOB_LIMIT_S and stall_max <= STALL_LIMIT_S and tele == 0 and jumps == 0 and pen == 0 and tug_fb == 0 and waves >= 3
	var txt := "%.0f s: Wellen %d, ältester Auftrag %.0f s (Grenze %.0f), längster Stillstand %.0f s, umgesetzt %d, Sprünge %d, Eindringen %d, Schlepper-Rückfälle %d, offen am Ende %d" % [
		SOAK_S, waves, oldest, JOB_LIMIT_S, stall_max, tele, jumps, pen, tug_fb, g.job_board.open_jobs().size()]
	GroundCrewBrain.player_probe = Callable()
	g.queue_free()
	await _step(3)
	return [ok, txt]
