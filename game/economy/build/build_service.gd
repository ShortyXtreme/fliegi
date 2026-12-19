class_name BuildService
extends Node
## M4 (Paket W3, docs/m4_vertrag.md §3.2; plan_m4: „BuildCrew“): Bau-Warteschlange und 2 Bautrupps
## je Nation. Ein Trupp fährt echt über das RoadNet (Convoy der Art BUILD_CREW im ConvoyService,
## angreifbar), arbeitet nur am Ort, nimmt sein Bauholz vor der Abfahrt aus dem Bauhof und meldet
## sich über EconomyEvents.crew_event. Läuft im SimClock (Phase BUILD, nach CONVOY).
##
## Ablauf je Trupp: frei am Bauhof → erster machbarer Auftrag der Warteschlange (Reihenfolge der
## Platzleitung) → Bauholz laden → hinfahren (departed) → am Ort (arrived, started) → Arbeitszeit
## (Minuten aus StructureDef × 60 / Tempo / Forschung „Schnellbau“) → Wirkung (done) → zurück zum
## Bauhof (Restholz zurück ins Lager). Ohne Bauholz bleibt der Auftrag BLOCKED (no_timber), der Trupp
## nimmt den nächsten machbaren. Verlorener Trupp (lost): Auftrag zurück in die Warteschlange
## (Fortschritt bleibt), Ersatz nach EconomyRules.crew_replace_s (replaced).
## Aufträge kommen nur über RoleService (QUEUE_BUILD …) bzw. FieldBrain mit Peer 0.

const CREWS_PER_NATION := 2
const CREW_REPLACE_S := 300.0
## Behelf: Anteil von Zeit und Bauholz der gründlichen Arbeit (EconomyRules.makeshift_time_frac).

static var current: BuildService = null

## Nation -> Array[BuildOrder] in Bearbeitungsreihenfolge.
var queues := {}
var economy: Economy = null
var convoys: ConvoyService = null
## Nation -> [{id: Convoy.id, order_id, state: &"idle"|&"driving"|&"working"|&"returning"|&"lost"}]
var _crews := {}
var _step := 0
## M4.2 (Platzleitung vor Ort): func(nation) -> Array[Vector3] – Sim-Positionen der Menschen mit der
## Rolle Platzleitung, die zu Fuß bzw. im Wagen unterwegs sind (setzt die Integration; leer = niemand).
var onsite_provider: Callable = Callable()


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Trupps anlegen (Heimat Bauhof, sonst Depot) und im SimClock anmelden.
func setup(eco: Economy, cs: ConvoyService, clock: SimClock = null) -> void:
	economy = eco
	convoys = cs
	if eco != null and cs != null:
		for n in Nations.COUNT:
			var ne := eco.nation(n)
			var home := ne.first_of(&"timber_yard")
			if home == null:
				home = ne.first_of(&"depot")
			if home == null:
				continue
			_crews[n] = []
			for i in CREWS_PER_NATION:
				var c := cs.create_crew(n, home.id, 10 + i)
				(_crews[n] as Array).append({id = c.id, order_id = 0, state = &"idle"})
	if clock != null:
		clock.register(SimClock.Phase.BUILD, Nations.NONE, 0, tick)


func queue_of(nation: int) -> Array:
	return queues.get(nation, [])


func get_order(nation: int, order_id: int) -> BuildOrder:
	for o in queue_of(nation):
		if o.id == order_id:
			return o
	return null


## Auftrag anhängen (nur Server). Rückgabe: BuildOrder.id oder 0 (ungültig).
func queue(nation: int, order: BuildOrder) -> int:
	if not Authority.is_server() or order == null:
		return 0
	if economy != null and not _valid(nation, order):
		return 0
	order.nation_id = nation
	if not queues.has(nation):
		queues[nation] = []
	(queues[nation] as Array).append(order)
	EconomyEvents.bus().crew_event.emit(0, &"queued", order.target_id)
	return order.id


## Reihenfolge setzen (Platzleitung zieht in der Liste). ids = vollständige neue Reihenfolge.
func reorder(nation: int, ids: PackedInt64Array) -> bool:
	if not Authority.is_server():
		return false
	var q: Array = queue_of(nation)
	if ids.size() != q.size():
		return false
	var by_id := {}
	for o in q:
		by_id[o.id] = o
	var out := []
	for i in ids:
		if not by_id.has(i):
			return false
		out.append(by_id[i])
	queues[nation] = out
	return true


func cancel(nation: int, order_id: int) -> bool:
	if not Authority.is_server():
		return false
	var q: Array = queue_of(nation)
	for i in q.size():
		if q[i].id == order_id:
			var o: BuildOrder = q[i]
			o.state = BuildOrder.State.CANCELLED
			q.remove_at(i)
			var cr := _crew_of_order(nation, order_id)
			if not cr.is_empty():
				_send_home(nation, cr)
			return true
	return false


## Bautrupps einer Nation: [{id, state, position, order_id}].
func crews(nation: int) -> Array:
	var out := []
	for cr in _crews.get(nation, []):
		var c: Convoy = convoys.get_convoy(cr.id) if convoys != null else null
		var pos := Vector3.ZERO
		if c != null and not c.trucks.is_empty():
			pos = c.trucks[0].position
		out.append({id = cr.id, state = cr.state, position = pos, order_id = cr.order_id})
	return out


# --- Aufträge prüfen und bemessen ---------------------------------------------------------

func _valid(nation: int, o: BuildOrder) -> bool:
	var ne := economy.nation(nation)
	if ne == null:
		return false
	match o.kind:
		BuildOrder.Kind.REPAIR, BuildOrder.Kind.REBUILD, BuildOrder.Kind.MAKESHIFT:
			var s := ne.structure(o.target_id)
			return s != null and s.def != null and (s.state != Structure.State.INTACT or s.makeshift)
		BuildOrder.Kind.NEW_BUILD:
			var st := economy.site(o.site_id)
			var d := Economy.load_def(o.def_id)
			return not st.is_empty() and int(st.nation) == nation and st.type == &"build_slot" \
				and economy.structure_at(o.site_id) == null and d != null and d.build_min > 0.0 \
				and not _site_taken(nation, o.site_id)
		BuildOrder.Kind.MAKESHIFT_BRIDGE:
			var sf := economy.site(o.site_id)
			return not sf.is_empty() and int(sf.nation) == nation and sf.type == &"ford" \
				and economy.structure_at(o.site_id) == null and not _site_taken(nation, o.site_id)
	return false


func _site_taken(nation: int, site: StringName) -> bool:
	for o in queue_of(nation):
		if o.site_id == site and (o.kind == BuildOrder.Kind.NEW_BUILD or o.kind == BuildOrder.Kind.MAKESHIFT_BRIDGE):
			return true
	return false


## [Arbeitszeit s bei Tempo Normal ohne Forschung, Bauholz t, Ziel-Position]. Leer = nichts zu tun.
func cost_of(nation: int, o: BuildOrder) -> Array:
	var ne := economy.nation(nation)
	var frac := economy.rules.makeshift_time_frac
	match o.kind:
		BuildOrder.Kind.REPAIR, BuildOrder.Kind.REBUILD, BuildOrder.Kind.MAKESHIFT:
			var s := ne.structure(o.target_id)
			if s == null or (s.state == Structure.State.INTACT and not s.makeshift):
				return []
			var destroyed := s.state == Structure.State.DESTROYED
			var mins := s.def.rebuild_min if destroyed else s.def.repair_min
			var t := s.def.rebuild_timber_t if destroyed else s.def.repair_timber_t
			if o.kind == BuildOrder.Kind.MAKESHIFT:
				return [mins * 60.0 * frac, t * frac, s.position]
			return [mins * 60.0, t, s.position]
		BuildOrder.Kind.NEW_BUILD, BuildOrder.Kind.MAKESHIFT_BRIDGE:
			var d := Economy.load_def(o.def_id if o.kind == BuildOrder.Kind.NEW_BUILD else &"makeshift_bridge")
			var st := economy.site(o.site_id)
			if d == null or st.is_empty():
				return []
			return [d.build_min * 60.0, d.build_timber_t, st.pos]
	return []


func _speed(nation: int) -> float:
	var r := economy.nation(nation).research
	return MatchRules.tempo_mul() * r.mul(&"build_crew", &"speed")


# --- Schritt --------------------------------------------------------------------------------

## Ein Schritt (SimClock Phase BUILD).
func tick(step_index: int) -> void:
	if not Authority.is_server() or economy == null or convoys == null:
		return
	_step = step_index
	var ns := _crews.keys()
	ns.sort()
	for n in ns:
		for cr in _crews[n]:
			_crew_step(n, cr)


func _crew_step(n: int, cr: Dictionary) -> void:
	var c := convoys.get_convoy(cr.id)
	if c == null:
		return
	if c.state == Convoy.State.LOST:
		if cr.state != &"lost":
			var o := get_order(n, cr.order_id)
			if o != null:
				o.state = BuildOrder.State.QUEUED
			EconomyEvents.bus().crew_event.emit(cr.id, &"lost", o.target_id if o != null else 0)
			cr.state = &"lost"
			cr.order_id = 0
		return
	if cr.state == &"lost":
		# Ersatz steht am Bauhof (ConvoyService._replace)
		cr.state = &"idle"
		EconomyEvents.bus().crew_event.emit(cr.id, &"replaced", 0)
	match cr.state:
		&"idle":
			if c.state == Convoy.State.IDLE and c.at_store == c.home_store:
				_pick(n, cr, c)
		&"driving":
			var o := get_order(n, cr.order_id)
			if o == null:
				_send_home(n, cr)
			elif c.state == Convoy.State.IDLE:
				_start_work(n, cr, c, o)
		&"working":
			_work(n, cr, c)
		&"returning":
			if c.state == Convoy.State.IDLE:
				cr.state = &"idle"


func _pick(n: int, cr: Dictionary, c: Convoy) -> void:
	var ne := economy.nation(n)
	var yard: Object = ne.store(c.home_store)
	for o in queue_of(n):
		if o.state != BuildOrder.State.QUEUED and o.state != BuildOrder.State.BLOCKED:
			continue
		if not _crew_of_order(n, o.id).is_empty():
			continue
		# Reparatur an zerstörtem Gebäude wird zum Wiederaufbau
		if o.kind == BuildOrder.Kind.REPAIR:
			var s := ne.structure(o.target_id)
			if s != null and s.state == Structure.State.DESTROYED:
				o.kind = BuildOrder.Kind.REBUILD
		var cost := cost_of(n, o)
		if cost.is_empty():
			_finish(n, o, &"done")
			return
		var need: float = maxf(float(cost[1]) - _timber_on(c), 0.0)
		if need > 0.0 and Goods.available(yard, Goods.TIMBER) < need - 1e-6:
			if o.state != BuildOrder.State.BLOCKED or o.blocked_reason != &"no_timber":
				o.state = BuildOrder.State.BLOCKED
				o.blocked_reason = &"no_timber"
				EconomyEvents.bus().crew_event.emit(cr.id, &"blocked", o.target_id)
			continue
		var node := convoys.net.nearest_node(cost[2]) if convoys.net != null else -1
		if node < 0:
			o.state = BuildOrder.State.BLOCKED
			o.blocked_reason = &"route"
			continue
		if need > 0.0:
			var got := Goods.take(yard, Goods.TIMBER, need)
			c.trucks[0].cargo.append({good = Goods.TIMBER, amount = got})
		if not convoys.send_crew(c.id, node):
			o.state = BuildOrder.State.BLOCKED
			o.blocked_reason = &"route"
			continue
		o.state = BuildOrder.State.DRIVING
		o.blocked_reason = &""
		cr.order_id = o.id
		cr.state = &"driving"
		EconomyEvents.bus().crew_event.emit(cr.id, &"departed", o.target_id)
		return


static func _timber_on(c: Convoy) -> float:
	return c.cargo_amount(Goods.TIMBER)


func _start_work(n: int, cr: Dictionary, c: Convoy, o: BuildOrder) -> void:
	var cost := cost_of(n, o)
	if cost.is_empty():
		_finish(n, o, &"done")
		_send_home(n, cr)
		return
	var pos: Vector3 = cost[2]
	var tp := c.trucks[0].position if not c.trucks.is_empty() else Vector3.INF
	if Vector2(tp.x - pos.x, tp.z - pos.z).length() > economy.rules.crew_work_radius_m:
		o.state = BuildOrder.State.BLOCKED
		o.blocked_reason = &"route"
		_send_home(n, cr)
		return
	EconomyEvents.bus().crew_event.emit(cr.id, &"arrived", o.target_id)
	# Bauholz verbauen (Verbrauch, Mengen-Bilanz der Nation)
	var t: float = minf(float(cost[1]), _timber_on(c))
	_take_cargo(c, Goods.TIMBER, t)
	var ne := economy.nation(n)
	ne.consumed[Goods.TIMBER] = float(ne.consumed.get(Goods.TIMBER, 0.0)) + t
	o.state = BuildOrder.State.WORKING
	cr.state = &"working"
	EconomyEvents.bus().crew_event.emit(cr.id, &"started", o.target_id)


static func _take_cargo(c: Convoy, good: StringName, amount: float) -> void:
	var left := amount
	for tr in c.trucks:
		var keep := []
		for x in tr.cargo:
			if x.good == good and left > 0.0:
				var mv := minf(float(x.amount), left)
				left -= mv
				if float(x.amount) - mv > 1e-9:
					keep.append({good = good, amount = float(x.amount) - mv})
			else:
				keep.append(x)
		tr.cargo = keep


func _work(n: int, cr: Dictionary, c: Convoy) -> void:
	var o := get_order(n, cr.order_id)
	if o == null:
		_send_home(n, cr)
		return
	var cost := cost_of(n, o)
	if cost.is_empty():
		_finish(n, o, &"done")
		_send_home(n, cr)
		return
	# Gebäude während der Reparatur zerstört: gründlicher Wiederaufbau nötig, neu einreihen
	var s := economy.nation(n).structure(o.target_id)
	if o.kind == BuildOrder.Kind.REPAIR and s != null and s.state == Structure.State.DESTROYED:
		o.kind = BuildOrder.Kind.REBUILD
		o.state = BuildOrder.State.QUEUED
		o.work_done_s = 0.0
		cr.order_id = 0
		_send_home(n, cr)
		return
	o.work_done_s += _speed(n) * onsite_mul(n, cost[2])
	if o.work_done_s + 1e-6 >= float(cost[0]):
		_apply(n, o)
		_finish(n, o, &"done", cr.id)
		_send_home(n, cr)


## Faktor „Platzleitung vor Ort“ (1 + field_onsite_bonus) an der Baustelle pos, sonst 1.
func onsite_mul(n: int, pos: Vector3) -> float:
	if not onsite_provider.is_valid() or economy == null or economy.rules == null:
		return 1.0
	var r := economy.rules.field_onsite_radius_m
	for p in onsite_provider.call(n):
		if Vector2((p as Vector3).x - pos.x, (p as Vector3).z - pos.z).length() <= r:
			return 1.0 + economy.rules.field_onsite_bonus
	return 1.0


func _apply(n: int, o: BuildOrder) -> void:
	var ne := economy.nation(n)
	match o.kind:
		BuildOrder.Kind.REPAIR:
			var s := ne.structure(o.target_id)
			if s != null:
				s.repair(s.hp_max())
		BuildOrder.Kind.REBUILD:
			var s2 := ne.structure(o.target_id)
			if s2 != null:
				s2.rebuild()
		BuildOrder.Kind.MAKESHIFT:
			var s3 := ne.structure(o.target_id)
			if s3 != null:
				if s3.state == Structure.State.DESTROYED:
					s3.rebuild()
				s3.set_makeshift()
		BuildOrder.Kind.NEW_BUILD, BuildOrder.Kind.MAKESHIFT_BRIDGE:
			var st := economy.site(o.site_id)
			var d := Economy.load_def(o.def_id if o.kind == BuildOrder.Kind.NEW_BUILD else &"makeshift_bridge")
			var ns := economy.add_structure(d, n, o.site_id, st.pos, float(st.get("yaw", 0.0)))
			o.target_id = ns.id
			if o.kind == BuildOrder.Kind.MAKESHIFT_BRIDGE:
				convoys.set_ford_bridge(o.site_id, true)


func _finish(n: int, o: BuildOrder, kind: StringName, crew_id := 0) -> void:
	o.state = BuildOrder.State.DONE
	var q: Array = queue_of(n)
	q.erase(o)
	EconomyEvents.bus().crew_event.emit(crew_id, kind, o.target_id)


func _crew_of_order(n: int, order_id: int) -> Dictionary:
	for cr in _crews.get(n, []):
		if cr.order_id == order_id and order_id != 0:
			return cr
	return {}


func _send_home(n: int, cr: Dictionary) -> void:
	var c := convoys.get_convoy(cr.id)
	cr.order_id = 0
	if c == null or c.state == Convoy.State.LOST:
		return
	if convoys.send_crew(c.id, convoys.node_of(c.home_store), true):
		cr.state = &"returning"
	else:
		cr.state = &"idle"


# --- Rollenbefehle (Platzleitung, Einsatzleiter) --------------------------------------------

func register_handlers(rs: RoleService) -> void:
	if rs == null:
		return
	rs.register_handler(RoleCommand.QUEUE_BUILD, _cmd_queue)
	rs.register_handler(RoleCommand.REORDER_BUILD, _cmd_reorder)
	rs.register_handler(RoleCommand.CANCEL_BUILD, _cmd_cancel)
	rs.register_handler(RoleCommand.ORDER_EMERGENCY_REPAIR, _cmd_emergency)


static func order_from(nation: int, d: Dictionary) -> BuildOrder:
	return BuildOrder.make(int(d.get("kind", BuildOrder.Kind.REPAIR)), nation, int(d.get("target_id", 0)),
		StringName(d.get("site_id", &"")), StringName(d.get("def_id", &"")))


func _cmd_queue(nation: int, _role: int, peer: int, cmd: Dictionary) -> bool:
	var o := order_from(nation, cmd.get("order", cmd))
	o.ordered_by_peer = peer
	return queue(nation, o) != 0


func _cmd_reorder(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	return reorder(nation, PackedInt64Array(cmd.get("ids", [])))


func _cmd_cancel(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	return cancel(nation, int(cmd.get("order_id", 0)))


## Notreparatur (Einsatzleiter, 2 Befehlspunkte – abgezogen von Strang R): gründliche Reparatur bzw.
## Wiederaufbau an die Spitze der Warteschlange (ein vorhandener Auftrag für das Ziel wird vorgezogen).
func _cmd_emergency(nation: int, _role: int, peer: int, cmd: Dictionary) -> bool:
	var id := int(cmd.get("structure_id", 0))
	var q: Array = queue_of(nation)
	for o in q:
		if o.target_id == id:
			q.erase(o)
			q.push_front(o)
			return true
	var s := economy.nation(nation).structure(id) if economy != null else null
	if s == null:
		return false
	var o2 := BuildOrder.make(BuildOrder.Kind.REBUILD if s.state == Structure.State.DESTROYED else BuildOrder.Kind.REPAIR,
		nation, id)
	o2.ordered_by_peer = peer
	if queue(nation, o2) == 0:
		return false
	q = queue_of(nation)
	q.erase(o2)
	q.push_front(o2)
	return true


func to_array() -> Array:
	var out := []
	var ns := queues.keys()
	ns.sort()
	for n in ns:
		out.append([n, (queues[n] as Array).map(func(o: BuildOrder) -> Array: return o.to_array()),
			(_crews.get(n, []) as Array).map(func(cr: Dictionary) -> Array: return [cr.id, String(cr.state), cr.order_id])])
	return out
