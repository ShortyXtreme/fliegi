class_name OrdnancePlanner
extends Node
## M4 Paket A4 (docs/m4_vertrag.md §3.5): Werkstatt-Ausrüstung je Maschine. Nimmt die Rollen-
## befehle SET_LOADOUT {aircraft_id, loadout[, gun]} und PREORDER {aircraft_id, loadout[, gun]}
## (Kanal 5 Werkstatt, Handler über register_handlers(RoleService)) an und legt für eine abgestellte
## Maschine (am Boden, < 1 m/s) die LoadOrdnanceJobs im JobBoard an: fehlende Bomben einhängen,
## falsche abnehmen. SET_LOADOUT gilt sofort (nächste Abfertigung), PREORDER erst nach der nächsten
## Landung. Das KI-Bodenpersonal (GroundCrewBrain) erledigt die Jobs wie Tanken/Munition, der
## Spieler kann selbst laden (gleiche Schritte über JobBoard.request_step()).
## Bomben kommen vom Munitionswagen der Platz-Abfertigung, wenn er welche trägt (wird am Stellplatz
## aus dem Bunker nachgeladen, BombLoading), sonst direkt aus dem Bunker (dispatch.store).
## Flügelwaffe (gun): Umrüsten über WeaponUpgrades/WeaponCatalog, nur wenn erforscht.
## Funk: Meldungen über GroundCrewDispatch.report (Kanal „ammo“).
## Nur Server; Takt 0,5 s.

const TICK_S := 0.5

static var current: OrdnancePlanner = null

## entity_id -> {loadout, gun, preorder: bool, nation}
var orders := {}
## Optional: func(a: Aircraft) -> AmmoStore (Tests/Szenario); sonst über GroundCrewDispatch.
var store_for: Callable = Callable()
var board: JobBoard = null
var _t := 0.0
## entity_id -> war in der Luft seit dem Befehl (für PREORDER)
var _airborne := {}
## entity_id -> schon gemeldet „wird geladen“
var _announced := {}


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func register_handlers(rs: RoleService) -> void:
	if rs == null:
		return
	rs.register_handler(RoleCommand.SET_LOADOUT, _cmd_set_loadout)
	rs.register_handler(RoleCommand.PREORDER, _cmd_preorder)


func _cmd_set_loadout(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	return set_order(nation, int(cmd.get("aircraft_id", 0)), int(cmd.get("loadout", 0)),
		StringName(cmd.get("gun", &"")), false)


func _cmd_preorder(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	return set_order(nation, int(cmd.get("aircraft_id", 0)), int(cmd.get("loadout", 0)),
		StringName(cmd.get("gun", &"")), true)


## Auftrag setzen (Handler; nur Server, nur eigene Maschine). false: ungültig.
func set_order(nation: int, aircraft_id: int, loadout: int, gun: StringName = &"", preorder := false) -> bool:
	if not Authority.is_server() or not StoresState.LOADOUTS.has(loadout):
		return false
	var a := find_aircraft(aircraft_id)
	if a == null or a.nation_id != nation:
		return false
	orders[aircraft_id] = {loadout = loadout, gun = gun, preorder = preorder, nation = nation}
	_airborne.erase(aircraft_id)
	_announced.erase(aircraft_id)
	return true


func order_of(aircraft_id: int) -> Dictionary:
	return orders.get(aircraft_id, {})


static func find_aircraft(entity_id: int) -> Aircraft:
	for t in ProjectileSystem.targets():
		if t.node is Aircraft and is_instance_valid(t.node) and (t.node as Aircraft).entity_id == entity_id:
			return t.node
	return null


func _board() -> JobBoard:
	return board if board != null and is_instance_valid(board) else JobBoard.current


static func _dispatch_for(nation: int) -> GroundCrewDispatch:
	for d in GroundCrewDispatch._live:
		if is_instance_valid(d) and d.nation_id == nation:
			return d
	return null


static func is_parked(a: Aircraft) -> bool:
	return a.seat_on_ground() and a.seat_speed() < 1.0 and not a.damage.is_destroyed


func _physics_process(dt: float) -> void:
	_t += dt
	if _t >= TICK_S:
		_t = 0.0
		tick()


## Alle Aufträge prüfen (Server). Öffentlich für Tests.
func tick() -> void:
	if not Authority.is_server() or _board() == null:
		return
	var ids := orders.keys()
	ids.sort()
	for id in ids:
		var o: Dictionary = orders[id]
		var a := find_aircraft(id)
		if a == null:
			continue
		if not a.seat_on_ground() and a.seat_speed() > 20.0:
			_airborne[id] = true
			_announced.erase(id)
			continue
		if not is_parked(a):
			continue
		if o.preorder and not _airborne.has(id):
			continue
		plan(a, o)


## Bombenquelle für die Maschine: Wagen mit Bomben, sonst Bunker.
func source_for(a: Aircraft, type: StringName) -> AmmoStore:
	if store_for.is_valid():
		return store_for.call(a)
	var d := _dispatch_for(a.nation_id)
	if d == null:
		return null
	var bunker: AmmoStore = d.store
	if d.ammo_cart != null and is_instance_valid(d.ammo_cart):
		var cs: AmmoStore = d.ammo_cart.store
		# Am Stellplatz (beim Bunker) aus dem Bunker nachladen
		if bunker != null and d.has_cart_pos and d.ammo_cart.global_position.distance_to(d.cart_pos) < 8.0:
			BombLoading.load_cart(cs, bunker, type, BombLoading.CART_SLOTS)
		if cs.available(type) > 0:
			return cs
	return bunker


## Jobs für den Auftrag anlegen (fehlende einhängen, falsche abnehmen). Rückgabe: neue Job-Ids.
func plan(a: Aircraft, o: Dictionary) -> Array:
	var ids := []
	var b := _board()
	if b == null or a.stores == null:
		return ids
	var want := {}
	for e in StoresState.LOADOUTS[int(o.loadout)]:
		want[a.stores.hardpoint_index(e[0])] = StringName(e[1])
	var open := b.open_jobs(a).filter(func(j): return j is LoadOrdnanceJob)
	var prio := GroundCrewBrain.Priority.AI_AIRCRAFT * 10 + 5
	var d := _dispatch_for(a.nation_id)
	if d != null:
		prio = d.priority_for(a) + 5
	for i in a.stores.slots.size():
		var have: OrdnanceDef = a.stores.slots[i]
		var need: StringName = want.get(i, &"")
		var hp_name := a.stores.hardpoint_names[i]
		if open.any(func(j): return j.hardpoint == hp_name):
			continue
		if have != null and have.id != need:
			ids.append(_add(b, a, hp_name, have.id, true, prio))
		elif have == null and need != &"":
			ids.append(_add(b, a, hp_name, need, false, prio))
	ids = ids.filter(func(x): return x > 0)
	var gun: StringName = o.get("gun", &"")
	if gun != &"" and a.weapons != null and a.weapons.weapon_of_group() != WeaponCatalog.weapon(gun):
		WeaponCatalog.equip(a, gun)
	if not ids.is_empty() and not _announced.has(a.entity_id):
		_announced[a.entity_id] = true
		if d != null:
			d.report("%s wird %s ausgerüstet" % [d._name_of(a), StoresState.LOADOUT_NAMES[int(o.loadout)]], null, &"ammo")
	if ids.is_empty() and o.preorder and is_loaded(a, int(o.loadout)):
		# Vorbestellung erfüllt -> gilt weiter als feste Ausrüstung
		o.preorder = false
	return ids


func _add(b: JobBoard, a: Aircraft, hp_name: String, ord: StringName, unload: bool, prio: int) -> int:
	var j := LoadOrdnanceJob.new()
	j.target = a
	j.hardpoint = hp_name
	j.ordnance = ord
	j.unload = unload
	j.store = source_for(a, ord)
	j.priority = prio
	j.reserved = false
	var id := b.add_job(j)
	if id > 0 and not GroundEvents.bus().job_done.is_connected(_on_job_done):
		GroundEvents.bus().job_done.connect(_on_job_done)
	return id


## Trägt die Maschine genau die Ausrüstung?
static func is_loaded(a: Aircraft, loadout: int) -> bool:
	var want := {}
	for e in StoresState.LOADOUTS[loadout]:
		want[a.stores.hardpoint_index(e[0])] = StringName(e[1])
	for i in a.stores.slots.size():
		var have: OrdnanceDef = a.stores.slots[i]
		var need: StringName = want.get(i, &"")
		if (have == null) != (need == &"") or (have != null and have.id != need):
			return false
	return true


func _on_job_done(job_id: int, target: Node) -> void:
	var b := _board()
	var j: GroundJob = b.get_job(job_id) if b != null else null
	if not j is LoadOrdnanceJob or not target is Aircraft:
		return
	var a := target as Aircraft
	var o: Dictionary = orders.get(a.entity_id, {})
	if o.is_empty() or not is_loaded(a, int(o.loadout)):
		return
	var d := _dispatch_for(a.nation_id)
	if d != null:
		var dud := false
		for i in a.stores.slots.size():
			if a.stores.slots[i] != null and a.stores.armed[i] == 0:
				dud = true
		d.report("Bomben an %s eingehängt%s" % [d._name_of(a), " – Zünder fehlt!" if dud else ""], null, &"ammo")


## [aircraft_id, loadout, preorder, gun-hash …] aufsteigend.
func to_array() -> Array:
	var a := []
	var ids := orders.keys()
	ids.sort()
	for id in ids:
		var o: Dictionary = orders[id]
		a.append_array([id, o.loadout, 1 if o.preorder else 0, String(o.gun)])
	return a
