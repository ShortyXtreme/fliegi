class_name EconomyEvents
extends RefCounted
## M4 (Paket 0a, docs/m4_vertrag.md §2.2): Ereignis-Bus für Wirtschaft, Konvois, Bau, Forschung,
## Aufklärung, Rollen und Partie (wie GroundEvents/CombatEvents; Signaturen nur in der
## Integration ändern). Zugriff: EconomyEvents.bus().structure_state.connect(...).
## Gesendet wird nur auf dem Server. Parameter sind Ids (int) und StringNames, keine Nodes –
## so bleiben Log und Netz unabhängig von der Szene. Das Ereignis-Log zählt SimClock-Ticks
## (nicht Physik-Frames) und ist Grundlage des Wirtschafts-Log-Hashes (Abnahme 10).

## Konvoi-Ereignisse (convoy_event.kind).
const CONVOY_KINDS: Array[StringName] = [&"departed", &"arrived", &"rerouted", &"halted",
	&"resumed", &"attacked", &"truck_lost", &"lost", &"returning", &"unloaded"]
## Bautrupp-Ereignisse (crew_event.kind).
const CREW_KINDS: Array[StringName] = [&"queued", &"departed", &"arrived", &"started", &"done",
	&"blocked", &"lost", &"replaced"]
## Engpass-Gründe (production_stalled.reason): genau einer je Gebäude.
const STALL_REASONS: Array[StringName] = [&"ok", &"input_missing", &"output_full", &"damaged",
	&"destroyed", &"no_crew", &"research_idle"]
## Partieende-Gründe (match_ended.reason).
const END_REASONS: Array[StringName] = [&"capitulation", &"time_limit", &"abort"]

## Gemeinsames Schadensereignis an einem Bodenziel (nach Rüstklasse, ev.applied gesetzt).
signal damage_applied(ev: DamageEvent)
## Gebäude/Brücke/Flak hat HP verloren. attacker_id = entity_id oder 0.
signal structure_damaged(structure_id: int, amount: float, attacker_id: int)
## Zustandswechsel (Structure.State: INTACT, DAMAGED, DESTROYED).
signal structure_state(structure_id: int, old_state: int, new_state: int)
## Engpass eines Gebäudes hat sich geändert (reason aus STALL_REASONS).
signal production_stalled(structure_id: int, reason: StringName)
## Lagerbestand einer Nation hat sich spürbar geändert (store_id = Structure-Id des Lagers).
signal stock_changed(nation: int, store_id: int, good: StringName)
signal convoy_event(convoy_id: int, kind: StringName)
signal crew_event(crew_id: int, kind: StringName, target_id: int)
signal research_done(nation: int, node_id: StringName)
## Meilenstein „Übergang Tier II“ erreicht (PO-Antwort 8: Kriegskraft-Bonus + Meldung an alle).
signal tier_reached(nation: int, tier: int)
## Flugzeug-Kontingent: Bestand im Hangar einer Nation geändert (ready = startbereit).
signal aircraft_pool_changed(nation: int, ready: int, in_transit: int)
## Angriff angekündigt (Sammeln über dem eigenen Platz). target_hint = grobe Richtung/Ziel-Art.
signal raid_announced(nation: int, target_hint: StringName, eta_s: float)
## Postenmeldung bzw. Sichtmeldung über Flugzeuge (Intel.Plot.id).
signal plot_report(nation: int, plot_id: int)
## Nation hat ein Bodenziel entdeckt bzw. neue Zustandsinfo bekommen (Intel).
signal entity_discovered(nation: int, entity_id: int, source: int)
signal intel_updated(nation: int, entity_id: int, source: int)
signal war_power(nation: int, value: float)
## Rollen: Besetzung geändert (peer 0 = KI) und angenommene Befehle (Aktionsprotokoll).
signal role_changed(nation: int, role: int, peer: int)
signal role_command(nation: int, role: int, peer: int, kind: StringName)
signal request_posted(request_id: int)
signal request_answered(request_id: int, choice: StringName)
signal request_expired(request_id: int)
## Funkmeldung an eine Nation (RadioReport.id; Text erst beim Empfänger).
signal radio_report(nation: int, report_id: int)
signal match_ended(winner: int, reason: StringName)

static var _bus: EconomyEvents = null

var log_enabled := false
var event_log: PackedStringArray = []


static func bus() -> EconomyEvents:
	if _bus == null:
		_bus = EconomyEvents.new()
	return _bus


## Neuer Bus ohne Verbindungen (Testläufer vor jedem Test, Partie-Neustart).
static func reset() -> void:
	_bus = EconomyEvents.new()


func _init() -> void:
	# Methoden statt Lambdas: keine Referenz-Zyklen (Bus ist RefCounted, AppShutdown).
	damage_applied.connect(_on_damage)
	structure_damaged.connect(_rec_3.bind("sdmg"))
	structure_state.connect(_rec_3.bind("sstate"))
	production_stalled.connect(_rec_2.bind("stall"))
	stock_changed.connect(_rec_3.bind("stock"))
	convoy_event.connect(_rec_2.bind("convoy"))
	crew_event.connect(_rec_3.bind("crew"))
	research_done.connect(_rec_2.bind("research"))
	tier_reached.connect(_rec_2.bind("tier"))
	aircraft_pool_changed.connect(_rec_3.bind("pool"))
	raid_announced.connect(_rec_3.bind("raid"))
	plot_report.connect(_rec_2.bind("plot"))
	entity_discovered.connect(_rec_3.bind("disc"))
	intel_updated.connect(_rec_3.bind("intel"))
	war_power.connect(_rec_2.bind("wp"))
	role_changed.connect(_rec_3.bind("role"))
	role_command.connect(_rec_4.bind("cmd"))
	request_posted.connect(_rec_1.bind("req"))
	request_answered.connect(_rec_2.bind("ans"))
	request_expired.connect(_rec_1.bind("exp"))
	radio_report.connect(_rec_2.bind("radio"))
	match_ended.connect(_rec_2.bind("end"))


func _on_damage(ev: DamageEvent) -> void:
	_rec("dmg", [ev.log_line()])


func _rec_1(a, kind: String) -> void:
	_rec(kind, [a])


func _rec_2(a, b, kind: String) -> void:
	_rec(kind, [a, b])


func _rec_3(a, b, c, kind: String) -> void:
	_rec(kind, [a, b, c])


func _rec_4(a, b, c, d, kind: String) -> void:
	_rec(kind, [a, b, c, d])


func _rec(kind: String, args: Array) -> void:
	if not log_enabled:
		return
	var parts := PackedStringArray()
	for x in args:
		parts.append(str(snappedf(x, 0.01)) if x is float else str(x))
	event_log.append("%d:%s:%s" % [SimClock.now_tick(), kind, ",".join(parts)])


## Hash über das Ereignis-Log (leer = 0). Ticks sind SimClock-Ticks seit Partiebeginn.
func log_hash() -> int:
	if event_log.is_empty():
		return 0
	return "\n".join(event_log).hash()
