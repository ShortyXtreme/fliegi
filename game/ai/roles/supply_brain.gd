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
const CONVOY_MIN_GAP_S := 360.0
const THRESHOLD := [0.6, 0.5, 0.7]
## Mindestbestand (Füllziel) der Platz-Lager als Anteil der Kapazität: nicht bis zum Rand füllen (Prüfwert d).
const FILL_GOAL := 0.8
const ESCORT_M := 5000.0
const HIDE_M := 3000.0
const MAX_DISPATCH := 2

var _last_departure := {}
var _hidden := {}


func _init() -> void:
	role = RoleService.Role.SUPPLY


func think(now_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ne := view.own()
	var cs := ConvoyService.current
	if ne == null or cs == null:
		return out
	policy = RoleService.current.policy(nation_id, role) if RoleService.current != null else policy
	out.append_array(_min_stocks(ne))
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
			if g == Goods.ERSATZ or g == Goods.BOMB250:
				continue
			var cap := NationEconomy.capacity_of(st, g)
			if cap > 0.0 and cap < INF and not (ne.min_stock.get(s.id, {}) as Dictionary).has(g):
				out.append(RoleCommand.make(RoleCommand.SET_MIN_STOCK, {store_id = s.id, good = g, amount = roundf(cap * FILL_GOAL)}))
	return out


func _schedule(ne: NationEconomy, cs: ConvoyService, now_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var depot := ne.first_of(&"depot")
	if depot == null or depot.state == Structure.State.DESTROYED:
		return out
	var cands := []
	for sid in TARGETS:
		var s := ne.first_of(sid)
		if s == null or s.state == Structure.State.DESTROYED or heading_to(cs, s.id):
			continue
		var f := need_frac(ne, cs, s)
		if f < float(THRESHOLD[clampi(policy, 0, 2)]):
			cands.append([f, s.id])
	cands.sort()
	var free: Array = []
	for c in cs.convoys(nation_id):
		if c.kind == Convoy.Kind.TRUCKS and c.state == Convoy.State.IDLE and not c.alive_trucks().is_empty() \
				and now_s - float(_last_departure.get(c.id, -1.0e9)) >= CONVOY_MIN_GAP_S:
			free.append(c)
	var dst: Object = ne.store(depot.id)
	for cand in cands:
		if free.is_empty() or out.size() >= MAX_DISPATCH:
			break
		var cargo := cs.special_cargo(nation_id, cand[1])
		for g in cargo.keys():
			var have := Goods.available(dst, g)
			if g == Goods.AVGAS:
				have += Goods.available(dst, Goods.ERSATZ)
			cargo[g] = minf(float(cargo[g]), have)
			if float(cargo[g]) < Goods.pallet_size(g) * 0.5:
				cargo.erase(g)
		if cargo.is_empty():
			continue
		var c: Convoy = free.pop_front()
		_last_departure[c.id] = now_s
		out.append(RoleCommand.make(RoleCommand.DISPATCH_CONVOY, {from_store = depot.id, to_store = cand[1],
			cargo = cargo, escort = false, _reason = "Lager unter %d %%" % roundi(float(cand[0]) * 100.0)}))
	return out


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
		f = minf(f, Goods.available(st, g) / (goal if goal > 0.0 else cap))
	return f


func _factory_mode(ne: NationEconomy) -> Dictionary:
	var f := ne.first_of(&"ammo_factory")
	var depot := ne.first_of(&"depot")
	if f == null or depot == null:
		return {}
	var st: Object = ne.store(depot.id)
	var bombs := Goods.available(st, Goods.BOMB50) / maxf(NationEconomy.capacity_of(st, Goods.BOMB50), 1.0)
	var belts := Goods.available(st, Goods.AMMO_792) / maxf(NationEconomy.capacity_of(st, Goods.AMMO_792), 1.0)
	if f.mode == &"belts" and bombs < 0.2 and belts > 0.15:
		return RoleCommand.make(RoleCommand.SET_FACTORY_MODE, {structure_id = f.id, mode = &"mixed"})
	if f.mode == &"mixed" and (belts < 0.1 or bombs > 0.5):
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
				_hidden[c.id] = true
				out.append(RoleCommand.make(RoleCommand.CONVOY_HALT, {convoy_id = c.id, forest = true}))
			elif near <= ESCORT_M and c.escort_request == 0 and policy != RoleService.Policy.SPARING:
				out.append(RoleCommand.make(RoleCommand.REQUEST_ESCORT, {convoy_id = c.id}))
		elif c.state == Convoy.State.HALT and _hidden.get(c.id, false) and near > ESCORT_M:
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
