class_name RoleDesk
extends Node
## M4 (Strang R, Paket R2): Führungsstand je Nation – alles, was Rollen über die Befehle hinaus
## brauchen und RoleService (eingefroren) nicht hält:
##  * Handler der R-Befehle (Vertrag §3.9): SET_FOCUS/CLEAR_FOCUS (max. 2 Schwerpunkte, Verlegen
##    90 s gesperrt), ORDER_MAJOR_RAID (3 Befehlspunkte, nur bekannte Ziele), POST_BOUNTY (0/25/50 %),
##    ACCEPT_BRIEFING (Lagebesprechung: 3 Vorschläge alle 8–10 min), REQUEST_ESCORT, ALARM_START,
##    VECTOR (Funkspruch an einen Jäger), UNDO (30 s), STATUS.
##  * Befehlspunkte (K2): +1 alle 3 min, +1 je erfülltes Schwerpunktziel, max. 5; Großangriff 3,
##    Notreparatur 2, Sonderkonvoi 2 – die Kosten zieht install() vor den W-Handlern ab.
##  * Rückgängig (30 s) für RoleCommand.UNDOABLE: install() hüllt die Handler ein, merkt den Zustand
##    vor dem Befehl und stellt ihn bei UNDO {command_seq} wieder her (nur derselbe Peer bzw. die KI).
##  * Übergabezettel beim Einsteigen (begin_flight) und Bericht nach der Landung (end_flight).
##  * ServiceRecord je Nation (Dienstbilanz, Kettenkredit über Convoy.ordered_by_*).
## Läuft im SimClock (Phase COMMANDS, Id 10 – nach RoleService.drain und RequestBus.tick).
## Nur der Server ändert; alle Änderungen laufen über RoleService.submit -> Handler.
## Anlegen: create(parent, clock, rs) – NACH Economy/ConvoyService/BuildService.register_handlers.

const FOCUS_SLOTS := 2
const FOCUS_LOCK_S := 90.0
const CP_MAX := 5
const CP_START := 2
const CP_EVERY_S := 180.0
const CP_COST := {&"order_major_raid": 3, &"order_emergency_repair": 2, &"order_special_convoy": 2}
const BOUNTIES := [0, 25, 50]
const BRIEFING_EVERY_S := Vector2(480.0, 600.0)
## Großangriff: so lange gilt der Befehl für den Staffelplaner (5 min alle KI-Staffeln aufs Ziel).
const RAID_ORDER_S := 300.0
## Schwerpunkt gilt als erfüllt, wenn das Ziel (laut eigenem Wissen) zerstört ist.

signal alarm_ordered(nation: int, count: int)
signal vector_ordered(nation: int, aircraft_id: int, plot_id: int)
signal briefing_ready(nation: int)
signal focus_changed(nation: int)

static var current: RoleDesk = null


## Führungsstand einer Nation.
class NationDesk:
	var nation_id := 0
	## Schwerpunkte: [{target_id, pos: Vector3, set_s, met: bool}] bzw. {} je Slot.
	var focus: Array = [{}, {}]
	var command_points := CP_START
	var cp_timer_s := 0.0
	## Ziel-Id -> Kopfgeld in %.
	var bounties := {}
	## Großangriff-Befehle [{target_id, until_s, peer}] (Staffelplaner liest).
	var raids: Array = []
	## Alarmstart-Wünsche [{count, t, peer}] (Staffelplaner bzw. Integration liest und leert).
	var alarms: Array = []
	var vectors: Array = []
	## Lagebesprechung: [{cmd, title, effect_pct, risk, aircraft, reason}] (3 Stück) und wann die nächste kommt.
	var briefing: Array = []
	var briefing_s := 0.0
	var next_briefing_s := 0.0
	var record: ServiceRecord
	## M4.8 (Teil B Punkt 3, Flak-Fernsprecher der Platzleitung): 0 = Feuer frei, 1 = Feuer halten, 2 = nur Sektoren
	## (Bitmaske N=1 O=2 S=4 W=8, Richtung vom Geschütz zum Ziel).
	var flak_mode := 0
	var flak_sectors := 15

	func to_array() -> Array:
		var f := []
		for x in focus:
			f.append([int(x.get("target_id", 0)), (x.get("pos", Vector3.ZERO) as Vector3).x,
				(x.get("pos", Vector3.ZERO) as Vector3).z, float(x.get("set_s", -1.0)), 1 if x.get("met", false) else 0]
				if not x.is_empty() else [])
		return [nation_id, f, command_points, cp_timer_s, bounties.duplicate(), raids.duplicate(true),
			next_briefing_s, flak_mode, flak_sectors]


var desks: Array[NationDesk] = []
var _rs: RoleService = null
## Rückgängig: [{seq, nation, role, peer, t, kind, restore: Callable}] (älteste zuerst).
var _undo: Array = []
var _pending_undo := {}
## Peer -> {since_s, policy} während er fliegt.
var _flights := {}
## M4.8: Peer -> {since_s, landed_s, lines} (letzter Bericht nach der Landung).
var last_reports := {}
var _rng: RandomNumberGenerator


func _init() -> void:
	_rng = SimRng.make(&"role_desk", Nations.NONE)
	for n in Nations.COUNT:
		var d := NationDesk.new()
		d.nation_id = n
		d.record = ServiceRecord.new()
		d.record.nation_id = n
		d.next_briefing_s = _rng.randf_range(BRIEFING_EVERY_S.x, BRIEFING_EVERY_S.y) * 0.25
		desks.append(d)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Anlege-Funktion für die Integration: Knoten unter parent, Handler anmelden, SimClock (COMMANDS, Id 10).
static func create(parent: Node, clock: SimClock, rs: RoleService) -> RoleDesk:
	var d := RoleDesk.new()
	d.name = "RoleDesk"
	parent.add_child(d)
	d.install(rs)
	if clock != null:
		clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 10, d.tick)
	return d


func desk(nation: int) -> NationDesk:
	return desks[nation] if nation >= 0 and nation < desks.size() else null


# --- Anmelden --------------------------------------------------------------------------------

## R-Handler anmelden, W-Handler für Befehlspunkte und Rückgängig einhüllen.
func install(rs: RoleService) -> void:
	_rs = rs
	if rs == null:
		return
	rs.register_handler(RoleCommand.SET_FOCUS, _cmd_set_focus)
	rs.register_handler(RoleCommand.CLEAR_FOCUS, _cmd_clear_focus)
	rs.register_handler(RoleCommand.ORDER_MAJOR_RAID, _cmd_major_raid)
	rs.register_handler(RoleCommand.POST_BOUNTY, _cmd_bounty)
	rs.register_handler(RoleCommand.ACCEPT_BRIEFING, _cmd_briefing)
	rs.register_handler(RoleCommand.REQUEST_ESCORT, _cmd_escort)
	rs.register_handler(RoleCommand.ALARM_START, _cmd_alarm)
	rs.register_handler(RoleCommand.VECTOR, _cmd_vector)
	rs.register_handler(RoleCommand.SET_FLAK, _cmd_flak)
	rs.register_handler(RoleCommand.UNDO, _cmd_undo)
	rs.register_handler(RoleCommand.STATUS, _cmd_status)
	# Befehlspunkte vor den W-Handlern (RoleService.wrap_handler, Integration §10 R2)
	for kind in [RoleCommand.ORDER_EMERGENCY_REPAIR, RoleCommand.ORDER_SPECIAL_CONVOY]:
		rs.wrap_handler(kind, _cp_wrapper.bind(kind))
	# Rückgängig: Zustand vor dem Befehl merken
	for kind in RoleCommand.UNDOABLE:
		rs.wrap_handler(kind, _undo_wrapper.bind(kind))
	if not rs.command_applied.is_connected(_on_applied):
		rs.command_applied.connect(_on_applied)
	_connect_bus()


## Dienstbilanz aus dem Ereignisbus (Kettenkredit: wer die Kolonne geschickt hat).
func _connect_bus() -> void:
	var bus := EconomyEvents.bus()
	if not bus.convoy_event.is_connected(_on_convoy):
		bus.convoy_event.connect(_on_convoy)
		bus.crew_event.connect(_on_crew)
		bus.entity_discovered.connect(_on_discovered)
		bus.role_command.connect(_on_role_command)


func _on_role_command(nation: int, role: int, _peer: int, kind: StringName) -> void:
	if desk(nation) != null and (kind == RoleCommand.SET_LOADOUT or kind == RoleCommand.PREORDER):
		desk(nation).record.add(role, &"loadouts")


func _on_convoy(id: int, kind: StringName) -> void:
	var c: Convoy = ConvoyService.current.get_convoy(id) if ConvoyService.current != null else null
	if c == null or desk(c.nation_id) == null:
		return
	var role := c.ordered_by_role if c.ordered_by_peer != 0 or c.ordered_by_role != 0 else RoleService.Role.SUPPLY
	if kind == &"unloaded" and c.kind == Convoy.Kind.TRUCKS:
		desk(c.nation_id).record.add(role, &"deliveries")
	elif kind == &"lost":
		desk(c.nation_id).record.add(RoleService.Role.SUPPLY, &"convoys_lost")


func _on_crew(_crew_id: int, kind: StringName, target_id: int) -> void:
	if kind != &"done" or Economy.current == null:
		return
	var s := Economy.current.structure(target_id)
	if s != null and desk(s.nation_id) != null:
		desk(s.nation_id).record.add(RoleService.Role.FIELD, &"repairs")


func _on_discovered(nation: int, _id: int, _source: int) -> void:
	if desk(nation) != null:
		desk(nation).record.add(RoleService.Role.RECON, &"discoveries")


## Angemeldeter Handler einer Befehlsart (RoleService.handler_of).
func _handler_of(kind: StringName) -> Callable:
	return _rs.handler_of(kind) if _rs != null else Callable()


static func _call(inner: Callable, nation: int, role: int, peer: int, cmd: Dictionary) -> bool:
	return inner.is_valid() and bool(inner.call(nation, role, peer, cmd))


func _cp_wrapper(nation: int, role: int, peer: int, cmd: Dictionary, inner: Callable, kind: StringName) -> bool:
	var d := desk(nation)
	var cost := int(CP_COST.get(kind, 0))
	if d == null or d.command_points < cost:
		return false
	if not _call(inner, nation, role, peer, cmd):
		return false
	d.command_points -= cost
	d.record.add(role, &"command_points", cost)
	return true


# --- Schritt ---------------------------------------------------------------------------------

## SimClock Phase COMMANDS (nach drain): Befehlspunkte, Schwerpunkt erfüllt, Lagebesprechung, Fristen.
func tick(step_index: int) -> void:
	if not Authority.is_server():
		return
	var now := float(step_index)
	for d in desks:
		d.cp_timer_s += 1.0
		if d.cp_timer_s >= CP_EVERY_S:
			d.cp_timer_s = 0.0
			d.command_points = mini(d.command_points + 1, CP_MAX)
		_check_focus(d, now)
		var keep: Array = []
		for r in d.raids:
			if now < float(r.until_s):
				keep.append(r)
		d.raids = keep
		if now >= d.next_briefing_s:
			make_briefing(d.nation_id, now)
		if step_index % int(ServiceRecord.HIGHLIGHT_EVERY_S) == 0:
			for r in RoleService.Role.size():
				d.record.highlight(r, now)
	var keep_u: Array = []
	for u in _undo:
		if now - float(u.t) <= RoleCommand.UNDO_WINDOW_S:
			keep_u.append(u)
	_undo = keep_u


## Schwerpunktziel laut eigenem Wissen zerstört -> +1 Befehlspunkt (einmal).
func _check_focus(d: NationDesk, now: float) -> void:
	var i := _intel(d.nation_id)
	if i == null:
		return
	for f in d.focus:
		if f.is_empty() or f.get("met", false) or int(f.get("target_id", 0)) == 0:
			continue
		var r := i.record(int(f.target_id))
		if r != null and r.state == Structure.State.DESTROYED:
			f.met = true
			d.command_points = mini(d.command_points + 1, CP_MAX)
			d.record.add(RoleService.Role.COMMAND, &"focus_met")
			d.record.note(now, RoleService.Role.COMMAND, "Schwerpunkt erfüllt: %s" % Knowledge.target_name(r))


func _intel(nation: int) -> Intel:
	return IntelService.current.intel(nation) if IntelService.current != null else null


# --- Lagebesprechung ---------------------------------------------------------------------------

## 3 Vorschläge aus dem Wissen der Nation (NationView): Wirkung in Kriegskraft-%, Risiko, Maschinen.
func make_briefing(nation: int, now: float) -> Array:
	var d := desk(nation)
	if d == null:
		return []
	d.briefing = Briefing.options(NationView.new(nation), d.command_points, now)
	d.briefing_s = now
	d.next_briefing_s = now + _rng.randf_range(BRIEFING_EVERY_S.x, BRIEFING_EVERY_S.y)
	briefing_ready.emit(nation)
	return d.briefing


# --- Handler (Einsatzleiter) -------------------------------------------------------------------

func _cmd_set_focus(nation: int, role: int, _peer: int, cmd: Dictionary) -> bool:
	var d := desk(nation)
	var slot := int(cmd.get("slot", 0))
	if d == null or slot < 0 or slot >= FOCUS_SLOTS:
		return false
	var now := SimClock.now_s()
	var old: Dictionary = d.focus[slot]
	if not old.is_empty() and now - float(old.get("set_s", -1.0e9)) < FOCUS_LOCK_S:
		return false
	var tid := int(cmd.get("target_id", 0))
	var pos: Vector3 = cmd.get("pos", Vector3.INF)
	if tid != 0:
		var view := NationView.new(nation)
		if not view.can_target(tid):
			return false
		pos = view.intel().record(tid).position
	elif pos == Vector3.INF:
		return false
	d.focus[slot] = {target_id = tid, pos = pos, set_s = now, met = false}
	d.record.add(role, &"focus_set")
	focus_changed.emit(nation)
	return true


func _cmd_clear_focus(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var d := desk(nation)
	var slot := int(cmd.get("slot", 0))
	if d == null or slot < 0 or slot >= FOCUS_SLOTS or (d.focus[slot] as Dictionary).is_empty():
		return false
	d.focus[slot] = {}
	focus_changed.emit(nation)
	return true


func _cmd_major_raid(nation: int, role: int, peer: int, cmd: Dictionary) -> bool:
	var d := desk(nation)
	var tid := int(cmd.get("target_id", 0))
	if d == null or d.command_points < 3 or not NationView.new(nation).can_target(tid):
		return false
	d.command_points -= 3
	d.raids.append({target_id = tid, until_s = SimClock.now_s() + RAID_ORDER_S, peer = peer})
	d.record.add(role, &"major_raids")
	return true


func _cmd_bounty(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var d := desk(nation)
	var tid := int(cmd.get("target_id", 0))
	var bonus := int(cmd.get("bonus", 0))
	if d == null or not BOUNTIES.has(bonus) or not NationView.new(nation).can_target(tid):
		return false
	if bonus == 0:
		d.bounties.erase(tid)
	else:
		d.bounties[tid] = bonus
	return true


## Vorschlag der Lagebesprechung annehmen: dessen Befehl sofort ausführen (gleicher Handler).
func _cmd_briefing(nation: int, role: int, peer: int, cmd: Dictionary) -> bool:
	var d := desk(nation)
	var opt := int(cmd.get("option", -1))
	if d == null or opt < 0 or opt >= d.briefing.size():
		return false
	var c: Dictionary = d.briefing[opt].cmd
	var h := _handler_of(StringName(c.get("kind", &"")))
	if not _call(h, nation, role, peer, c):
		return false
	d.briefing = []
	d.record.add(role, &"briefings_accepted")
	return true


# --- Handler (Nachschub, Platzleitung, alle) ---------------------------------------------------

## Begleitschutz für eine eigene Kolonne beim Einsatzleiter anfragen (RequestBus, 120 s Frist).
func _cmd_escort(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var cs := ConvoyService.current
	var c: Convoy = cs.get_convoy(int(cmd.get("convoy_id", 0))) if cs != null else null
	if c == null or c.nation_id != nation or RequestBus.current == null:
		return false
	c.escort_request = RequestBus.current.post(nation, RoleService.Role.SUPPLY, RoleService.Role.COMMAND, &"escort",
		{convoy_id = c.id}, 120.0, 0, &"accept")
	return c.escort_request != 0


func _cmd_alarm(nation: int, role: int, peer: int, cmd: Dictionary) -> bool:
	var d := desk(nation)
	var n := clampi(int(cmd.get("count", 2)), 1, 6)
	if d == null:
		return false
	d.alarms.append({count = n, t = SimClock.now_s(), peer = peer})
	d.record.add(role, &"alarms")
	alarm_ordered.emit(nation, n)
	if RadioReports.current != null:
		RadioReports.current.post(nation, 7, &"alarm_start", {count = n}, 2)
	return true


## M4.8: Flak-Fernsprecher – Feuerfreigabe und Sektoren (FlakGun fragt flak_allows).
const FLAK_MODES := ["Feuer frei", "Feuer halten", "nur Sektoren"]
const SECTOR_NAMES := ["Nord", "Ost", "Süd", "West"]


func _cmd_flak(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var d := desk(nation)
	var m := int(cmd.get("mode", d.flak_mode if d != null else 0))
	if d == null or m < 0 or m > 2:
		return false
	d.flak_mode = m
	d.flak_sectors = clampi(int(cmd.get("sectors", d.flak_sectors)), 0, 15)
	if RadioReports.current != null:
		RadioReports.current.post(nation, 7, &"flak_order", {mode = m, sectors = d.flak_sectors}, 1)
	return true


## Sektor-Bit (N=1, O=2, S=4, W=8) der Richtung von a nach b (−Z = Nord).
static func sector_bit(a: Vector3, b: Vector3) -> int:
	var brg := fposmod(rad_to_deg(atan2(b.x - a.x, -(b.z - a.z))), 360.0)
	return 1 << (int(floor(fposmod(brg + 45.0, 360.0) / 90.0)) % 4)


## Darf die Flak der Nation von gun auf ein Ziel bei target schießen? Ohne RoleDesk immer.
static func flak_allows(nation: int, gun: Vector3, target: Vector3) -> bool:
	var d: NationDesk = current.desk(nation) if current != null else null
	if d == null or d.flak_mode == 0:
		return true
	if d.flak_mode == 1:
		return false
	return (d.flak_sectors & sector_bit(gun, target)) != 0


## Vektor: grober Kurs zu einem Plot als Funkspruch an einen eigenen Jäger (V3 light, kein HUD-Pfeil).
func _cmd_vector(nation: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var d := desk(nation)
	var i := _intel(nation)
	var pid := int(cmd.get("plot_id", 0))
	var aid := int(cmd.get("aircraft_id", 0))
	if d == null or i == null:
		return false
	var plot: Plot = null
	for p in i.plots:
		if p.id == pid:
			plot = p
	if plot == null:
		return false
	d.vectors.append({aircraft_id = aid, plot_id = pid, t = SimClock.now_s()})
	vector_ordered.emit(nation, aid, pid)
	if RadioReports.current != null:
		var from := Briefing._home(NationView.new(nation))
		var t := ProjectileSystem.target_by_id(aid)
		if t != null and t.node is Node3D:
			from = WorldOrigin.to_abs((t.node as Node3D).global_position)
		var dv := plot.position - from
		RadioReports.current.post(nation, 7, &"vector", {aircraft_id = aid, plot_id = pid,
			band = plot.alt_band, count = plot.count_text(), bearing = fposmod(rad_to_deg(atan2(dv.x, -dv.z)), 360.0)}, 1)
	return true


func _cmd_status(nation: int, role: int, _peer: int, _cmd: Dictionary) -> bool:
	if RadioReports.current == null:
		return true
	var ch: int = {RoleService.Role.WORKSHOP: 5, RoleService.Role.SUPPLY: 6, RoleService.Role.FIELD: 7,
		RoleService.Role.COMMAND: 8}.get(role, 0)
	RadioReports.current.post(nation, ch, &"status", StatusReport.args_for(nation, role))
	return true


# --- Rückgängig --------------------------------------------------------------------------------

func _undo_wrapper(nation: int, role: int, peer: int, cmd: Dictionary, inner: Callable, kind: StringName) -> bool:
	var restore := _snapshot(nation, kind, cmd)
	var ok := _call(inner, nation, role, peer, cmd)
	if ok:
		var post := _post_snapshot(nation, kind, cmd, restore)
		_pending_undo = {nation = nation, role = role, peer = peer, t = SimClock.now_s(), kind = kind, restore = post}
	return ok


## command_applied folgt direkt auf den Handler-Aufruf: hier bekommt der Eintrag seine seq.
func _on_applied(seq: int, ok: bool) -> void:
	if ok and not _pending_undo.is_empty():
		var u := _pending_undo
		u.seq = seq
		_undo.append(u)
	_pending_undo = {}


## Zustand vor dem Befehl (Callable, das ihn wiederherstellt; ungültig = nicht rückgängig zu machen).
func _snapshot(nation: int, kind: StringName, cmd: Dictionary) -> Callable:
	var eco := Economy.current
	var bs := BuildService.current
	match kind:
		RoleCommand.SET_FOCUS, RoleCommand.CLEAR_FOCUS:
			var d := desk(nation)
			var slot := clampi(int(cmd.get("slot", 0)), 0, FOCUS_SLOTS - 1)
			var old: Dictionary = (d.focus[slot] as Dictionary).duplicate()
			return func() -> bool:
				d.focus[slot] = old
				focus_changed.emit(nation)
				return true
		RoleCommand.SET_MIN_STOCK:
			var ne := eco.nation(nation) if eco != null else null
			if ne == null:
				return Callable()
			var sid := int(cmd.get("store_id", 0))
			var g := StringName(cmd.get("good", &""))
			var had := (ne.min_stock.get(sid, {}) as Dictionary).has(g)
			var old_v := ne.min_stock_of(sid, g)
			return func() -> bool:
				if had:
					return ne.set_min_stock(sid, g, old_v)
				(ne.min_stock.get(sid, {}) as Dictionary).erase(g)
				return true
		RoleCommand.SET_STORE_PRIORITY:
			var ne2 := eco.nation(nation) if eco != null else null
			if ne2 == null:
				return Callable()
			var old_p := ne2.store_priority.duplicate()
			return func() -> bool: return ne2.set_store_priority(old_p)
		RoleCommand.REORDER_BUILD:
			if bs == null:
				return Callable()
			var ids := PackedInt64Array()
			for o in bs.queue_of(nation):
				ids.append(o.id)
			return func() -> bool: return bs.reorder(nation, ids)
		RoleCommand.CANCEL_BUILD:
			var o: BuildOrder = bs.get_order(nation, int(cmd.get("order_id", 0))) if bs != null else null
			if o == null:
				return Callable()
			var k := o.kind
			var tid := o.target_id
			var site := o.site_id
			var def := o.def_id
			var pos := bs.queue_of(nation).find(o)
			return func() -> bool:
				var o2 := BuildOrder.make(k, nation, tid, site, def)
				if bs.queue(nation, o2) == 0:
					return false
				var q: Array = bs.queue_of(nation)
				q.erase(o2)
				q.insert(mini(pos, q.size()), o2)
				return true
	return Callable()


## Nach dem Befehl (für Befehle, deren Ergebnis erst danach feststeht: neuer Auftrag, Kolonne).
func _post_snapshot(nation: int, kind: StringName, _cmd: Dictionary, pre: Callable) -> Callable:
	match kind:
		RoleCommand.QUEUE_BUILD:
			var bs := BuildService.current
			var q: Array = bs.queue_of(nation) if bs != null else []
			if q.is_empty():
				return Callable()
			var oid: int = q.back().id
			return func() -> bool:
				var o := bs.get_order(nation, oid)
				return o != null and o.state != BuildOrder.State.WORKING and o.state != BuildOrder.State.DONE \
					and bs.cancel(nation, oid)
		RoleCommand.DISPATCH_CONVOY:
			var cs := ConvoyService.current
			if cs == null:
				return Callable()
			var cid := 0
			for c in cs.convoys(nation):
				if c.kind == Convoy.Kind.TRUCKS and c.ordered_by_role == RoleService.Role.SUPPLY \
						and (c.state == Convoy.State.LOADING or c.leg == Convoy.Leg.APPROACH):
					cid = c.id
			if cid == 0:
				return Callable()
			return func() -> bool: return ConvoyCancel.cancel(cs, cid)
	return pre


## UNDO {command_seq}: nur innerhalb von 30 s, nur der Peer, der den Befehl gab (KI: Peer 0).
func _cmd_undo(nation: int, _role: int, peer: int, cmd: Dictionary) -> bool:
	var seq := int(cmd.get("command_seq", 0))
	for i in range(_undo.size() - 1, -1, -1):
		var u: Dictionary = _undo[i]
		if int(u.get("seq", -1)) != seq:
			continue
		if int(u.nation) != nation or int(u.peer) != peer \
				or SimClock.now_s() - float(u.t) > RoleCommand.UNDO_WINDOW_S:
			return false
		var r: Callable = u.restore
		_undo.remove_at(i)
		return r.is_valid() and bool(r.call())
	return false


## Rückgängig machbare Befehle eines Peers (Tafel: „Rückgängig“-Knopf): [{seq, kind, left_s}].
func undoable_for(nation: int, peer: int) -> Array:
	var out := []
	var now := SimClock.now_s()
	for u in _undo:
		if int(u.nation) == nation and int(u.peer) == peer and (u.restore as Callable).is_valid():
			out.append({seq = u.seq, kind = u.kind, left_s = RoleCommand.UNDO_WINDOW_S - (now - float(u.t))})
	return out


# --- Übergabezettel und Bericht nach der Landung ------------------------------------------------

## Spieler steigt ins Cockpit: Übergabezettel für alle seine Rollen, KI führt (Automatik).
func begin_flight(peer: int, policy: int) -> void:
	if not Authority.is_server() or _rs == null or peer <= 0:
		return
	_rs.handover(peer, policy)
	_rs.set_away(peer, true)
	_flights[peer] = {since_s = SimClock.now_s(), policy = policy}


## Nach der Landung: Spieler wieder am Boden. Rückgabe: Zeilen „was die KI getan hat“.
func end_flight(peer: int) -> PackedStringArray:
	var out := PackedStringArray()
	if _rs == null or not _flights.has(peer):
		return out
	var since := float(_flights[peer].since_s)
	_flights.erase(peer)
	_rs.set_away(peer, false)
	out = flight_report(peer, since)
	# M4.8 (Teil B Punkt 5): letzter Bericht nach der Landung je Peer – die Einsatztafel zeigt ihn als Formular.
	last_reports[peer] = {since_s = since, landed_s = SimClock.now_s(), lines = out.duplicate()}
	return out


## Was die KI seit since_s in den Rollen des Peers getan hat (aus dem Aktionsprotokoll).
func flight_report(peer: int, since_s: float) -> PackedStringArray:
	var out := PackedStringArray()
	if _rs == null:
		return out
	var mine := {}
	for n in Nations.COUNT:
		for r in RoleService.Role.size():
			if _rs.occupant(n, r) == peer:
				mine[n * 10 + r] = true
	var counts := {}
	var order: Array = []
	for e in _rs.action_log:
		if int(e.peer) != 0 or float(e.t) < since_s or not e.ok or not mine.has(int(e.nation) * 10 + int(e.role)):
			continue
		var key := "%d|%s" % [e.role, e.kind]
		if not counts.has(key):
			order.append([int(e.role), StringName(e.kind)])
		counts[key] = int(counts.get(key, 0)) + 1
	for k in order:
		var n: int = counts["%d|%s" % [k[0], k[1]]]
		out.append("KI %s: %s%s" % [RoleService.ROLE_NAMES[k[0]], CommandText.verb(k[1]), "" if n == 1 else " (%d×)" % n])
	if out.is_empty():
		out.append("KI: keine Änderungen in deinen Rollen")
	return out


func is_flying(peer: int) -> bool:
	return _flights.has(peer)


func to_array() -> Array:
	return desks.map(func(d: NationDesk) -> Array: return d.to_array())
