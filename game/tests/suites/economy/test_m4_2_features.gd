extends TestSuite
## M4.2 „Feinschliff“ (docs/m4_vertrag.md §12.3): Wald-Halt am Waldrand, Kisten aus Wracks bergen,
## Beobachtungsposten als zerstörbare Bodenziele, Gelände-Relief der Strategiekarte, KI-Vorschlag auf
## Knopfdruck bei menschlicher Rolle, Platzleitung vor Ort +25 %, neue Funkmeldungen.

const SUITE := "fast"
const GRAPH := preload("res://tests/suites/economy/test_convoys.gd")

var eco: Economy
var cs: ConvoyService
var reg: GroundTargetRegistry
var step := 0


func after_each() -> void:
	for n in [cs, eco, reg]:
		if n != null and is_instance_valid(n):
			n.free()
	cs = null
	eco = null
	reg = null


func _setup() -> void:
	step = 0
	reg = GroundTargetRegistry.new()
	world.add_child(reg)
	eco = Economy.new()
	world.add_child(eco)
	var B := Nations.BLUE
	eco.add_structure(Economy.load_def(&"depot"), B, &"t_depot", Vector3(0, 0, 0))
	eco.add_structure(Economy.load_def(&"fuel_store"), B, &"t_fuel", Vector3(4000, 0, 10))
	eco.add_structure(Economy.load_def(&"creek_bridge"), B, GRAPH.BRIDGE_SITE, Vector3(2015, 0, 0))
	cs = ConvoyService.new()
	world.add_child(cs)
	cs.setup(eco, RoadNet.from_dict(GRAPH.graph()))


func _run(n: int) -> void:
	for i in n:
		step += 1
		eco.tick(step)
		cs.tick(step)


## Waldmaske: Wald nur zwischen x = 2.400 und 2.900 m (Karte 40 km, 1.024 Pixel).
func _mask() -> Image:
	var img := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for x in range(int((2400.0 / 40000.0 + 0.5) * 1024), int((2900.0 / 40000.0 + 0.5) * 1024) + 1):
		for z in range(500, 530):
			img.set_pixel(x, z, Color(1, 0, 0, 1))
	return img


func _dispatch() -> Convoy:
	var depot := eco.structure_at(&"t_depot").id
	var fuel := eco.structure_at(&"t_fuel").id
	var id := cs.dispatch(Nations.BLUE, depot, fuel, {Goods.AVGAS: 1200.0})
	return cs.get_convoy(id)


func test_forest_halt_seeks_edge() -> Array:
	_setup()
	cs.forest_mask = _mask()
	var c := _dispatch()
	while c.state != Convoy.State.DRIVING or c.trucks[0].position.x < 1200.0:
		_run(1)
	var before := c.trucks[0].position.x
	cs.halt(c.id, true)
	var still_driving := c.state == Convoy.State.DRIVING and c.seek_m > 0.0
	var t := 0
	while c.state != Convoy.State.HALT and t < 600:
		_run(1)
		t += 1
	var at := c.trucks[0].position.x
	var vis := reg.get_target(c.trucks[0].id).visibility
	# ohne Wald voraus: sofort halten, halb versteckt
	cs.resume(c.id)
	while c.trucks[0].position.x < 3100.0 and c.is_moving():
		_run(1)
	cs.halt(c.id, true)
	var open_halt := c.state == Convoy.State.HALT
	var vis2 := reg.get_target(c.trucks[0].id).visibility
	var ok: bool = still_driving and at >= 2390.0 and at <= 2500.0 and is_equal_approx(vis, Convoy.FOREST_VISIBILITY) \
		and open_halt and is_equal_approx(vis2, ConvoyService.OPEN_HALT_VISIBILITY)
	return [ok, "Halt-Befehl bei x %.0f m: fährt weiter %s, hält bei x %.0f m (Sicht %.1f); ohne Wald sofort %s (Sicht %.1f)" % [
		before, still_driving, at, vis, open_halt, vis2]]


func test_salvage_crates_from_wreck() -> Array:
	_setup()
	var c := _dispatch()
	while c.state != Convoy.State.DRIVING:
		_run(1)
	var wp := c.route.point_at(cs.net, 1500.0).origin
	cs.wrecks.append({nation = Nations.BLUE, position = wp, cargo = {Goods.AMMO_792: 3000.0, Goods.BOMB50: 2.0}})
	var before := cs.goods_on_road(Nations.BLUE, Goods.AMMO_792)
	var events := []
	var cb := func(id, k):
		if k == &"salvaged":
			events.append(id)
	EconomyEvents.bus().convoy_event.connect(cb)
	_run(400)
	EconomyEvents.bus().convoy_event.disconnect(cb)
	var after := cs.goods_on_road(Nations.BLUE, Goods.AMMO_792)
	var on_truck: float = c.cargo_dict().get(Goods.AMMO_792, 0.0)
	var ok: bool = cs.wrecks.is_empty() and events.size() == 1 and is_equal_approx(float(on_truck), 3000.0) \
		and is_equal_approx(float(before.trucks) + float(before.wrecks), float(after.trucks) + float(after.wrecks))
	return [ok, "Wracks übrig %d, Meldungen %d, auf dem Lkw %.0f Schuss, Summe %.0f -> %.0f" % [cs.wrecks.size(), events.size(),
		float(on_truck), float(before.trucks) + float(before.wrecks), float(after.trucks) + float(after.wrecks)]]


func test_posts_are_destructible() -> Array:
	MatchRules.match_seed = 1
	var sim := RoleSim.new()
	var host := Node.new()
	world.add_child(host)
	sim.build(host, load("res://world/terrain/data/terrain_main.res"))
	sim.simulate_flights = false
	sim.clock.advance_steps(2)
	var ids := sim.intel.posts.keys()
	var blue := ids.filter(func(i): return int(sim.intel.posts[i].nation) == Nations.BLUE)
	var id: int = blue[0]
	var t := sim.reg.get_target(id)
	var n0 := sim.intel.manned_posts(Nations.BLUE).size()
	var reports := []
	var cb := func(n, rid):
		var r = sim.radio.get_report(rid)
		if r != null and r.key == &"post_lost":
			reports.append(n)
	EconomyEvents.bus().radio_report.connect(cb)
	for k in 12:     # 12 MG-Treffer à 10
		var ev := DamageEvent.make(id, DamageEvent.Kind.BULLET, 10.0)
		ev.attacker_nation = Nations.RED
		sim.reg.apply_damage(ev)
	EconomyEvents.bus().radio_report.disconnect(cb)
	var n1 := sim.intel.manned_posts(Nations.BLUE).size()
	var disabled := not t.enabled
	var known := sim.intel.intel(Nations.RED).knows(id)
	sim.clock.advance_steps(int(IntelService.POST_REMAN_S) + 20)
	var n2 := sim.intel.manned_posts(Nations.BLUE).size()
	var ok: bool = ids.size() >= 10 and t.kind == DamageEvent.TargetKind.CREW and t.armor == GroundTargetRegistry.Armor.SOFT \
		and n1 == n0 - 1 and disabled and reports == [Nations.BLUE] and known and n2 == n0
	ok = ok and sim.reg.get_target(id).enabled
	sim.free_nodes()
	host.free()
	return [ok, "Posten %d (Blau %d besetzt), nach 12 Treffern %d, Meldung %s, Angreifer kennt ihn %s, nach Ablösung %d" % [
		ids.size(), n0, n1, reports, known, n2]]


func test_map_relief() -> Array:
	var td: TerrainData = load("res://world/terrain/data/terrain_main.res")
	MapRelief.reset()
	MapRelief.prepare(td, false)
	var tex := MapRelief.texture()
	var img := MapRelief._image
	var wr := MapRelief.world_rect()
	# Schummerung: helle und dunkle Hänge, Wasser blau
	var lo := 1.0
	var hi := 0.0
	var blue := 0
	for i in 2000:
		var c := img.get_pixel(i * 37 % MapRelief.RES, i * 53 % MapRelief.RES)
		lo = minf(lo, c.get_luminance())
		hi = maxf(hi, c.get_luminance())
		if c.b > c.g and c.b > c.r:
			blue += 1
	MapRelief.reset()
	var ok: bool = tex != null and img.get_width() == MapRelief.RES and hi - lo > 0.25 and blue > 0 \
		and is_equal_approx(wr.size.x, td.size_m)
	return [ok, "Relief %d px, Helligkeit %.2f–%.2f, Wasserpunkte %d" % [img.get_width(), lo, hi, blue]]


func test_suggestion_refresh_for_human_role() -> Array:
	MatchRules.match_seed = 1
	var sim := RoleSim.new()
	var host := Node.new()
	world.add_child(host)
	sim.build(host, load("res://world/terrain/data/terrain_main.res"))
	sim.simulate_flights = false
	sim.rs.request_take(1, Nations.BLUE, RoleService.Role.FIELD)
	var ne := sim.eco.nation(Nations.BLUE)
	var fs := ne.first_of(&"fuel_store")
	fs.take_damage(DamageEvent.make(fs.id, DamageEvent.Kind.BLAST, fs.hp_max() * 0.5))
	sim.clock.advance_steps(5)
	var b: RoleBrain = sim.ais[Nations.BLUE].brains[RoleService.Role.FIELD]
	var q0: int = sim.bs.queue_of(Nations.BLUE).size()
	var sug := BrainPreview.refresh(b, SimClock.now_s())
	sim.clock.advance_steps(5)
	var q1: int = sim.bs.queue_of(Nations.BLUE).size()
	var ok: bool = not sug.is_empty() and sug.cmd.kind == RoleCommand.QUEUE_BUILD and q1 == q0 and not BrainPreview.active(b)
	sim.free_nodes()
	host.free()
	return [ok, "Vorschlag %s (%s), Warteschlange %d -> %d (KI handelt nicht)" % [
		sug.get("cmd", {}).get("kind", "-"), sug.get("reason", ""), q0, q1]]


func test_field_onsite_bonus() -> Array:
	MatchRules.match_seed = 1
	var sim := RoleSim.new()
	var host := Node.new()
	world.add_child(host)
	sim.build(host, load("res://world/terrain/data/terrain_main.res"))
	var pos := sim.eco.nation(Nations.BLUE).first_of(&"fuel_store").position
	var here := [pos + Vector3(40, 0, 30)]
	sim.bs.onsite_provider = func(n): return here if n == Nations.BLUE else []
	var m_on := sim.bs.onsite_mul(Nations.BLUE, pos)
	var m_red := sim.bs.onsite_mul(Nations.RED, pos)
	here[0] = pos + Vector3(400, 0, 0)
	var m_far := sim.bs.onsite_mul(Nations.BLUE, pos)
	sim.free_nodes()
	host.free()
	var ok := is_equal_approx(m_on, 1.25) and is_equal_approx(m_red, 1.0) and is_equal_approx(m_far, 1.0)
	return [ok, "vor Ort ×%.2f, andere Nation ×%.2f, 400 m weg ×%.2f" % [m_on, m_red, m_far]]


func test_new_radio_texts() -> Array:
	var keys := {&"raid_planned": {type = &"refinery", owner = Nations.RED, rally_s = 120.0},
		&"recon_planned": {bearing = 90.0}, &"protection_over": {}, &"briefing": {}, &"post_lost": {},
		&"convoy_salvaged": {number = 2}, &"raid_seen": {}, &"target_found": {type = &"depot", owner = Nations.RED}}
	var bad := []
	var txt := []
	for k in keys:
		var r := RadioReports.RadioReport.new()
		r.key = k
		r.args = keys[k]
		var t := RadioReports.text(r)
		txt.append(t)
		var rx := RegEx.create_from_string("[0-9]")
		var digits := t.replace("Kolonne 2", "") if k == &"convoy_salvaged" else t
		if t == String(k) or rx.search(digits) != null:
			bad.append(k)
	return [bad.is_empty(), "fehlerhaft %s; %s" % [bad, " | ".join(txt)]]
