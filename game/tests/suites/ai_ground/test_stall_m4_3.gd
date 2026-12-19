extends TestSuite
## M4.3 (K7): Hängende KI-Aufträge löst ein Zeitlimit auf (Worker entzogen, Sperre, Nachfüllauftrag
## abgebrochen) und fehlender Vorrat wird klar gefunkt („Bunker leer – warte auf Nachschub“).

const StubCrew := preload("res://tests/suites/ai_ground/stub_crew.gd")


class StuckJob extends GroundJob:
	func _init() -> void:
		kind = &"stuck"
		steps = [&"a", &"b"]


func _board() -> JobBoard:
	var b := JobBoard.new()
	b.rules = GroundRules.for_realism()
	world.add_child(b)
	return b


func test_stalled_job_released() -> Array:
	var b := _board()
	var c := StubCrew.new()
	world.add_child(c)
	var br := GroundCrewBrain.new()
	c.add_child(br)
	var j := StuckJob.new()
	b.add_job(j)
	b.claim(0, j.id, br)
	var seen := []
	b.job_stalled.connect(func(jj, w): seen.append([jj.id, w == br]))
	b.tick(1.0)                        # Beobachtung beginnt
	b.tick(JobBoard.STALL_S * 0.5)
	var early := j.worker == br and seen.is_empty()
	b.tick(JobBoard.STALL_S * 0.6)     # insgesamt über dem Limit ohne jede Veränderung
	var released := j.worker == null and j.hold_until > b.clock_s and seen.size() == 1 and j.is_open()
	return [early and released, "früh gehalten %s, danach entzogen %s (%s), gesperrt bis %.0f (Zeit %.0f)" % [
		early, released, seen, j.hold_until, b.clock_s]]


func test_refill_job_cancelled_when_stalled() -> Array:
	var b := _board()
	var c := StubCrew.new()
	world.add_child(c)
	var br := GroundCrewBrain.new()
	c.add_child(br)
	var rj := RefuelJob.new()
	rj.dest_source = FuelSource.new()
	b.add_job(rj)
	b.claim(0, rj.id, br)
	b.tick(1.0)
	b.tick(JobBoard.STALL_S + 1.0)
	return [b.get_job(rj.id) == null, "Nachfüllauftrag abgebrochen: %s" % (b.get_job(rj.id) == null)]


func test_empty_supply_is_announced() -> Array:
	var d := GroundCrewDispatch.new()
	world.add_child(d)
	var b := _board()
	d.board = b
	var a := _spawn(true)
	d.nation_id = a.nation_id
	var lines := []
	d.crew_report.connect(func(t, _b, ch): lines.append([t, ch]))
	var rj := RearmJob.new()
	rj.target = a
	b.add_job(rj)
	rj.blocked_reason = &"store_empty"
	d._radio_milestones()
	d._radio_milestones()                      # sofort nochmal: keine zweite Meldung
	var first := lines.duplicate()
	b.tick(GroundCrewDispatch.WAIT_REMIND_S + 1.0)
	rj.blocked_reason = &"store_empty"
	d._radio_milestones()
	var ok: bool = first.size() == 1 and String(first[0][0]) == "Bunker leer – warte auf Nachschub" \
		and first[0][1] == &"ammo" and lines.size() == 2
	return [ok, "Meldungen %s" % [lines]]
