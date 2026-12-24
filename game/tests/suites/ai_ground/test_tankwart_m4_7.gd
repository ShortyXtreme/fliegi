extends TestSuite
## M4.7 Paket 1 (Feedback M4.4/M4.6 L9–L11): Tankwart endgültig. Jeder Tester-Fall als Nachbau:
## - 19.12. 20-37-07 „tankwart geht einfach weg von anderen flugzeug in mitten von tanken“
## - 19.12. 20-37-52 „tankwart hat dadurch nicht den schlauch abgeschlossen und andere wart fährt weg“
## - 19.12. 20-39-39 „koppelt nicht ab wenn fertig“ (360/360 l, Motor läuft, Spieler sitzt drin)
## - 23.12. 15-22-32 „fertig getankt die ki aber fährt nicht zurück“
## Ablauf wie im Spiel: Platz aus AirfieldLayout (Fahrspur, Abstellplätze), zwei Mechaniker, Tankwagen,
## eine KI-Maschine (Automatik) und die Spieler-Maschine („Nur auf Funk“).

const StubCrew := preload("res://tests/suites/ai_ground/stub_crew.gd")
const C := GroundCrewBrain.Command


func _plane(pos: Vector3, fuel: float, dir: Vector3) -> Aircraft:
	var a := Aircraft.create(load(FIGHTER), false)
	world.add_child(a)
	a.place_on_ground(pos, dir)
	a.damage.fuel.set_fraction(fuel)
	return a


## Platz mit KI-Maschine „other“ (Stellplatz 3) und Spieler-Maschine „me“ (Stellplatz 1).
func _setup(crews := 2, other_fuel := 0.55) -> Dictionary:
	var l := AirfieldLayout.make_default(0, 1300.0, 60.0, Nations.BLUE)
	l.center = Vector3.ZERO
	var xo := l.parking_transform(3)
	var xm := l.parking_transform(1)
	var other := _plane(xo.origin, other_fuel, -xo.basis.z)
	var me := _plane(xm.origin, 0.3, -xm.basis.z)
	var board := JobBoard.new()
	board.rules = GroundRules.for_realism(MatchRules.GroundRealism.STANDARD)
	world.add_child(board)
	var disp := GroundCrewDispatch.new()
	disp.board = board
	disp.depot = FuelDepot.new()
	disp.store = AmmoBunker.new()
	disp.aircraft = [other, me]
	disp.player_aircraft = [me]
	disp.setup_from_layout(l)
	world.add_child(disp)
	world.add_child(SeatService.new())
	var said := []
	disp.crew_report.connect(func(t, b, ch): said.append([ch, t, b]))
	var t := FuelTruck.create(2000.0)
	world.add_child(t)
	t.place(disp.truck_pos, 0.0)
	t.depot = disp.depot
	disp.depot.position = disp.depot_pos
	disp.fuel_truck = t
	disp.set_home(t, t.global_position)
	var brs := []
	for k in crews:
		var br := GroundCrewBrain.new()
		br.dispatch = disp
		br.board = board
		br.force_mode = 0
		br.sim_pos = disp.crew_spawn + Vector3(0, 0, k * 2.5)
		var c := StubCrew.new()
		c.name = "Mechaniker %s" % ["A", "B", "C"][k]
		world.add_child(c)
		c.global_position = br.sim_pos
		c.add_child(br)
		c.crew_seat.possess(br)
		disp.crews.append(br)
		brs.append(br)
	return {other = other, me = me, board = board, disp = disp, truck = t, brs = brs, said = said}


## Tank-Auftrag der Maschine a (offen) oder null.
static func _refuel_of(s: Dictionary, a: Node) -> RefuelJob:
	for j in s.board.open_jobs(a):
		if j is RefuelJob:
			return j
	return null


## Wer arbeitet am Tank-Auftrag der Maschine a (Brain) oder null.
static func _fueler(s: Dictionary, a: Node) -> GroundCrewBrain:
	var j := _refuel_of(s, a)
	if j == null:
		return null
	for br in s.brs:
		if j.worker == br._worker_node():
			return br
	return null


func _wait(max_t: float, until: Callable) -> float:
	var t := 0.0
	while t < max_t:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if until.call():
			break
	return t


static func _flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()


## Gemeinsamer Ablauf für die Fälle 20-37-07, 20-37-52 und 15-22-32: die KI-Maschine wird automatisch
## betankt; während die Pumpe läuft, fordert der Spieler per Funk den „Kompletten Ablauf“ (Voll
## abfertigen) an – wie im Spiel empfohlen. Beobachtet: bleibt der Tankwart an der Maschine, fährt der
## Wagen jemals mit angekoppeltem oder ausgelegtem Schlauch, kommt alles zurück?
func _scenario_full_service_during_pump(crews := 2) -> Dictionary:
	var s := _setup(crews)
	s.me.weapons.set_ammo_fraction(0.0)
	await _step(30)
	var t: FuelTruck = s.truck
	var tt := await _wait(240.0, func():
		var j := _refuel_of(s, s.other)
		return j != null and j.current_step() == &"pump" and t.hose.is_coupled())
	var r := {s = s, pumping = tt < 240.0}
	var holder := _fueler(s, s.other)
	r.holder = holder
	var cap: Vector3 = s.other.service_point(ServiceMarkers.SVC_FUEL_CAP)
	# Funk wie im Spiel: Auftrag ohne Mechaniker-Wahl
	r.n = s.disp.command(C.FULL_SERVICE, s.me)
	var max_away := 0.0
	var moved_coupled := 0.0
	var moved_unstowed := 0.0
	var holder_free := false
	var p_prev := t.global_position
	var other_done_t := -1.0
	var stowed_after_other := false
	var t1 := 0.0
	while t1 < 900.0:
		await get_tree().physics_frame
		t1 += 1.0 / 60.0
		var step := _flat(t.global_position, p_prev)
		p_prev = t.global_position
		if t.hose.is_coupled():
			moved_coupled += step
		elif not t.hose.stowed:
			moved_unstowed += step
		var oj := _refuel_of(s, s.other)
		if oj != null and holder != null:
			# Fall 20-37-07: solange der Schlauch an der anderen Maschine hängt (Pumpen bis Abkoppeln)
			max_away = maxf(max_away, _flat(holder.position_now(), cap))
			# galt er als frei (bekäme einen neuen Funkauftrag)?
			var holds: bool = holder.has_method("holds_hose") and holder.holds_hose()
			if holder.job_id == 0 and not holder.ordered and holder._leg_for != "cmd" and not holds:
				holder_free = true
		elif other_done_t < 0.0:
			other_done_t = t1
		if other_done_t >= 0.0 and t.hose.stowed:
			stowed_after_other = true
		var done: bool = s.me.damage.fuel.fraction() > 0.99 and s.me.weapons.ammo() >= s.me.weapons.ammo_max() \
			and t.hose.stowed and s.disp.home_of(t).distance_to(t.global_position) < GroundCrewBrain.HOME_R \
			and s.brs.all(func(b): return not b.ordered and b._leg_for == "") and not s.disp.service_active(s.me)
		if done:
			break
	r.t = t1
	r.max_away = max_away
	r.holder_free = holder_free
	r.moved_coupled = moved_coupled
	r.moved_unstowed = moved_unstowed
	r.other_full = s.other.damage.fuel.fraction() > 0.99
	r.me_full = s.me.damage.fuel.fraction() > 0.99
	r.me_ammo = s.me.weapons.ammo() >= s.me.weapons.ammo_max()
	r.truck_home = _flat(s.disp.home_of(t), t.global_position) < GroundCrewBrain.HOME_R
	r.stowed = t.hose.stowed
	r.told = s.said.any(func(x): return String(x[1]).contains("Tanke gerade") or String(x[1]).contains("komme danach"))
	r.open = s.board.open_jobs().size()
	return r


## 20-37-07 „tankwart geht einfach weg von anderen flugzeug in mitten von tanken“: vorher galt der
## Mechaniker beim Pumpen als frei (job_id 0) und bekam den Funkauftrag für die Spieler-Maschine.
## Jetzt bleibt er von Ankoppeln bis Abkoppeln an der Maschine; der Funkauftrag geht an den anderen.
func test_tester_20_37_07_tankwart_geht_weg() -> Array:
	var r := await _scenario_full_service_during_pump()
	var ok: bool = r.pumping and r.holder != null and r.max_away < 15.0 and not r.holder_free and r.other_full
	return [ok, "Pumpen %s, Tankwart %s: weitester Abstand vom Stutzen %.1f m, galt als frei %s, andere voll %s" % [
		r.pumping, r.holder.crew_name() if r.holder != null else "-", r.max_away, r.holder_free, r.other_full]]


## 20-37-52 „tankwart hat dadurch nicht den schlauch abgeschlossen und andere wart fährt weg“: der
## Wagen fährt nie, solange der Schlauch angekoppelt ist oder noch ausgelegt am Boden liegt.
func test_tester_20_37_52_schlauch_nicht_ab_wagen_faehrt() -> Array:
	var r := await _scenario_full_service_during_pump()
	var ok: bool = r.moved_coupled < 0.05 and r.moved_unstowed < 0.5 and r.me_full and r.told
	return [ok, "Weg mit angekoppeltem Schlauch %.2f m, mit ausgelegtem Schlauch %.2f m, Spieler voll %s, Funk „komme danach“ %s" % [
		r.moved_coupled, r.moved_unstowed, r.me_full, r.told]]


## 23.12. 15-22-32 „fertig getankt die ki aber fährt nicht zurück“ (Analyse L11): der Funkauftrag zog den
## pumpenden Tankwart ab, sein Anspruch am Tank-Auftrag der anderen Maschine blieb stehen – niemand durfte
## abkoppeln, der Schlauch hing, der Wagen kam nie zurück (Verklemmung; mit einem Mechaniker immer, mit zwei
## je nach Reihenfolge). Jetzt: erst abkoppeln und einrollen, dann der vorgemerkte Auftrag, am Ende alles zurück.
func test_tester_15_22_32_faehrt_nicht_zurueck() -> Array:
	var r := await _scenario_full_service_during_pump(1)
	var ok: bool = r.pumping and r.max_away < 15.0 and r.other_full and r.me_full and r.me_ammo \
		and r.moved_coupled < 0.05 and r.moved_unstowed < 0.5 and r.stowed and r.truck_home and r.open == 0
	return [ok, "nach %.0f s: weitester Abstand %.1f m, andere voll %s, Spieler voll %s / Munition %s, Weg mit Schlauch %.2f/%.2f m, eingerollt %s, Wagen am Stellplatz %s, offene Aufträge %d" % [
		r.t, r.max_away, r.other_full, r.me_full, r.me_ammo, r.moved_coupled, r.moved_unstowed, r.stowed, r.truck_home, r.open]]


## 15-22-32, zweiter Weg: der Wagen stand schon neben der KI-Maschine (z. B. vom Spieler gerufen oder vom
## vorigen Auftrag). Ohne Fahrt zum Stutzen wurde er nie als „gehört zurück“ markiert und blieb nach dem
## Tanken samt Schlauch stehen. Jetzt: nach jedem Tank-Auftrag einrollen und zurück.
func test_tester_15_22_32_wagen_stand_schon_da() -> Array:
	var s := _setup(2)
	var t: FuelTruck = s.truck
	s.disp.aircraft = [s.other]
	var spot = s.disp.vehicle_spot(s.other, false)
	var fz: Vector3 = s.other.global_transform.basis.z
	t.place(spot, atan2(-fz.x, -fz.z))
	await _step(10)
	var near: bool = t.global_position.distance_to(s.other.service_point(ServiceMarkers.SVC_FUEL_CAP)) <= FuelTruck.HOSE_LENGTH
	var full_t := await _wait(300.0, func(): return s.other.damage.fuel.fraction() > 0.99 and _refuel_of(s, s.other) == null)
	var tt := await _wait(240.0, func():
		return t.hose.stowed and _flat(s.disp.home_of(t), t.global_position) < GroundCrewBrain.HOME_R)
	var ok: bool = near and full_t < 300.0 and tt < 240.0
	return [ok, "Wagen in Reichweite %s, voll nach %.0f s, danach eingerollt und am Stellplatz nach %.0f s (eingerollt %s, %.0f m vom Stellplatz)" % [
		near, full_t, tt, t.hose.stowed, _flat(s.disp.home_of(t), t.global_position)]]


## Zwei Mechaniker: Gesamtablauf inkl. Rückkehr (Gegenprobe zum Fall 15-22-32).
func test_full_service_during_pump_two_crews_all_home() -> Array:
	var r := await _scenario_full_service_during_pump()
	var ok: bool = r.other_full and r.me_full and r.me_ammo and r.stowed and r.truck_home and r.open == 0 and r.t < 900.0
	return [ok, "nach %.0f s: andere voll %s, Spieler voll %s / Munition %s, Schlauch eingerollt %s, Wagen am Stellplatz %s, offene Aufträge %d" % [
		r.t, r.other_full, r.me_full, r.me_ammo, r.stowed, r.truck_home, r.open]]


## 20-39-39 „koppelt nicht ab wenn fertig“: Tank voll, der Spieler sitzt drin und der Motor läuft. Vorher
## stand der Auftrag still ohne jede Meldung. Jetzt: Funk „Motor aus zum Abkoppeln“, Panel „wartet:
## Propeller läuft“; nach Motor aus koppelt der Tankwart ab, rollt ein und fährt den Wagen zurück.
func test_tester_20_39_39_koppelt_nicht_ab_motor_laeuft() -> Array:
	var s := _setup(2, 1.0)
	var t: FuelTruck = s.truck
	var me: Aircraft = s.me
	me.flight.engine.running = false
	await _step(30)
	s.disp.command(C.FUEL_ONLY, me)
	var tt := await _wait(300.0, func():
		var j := _refuel_of(s, me)
		return j != null and j.current_step() == &"detach" or me.damage.fuel.fraction() > 0.97)
	# Spieler steigt ein und lässt an, bevor abgekoppelt ist
	var pilot := Controller.new()
	pilot.peer_id = 1
	me.add_child(pilot)
	me.pilot_seat.possess(pilot)
	me.flight.engine.running = true
	var told := false
	var shown := false
	var tw := 0.0
	while tw < 60.0:
		await get_tree().physics_frame
		tw += 1.0 / 60.0
		var j := _refuel_of(s, me)
		if j == null:
			break
		var fu := _fueler(s, me)
		if fu != null and String(fu.status().text).contains("Propeller"):
			shown = true
		told = s.said.any(func(x): return String(x[1]).contains("Motor aus"))
		if told and shown and me.damage.fuel.fraction() > 0.99 and tw > 10.0:
			break
	var still_coupled := t.hose.is_coupled()
	var waiting_ok := still_coupled or (_refuel_of(s, me) == null and not t.hose.is_coupled())
	# Motor aus: jetzt abkoppeln
	me.flight.engine.running = false
	var t2 := await _wait(240.0, func():
		return not t.hose.is_coupled() and t.hose.stowed and _flat(s.disp.home_of(t), t.global_position) < GroundCrewBrain.HOME_R \
			and s.board.open_jobs(me).is_empty())
	var ok: bool = tt < 300.0 and told and shown and waiting_ok and t2 < 240.0 and me.damage.fuel.fraction() > 0.99
	return [ok, "voll nach %.0f s, Funk „Motor aus“ %s, Panel „Propeller“ %s, wartet sicher %s, nach Motor aus zurück in %.0f s" % [
		tt, told, shown, waiting_ok, t2]]


## Schlauch liegt nach einem Abbruch noch ausgelegt am Boden (nicht eingerollt): wer den Wagen fahren
## will, rollt ihn zuerst ein (vorher fuhr der Wagen los und zog den Schlauch über den Platz).
func test_truck_never_drives_with_hose_out() -> Array:
	var s := _setup(2)
	var t: FuelTruck = s.truck
	s.disp.aircraft = [s.me]                       # nur die Spieler-Maschine wird abgefertigt
	# Ende liegt nach einem Abbruch frei am Boden, 9 m neben dem Wagen
	var lay: Vector3 = t.hose.reel_position() + Vector3(9.0, 0.0, 0.0)
	t.hose._lay_end_at(lay)
	await _step(2)
	var lying := not t.hose.stowed and not t.hose.is_coupled()
	await _step(10)
	s.disp.command(C.FUEL_ONLY, s.me)
	var moved_unstowed := 0.0
	var p_prev := t.global_position
	var tt := await _wait(400.0, func():
		var step := _flat(t.global_position, p_prev)
		p_prev = t.global_position
		if not t.hose.stowed and not t.hose.is_coupled():
			moved_unstowed += step
		return s.me.damage.fuel.fraction() > 0.99 and t.hose.stowed)
	var ok: bool = lying and moved_unstowed < 0.5 and s.me.damage.fuel.fraction() > 0.99
	return [ok, "Schlauch lag aus %s, Weg mit ausgelegtem Schlauch %.2f m, Spieler voll nach %.0f s" % [
		lying, moved_unstowed, tt]]
