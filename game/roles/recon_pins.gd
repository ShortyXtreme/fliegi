class_name ReconPins
extends Node
## Gefechtsstand (docs/arbeitsplaetze_konzept.md „Aufklärung steckt“): Welche bestätigten Feindziele stecken auf dem
## Lagetisch? Das Wissen der Nation (IntelService/Intel) bleibt die einzige Quelle – KI-Rollen, Kniekarte, Funk und
## Briefing lesen es unverändert. Nur die DARSTELLUNG am Lagetisch (TableFigures, Strategiekarte) zeigt ein Feindziel
## erst, wenn es gesteckt ist:
##  * Rolleninhaber Aufklärung steckt am Arbeitsplatz „Auswertung“ (RoleCommand.PIN_TARGET über RoleService.submit).
##  * Führt die KI die Aufklärung (frei oder Inhaber fliegt), steckt der Melder nach MELDER_DELAY_S selbst (Peer 0).
##  * Startwissen (Quelle START) steckt von Anfang an.
## Server-autoritativ, deterministisch (nur SimClock-Zeit, Ids aufsteigend). Läuft im SimClock (COMMANDS, Id 13).

const MELDER_DELAY_S := 60.0

static var current: ReconPins = null

## [nation] -> {entity_id: gesteckt_s}
var _pinned: Array = []
## [nation] -> {entity_id: seit_s (bestätigt, noch nicht gesteckt)}
var _waiting: Array = []
## Melder-Befehle, die schon eingereicht sind (nicht doppelt einreichen): [nation] -> {id: true}
var _sent: Array = []
## false = alles Wissen steckt sofort (Rückfall, alte Tests).
var active := true


func _init() -> void:
	for n in Nations.COUNT:
		_pinned.append({})
		_waiting.append({})
		_sent.append({})


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Handler anmelden (RoleCommand.PIN_TARGET) und im SimClock laufen.
func setup(rs: RoleService, clock: SimClock = null) -> void:
	if rs != null:
		rs.register_handler(RoleCommand.PIN_TARGET, _on_pin_cmd)
	if clock != null:
		clock.register(SimClock.Phase.COMMANDS, Nations.NONE, 13, tick)


func _intel(n: int) -> Intel:
	return IntelService.current.intel(n) if IntelService.current != null else null


## Bestätigte Feindziele der Nation (aufsteigende Id) – Grundlage, nicht Darstellung.
func confirmed(n: int) -> Array:
	var out: Array = []
	var it := _intel(n)
	if it == null:
		return out
	for id in it.known_ids(Nations.NONE, -1):
		var r := it.record(id)
		if r != null and r.owner_nation != n and Nations.is_hostile(n, r.owner_nation):
			out.append(int(id))
	return out


func is_pinned(n: int, id: int) -> bool:
	if not active:
		return true
	return Nations.is_valid(n) and (_pinned[n] as Dictionary).has(id)


func pinned_ids(n: int) -> Array:
	var out: Array = (_pinned[n] as Dictionary).keys() if Nations.is_valid(n) else []
	out.sort()
	return out


## Bestätigt, aber noch nicht gesteckt (aufsteigend).
func pending(n: int) -> Array:
	var out: Array = []
	for id in confirmed(n):
		if not is_pinned(n, id):
			out.append(id)
	return out


## Wie lange wartet die Meldung schon auf das Stecken (s, 0 = unbekannt).
func waiting_s(n: int, id: int, now_s: float) -> float:
	return now_s - float((_waiting[n] as Dictionary).get(id, now_s)) if Nations.is_valid(n) else 0.0


## Nur die gesteckten Feindziele einer Liste (Darstellung am Lagetisch).
func filter_records(n: int, records: Array) -> Array:
	if not active:
		return records
	return records.filter(func(r) -> bool: return is_pinned(n, int(r.entity_id)))


## Sofort stecken (Server, Handler/Melder). Nur bestätigte Ziele.
func pin_now(n: int, id: int) -> bool:
	if not Authority.is_server() or not Nations.is_valid(n):
		return false
	var it := _intel(n)
	if it == null or not it.knows(id) or (_pinned[n] as Dictionary).has(id):
		return false
	(_pinned[n] as Dictionary)[id] = SimClock.now_s()
	(_waiting[n] as Dictionary).erase(id)
	(_sent[n] as Dictionary).erase(id)
	return true


func _on_pin_cmd(n: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	if bool(cmd.get("all", false)):
		var any := false
		for id in pending(n):
			any = pin_now(n, id) or any
		return any
	return pin_now(n, int(cmd.get("target_id", 0)))


## SimClock-Schritt: Wartezeiten führen, Startwissen stecken, Melder-KI, vergessene Ziele abziehen.
func tick(_step := 0) -> void:
	if not Authority.is_server():
		return
	var now := SimClock.now_s()
	var rs := RoleService.current
	for n in Nations.COUNT:
		var it := _intel(n)
		if it == null:
			continue
		var pins: Dictionary = _pinned[n]
		for id in pins.keys():
			if not it.knows(id):
				pins.erase(id)        # Kolonne vergessen: Nadel zieht der Melder ab
		var wait: Dictionary = _waiting[n]
		for id in wait.keys():
			if not it.knows(id):
				wait.erase(id)
		for id in (_sent[n] as Dictionary).keys():
			if not it.knows(id):
				(_sent[n] as Dictionary).erase(id)
		var melder := rs == null or rs.ai_drives(n, RoleService.Role.RECON)
		for id in pending(n):
			var r := it.record(id)
			if r != null and r.source == IntelService.Source.START:
				pin_now(n, id)
				continue
			if not wait.has(id):
				wait[id] = now
			if melder and now - float(wait[id]) >= MELDER_DELAY_S and not (_sent[n] as Dictionary).has(id):
				if rs == null:
					pin_now(n, id)
				elif rs.submit(0, n, RoleService.Role.RECON, RoleCommand.make(RoleCommand.PIN_TARGET, {target_id = id})) == RoleService.Result.OK:
					(_sent[n] as Dictionary)[id] = true


func to_array() -> Array:
	var out: Array = []
	for n in Nations.COUNT:
		out.append([pinned_ids(n), (_waiting[n] as Dictionary).duplicate()])
	return out
