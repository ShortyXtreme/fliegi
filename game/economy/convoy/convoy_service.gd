class_name ConvoyService
extends Node
## M4 (Paket W2, docs/m4_vertrag.md §3.2): bewegt alle Kolonnen im SimClock (Phase CONVOY),
## lädt/entlädt automatisch (60 s je Lkw), plant bei gesperrter Kante sofort um (im selben
## Schritt, also ≤ 1 s) oder kehrt um, Wald-Halt (2 min, Erkennung ×0,3). Lkw sind Bodenziele
## (GroundTargetRegistry, Kind TRUCK, weich, 80 HP); Treffer -> Lkw-HP, Verlust -> Ladung brennt
## zum Teil, der Rest liegt als Kisten am Wrack (Mengen-Erhalt: burned/wrecks).
## Aufträge nur über RoleService-Befehle (Nachschub) bzw. SupplyBrain mit Peer 0; der Tieflader
## fährt selbsttätig, sobald im Flugzeugwerk genug Maschinen warten.
##
## Flotte je Nation (EconomyRules): convoys_per_nation Lkw-Kolonnen (Heimat Depot) und ein
## Tieflader (Heimat Flugzeugwerk). Ids: Kolonne, dann ihre Lkw, Nationen nacheinander.
## Fahrtabschnitte: APPROACH (leer zum Ladelager) -> LOADING -> OUT (beladen) -> UNLOADING ->
## BACK (zum Heimatlager, Restladung zurück) -> IDLE. Nichts hängt an Kamera, Jolt oder Grafik.

## Treffer an einem Lkw (nach Rüstklasse, ev.applied gesetzt) – für Effekte/Funk (Strang A/R).
signal truck_hit(convoy_id: int, truck_id: int, ev: DamageEvent)

const TRUCK_HALF := Vector3(1.2, 1.4, 3.6)

static var current: ConvoyService = null

var net: RoadNet = null
var economy: Economy = null
var rules: EconomyRules = null
var _convoys: Array[Convoy] = []
## Mengen-Erhalt: verbrannte Ladung je Nation {ware: menge} und liegengebliebene Kisten.
var burned := {}
## [{nation, position: Vector3, cargo: {ware: menge}}]
var wrecks: Array = []
var _step := 0
var _store_node := {}
var _wait_since := {}
var _blast_def: Resource = null
## M4.2 (§10 W2 Nr. 3): Waldmaske aus TerrainData (R = Wald) für den Wald-Halt am Waldrand.
var forest_mask: Image = null
var _map_size_m := 40000.0
## Wald-Halt: so weit (m Fahrstrecke) sucht die Kolonne voraus nach Wald; ohne Wald hält sie am Ort
## und ist nur halb so gut versteckt (Sichtbarkeit OPEN_HALT_VISIBILITY statt FOREST_VISIBILITY).
const FOREST_SEEK_M := 1500.0
const FOREST_STEP_M := 50.0
const OPEN_HALT_VISIBILITY := 0.6


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Flotte anlegen und im SimClock anmelden (Phase CONVOY). net = RoadNet aus TerrainData.roads.
func setup(eco: Economy, p_net: RoadNet, clock: SimClock = null) -> void:
	economy = eco
	net = p_net
	rules = eco.rules if eco != null and eco.rules != null else EconomyRules.load_default()
	if eco != null:
		for n in Nations.COUNT:
			var ne := eco.nation(n)
			var depot := ne.first_of(&"depot")
			var fac := ne.first_of(&"aircraft_factory")
			if depot != null:
				for i in rules.convoys_per_nation:
					_create(n, Convoy.Kind.TRUCKS, i + 1, depot.id, rules.trucks_per_convoy)
			if fac != null:
				_create(n, Convoy.Kind.LOWLOADER, rules.convoys_per_nation + 1, fac.id, 1)
	if clock != null:
		clock.register(SimClock.Phase.CONVOY, Nations.NONE, 0, tick)


func _create(nation: int, kind: int, number: int, home: int, n_trucks: int) -> Convoy:
	var c := Convoy.new()
	c.id = EntityIds.next()
	c.nation_id = nation
	c.kind = kind
	c.number = number
	c.home_store = home
	c.at_store = home
	c.at_node = node_of(home)
	c.state = Convoy.State.IDLE
	for i in n_trucks:
		_add_truck(c)
	_convoys.append(c)
	_place_trucks(c)
	return c


func _add_truck(c: Convoy) -> Convoy.Truck:
	var t := Convoy.Truck.new()
	t.id = EntityIds.next()
	t.position = _node_pos(c.at_node, c.home_store)
	c.trucks.append(t)
	var reg := GroundTargetRegistry.current
	if reg != null:
		reg.register_box(t.id, DamageEvent.TargetKind.TRUCK, c.nation_id, GroundTargetRegistry.Armor.SOFT,
			t.position, 0.0, TRUCK_HALF, _on_truck_hit.bind(c.id, t.id))
	return t


# --- Abfragen ---------------------------------------------------------------------------------

## Kolonnen einer Nation in Id-Reihenfolge (eigene Tafel; fremde nur über Intel).
func convoys(nation: int) -> Array[Convoy]:
	var out: Array[Convoy] = []
	for c in _convoys:
		if c.nation_id == nation:
			out.append(c)
	return out


func get_convoy(id: int) -> Convoy:
	for c in _convoys:
		if c.id == id:
			return c
	return null


## Kolonne, zu der ein Lkw gehört (Treffer-Debug, Intel).
func convoy_of_truck(truck_id: int) -> Convoy:
	for c in _convoys:
		for t in c.trucks:
			if t.id == truck_id:
				return c
	return null


## Straßenknoten eines Lagers (TerrainData.sites[].road_node bzw. nächster Knoten).
func node_of(structure_id: int) -> int:
	if _store_node.has(structure_id):
		return _store_node[structure_id]
	var n := -1
	if economy != null:
		var s := economy.structure(structure_id)
		if s != null:
			n = int(economy.site(s.site_id).get("road_node", -1))
			if (n < 0 or net == null or n >= net.nodes.size()) and net != null and not net.nodes.is_empty():
				n = net.nearest_node(s.position)
	_store_node[structure_id] = n
	return n


func _node_pos(node: int, fallback_store := 0) -> Vector3:
	if net != null and node >= 0 and node < net.nodes.size():
		return net.nodes[node]
	if economy != null:
		var s := economy.structure(fallback_store)
		if s != null:
			return s.position
	return Vector3.ZERO


func _store_obj(structure_id: int) -> Object:
	if economy == null:
		return null
	var s := economy.structure(structure_id)
	return s.output_store if s != null else null


## Ankunftszeit am Ziellager (s Partiezeit ab jetzt), INF ohne Fahrt.
func eta(id: int) -> float:
	var c := get_convoy(id)
	if c == null or net == null:
		return INF
	var load_s := Convoy.LOAD_S_PER_TRUCK * c.alive_trucks().size()
	match c.state:
		Convoy.State.LOADING:
			return c.wait_s + _route_time(c, node_of(c.from_store), node_of(c.to_store))
		Convoy.State.DRIVING:
			var rem := _remaining_s(c)
			if c.leg == Convoy.Leg.APPROACH:
				return rem + load_s + _route_time(c, node_of(c.from_store), node_of(c.to_store))
			return rem if c.leg == Convoy.Leg.OUT else INF
		Convoy.State.HALT:
			if c.leg == Convoy.Leg.OUT:
				return (c.halt_left_s if c.halt_left_s < INF else 0.0) + _remaining_s(c)
			return INF
		Convoy.State.UNLOADING:
			return 0.0
	return INF


func _speed_mul(c: Convoy) -> float:
	for t in c.trucks:
		if not t.lost and t.driver_peer != 0:
			return 1.1
	return 1.0


func _route_time(c: Convoy, a: int, b: int) -> float:
	if a == b:
		return 0.0
	var r := net.route(a, b, PackedInt32Array(), _speed_mul(c))
	return net.eta(r, _speed_mul(c)) if not r.is_empty() else INF


## Restfahrzeit auf der aktuellen Route.
func _remaining_s(c: Convoy) -> float:
	if c.route == null or c.route.is_empty():
		return 0.0
	var m := _speed_mul(c)
	var i := c.route.edge_index_at(net, c.progress_m)
	var t := (c.route.start_of_edge(net, i + 1) - c.progress_m) / net.edge_speed(c.route.edges[i], m)
	for k in range(i + 1, c.route.edges.size()):
		t += net.edge_time(c.route.edges[k], m) if not net.blocked.get(c.route.edges[k], false) \
			else float(net.edges[c.route.edges[k]].length) / net.edge_speed(c.route.edges[k], m)
	return maxf(t, 0.0)


## Gesamtmenge einer Ware auf Kolonnen, in Wracks und verbrannt (Mengen-Erhalt).
func goods_on_road(nation: int, good: StringName) -> Dictionary:
	var on := 0.0
	for c in convoys(nation):
		on += c.cargo_amount(good)
	var wr := 0.0
	for w in wrecks:
		if int(w.nation) == nation:
			wr += float((w.cargo as Dictionary).get(good, 0.0))
	return {trucks = on, wrecks = wr, burned = float((burned.get(nation, {}) as Dictionary).get(good, 0.0))}


# --- Aufträge -------------------------------------------------------------------------------

## Kolonne losschicken (nur Server). cargo: {ware: menge}. Rückgabe: Convoy.id oder 0.
## Nimmt die erste freie Kolonne passender Art (bevorzugt eine, die schon am Ladelager steht).
func dispatch(nation: int, from_store: int, to_store: int, cargo: Dictionary, escort := false) -> int:
	if not Authority.is_server() or economy == null or net == null or cargo.is_empty() or from_store == to_store:
		return 0
	var ne := economy.nation(nation)
	if ne == null or ne.structure(from_store) == null or ne.structure(to_store) == null:
		return 0
	var lowloader := cargo.has(Goods.AIRCRAFT)
	for g in cargo:
		if float(cargo[g]) <= 0.0 or (lowloader and g != Goods.AIRCRAFT) or (not lowloader and not Goods.is_cargo(g)):
			return 0
	var kind := Convoy.Kind.LOWLOADER if lowloader else Convoy.Kind.TRUCKS
	var pick: Convoy = null
	for c in convoys(nation):
		if c.kind != kind or c.state != Convoy.State.IDLE or c.alive_trucks().is_empty():
			continue
		if pick == null or (c.at_store == from_store and pick.at_store != from_store):
			pick = c
	if pick == null:
		return 0
	var fn := node_of(from_store)
	var tn := node_of(to_store)
	if fn < 0 or tn < 0 or (fn != tn and net.route(fn, tn).is_empty()):
		return 0
	if pick.at_node != fn and net.route(pick.at_node, fn).is_empty():
		return 0
	pick.from_store = from_store
	pick.to_store = to_store
	pick.order = cargo.duplicate()
	pick.escort_request = 0
	if escort and RequestBus.current != null:
		pick.escort_request = RequestBus.current.post(nation, RoleService.Role.SUPPLY, RoleService.Role.COMMAND,
			&"escort", {convoy_id = pick.id}, 120.0)
	if pick.at_store == from_store or pick.at_node == fn:
		_start_loading(pick)
	else:
		pick.leg = Convoy.Leg.APPROACH
		pick.at_store = 0
		_set_route(pick, pick.at_node, fn)
		pick.state = Convoy.State.DRIVING
	return pick.id


## Wald-Halt (forest, 2 min, Erkennung ×0,3) bzw. Anhalten bis resume() (Nachschub-Befehl).
func halt(id: int, forest := true) -> bool:
	if not Authority.is_server():
		return false
	var c := get_convoy(id)
	if c == null or not c.is_moving():
		return false
	if forest and forest_mask != null and c.route != null and not c.route.is_empty():
		var at := _forest_ahead(c)
		if at > c.progress_m + 1.0:
			if c.seek_m < 0.0:
				EconomyEvents.bus().convoy_event.emit(c.id, &"seeking_cover")
			c.seek_m = at     # weiter bis zum Waldrand, dort halten (_drive)
			return true
	_halt_now(c, forest)
	return true


func _halt_now(c: Convoy, forest: bool) -> void:
	c.seek_m = -1.0
	c.state_before_halt = c.state
	c.state = Convoy.State.HALT
	c.forest = forest
	c.halt_left_s = Convoy.FOREST_HALT_S if forest else INF
	var vis := 1.0
	if forest:
		vis = Convoy.FOREST_VISIBILITY if forest_mask == null or _in_forest(c.trucks[0].position if not c.trucks.is_empty() else Vector3.ZERO) \
			else OPEN_HALT_VISIBILITY
	_set_visibility(c, vis)
	EconomyEvents.bus().convoy_event.emit(c.id, &"halted")


## Waldmaske setzen (TerrainData, R-Kanal); ohne Maske hält die Kolonne wie bisher an Ort und Stelle.
func set_forest_mask(td: TerrainData) -> void:
	if td == null or td.mask_png.is_empty():
		return
	forest_mask = td.decode_mask()
	_map_size_m = td.size_m


func _in_forest(p: Vector3) -> bool:
	if forest_mask == null:
		return false
	var w := forest_mask.get_width()
	var h := forest_mask.get_height()
	var x := clampi(int((p.x / _map_size_m + 0.5) * w), 0, w - 1)
	var z := clampi(int((p.z / _map_size_m + 0.5) * h), 0, h - 1)
	return forest_mask.get_pixel(x, z).r > 0.5


## Fahrstrecke des nächsten Waldpunkts voraus auf der Route (≤ FOREST_SEEK_M), sonst −1.
func _forest_ahead(c: Convoy) -> float:
	var end := c.route.start_of_edge(net, c.route.edges.size())
	var m := c.progress_m
	while m <= minf(c.progress_m + FOREST_SEEK_M, end):
		if _in_forest(c.route.point_at(net, m).origin):
			return m
		m += FOREST_STEP_M
	return -1.0


func resume(id: int) -> bool:
	if not Authority.is_server():
		return false
	var c := get_convoy(id)
	if c == null or c.state != Convoy.State.HALT:
		return false
	c.state = c.state_before_halt
	c.halt_left_s = 0.0
	c.forest = false
	c.seek_m = -1.0
	_set_visibility(c, 1.0)
	EconomyEvents.bus().convoy_event.emit(c.id, &"resumed")
	if c.route != null and net.blocked_on(c.route, c.route.edge_index_at(net, c.progress_m)):
		_replan(c)
	return true


## M4 (Integration, Wunsch §10 R2): Auftrag zurücknehmen (Rückgängig von DISPATCH_CONVOY). Eine
## Kolonne, die noch am Ladelager lädt, lädt zurück ins Lager (Mengen-Erhalt) und bleibt stehen;
## eine, die leer zum Ladelager fährt, kehrt heim. Abgefahren = nicht mehr möglich (false).
func cancel(id: int) -> bool:
	if not Authority.is_server():
		return false
	var c := get_convoy(id)
	if c == null:
		return false
	if c.state == Convoy.State.LOADING and c.at_store == c.from_store:
		_unload_into(c, c.from_store)
		c.state = Convoy.State.IDLE
		c.leg = Convoy.Leg.NONE
		c.order = {}
		c.route = null
		c.progress_m = 0.0
		c.wait_s = 0.0
		return c.cargo_dict().is_empty()
	if c.leg == Convoy.Leg.APPROACH and c.cargo_dict().is_empty():
		c.order = {}
		_go_home(c)
		return true
	return false


func _set_visibility(c: Convoy, v: float) -> void:
	var reg := GroundTargetRegistry.current
	if reg == null:
		return
	for t in c.trucks:
		var gt := reg.get_target(t.id)
		if gt != null:
			gt.visibility = v


## Bautrupp-Fahrzeug anlegen (BuildService, W3): eine Kolonne der Art BUILD_CREW mit einem Lkw.
func create_crew(nation: int, home_store: int, number: int) -> Convoy:
	return _create(nation, Convoy.Kind.BUILD_CREW, number, home_store, 1)


## Bautrupp zu einem Straßenknoten schicken (nur Server). Rückgabe: Weg gefunden.
func send_crew(id: int, node: int, home := false) -> bool:
	var c := get_convoy(id)
	if not Authority.is_server() or c == null or c.kind != Convoy.Kind.BUILD_CREW or net == null:
		return false
	if c.state == Convoy.State.LOST or c.alive_trucks().is_empty():
		return false
	if c.at_node != node and net.route(c.at_node, node).is_empty():
		return false
	c.leg = Convoy.Leg.BACK if home else Convoy.Leg.OUT
	c.at_store = 0
	_set_route(c, c.at_node, node)
	c.state = Convoy.State.RETURNING if home else Convoy.State.DRIVING
	if c.route.is_empty():
		_arrive(c)
	return true


## Behelfsbrücke an einer Furt fertig (true) bzw. zerstört (false): Furtkanten fahren dann mit
## Brückentempo statt Schritttempo. Kolonnen planen um.
func set_ford_bridge(ford_site: StringName, on: bool) -> void:
	if net == null:
		return
	for e in net.edges:
		if e.get("ford_site", &"") == ford_site:
			e.speed_kmh = RoadNet.SPEED_KMH[RoadNet.EdgeKind.BRIDGE] if on else RoadNet.SPEED_KMH[RoadNet.EdgeKind.FORD]
	for c in _convoys:
		if c.is_moving():
			_replan(c)


## Brücke zerstört/repariert (Economy hört auf structure_state). Alle fahrenden Kolonnen planen im
## selben Aufruf um (Abnahme ≤ 5 s): weiter, umdrehen oder heim; ohne Weg halten sie an.
func on_bridge_state(bridge_site: StringName, passable: bool) -> void:
	if net == null:
		return
	net.block_bridge(bridge_site, not passable)
	for e in net.edges:
		if e.get("ford_site", &"") == bridge_site:
			e.speed_kmh = RoadNet.SPEED_KMH[RoadNet.EdgeKind.BRIDGE if passable else RoadNet.EdgeKind.FORD]
	for c in _convoys:
		if c.is_moving() or c.state == Convoy.State.HALT:
			_replan(c)


func _start_loading(c: Convoy) -> void:
	c.state = Convoy.State.LOADING
	c.at_store = c.from_store
	c.at_node = node_of(c.from_store)
	c.leg = Convoy.Leg.NONE
	c.wait_s = Convoy.LOAD_S_PER_TRUCK * c.alive_trucks().size()
	_load(c)


## Ladung aus dem Ladelager auf die Lkw (Paletten), Ersatz-Regel für Flugbenzin.
func _load(c: Convoy) -> void:
	var st := _store_obj(c.from_store)
	var src := economy.structure(c.from_store)
	if st == null or src == null or src.state == Structure.State.DESTROYED:
		return
	var order := c.order.duplicate()
	if order.has(Goods.AVGAS):
		var av := Goods.available(st, Goods.AVGAS)
		if av < rules.ersatz_threshold_l:
			var want := float(order[Goods.AVGAS])
			var a := minf(want, av)
			order[Goods.AVGAS] = a
			order[Goods.ERSATZ] = float(order.get(Goods.ERSATZ, 0.0)) + want - a
	var alive := c.alive_trucks()
	if c.kind == Convoy.Kind.LOWLOADER:
		var n := floorf(minf(float(order.get(Goods.AIRCRAFT, 0.0)), float(rules.lowloader_capacity)))
		var got := floorf(Goods.take(st, Goods.AIRCRAFT, n))
		if got > 0.0 and not alive.is_empty():
			alive[0].cargo.append({good = Goods.AIRCRAFT, amount = got})
		return
	for g in Goods.CARGO:
		if not order.has(g):
			continue
		var ps := Goods.pallet_size(g)
		var cap := 0.0
		for t in alive:
			cap += float(Goods.TRUCK_PALLETS - t.pallets()) * ps
		var want := minf(float(order[g]), cap)
		if st is AmmoStore:
			want = floorf(want)
		var got := Goods.take(st, g, want)
		for t in alive:
			if got <= 0.0:
				break
			var room := float(Goods.TRUCK_PALLETS - t.pallets()) * ps
			var x := minf(got, room)
			if x > 0.0:
				t.cargo.append({good = g, amount = x})
				got -= x
		if got > 1e-9:
			Goods.put(st, g, got)


func _set_route(c: Convoy, a: int, b: int) -> void:
	c.seek_m = -1.0
	c.route = net.route(a, b, PackedInt32Array(), _speed_mul(c)) if a != b else Route.new()
	if a == b:
		c.route.nodes = PackedInt32Array([a])
	c.progress_m = 0.0


func _depart(c: Convoy) -> void:
	if c.cargo_dict().is_empty():
		c.state = Convoy.State.IDLE
		return
	c.leg = Convoy.Leg.OUT
	c.at_store = 0
	_set_route(c, node_of(c.from_store), node_of(c.to_store))
	c.state = Convoy.State.DRIVING
	EconomyEvents.bus().convoy_event.emit(c.id, &"departed")
	if c.route.is_empty():
		_arrive(c)


func _go_home(c: Convoy) -> void:
	c.leg = Convoy.Leg.BACK
	c.at_store = 0
	_set_route(c, c.at_node, node_of(c.home_store))
	c.state = Convoy.State.RETURNING
	EconomyEvents.bus().convoy_event.emit(c.id, &"returning")
	if c.route.is_empty():
		_arrive(c)


func _arrive(c: Convoy) -> void:
	if c.route != null and not c.route.nodes.is_empty():
		c.at_node = c.route.nodes[c.route.nodes.size() - 1]
	match c.leg:
		Convoy.Leg.APPROACH:
			_start_loading(c)
		Convoy.Leg.OUT when c.kind == Convoy.Kind.BUILD_CREW:
			# Bautrupp: am Ziel stehen bleiben, BuildService übernimmt (Arbeit nur am Ort).
			c.state = Convoy.State.IDLE
			c.leg = Convoy.Leg.NONE
			c.at_store = 0
			c.route = null
			c.progress_m = 0.0
		Convoy.Leg.OUT:
			c.state = Convoy.State.UNLOADING
			c.at_store = c.to_store
			c.wait_s = Convoy.LOAD_S_PER_TRUCK * c.alive_trucks().size()
			EconomyEvents.bus().convoy_event.emit(c.id, &"arrived")
		_:
			c.state = Convoy.State.IDLE
			c.leg = Convoy.Leg.NONE
			c.at_store = c.home_store
			_unload_into(c, c.home_store)
			c.route = null
			c.progress_m = 0.0


## Ladung ins Lager (was nicht passt, bleibt auf dem Lkw). Tieflader: Maschinen in den Hangar.
func _unload_into(c: Convoy, store_id: int) -> void:
	var s := economy.structure(store_id)
	if s == null or s.state == Structure.State.DESTROYED:
		return
	for t in c.alive_trucks():
		var keep: Array = []
		for x in t.cargo:
			var amt := float(x.amount)
			var acc := 0.0
			# Werk (z. B. Flugzeugwerk): Lieferung in den Eingangspuffer, sonst ins Lager
			var st: Object = s.input_store if s.input_store != null and s.input_store.capacity(x.good) > 0.0 \
				else s.output_store
			if x.good == Goods.AIRCRAFT and s.def != null and s.def.id == &"hangar":
				acc = float(economy.nation(c.nation_id).aircraft.deliver(int(amt)))
			elif st != null:
				acc = Goods.put(st, x.good, amt)
			if amt - acc > 1e-9:
				keep.append({good = x.good, amount = amt - acc})
		t.cargo = keep


func _unload(c: Convoy) -> void:
	_unload_into(c, c.to_store)
	EconomyEvents.bus().convoy_event.emit(c.id, &"unloaded")
	if c.escort_request != 0:
		c.escort_request = 0
	_go_home(c)


# --- Schritt --------------------------------------------------------------------------------

## Ein Schritt (SimClock Phase CONVOY), alle Kolonnen in Id-Reihenfolge.
func tick(step_index: int) -> void:
	if not Authority.is_server() or net == null:
		return
	_step = step_index
	for c in _convoys:
		match c.state:
			Convoy.State.IDLE:
				_idle(c)
			Convoy.State.LOADING:
				c.wait_s -= 1.0
				if c.wait_s <= 0.0:
					_depart(c)
			Convoy.State.DRIVING, Convoy.State.RETURNING:
				_drive(c, 1.0)
			Convoy.State.HALT:
				if c.halt_left_s < INF:
					c.halt_left_s -= 1.0
					if c.halt_left_s <= 0.0:
						resume(c.id)
			Convoy.State.UNLOADING:
				c.wait_s -= 1.0
				if c.wait_s <= 0.0:
					_unload(c)
			Convoy.State.LOST:
				c.lost_s += 1.0
				if c.lost_s >= (rules.crew_replace_s if c.kind == Convoy.Kind.BUILD_CREW else rules.convoy_replace_s):
					_replace(c)
		_burn_tick(c)
		if c.state != Convoy.State.IDLE or c.route != null:
			_place_trucks(c)
	if not wrecks.is_empty() and step_index % SALVAGE_EVERY == 0:
		_salvage()
	_auto_lowloader()


## M4.2 (§10 W2 Nr. 4, „Kisten noch nicht bergbar“): Eine eigene Lkw-Kolonne, die an liegengebliebenen
## Kisten vorbeifährt (≤ SALVAGE_M), lädt sie in freie Paletten und bringt sie mit (Ziel bzw. Heimatlager).
## Mengen-Erhalt: Kisten wandern vom Wrack auf den Lkw. Meldung convoy_event &"salvaged".
const SALVAGE_M := 40.0
const SALVAGE_EVERY := 5


func _salvage() -> void:
	for c in _convoys:
		if c.kind != Convoy.Kind.TRUCKS or not (c.state == Convoy.State.DRIVING or c.state == Convoy.State.RETURNING):
			continue
		var alive := c.alive_trucks()
		if alive.is_empty():
			continue
		var got := false
		for wi in range(wrecks.size() - 1, -1, -1):
			var w: Dictionary = wrecks[wi]
			if int(w.nation) != c.nation_id:
				continue
			var wp: Vector3 = w.position
			if Vector2(alive[0].position.x - wp.x, alive[0].position.z - wp.z).length() > SALVAGE_M:
				continue
			var cargo: Dictionary = w.cargo
			for g in cargo.keys():
				var ps := Goods.pallet_size(g)
				for t in alive:
					var left := float(cargo[g])
					if left <= 1e-9 or ps <= 0.0:
						break
					var room := float(Goods.TRUCK_PALLETS - t.pallets()) * ps
					var mv := minf(left, room)
					if Goods.AMMO.has(g):
						mv = floorf(mv)
					if mv > 1e-9:
						t.cargo.append({good = g, amount = mv})
						cargo[g] = left - mv
						got = true
				if float(cargo[g]) <= 1e-9:
					cargo.erase(g)
			if cargo.is_empty():
				wrecks.remove_at(wi)
		if got:
			EconomyEvents.bus().convoy_event.emit(c.id, &"salvaged")


func _drive(c: Convoy, dt: float) -> void:
	if c.route == null or c.route.is_empty():
		_arrive(c)
		return
	var m := _speed_mul(c)
	var left := dt
	var last := c.route.edges.size() - 1
	# M4.11 K1: Schleifenbegrenzung – je Kante höchstens ein Durchlauf plus wenige Umplanungen; was darüber
	# hinausgeht, wäre ein Planungsfehler und darf den Server nicht einfrieren (Rest des Schritts verfällt).
	var guard := c.route.edges.size() + 8
	var replans := 0
	while left > 1e-9 and guard > 0:
		guard -= 1
		var i := c.route.edge_index_at(net, c.progress_m)
		var ei := c.route.edges[i]
		if ei != c.escape_edge:
			c.escape_edge = -1
		# Gesperrte Kante: umplanen – außer die Kolonne fährt gerade (Umkehr) von genau dieser Kante herunter.
		if net.blocked.get(ei, false) and ei != c.escape_edge:
			if replans >= 2:
				break
			replans += 1
			_replan(c)
			if not c.is_moving() or c.route == null or c.route.is_empty():
				return
			last = c.route.edges.size() - 1
			continue
		var end := c.route.start_of_edge(net, i + 1)
		var v := net.edge_speed(ei, m)
		var need := (end - c.progress_m) / v
		if need <= left:
			c.progress_m = end
			left -= need
			if i >= last:
				_arrive(c)
				return
			c.progress_m = end + 1e-6
		else:
			c.progress_m += v * left
			left = 0.0
	if c.seek_m >= 0.0 and c.progress_m + 1e-6 >= c.seek_m:
		_place_trucks(c)
		_halt_now(c, true)     # Waldrand erreicht


func _idle(c: Convoy) -> void:
	if c.kind != Convoy.Kind.TRUCKS or c.at_store != c.home_store:
		return
	var want := rules.trucks_per_convoy + int(economy.nation(c.nation_id).research.add_of(&"convoy", &"trucks"))
	while c.alive_trucks().size() < want:
		_add_truck(c)
		_place_trucks(c)


func _replace(c: Convoy) -> void:
	var reg := GroundTargetRegistry.current
	for t in c.trucks:
		if reg != null:
			reg.unregister(t.id)
	c.trucks.clear()
	c.state = Convoy.State.IDLE
	c.leg = Convoy.Leg.NONE
	c.route = null
	c.progress_m = 0.0
	c.at_store = c.home_store
	c.at_node = node_of(c.home_store)
	c.lost_s = 0.0
	var n := 1 if c.kind == Convoy.Kind.LOWLOADER else rules.trucks_per_convoy
	for i in n:
		_add_truck(c)
	_place_trucks(c)


## Neue Route ab der aktuellen Position: weiter über die laufende Kante oder umdrehen, je nachdem,
## was schneller ans Ziel führt; ohne Weg zum Ziel heim (Ladung zurück), sonst Halt.
func _replan(c: Convoy) -> void:
	if c.route == null or c.route.edges.is_empty():
		return
	var ce := c.route.edge_index_at(net, c.progress_m)
	var target := c.route.nodes[c.route.nodes.size() - 1]
	var old_rest := c.route.edges.slice(ce)
	var best := _best_from_here(c, ce, target)
	if best.is_empty() and c.leg != Convoy.Leg.BACK:
		best = _best_from_here(c, ce, node_of(c.home_store))
		if not best.is_empty():
			c.leg = Convoy.Leg.BACK
			c.state = Convoy.State.RETURNING if c.state != Convoy.State.HALT else c.state
			if c.state == Convoy.State.HALT:
				c.state_before_halt = Convoy.State.RETURNING
			EconomyEvents.bus().convoy_event.emit(c.id, &"returning")
	if best.is_empty():
		if c.state != Convoy.State.HALT:
			c.state_before_halt = c.state
			c.state = Convoy.State.HALT
			c.halt_left_s = INF
			EconomyEvents.bus().convoy_event.emit(c.id, &"halted")
		return
	var r: Route = best.route
	c.route = r
	c.progress_m = best.progress
	# M4.11 K1: von einer gesperrten Kante herunter (Umkehr) – diese Kante darf _drive noch zu Ende fahren.
	c.escape_edge = r.edges[0] if net.blocked.get(r.edges[0], false) else -1
	if r.edges != old_rest:
		EconomyEvents.bus().convoy_event.emit(c.id, &"rerouted")


func _best_from_here(c: Convoy, ce: int, target: int) -> Dictionary:
	var m := _speed_mul(c)
	var ei := c.route.edges[ce]
	var a := c.route.nodes[ce]
	var b := c.route.nodes[ce + 1]
	var elen := float(net.edges[ei].length)
	var off := clampf(c.progress_m - c.route.start_of_edge(net, ce), 0.0, elen)
	var v := net.edge_speed(ei, m)
	var best := {}
	var best_t := INF
	# weiter (nur wenn die laufende Kante offen ist – oder die Kolonne schon von ihr herunterfährt, M4.11 K1:
	# sonst kehrte jede weitere Umplanung die Richtung erneut um)
	if not net.blocked.get(ei, false) or c.escape_edge == ei:
		var tail := net.route(b, target, PackedInt32Array(), m) if b != target else _single(b)
		if not tail.nodes.is_empty():
			var t := (elen - off) / v + net.eta(tail, m)
			if t < best_t:
				best_t = t
				best = {route = _join(a, b, ei, tail), progress = off}
	# umdrehen (auch von einer gesperrten Kante herunter; nicht noch einmal auf der Fluchtkante)
	if c.escape_edge == ei and not best.is_empty():
		return best
	var tail2 := net.route(a, target, PackedInt32Array(), m) if a != target else _single(a)
	if not tail2.nodes.is_empty():
		var t2 := off / v + net.eta(tail2, m)
		if t2 < best_t - 1e-6:
			best_t = t2
			best = {route = _join(b, a, ei, tail2), progress = elen - off}
	return best


static func _single(n: int) -> Route:
	var r := Route.new()
	r.nodes = PackedInt32Array([n])
	return r


func _join(a: int, b: int, ei: int, tail: Route) -> Route:
	var r := Route.new()
	r.nodes = PackedInt32Array([a, b])
	r.nodes.append_array(tail.nodes.slice(1))
	r.edges = PackedInt32Array([ei])
	r.edges.append_array(tail.edges)
	for e in r.edges:
		r.length_m += float(net.edges[e].length)
	return r


func _place_trucks(c: Convoy) -> void:
	var reg := GroundTargetRegistry.current
	var i := 0
	for t in c.trucks:
		if t.lost:
			continue
		if c.route != null and not c.route.edges.is_empty():
			var p := maxf(c.progress_m - i * Convoy.TRUCK_GAP_M, 0.0)
			t.position = c.route.point_at(net, p).origin
			t.yaw = c.route.yaw_at(net, p)
		else:
			t.position = _node_pos(c.at_node, c.home_store) + Vector3(i * Convoy.TRUCK_GAP_M * 0.4, 0.0, 0.0)
		if reg != null:
			reg.move(t.id, t.position, t.yaw)
		i += 1


func _auto_lowloader() -> void:
	if economy == null:
		return
	for c in _convoys:
		if c.kind != Convoy.Kind.LOWLOADER or c.state != Convoy.State.IDLE or c.at_store != c.home_store:
			continue
		var ne := economy.nation(c.nation_id)
		var fac := ne.structure(c.home_store)
		var hangar := ne.first_of(&"hangar")
		if fac == null or hangar == null or fac.output_store == null:
			continue
		var waiting := floorf(Goods.available(fac.output_store, Goods.AIRCRAFT) + 1e-6)
		if waiting < 1.0:
			_wait_since.erase(c.nation_id)
			continue
		if not _wait_since.has(c.nation_id):
			_wait_since[c.nation_id] = _step
		var long_wait := float(_step - int(_wait_since[c.nation_id])) >= rules.lowloader_max_wait_s
		if waiting >= float(rules.lowloader_auto_min) or long_wait:
			if dispatch(c.nation_id, fac.id, hangar.id, {Goods.AIRCRAFT: minf(waiting, rules.lowloader_capacity)}) != 0:
				_wait_since.erase(c.nation_id)


# --- Treffer, Brand, Verlust ------------------------------------------------------------------

func _on_truck_hit(ev: DamageEvent, convoy_id: int, truck_id: int) -> void:
	var c := get_convoy(convoy_id)
	if c == null or not Authority.is_server():
		return
	var t: Convoy.Truck = null
	for x in c.trucks:
		if x.id == truck_id:
			t = x
	if t == null or t.lost:
		return
	var amt := minf(ev.amount, t.hp)
	t.hp -= amt
	ev.applied = amt
	t.hits += 1
	if c.attacked_step != _step:
		c.attacked_step = _step
		EconomyEvents.bus().convoy_event.emit(c.id, &"attacked")
	if ev.kind == DamageEvent.Kind.BULLET and not t.is_burning() and _flammable(t) \
			and SimRng.unit(&"truck_fire", ev.tick, t.id, t.hits) < rules.truck_fire_chance:
		t.burn_s = 0.0
		ev.flags |= DamageEvent.FLAG_FIRE
	if t.hp <= 0.0:
		ev.flags |= DamageEvent.FLAG_KILL
		_lose_truck(c, t)
	truck_hit.emit(c.id, t.id, ev)


static func _flammable(t: Convoy.Truck) -> bool:
	for x in t.cargo:
		if Goods.FUELS.has(x.good) or Goods.AMMO.has(x.good):
			return true
	return false


static func _is_ammo(t: Convoy.Truck) -> bool:
	for x in t.cargo:
		if Goods.AMMO.has(x.good):
			return true
	return false


func _burn_tick(c: Convoy) -> void:
	for t in c.trucks:
		if t.lost or not t.is_burning():
			continue
		t.burn_s += 1.0
		if _is_ammo(t) and t.burn_s >= rules.ammo_truck_blast_s:
			var pos := t.position
			_lose_truck(c, t)
			_secondary_blast(pos, c.nation_id)
		elif t.burn_s >= rules.truck_burn_s:
			_lose_truck(c, t)


## Munitions-Lkw explodiert (Splitter wie 50 kg, Kind BLAST über OrdnanceSystem.blast).
func _secondary_blast(pos: Vector3, _nation: int) -> void:
	if OrdnanceSystem.current == null:
		return
	if _blast_def == null:
		_blast_def = load("res://weapons/ordnance/data/bomb50.tres")
	if _blast_def != null:
		OrdnanceSystem.current.blast(pos, _blast_def, 0, Nations.NONE)


func _lose_truck(c: Convoy, t: Convoy.Truck) -> void:
	if t.lost:
		return
	t.lost = true
	t.hp = 0.0
	var frac := 1.0 if t.is_burning() else rules.lost_cargo_burn
	var crates := {}
	var b: Dictionary = burned.get(c.nation_id, {})
	for x in t.cargo:
		var amt := float(x.amount)
		if x.good == Goods.AIRCRAFT:
			economy.nation(c.nation_id).aircraft.lose_in_transit(int(amt))
			b[x.good] = float(b.get(x.good, 0.0)) + amt
			continue
		var bu := amt * frac
		b[x.good] = float(b.get(x.good, 0.0)) + bu
		if amt - bu > 1e-9:
			crates[x.good] = float(crates.get(x.good, 0.0)) + amt - bu
	burned[c.nation_id] = b
	t.cargo = []
	if not crates.is_empty():
		wrecks.append({nation = c.nation_id, position = t.position, cargo = crates})
	var reg := GroundTargetRegistry.current
	if reg != null:
		reg.set_enabled(t.id, false)
	EconomyEvents.bus().convoy_event.emit(c.id, &"truck_lost")
	if c.alive_trucks().is_empty():
		c.state = Convoy.State.LOST
		c.lost_s = 0.0
		c.at_store = 0
		EconomyEvents.bus().convoy_event.emit(c.id, &"lost")


# --- Rollenbefehle (Nachschub, Einsatzleiter) -------------------------------------------------

func register_handlers(rs: RoleService) -> void:
	if rs == null:
		return
	rs.register_handler(RoleCommand.DISPATCH_CONVOY, _cmd_dispatch)
	rs.register_handler(RoleCommand.CONVOY_HALT, _cmd_halt)
	rs.register_handler(RoleCommand.CONVOY_RESUME, _cmd_resume)
	rs.register_handler(RoleCommand.ORDER_SPECIAL_CONVOY, _cmd_special)


func _cmd_dispatch(nation: int, role: int, peer: int, cmd: Dictionary) -> bool:
	var id := dispatch(nation, int(cmd.get("from_store", 0)), int(cmd.get("to_store", 0)), cmd.get("cargo", {}),
		bool(cmd.get("escort", false)))
	_credit(id, role, peer)
	return id != 0


func _cmd_halt(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var c := get_convoy(int(cmd.get("convoy_id", 0)))
	return c != null and c.nation_id == nation and halt(c.id, bool(cmd.get("forest", true)))


func _cmd_resume(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var c := get_convoy(int(cmd.get("convoy_id", 0)))
	return c != null and c.nation_id == nation and resume(c.id)


## Sonderkonvoi (Einsatzleiter, 2 Befehlspunkte – die zieht RoleService/CommandBrain ab): Depot ->
## Ziellager mit dem, was dort am meisten unter Mindestbestand bzw. Kapazität fehlt.
func _cmd_special(nation: int, role: int, peer: int, cmd: Dictionary) -> bool:
	var ne := economy.nation(nation) if economy != null else null
	if ne == null:
		return false
	var depot := ne.first_of(&"depot")
	var to := int(cmd.get("to_store", 0))
	var dst := receiver_of(nation, to)
	if depot == null or dst == null:
		return false
	var cargo := special_cargo(nation, to)
	var id := dispatch(nation, depot.id, to, cargo, bool(cmd.get("escort", false))) if not cargo.is_empty() else 0
	_credit(id, role, peer)
	return id != 0


## Ladung für ein Ziellager nach Bedarf (Mindestbestand, sonst Kapazität), höchstens eine volle
## Kolonne, in fester Warenreihenfolge.
func special_cargo(nation: int, to_store: int) -> Dictionary:
	var ne := economy.nation(nation)
	var dst := receiver_of(nation, to_store)
	if dst == null:
		return {}
	var pallets := Goods.TRUCK_PALLETS * (rules.trucks_per_convoy + int(ne.research.add_of(&"convoy", &"trucks")))
	var out := {}
	for g in Goods.CARGO:
		if pallets <= 0:
			break
		var cap := NationEconomy.capacity_of(dst, g)
		if cap <= 0.0:
			continue
		var goal := ne.min_stock_of(to_store, g)
		if goal <= 0.0:
			goal = cap if cap < INF else 0.0
		var need := goal - Goods.available(dst, g)
		var ps := Goods.pallet_size(g)
		if need <= 0.0 or ps <= 0.0:
			continue
		var np := mini(ceili(need / ps), pallets)
		out[g] = minf(need, np * ps)
		pallets -= np
	return out


## Annehmendes Lager eines Ziels: Lager-Gebäude bzw. Eingangspuffer eines Werks (Flugzeugwerk).
func receiver_of(nation: int, structure_id: int) -> Object:
	var ne := economy.nation(nation) if economy != null else null
	if ne == null:
		return null
	if ne.store(structure_id) != null:
		return ne.store(structure_id)
	var s := ne.structure(structure_id)
	return s.input_store if s != null else null


func _credit(id: int, role: int, peer: int) -> void:
	var c := get_convoy(id)
	if c != null:
		c.ordered_by_role = role
		c.ordered_by_peer = peer


func to_array() -> Array:
	return _convoys.map(func(c: Convoy) -> Array: return c.to_array())
