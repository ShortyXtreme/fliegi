class_name SupplyBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket R3): Nachschub-KI: Standardfahrplan nach Mindestbeständen (Abfahrt, sobald ein Ziellager darunter fällt, frühestens alle 6 min je Kolonne), Begleitschutz bei Feindsichtung, Wald-Halt bei Postenmeldung, Ersatzanteil bei knappem Flugbenzin.
##
## R3 (ersetzt den Fahrplan aus tools/economy_sim.gd): Ziellager = Platz-Lager (Tanklager, Bunker,
## Flak-Lager, Bauhof) und Flugzeugwerk (Bauholz). Bedarf = kleinster Füllstand der Lagerwaren
## (Mindestbestand bzw. Kapazität); unter der Schwelle (wie bisher 50 %, sparsam 40 %, aggressiv 60 %)
## fährt die erste freie Kolonne mit der Ladung aus ConvoyService.special_cargo, gekappt auf den
## Depotbestand (keine Luftfahrten). Je Entscheidung höchstens 2 Abfahrten. Munitionsfabrik: Bomben
## knapp -> gemischt, Gurte knapp -> Gurte. Feindverband (Plot) ≤ 5 km an einer fahrenden Kolonne:
## Begleitschutz anfordern, ≤ 3 km: Wald-Halt. Kommt danach kein Plot mehr nahe: weiterfahren.

const TARGETS: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard", &"aircraft_factory"]
## Platz-Lager (Lebensader, Vorrang) – das Flugzeugwerk bekommt nur Fahrten, wenn danach noch
## FACTORY_RESERVE Kolonnen für den Platz frei bleiben (M4.2: vorher banden zwei Holzfahrten à 66 min
## zwei der drei Kolonnen, das Tanklager lief leer).
const AIRFIELD: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]
## Vorrang bei gleicher Dringlichkeit (wird zum erwarteten Füllanteil addiert): Treibstoff vor Munition
## vor Flak und Bauholz (bei nur einer freien Kolonne fährt sie zum Tanklager).
const PRIORITY := {&"fuel_store": 0.0, &"ammo_bunker": 0.03, &"flak_store": 0.1, &"timber_yard": 0.15, &"aircraft_factory": 0.0}
const CONVOY_MIN_GAP_S := 360.0
## Rückfall ohne Verbrauchsschätzung: Abfahrt unter diesem Anteil des Füllziels (wie bisher, sparsam, aggressiv).
const THRESHOLD := [0.6, 0.5, 0.7]
## M4.2: Abfahrt, sobald der bei Ankunft erwartete Bestand (Bestand − Verbrauch × (Fahrzeit + Vorlauf))
## unter diesen Anteil der Kapazität fällt (Prüfwert a: Band 25–90 %).
const LOW_AT_ARRIVAL := [0.36, 0.3, 0.42]
## Vorlauf zur Fahrzeit: Entscheidungstakt, Laden, 6-min-Sperre der Kolonne.
const LEAD_EXTRA_S := 300.0
## Glättung der Verbrauchsschätzung je Entscheidung (beobachtete Abnahme, Lieferungen zählen nicht).
const RATE_ALPHA := 0.35
## Mindestbestand (Füllziel) der Platz-Lager als Anteil der Kapazität: nicht bis zum Rand füllen (Prüfwert d).
const FILL_GOAL := 0.8
## Obergrenze bei Ankunft (Prüfwert d: kein Lager über 90 %).
const ARRIVAL_CAP := 0.88
const FACTORY_RESERVE := 2
## Munitionsfabrik (Depot-Füllstand): Bomben unter LOW -> „gemischt“, über HIGH oder Gurte unter
## BELTS_LOW -> „Gurte“ (M4.2: im Band 25–90 % statt 20/50 %; „gemischt“ liefert auch Gurte, erst bei
## fast leerem Gurtvorrat geht die Fabrik ganz auf Gurte – vorher blieb sie nach zwei verlorenen
## Kolonnen auf „Gurte“ und baute eine Stunde lang keine Bombe).
const FACTORY_BOMBS_LOW := 0.45
const FACTORY_BOMBS_HIGH := 0.75
const FACTORY_BELTS_LOW := 0.1
const ESCORT_M := 5000.0
const HIDE_M := 3000.0
const MAX_DISPATCH := 2

var _last_departure := {}
var _hidden := {}
## M4.2: Verbrauchsschätzung je "lager|ware": [letzte Zeit, letzter Bestand, Rate pro s].
var _rate := {}
## Fahrzeit Depot -> Ziel (s) je Ziel-Id (Straßennetz, ohne Sperren).
var _eta := {}


func _init() -> void:
	role = RoleService.Role.SUPPLY


func think(now_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ne := view.own()
	var cs := ConvoyService.current
	if ne == null or cs == null:
		return out
	policy = RoleService.current.policy(nation_id, role) if RoleService.current != null else policy
	var ms := _min_stocks(ne)
	_observe(ne, cs, now_s)
	out.append_array(ms)
	out.append_array(_threats(cs))
	out.append_array(_schedule(ne, cs, now_s))
	var m := _factory_mode(ne)
	if not m.is_empty():
		out.append(m)
	return out


## Einmalig: Mindestbestände der Platz-Lager auf FILL_GOAL der Kapazität (Kolonnen füllen bis dorthin).
func _min_stocks(ne: NationEconomy) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid in TARGETS:
		var s := ne.first_of(sid)
		var st: Object = ne.store(s.id) if s != null else null
		if st == null:
			continue
		for g in Goods.CARGO:
			var cap := NationEconomy.capacity_of(st, g)
			if cap > 0.0 and cap < INF and not (ne.min_stock.get(s.id, {}) as Dictionary).has(g):
				out.append(RoleCommand.make(RoleCommand.SET_MIN_STOCK, {store_id = s.id, good = g, amount = _goal_amount(g, cap)}))
	return out


## Füllziel einer Ware: FILL_GOAL der Kapazität, Stückgut ganzzahlig und höchstens ARRIVAL_CAP.
static func _goal_amount(g: StringName, cap: float) -> float:
	var a := cap * FILL_GOAL
	if Goods.AMMO.has(g):
		a = minf(roundf(a), floorf(cap * ARRIVAL_CAP))
	return roundf(a)


## Verbrauch je Ziellager und Ware aus der beobachteten Abnahme schätzen (nur eigene Lagerzahlen).
func _observe(ne: NationEconomy, cs: ConvoyService, now_s: float) -> void:
	for sid in TARGETS:
		var s := ne.first_of(sid)
		var st: Object = cs.receiver_of(nation_id, s.id) if s != null else null
		if st == null:
			continue
		for g in Goods.CARGO:
			var cap := NationEconomy.capacity_of(st, g)
			if cap <= 0.0 or cap == INF:
				continue
			var key := "%d|%s" % [s.id, g]
			var have := Goods.available(st, g)
			var r: Array = _rate.get(key, [now_s, have, 0.0])
			var dt := now_s - float(r[0])
			var rate := float(r[2])
			if dt > 1.0 and have <= float(r[1]):
				rate = lerpf(rate, (float(r[1]) - have) / dt, RATE_ALPHA)
			_rate[key] = [now_s, have, rate]


## Geschätzter Verbrauch (pro s) einer Ware in einem Ziellager.
func rate_of(store_id: int, g: StringName) -> float:
	return float((_rate.get("%d|%s" % [store_id, g], [0.0, 0.0, 0.0]) as Array)[2])


func _eta_to(ne: NationEconomy, cs: ConvoyService, depot: Structure, s: Structure) -> float:
	if not _eta.has(s.id):
		var a := cs.node_of(depot.id)
		var b := cs.node_of(s.id)
		var t := 0.0
		if a >= 0 and b >= 0 and a != b and cs.net != null:
			var r := cs.net.route(a, b)
			t = cs.net.eta(r) if not r.is_empty() else 0.0
		_eta[s.id] = t
	return float(_eta[s.id])


## Bedarf eines Ziellagers: [Dringlichkeit (erwarteter Anteil bei Ankunft), Ladung {ware: menge}].
## Leer, wenn keine Fahrt nötig.
func _need(ne: NationEconomy, cs: ConvoyService, depot: Structure, s: Structure) -> Array:
	var st: Object = cs.receiver_of(nation_id, s.id)
	if st == null:
		return []
	var travel := _eta_to(ne, cs, depot, s)
	var lead := travel + LEAD_EXTRA_S
	var low := float(LOW_AT_ARRIVAL[clampi(policy, 0, 2)])
	var urgent := INF
	var trigger := need_frac(ne, cs, s) < float(THRESHOLD[clampi(policy, 0, 2)])
	var wants := []
	for g in Goods.CARGO:
		var cap := NationEconomy.capacity_of(st, g)
		if cap <= 0.0 or cap == INF:
			continue
		var have := Goods.available(st, g)
		var used := rate_of(s.id, g) * lead
		var at_arrival := maxf(have - used, 0.0)
		var goal := ne.min_stock_of(s.id, g)
		if goal <= 0.0:
			goal = _goal_amount(g, cap)    # Füllziel noch nicht gesetzt (erste Entscheidung)
		var f := at_arrival / cap
		if used > 0.0 and f < low:
			trigger = true
		if g != Goods.ERSATZ:
			urgent = minf(urgent, f)
		# Ankunftsbestand vorsichtig (80 % des geschätzten Verbrauchs), damit nichts über das Ziel läuft
		var want := minf(goal, cap * ARRIVAL_CAP) - maxf(have - rate_of(s.id, g) * travel * 0.8, 0.0)
		if want > 0.0:
			wants.append([f, g, want])
	if not trigger or wants.is_empty():
		return []
	wants.sort()
	var dst: Object = ne.store(depot.id)
	var pallets := Goods.TRUCK_PALLETS * (cs.rules.trucks_per_convoy + int(ne.research.add_of(&"convoy", &"trucks"))) \
		if cs.rules != null else Goods.TRUCK_PALLETS * 2
	var cargo := {}
	for w in wants:
		var g: StringName = w[1]
		var ps := Goods.pallet_size(g)
		if pallets <= 0 or ps <= 0.0:
			break
		var have_d := Goods.available(dst, g)
		if g == Goods.AVGAS:
			have_d += Goods.available(dst, Goods.ERSATZ)
		var amt := minf(float(w[2]), have_d)
		if Goods.AMMO.has(g):
			amt = floorf(amt)
		var np := mini(ceili(amt / ps), pallets)
		amt = minf(amt, np * ps)
		if amt < ps * 0.5 and not (Goods.AMMO.has(g) and amt >= 1.0):
			continue
		cargo[g] = amt
		pallets -= np
	if cargo.is_empty():
		return []
	return [urgent, cargo]


func _schedule(ne: NationEconomy, cs: ConvoyService, now_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var depot := ne.first_of(&"depot")
	if depot == null or depot.state == Structure.State.DESTROYED:
		return out
	var cands := []
	var late := []
	for sid in TARGETS:
		var s := ne.first_of(sid)
		if s == null or s.state == Structure.State.DESTROYED or heading_to(cs, s.id):
			continue
		var nd := _need(ne, cs, depot, s)
		if nd.is_empty():
			continue
		var key := float(nd[0]) + _rank_bonus(ne, s.id, sid)
		if AIRFIELD.has(sid):
			cands.append([key, s.id, nd[1]])
		else:
			late.append([key, s.id, nd[1]])
	cands.sort()
	late.sort()
	var free: Array = []
	for c in cs.convoys(nation_id):
		if c.kind == Convoy.Kind.TRUCKS and c.state == Convoy.State.IDLE and not c.alive_trucks().is_empty() \
				and now_s - float(_last_departure.get(c.id, -1.0e9)) >= CONVOY_MIN_GAP_S:
			free.append(c)
	for cand in cands + late:
		if free.is_empty() or out.size() >= MAX_DISPATCH:
			break
		if not cands.has(cand) and free.size() <= FACTORY_RESERVE:
			break
		var c: Convoy = free.pop_front()
		if not BrainPreview.active(self):
			_last_departure[c.id] = now_s
		out.append(RoleCommand.make(RoleCommand.DISPATCH_CONVOY, {from_store = depot.id, to_store = cand[1],
			cargo = cand[2], escort = false, _reason = "Lager bei Ankunft unter %d %%" % roundi(clampf(float(cand[0]), 0.0, 1.0) * 100.0)}))
	return out


## Vorrang bei gleicher Dringlichkeit: gesteckte Reihenfolge des Nachschubs (SET_STORE_PRIORITY, M4.8 Schreibstube)
## vor der Vorgabe PRIORITY; je Rang 0,05.
static func _rank_bonus(ne: NationEconomy, store_id: int, def_id: StringName) -> float:
	var i := ne.store_priority.find(store_id)
	if i >= 0:
		return 0.05 * i
	return float(PRIORITY.get(def_id, 0.0)) + (0.05 * ne.store_priority.size() if not ne.store_priority.is_empty() else 0.0)


## Fährt schon eine Kolonne dorthin (Hinweg)?
func heading_to(cs: ConvoyService, store_id: int) -> bool:
	for c in cs.convoys(nation_id):
		if c.to_store == store_id and c.state != Convoy.State.IDLE and c.state != Convoy.State.LOST \
				and c.leg != Convoy.Leg.BACK and c.state != Convoy.State.RETURNING:
			return true
	return false


## Kleinster Füllstand der Lagerwaren (Mindestbestand bzw. Kapazität) eines Ziellagers.
static func need_frac(ne: NationEconomy, cs: ConvoyService, s: Structure) -> float:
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
		var goal := ne.min_stock_of(s.id, g)
		f = minf(f, Goods.available(st, g) / (goal if goal > 0.0 else _goal_amount(g, cap)))
	return f


func _factory_mode(ne: NationEconomy) -> Dictionary:
	var f := ne.first_of(&"ammo_factory")
	var depot := ne.first_of(&"depot")
	if f == null or depot == null:
		return {}
	var st: Object = ne.store(depot.id)
	var bombs := Goods.available(st, Goods.BOMB50) / maxf(NationEconomy.capacity_of(st, Goods.BOMB50), 1.0)
	var belts := Goods.available(st, Goods.AMMO_792) / maxf(NationEconomy.capacity_of(st, Goods.AMMO_792), 1.0)
	if f.mode == &"belts" and bombs < FACTORY_BOMBS_LOW and belts > FACTORY_BELTS_LOW + 0.05:
		return RoleCommand.make(RoleCommand.SET_FACTORY_MODE, {structure_id = f.id, mode = &"mixed"})
	if f.mode == &"mixed" and (belts < FACTORY_BELTS_LOW or bombs > FACTORY_BOMBS_HIGH):
		return RoleCommand.make(RoleCommand.SET_FACTORY_MODE, {structure_id = f.id, mode = &"belts"})
	return {}


## Feindverbände nahe fahrender Kolonnen: Begleitschutz, Wald-Halt; Halt wieder auflösen.
func _threats(cs: ConvoyService) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plots := view.plots().filter(func(p: Plot) -> bool: return p.owner_nation != nation_id)
	for c in cs.convoys(nation_id):
		if c.kind != Convoy.Kind.TRUCKS or c.trucks.is_empty():
			continue
		var pos := c.trucks[0].position
		var near := INF
		for p in plots:
			near = minf(near, Vector2(p.position.x - pos.x, p.position.z - pos.z).length())
		if c.is_moving():
			if near <= HIDE_M:
				if not BrainPreview.active(self):
					_hidden[c.id] = true
				out.append(RoleCommand.make(RoleCommand.CONVOY_HALT, {convoy_id = c.id, forest = true}))
			elif near <= ESCORT_M and c.escort_request == 0 and policy != RoleService.Policy.SPARING:
				out.append(RoleCommand.make(RoleCommand.REQUEST_ESCORT, {convoy_id = c.id}))
		elif c.state == Convoy.State.HALT and _hidden.get(c.id, false) and near > ESCORT_M:
			if not BrainPreview.active(self):
				_hidden.erase(c.id)
			out.append(RoleCommand.make(RoleCommand.CONVOY_RESUME, {convoy_id = c.id}))
	return out


func reason_for(cmd: Dictionary) -> String:
	match StringName(cmd.get("kind", &"")):
		RoleCommand.DISPATCH_CONVOY:
			return "Kolonne: %s" % cmd.get("_reason", "Lager knapp")
		RoleCommand.CONVOY_HALT:
			return "Feindverband nahe der Kolonne – Wald-Halt"
		RoleCommand.REQUEST_ESCORT:
			return "Feindverband in der Nähe – Begleitschutz"
		RoleCommand.SET_FACTORY_MODE:
			return "Munitionsfabrik nach Bedarf umgestellt"
	return ""
