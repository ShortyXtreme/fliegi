class_name FieldBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket R3): Platzleitung-KI: Reparatur nach Kriegskraft-Gewicht, Behelf bei Brücken, Neubau an Bauplätzen nach Treffern (Flak), Alarmstart nach der zweiten Postenmeldung, Vektor-Funkspruch.
##
## R3: (1) beschädigte/zerstörte eigene Gebäude ohne Auftrag in fester Reihenfolge nach Gewicht
## einreihen (zerstörte Brücke: erst Behelfsbrücke an der Furt, dann Wiederaufbau); (2) Flak-Wunsch
## des Staffelplaners (RequestBus &"flak_wish") annehmen und eine Flak-Stellung am nächsten freien
## Bauplatz bauen; (3) Alarmstart, sobald ein feindlicher Verband zum zweiten Mal gemeldet wurde und
## ≤ 15 km vor einem eigenen Platz/Werk steht (Sperre 5 min).

const ALARM_RANGE_M := 15000.0
const ALARM_COOLDOWN_S := 300.0

var _last_alarm_s := -1.0e9
## Plot-Id -> Anzahl Meldungen (zweite Meldung löst Alarm aus).
var _plot_seen := {}
var _flak_wishes: Array = []
var _connected := false


func _init() -> void:
	role = RoleService.Role.FIELD


func think(now_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ne := view.own()
	if ne == null:
		return out
	policy = RoleService.current.policy(nation_id, role) if RoleService.current != null else policy
	_connect()
	if not BrainPreview.active(self):
		_answer_requests()
	var bs := BuildService.current
	if bs != null:
		out.append_array(_repairs(ne, bs))
		out.append_array(_flak(ne, bs))
	var a := _alarm(ne, now_s)
	if not a.is_empty():
		out.append(a)
	return out


func _connect() -> void:
	if _connected:
		return
	_connected = true
	EconomyEvents.bus().plot_report.connect(func(n: int, id: int):
		if n == nation_id:
			_plot_seen[id] = int(_plot_seen.get(id, 0)) + 1)


func _repairs(ne: NationEconomy, bs: BuildService) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var queued := {}
	for o in bs.queue_of(nation_id):
		queued[o.target_id] = true
		if o.site_id != &"":
			queued[o.site_id] = true
	var cands := []
	for s in ne.structures:
		if s.def == null or s.state == Structure.State.INTACT or queued.has(s.id):
			continue
		cands.append([-s.def.war_power_weight, s.id, s])
	cands.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for c in cands:
		var s: Structure = c[2]
		if s.def.category == StructureDef.Category.BRIDGE and s.state == Structure.State.DESTROYED and Economy.current != null:
			var ford := _ford_for(s)
			if ford != &"" and not queued.has(ford) and Economy.current.structure_at(ford) == null:
				out.append(RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.MAKESHIFT_BRIDGE, site_id = ford}}))
		var k := BuildOrder.Kind.REBUILD if s.state == Structure.State.DESTROYED else BuildOrder.Kind.REPAIR
		if policy == RoleService.Policy.AGGRESSIVE and s.state == Structure.State.DESTROYED:
			k = BuildOrder.Kind.MAKESHIFT
		out.append(RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = k, target_id = s.id}}))
	return out


func _ford_for(bridge: Structure) -> StringName:
	var best: StringName = &""
	var bd := INF
	for site in Economy.current.sites_of(&"ford", nation_id):
		var d := (site.pos as Vector3).distance_to(bridge.position)
		if d < bd:
			bd = d
			best = StringName(site.id)
	return best


func _answer_requests() -> void:
	var bus := RequestBus.current
	if bus == null:
		return
	for r in bus.open_for(nation_id, role):
		if r.kind == &"flak_wish":
			_flak_wishes.append(r.payload.duplicate())
		bus.answer(r.id, &"accept", 0)


func _flak(ne: NationEconomy, bs: BuildService) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _flak_wishes.is_empty() or Economy.current == null:
		return out
	var w: Dictionary = _flak_wishes.front() if BrainPreview.active(self) else _flak_wishes.pop_front()
	var pos: Vector3 = w.get("pos", Vector3.ZERO)
	var taken := {}
	for o in bs.queue_of(nation_id):
		taken[o.site_id] = true
	var best: StringName = &""
	var bd := INF
	for site in Economy.current.sites_of(&"build_slot", nation_id):
		var sid := StringName(site.id)
		if taken.has(sid) or Economy.current.structure_at(sid) != null:
			continue
		var d := (site.pos as Vector3).distance_to(pos)
		if d < bd:
			bd = d
			best = sid
	if best != &"":
		out.append(RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.NEW_BUILD, site_id = best, def_id = &"flak_position"}}))
	return out


func _alarm(ne: NationEconomy, now_s: float) -> Dictionary:
	if now_s - _last_alarm_s < ALARM_COOLDOWN_S:
		return {}
	for p in view.plots():
		if p.owner_nation == nation_id or int(_plot_seen.get(p.id, 0)) < 2:
			continue
		for s in ne.structures:
			if s.def != null and s.def.war_power_weight >= 1.0 and Vector2(s.position.x - p.position.x,
					s.position.z - p.position.z).length() <= ALARM_RANGE_M:
				if not BrainPreview.active(self):
					_last_alarm_s = now_s
				return RoleCommand.make(RoleCommand.ALARM_START, {count = clampi(p.count_max, 1, 4)})
	return {}


func reason_for(cmd: Dictionary) -> String:
	match StringName(cmd.get("kind", &"")):
		RoleCommand.QUEUE_BUILD:
			return "Schaden beheben (nach Gewicht)"
		RoleCommand.ALARM_START:
			return "Feindverband zum zweiten Mal gemeldet"
	return ""
