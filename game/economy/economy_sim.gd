class_name EconomySim
extends RefCounted
## M4 (Paket W4): Balance-Lauf ohne Grafik (plan_m4 §4.4 Risiko 6, §6 Prüfwerte a–d). Baut
## Wirtschaft, Kolonnen, Bautrupps und Partie auf den Kartendaten auf, ersetzt Flugbetrieb und
## Rollen-KIs durch einfache, deterministische Regeln:
##  - Verbrauch je Flugplatz und Stunde (plan_m4 §6): 5.500 l Flugbenzin (Ersatz, wenn leer),
##    18.000 Schuss 7,92 mm, 12 Bomben 50 kg, 600 Schuss 2 cm (Flak-Lager).
##  - Standardfahrplan: alle 60 s je Nation; fällt ein Platz-Lager unter seinen Mindestbestand
##    (Standard 50 %), fährt die erste freie Kolonne (je Kolonne frühestens alle 6 min) mit dem Bedarf.
##  - Forschung: feste Reihenfolge der fünf Tier-I-Knoten, dann Übergang Tier II.
##  - Störungen (events): [{t_s, nation, kind: &"destroy"|&"lose_convoy", what: StringName}]
##    (lose_convoy: what = Ziel-Typ der Kolonne, leer = die erste beladen fahrende).
## Aufruf: tools/economy_sim.gd (Konsole) und tests/suites/economy/test_balance.gd.

const USE_PER_H := {Goods.AVGAS: 5500.0, Goods.AMMO_792: 18000.0, Goods.BOMB50: 12.0, Goods.AMMO_20: 600.0}
## Schnellster Weg zum Meilenstein (3 Knoten + Übergang = 360 FP), danach der Rest.
const RESEARCH_ORDER: Array[StringName] = [&"high_octane", &"belt_production", &"convoy_command", &"tier2",
	&"rapid_build", &"flak_director", &"weapon_127", &"weapon_20"]
const SCHEDULE_EVERY_S := 60
const CONVOY_MIN_GAP_S := 360.0
const STORES: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard", &"aircraft_factory"]

var clock: SimClock
var reg: GroundTargetRegistry
var eco: Economy
var cs: ConvoyService
var bs: BuildService
var md: MatchDirector
var events: Array = []
var log_lines := PackedStringArray()
## Füllstand je Nation/Lager/Ware: [min, max] ab Minute 15.
var fill_range := {}
## Erste Minute, in der am Platz Ersatz getankt wurde (−1 = nie), je Nation.
var first_ersatz_min := {}
var depot_avgas_low_min := {}
## Minuten mit Depot-Flugbenzin unter 2.000 l je Nation; verlorene Kolonnen [nation, minute].
var depot_low_minutes := {}
var lost_convoys: Array = []
## Depot-Flugbenzin (l) je Nation und Minute.
var depot_avgas := {}
var shortfall := {}
## M4.2: Verlauf je Nation {"lager.ware": PackedFloat32Array Menge je Minute} und Kapazität je Schlüssel.
var history := {}
var caps := {}
## M4.2: Ersatz, der am Platz getankt wurde (l) je Nation und Minute.
var ersatz_used := {}
var _last_departure := {}
var _consume_carry := {}


func build(parent: Node, td: TerrainData) -> void:
	clock = SimClock.new()
	clock.name = "SimClock"
	parent.add_child(clock)
	reg = GroundTargetRegistry.new()
	reg.name = "GroundTargets"
	parent.add_child(reg)
	eco = Economy.new()
	eco.name = "Economy"
	parent.add_child(eco)
	cs = ConvoyService.new()
	cs.name = "Convoys"
	parent.add_child(cs)
	bs = BuildService.new()
	bs.name = "Build"
	parent.add_child(bs)
	md = MatchDirector.new()
	md.name = "Match"
	parent.add_child(md)
	eco.setup(td, clock)
	cs.setup(eco, RoadNet.from_terrain(td), clock)
	cs.set_forest_mask(td)
	bs.setup(eco, cs, clock)
	md.setup(eco, clock)
	clock.register(SimClock.Phase.BRAINS, Nations.NONE, 0, _rules_step)


func free_nodes() -> void:
	for n in [md, bs, cs, eco, reg, clock]:
		if is_instance_valid(n):
			n.free()


## Läuft minutes Partieminuten; Rückgabe: Zusammenfassung (Prüfwerte).
func run(minutes: float) -> Dictionary:
	clock.advance_steps(int(minutes * 60.0))
	return summary()


func _rules_step(step: int) -> void:
	var t := float(step)
	for e in events:
		if int(e.t_s) == step:
			_apply_event(e)
	for ne in eco.nations:
		_consume(ne)
		_research(ne)
		if step % SCHEDULE_EVERY_S == 0:
			_factory_mode(ne)
		if step % SCHEDULE_EVERY_S == 0:
			_schedule(ne, t)
		if step % 60 == 0:
			_record(ne, step / 60)


func _store(ne: NationEconomy, def_id: StringName) -> Structure:
	return ne.first_of(def_id)


func _consume(ne: NationEconomy) -> void:
	var fs := _store(ne, &"fuel_store")
	var ab := _store(ne, &"ammo_bunker")
	var fl := _store(ne, &"flak_store")
	for g in USE_PER_H:
		var st: Structure = fs if g == Goods.AVGAS else (fl if g == Goods.AMMO_20 else ab)
		if st == null:
			continue
		var key := "%d|%s" % [ne.nation_id, g]
		var want := float(_consume_carry.get(key, 0.0)) + float(USE_PER_H[g]) / 3600.0
		var obj: Object = ne.store(st.id)
		var whole := want if not (obj is AmmoStore) else floorf(want)
		var first: StringName = g
		if g == Goods.AVGAS and obj is FuelSource:
			first = (obj as FuelSource).pick_grade(Goods.AVGAS)   # Reserve: Ersatz zuerst (wie der Tankwart)
			first = Goods.AVGAS if first == &"" else first
		var got := Goods.take(obj, first, whole)
		if first == Goods.ERSATZ:
			if got > 0.0 and not first_ersatz_min.has(ne.nation_id):
				first_ersatz_min[ne.nation_id] = clock.step_index / 60.0
			if got > 0.0:
				var m0 := clock.step_index / 60
				if not ersatz_used.has(ne.nation_id):
					ersatz_used[ne.nation_id] = {}
				ersatz_used[ne.nation_id][m0] = float(ersatz_used[ne.nation_id].get(m0, 0.0)) + got
			if got < whole - 1e-6:
				got += Goods.take(obj, Goods.AVGAS, whole - got)
		elif g == Goods.AVGAS and got < whole - 1e-6:
			var e := Goods.take(obj, Goods.ERSATZ, whole - got)
			if e > 0.0 and not first_ersatz_min.has(ne.nation_id):
				first_ersatz_min[ne.nation_id] = clock.step_index / 60.0
			if e > 0.0:
				var m := clock.step_index / 60
				if not ersatz_used.has(ne.nation_id):
					ersatz_used[ne.nation_id] = {}
				ersatz_used[ne.nation_id][m] = float(ersatz_used[ne.nation_id].get(m, 0.0)) + e
			got += e
		ne.consumed[g] = float(ne.consumed.get(g, 0.0)) + got
		if got < whole - 1e-6:
			shortfall[key] = float(shortfall.get(key, 0.0)) + whole - got
		_consume_carry[key] = want - whole


## Munitionsfabrik umstellen (Nachschub, L4): Bomben knapp -> gemischt, Gurte knapp -> Gurte.
func _factory_mode(ne: NationEconomy) -> void:
	var f := ne.first_of(&"ammo_factory")
	var depot := ne.first_of(&"depot")
	if f == null or depot == null:
		return
	var st: Object = ne.store(depot.id)
	var bombs := Goods.available(st, Goods.BOMB50) / maxf(NationEconomy.capacity_of(st, Goods.BOMB50), 1.0)
	var belts := Goods.available(st, Goods.AMMO_792) / maxf(NationEconomy.capacity_of(st, Goods.AMMO_792), 1.0)
	if f.mode == &"belts" and bombs < 0.2 and belts > 0.15:
		ne.set_mode(f.id, &"mixed")
	elif f.mode == &"mixed" and (belts < 0.1 or bombs > 0.5):
		ne.set_mode(f.id, &"belts")


func _research(ne: NationEconomy) -> void:
	if ne.research.current != &"":
		return
	for id in RESEARCH_ORDER:
		if ne.research.can_choose(id):
			ne.research.choose(id)
			return


## Standardfahrplan: bedürftigstes Platz-Lager (kleinster Füllstand unter 50 %) bekommt die erste freie
## Kolonne, die seit mindestens 6 min nicht abgefahren ist.
func _schedule(ne: NationEconomy, t: float) -> void:
	var depot := ne.first_of(&"depot")
	if depot == null or depot.state == Structure.State.DESTROYED:
		return
	var cands := []
	for sid in STORES:
		var s := ne.first_of(sid)
		if s == null or s.state == Structure.State.DESTROYED or _convoy_heading_to(ne.nation_id, s.id):
			continue
		var f := _need_frac(ne, s)
		if f < 0.5:
			cands.append([f, s.id])
	cands.sort()
	if cands.is_empty():
		return
	var conv: Convoy = null
	for c in cs.convoys(ne.nation_id):
		if c.kind == Convoy.Kind.TRUCKS and c.state == Convoy.State.IDLE \
				and t - float(_last_departure.get(c.id, -1.0e9)) >= CONVOY_MIN_GAP_S:
			conv = c
			break
	if conv == null:
		return
	for cand in cands:
		var cargo := cs.special_cargo(ne.nation_id, cand[1])
		# Mengen nach Depotbestand kappen (sonst fährt Luft)
		for g in cargo.keys():
			var have := Goods.available(ne.store(depot.id), g)
			if g == Goods.AVGAS:
				have += Goods.available(ne.store(depot.id), Goods.ERSATZ)
			cargo[g] = minf(float(cargo[g]), have)
			if float(cargo[g]) < Goods.pallet_size(g) * 0.5:
				cargo.erase(g)
		if cargo.is_empty():
			continue
		var id := cs.dispatch(ne.nation_id, depot.id, cand[1], cargo)
		if id != 0:
			_last_departure[id] = t
			return


func _convoy_heading_to(n: int, store_id: int) -> bool:
	for c in cs.convoys(n):
		if c.to_store == store_id and c.state != Convoy.State.IDLE and c.state != Convoy.State.LOST \
				and c.leg != Convoy.Leg.BACK and c.state != Convoy.State.RETURNING:
			return true
	return false


## Kleinster Füllstand der Lagerwaren (Mindestbestand bzw. Kapazität) eines Lagers.
func _need_frac(ne: NationEconomy, s: Structure) -> float:
	var st: Object = cs.receiver_of(ne.nation_id, s.id)
	if st == null:
		return 1.0
	var f := 1.0
	for g in Goods.CARGO:
		if g == Goods.ERSATZ or g == Goods.BOMB250:
			continue
		var cap := NationEconomy.capacity_of(st, g)
		if cap <= 0.0 or cap == INF:
			continue
		f = minf(f, Goods.available(st, g) / cap)
	return f


func _record(ne: NationEconomy, minute: int) -> void:
	var n := ne.nation_id
	var depot := ne.first_of(&"depot")
	if depot != null:
		if not depot_avgas.has(n):
			depot_avgas[n] = []
		depot_avgas[n].append(Goods.available(ne.store(depot.id), Goods.AVGAS))
	if depot != null and Goods.available(ne.store(depot.id), Goods.AVGAS) < 2000.0:
		if not depot_avgas_low_min.has(n):
			depot_avgas_low_min[n] = minute
		if not depot_low_minutes.has(n):
			depot_low_minutes[n] = []
		depot_low_minutes[n].append(minute)
	var parts := []
	var all_stores: Array[StringName] = [&"depot", &"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]
	var goods: Array[StringName] = [Goods.AVGAS, Goods.AMMO_792, Goods.BOMB50, Goods.TIMBER, Goods.AMMO_20]
	if not history.has(n):
		history[n] = {}
	for sid in all_stores:
		var s := ne.first_of(sid)
		if s == null:
			continue
		var st: Object = ne.store(s.id)
		for g in goods + [Goods.ERSATZ, Goods.BOMB250]:
			var cap := NationEconomy.capacity_of(st, g)
			if cap <= 0.0 or cap == INF:
				continue
			var key := "%s.%s" % [sid, g]
			if not history[n].has(key):
				history[n][key] = PackedFloat32Array()
				caps[key] = cap
			history[n][key].append(Goods.available(st, g))
		for g in goods:
			var cap := NationEconomy.capacity_of(st, g)
			if cap <= 0.0 or cap == INF:
				continue
			var f := Goods.available(st, g) / cap
			var key := "%s.%s" % [sid, g]
			if minute >= 15:
				var r: Array = (fill_range.get(n, {}) as Dictionary).get(key, [INF, -INF])
				r = [minf(r[0], f), maxf(r[1], f)]
				if not fill_range.has(n):
					fill_range[n] = {}
				fill_range[n][key] = r
			parts.append("%s %d%%" % [key, roundi(f * 100.0)])
	if minute % 5 == 0:
		log_lines.append("%s min %d: KK %.0f (Höchst %.0f), FP %.0f %s, Stufe %d, Flugzeuge %d+%d | %s" % [
			Nations.display_name(n), minute, ne.war_power, ne.war_power_peak, ne.research.spent, ne.research.done,
			ne.research.tier, ne.aircraft.ready, ne.aircraft.in_transit, ", ".join(parts)])


func _apply_event(e: Dictionary) -> void:
	var ne := eco.nation(int(e.nation))
	match StringName(e.kind):
		&"destroy":
			var s := ne.first_of(StringName(e.what))
			if s != null:
				s.take_damage(DamageEvent.make(s.id, DamageEvent.Kind.BLAST, s.hp_max() * 2.0))
				if bool(e.get("repair", true)):
					bs.queue(ne.nation_id, BuildOrder.make(BuildOrder.Kind.REBUILD, ne.nation_id, s.id))
		&"lose_convoy":
			for c in cs.convoys(ne.nation_id):
				var to := ne.structure(c.to_store)
				if StringName(e.what) != &"" and (to == null or to.def == null or to.def.id != StringName(e.what)):
					continue    # M4.2: nur Kolonnen zu diesem Ziel-Typ (leer = jede)
				if c.kind == Convoy.Kind.TRUCKS and c.is_moving() and c.leg == Convoy.Leg.OUT:
					for t in c.alive_trucks():
						reg.apply_damage(DamageEvent.make(t.id, DamageEvent.Kind.BLAST, 500.0))
					lost_convoys.append([ne.nation_id, clock.step_index / 60.0])
					return
			e.t_s = int(e.t_s) + 1    # keine Kolonne unterwegs: im nächsten Schritt wieder versuchen


func summary() -> Dictionary:
	var out := {}
	for ne in eco.nations:
		var n := ne.nation_id
		var bad := []
		var rng: Dictionary = fill_range.get(n, {})
		for k in rng:
			var r: Array = rng[k]
			if r[0] < 0.25 or r[1] > 0.9:
				bad.append("%s %d–%d %%" % [k, roundi(r[0] * 100.0), roundi(r[1] * 100.0)])
		out[n] = {war_power = ne.war_power, peak = ne.war_power_peak, tier2_min = ne.research.tier2_at_s / 60.0,
			outside = bad, first_ersatz_min = first_ersatz_min.get(n, -1.0), depot_low_min = depot_avgas_low_min.get(n, -1),
			aircraft = ne.aircraft.operational()}
	out.match = [md.phase, md.winner, String(md.end_reason)]
	return out
