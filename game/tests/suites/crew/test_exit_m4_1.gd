extends TestSuite
## M4.1 (Feedback M4.0 „kann nicht aus fahrzeug steigen“): Aussteigen ist nie blockiert.
## - Beifahrersitz: sein Controller wird je Tick abgefragt (Halte-Taste zum Aussteigen wirkt).
## - Einstiegspunkt in einer Wand: freier Punkt im Umkreis ≤ 6 m, Figur steht nicht in der Wand.
## - Wagen ringsum eingemauert (nur vorn/hinten Luft): Wagen wird freigestellt, Figur kommt frei.

const SUITE := "fast"


class CountingController extends Controller:
	var calls := 0
	var pi := PilotIntent.new()

	func compute_intent(_dt: float) -> PilotIntent:
		calls += 1
		return pi


func _svc() -> SeatService:
	var svc := SeatService.new()
	world.add_child(svc)
	return svc


## Wand (WORLD, solid_obstacle) als Quader: Mitte c, Größe s.
func _wall(c: Vector3, s: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.add_to_group(&"solid_obstacle")
	world.add_child(b)
	b.global_position = c
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	b.add_child(cs)
	return b


## Steckt die Figur (Kapsel) in einem Hindernis?
func _inside(svc: SeatService, v: Node3D, ch: CrewCharacter) -> bool:
	return not svc.exit_point_free(v, ch.global_position)


func _enter(v: GroundVehicle, seat: Seat, ch: CrewCharacter, svc: SeatService) -> int:
	ch.global_position = seat.entry_position()
	ch._snap_to_ground()
	await _step(2)
	return svc.request_enter(1, ch, seat)


func test_passenger_seat_polled() -> Array:
	var v := GroundVehicle.new()
	world.add_child(v)
	v.place(Vector3(20, 0, 50), 0.0)
	var c := CountingController.new()
	v.add_child(c)
	v.passenger_seat.possess(c)
	await _step(10)
	var ok := c.calls >= 9 and v.speed == 0.0
	return [ok, "Beifahrer-Controller abgefragt %d× in 10 Ticks (Wagen steht: %s)" % [c.calls, v.speed == 0.0]]


func test_exit_blocked_entry_finds_free_spot() -> Array:
	var svc := _svc()
	var v := GroundVehicle.new()
	world.add_child(v)
	v.place(Vector3(20, 0, 50), 0.0)
	var ch := CrewTestUtil.make_crew(world, Vector3(30, 0, 50))
	var R := SeatService.Result
	var res := []
	for seat: Seat in [v.passenger_seat, v.driver_seat]:
		res.append(await _enter(v, seat, ch, svc))
		# Wand genau über dem Einstiegspunkt (Erdwall-Flanke direkt neben dem Wagen)
		var e := seat.entry_position()
		var w := _wall(e + Vector3(0, 1.0, 0), Vector3(1.6, 2.0, 7.0))
		await _step(2)
		var blocked := not svc.exit_point_free(v, e)
		res.append(svc.request_exit(1, seat))
		await _step(2)
		res.append([blocked, svc.last_exit.blocked, _inside(svc, v, ch),
			snappedf(Vector2(ch.global_position.x - e.x, ch.global_position.z - e.z).length(), 0.1)])
		w.queue_free()
		await _step(2)
	var ok: bool = res[0] == R.OK and res[1] == R.OK and res[2][0] and res[2][1] and not res[2][2] \
		and res[2][3] <= 6.5 and res[3] == R.OK and res[4] == R.OK and res[5][0] and not res[5][2] \
		and res[5][3] <= 6.5 and ch.in_seat == null
	return [ok, "Beifahrer: %s/%s %s, Fahrer: %s/%s %s ([blockiert, gesucht, in Wand, Abstand m])" % [
		SeatService.result_text(res[0]), SeatService.result_text(res[1]), res[2],
		SeatService.result_text(res[3]), SeatService.result_text(res[4]), res[5]]]


func test_exit_walled_in_vehicle_is_freed() -> Array:
	var svc := _svc()
	var v := GroundVehicle.new()
	world.add_child(v)
	v.place(Vector3(-20, 0, 60), 0.0)
	var ch := CrewTestUtil.make_crew(world, Vector3(-10, 0, 60))
	var r_in: int = await _enter(v, v.driver_seat, ch, svc)
	# Gasse: links/rechts dicht (Wände bis 8 m seitlich), vorn und hinten 7 m dahinter dicht -> kein
	# freier Punkt im Umkreis; vorn 3 m Platz zum Freistellen nur außerhalb des Suchradius nicht nötig
	var c := v.global_position
	var walls := [
		_wall(c + Vector3(-5.0, 1.0, 0), Vector3(7.0, 2.0, 30.0)),
		_wall(c + Vector3(5.0, 1.0, 0), Vector3(7.0, 2.0, 30.0)),
		_wall(c + Vector3(0, 1.0, 12.5), Vector3(4.0, 2.0, 3.0)),
	]
	await _step(2)
	var r_out := svc.request_exit(1, v.driver_seat)
	await _step(2)
	var info := svc.last_exit.duplicate()
	var free_now := not _inside(svc, v, ch)
	var ok: bool = r_in == SeatService.Result.OK and r_out == SeatService.Result.OK and ch.in_seat == null \
		and info.blocked and free_now
	for w in walls:
		w.queue_free()
	return [ok, "Einstieg %s, Aussteigen %s, Suche %s, Figur frei %s, Wagen versetzt %s" % [
		SeatService.result_text(r_in), SeatService.result_text(r_out), info, free_now,
		v.global_position.distance_to(c) > 0.5]]
