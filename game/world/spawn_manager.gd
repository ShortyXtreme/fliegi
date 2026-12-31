class_name SpawnManager
extends Node
## Neustart nach Verlust/Ausstieg/Landung (Paket 6, Agent B). Nur Server.
## game.gd registriert jedes Flugzeug einmal mit einer Respawn-Funktion:
##   spawn_manager.register(aircraft, controller, respawn_callable)
## Ablauf: Abschuss (CombatEvents.aircraft_destroyed), Ausstieg oder Flugende am Boden
## (DamageModel.grounded) -> nach MatchRules.respawn_delay (Simulationszeit) respawn_callable.
## Beim Neustart bleibt ein Wrack liegen, bis MatchRules.wreck_lifetime ab Absturz um ist.
## Pilot: überlebt (Bauchlandung, Ausstieg mit Fallschirm) -> gleicher PilotRecord,
## sonst neuer Pilot (Level 1, offene XP verloren).
##
## M3 Paket 10 (Strang C): Spawn am Boden. register_ground(aircraft, controller, layout)
## meldet ein Flugzeug mit Neustart auf einem freien Abstellplatz an (kein Spawn in der
## Luft). spawn_on_ground(aircraft, layout, kind) setzt es dorthin, mit ServiceState nach
## MatchRules (FIRST 50 %/voll, AFTER_LOSS 15 %/0, AFTER_LANDING Restzustand), und richtet
## bei KI (AIPilotBrain) die Flugplatz-Phasen ab PARKED ein.

signal respawned(aircraft: Node3D)
## Neustart geplant (für HUD: Countdown über time_to_respawn()).
signal respawn_scheduled(aircraft: Node3D, delay: float)

## aircraft -> {"controller", "respawn", "timer" (-1 = keiner), "down_since", "down_xf"}
var entries := {}
static var current: SpawnManager = null
## Erzeugte Wracks (noch lebend).
var wrecks: Array[Wreck] = []
## M3.5: Spieler – Neustart-Zeit läuft nicht, solange das abgeschossene Flugzeug noch fällt
## (Kamera folgt bis zum Aufschlag), höchstens IMPACT_WAIT_MAX s; nach dem Aufschlag noch
## mindestens IMPACT_HOLD s (Explosion sehen).
const IMPACT_WAIT_MAX := 45.0
const IMPACT_HOLD := 4.0
var _bus_connected := false
## M4 (Integration, Kontingent §3.3): vor jedem Neustart gefragt: func(aircraft) -> bool. false =
## keine Maschine frei (AircraftPool), neuer Versuch nach GATE_RETRY_S. Leer = immer (M3).
var spawn_gate: Callable = Callable()
## M4: Verlust gemeldet (Abschuss, Absturz, Bauchlandung, Ausstieg): func(aircraft). Einmal je Verlust.
var lost_hook: Callable = Callable()
const GATE_RETRY_S := 15.0
## Signal: Neustart verschoben (keine Maschine frei).
signal respawn_blocked(aircraft: Node3D)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	_connect_bus()


func _connect_bus() -> void:
	if _bus_connected:
		return
	_bus_connected = true
	var bus := CombatEvents.bus()
	bus.aircraft_destroyed.connect(_on_destroyed)
	bus.pilot_ejected.connect(func(a, _p): _schedule(a))


## delay (optional): Callable -> float, Ausfallzeit nur für dieses Flugzeug
## (Paket 14: KI 30–60 s); ohne gilt MatchRules.respawn_delay.
func register(aircraft: Node3D, controller: Controller, respawn: Callable,
		delay: Callable = Callable()) -> void:
	_connect_bus()
	entries[aircraft] = {"controller": controller, "respawn": respawn, "timer": -1.0,
		"down_since": -1.0, "down_xf": Transform3D.IDENTITY, "burning": false, "delay": delay,
		"wait_impact": false, "wait_t": 0.0}
	if aircraft.get("pilot") == null:
		_assign_pilot(aircraft, PilotRecord.new())
	var d = aircraft.get("damage")
	if d is DamageModel and not d.grounded.is_connected(_on_grounded):
		d.grounded.connect(_on_grounded.bind(aircraft))
		d.was_reset.connect(_on_reset.bind(aircraft))


## M3: Anmeldung mit Neustart am Boden (Abstellplatz von layout). Der erste Spawn
## (spawn_on_ground(..., FIRST)) ist Sache des Aufrufers; jeder Neustart danach läuft
## als AFTER_LOSS bzw. nach respawn_after_landing() als AFTER_LANDING.
func register_ground(aircraft: Node3D, controller: Controller, layout: AirfieldLayout,
		delay: Callable = Callable()) -> void:
	register(aircraft, controller, func(): spawn_on_ground(aircraft, layout, next_start_kind(aircraft)),
		delay)
	entries[aircraft]["layout"] = layout
	entries[aircraft]["kind"] = MatchRules.StartKind.AFTER_LOSS


## Startart für den nächsten Neustart dieses Flugzeugs.
func next_start_kind(aircraft: Node3D) -> int:
	if entries.has(aircraft):
		return int(entries[aircraft].get("kind", MatchRules.StartKind.AFTER_LOSS))
	return MatchRules.StartKind.AFTER_LOSS


## Neustart nach Landung am eigenen Platz (Restzustand bleibt), z. B. „neue Maschine“
## aus dem Menü oder Paket 14. Sofort, ohne Wrack.
func respawn_after_landing(aircraft: Node3D) -> void:
	if not entries.has(aircraft):
		return
	entries[aircraft]["kind"] = MatchRules.StartKind.AFTER_LANDING
	respawn_now(aircraft)
	entries[aircraft]["kind"] = MatchRules.StartKind.AFTER_LOSS


## Flugzeug auf einen Abstellplatz von layout setzen (spot < 0 = freien wählen).
## Rückgabe: Platzindex, -1 = kein Server/kein Platz.
func spawn_on_ground(aircraft: Node3D, layout: AirfieldLayout, kind: int, spot: int = -1) -> int:
	if not Authority.is_server() or layout == null or layout.parking_count() == 0:
		return -1
	var s := spot if spot >= 0 else free_spot(layout, aircraft)
	if s < 0:
		s = _least_crowded_spot(layout, aircraft)
	var xf := layout.parking_transform(s)
	if aircraft is Aircraft:
		# M4.9 (PO 25.12.): Partiestart und Neubau stehen in einer Halle des Platzes (HangarService), nach der Landung
		# (AFTER_LANDING) bleibt die Maschine draußen am Abstellplatz.
		var hs := HangarService.for_layout(layout)
		var in_hall := spot < 0 and kind != MatchRules.StartKind.AFTER_LANDING and hs != null and hs.enabled \
			and hs.place_in_hall(aircraft as Aircraft, ServiceState.for_start(kind))
		if not in_hall:
			(aircraft as Aircraft).place_on_ground(xf.origin, -xf.basis.z, false, ServiceState.for_start(kind))
		EngineControl.of(aircraft).cold()        # M3.5: am Abstellplatz steht der Motor
	var c = entries[aircraft]["controller"] if entries.has(aircraft) else null
	if c is AIPilotBrain:
		var br := c as AIPilotBrain
		if br.airfield == null:
			br.airfield = AirfieldPhases.new()
		br.airfield.setup(layout, RunwayControl.find_or_create(self, layout.airfield_index), s,
			AirfieldPhases.Phase.PARKED)
	return s


## Erster freier Abstellplatz (kein Flugzeug/Wrack näher als PARKING_CLEARANCE, nicht von
## einer heimkehrenden KI belegt). -1 = alle belegt.
const PARKING_CLEARANCE := 14.0
func free_spot(layout: AirfieldLayout, exclude: Node3D = null) -> int:
	for s in layout.parking_count():
		if spot_free(layout, s, exclude):
			return s
	return -1


## M4.9: Abstellplatz s frei (kein Flugzeug/Wrack näher als PARKING_CLEARANCE, keine heimkehrende KI, kein
## Schlepp-Auftrag dorthin)? M4.11 (S4): kein Tank-/Munitionswagen oder Schlepper näher als VEHICLE_CLEARANCE am
## Grundriss der Maschine auf dem Platz.
const VEHICLE_CLEARANCE := 2.0
func spot_free(layout: AirfieldLayout, s: int, exclude: Node3D = null) -> bool:
	var others := _ground_bodies(exclude)
	if s in AirfieldPhases.reserved_spots(layout, exclude):
		return false
	var hs := HangarService.for_layout(layout)
	if hs != null and hs.reserved.has(s) and hs.reserved[s] != exclude:
		return false
	var xf := layout.parking_transform(s)
	var p := xf.origin
	for o in others:
		if Vector2(o.x - p.x, o.z - p.z).length() < PARKING_CLEARANCE:
			return false
	if HangarGeometry.aircraft_vehicle_hit(p, -xf.basis.z, HangarGeometry.vehicle_rects([exclude]), VEHICLE_CLEARANCE):
		return false
	return true


func _least_crowded_spot(layout: AirfieldLayout, exclude: Node3D) -> int:
	var others := _ground_bodies(exclude, true)
	var best := 0
	var best_d := -1.0
	for s in layout.parking_count():
		var p := layout.parking_transform(s).origin
		var dmin := INF
		for o in others:
			dmin = minf(dmin, Vector2(o.x - p.x, o.z - p.z).length())
		if dmin > best_d:
			best_d = dmin
			best = s
	return best


## Lagen der Flugzeuge, Wracks und (vehicles, M4.11 S4) der Tank-/Munitionswagen und Schlepper am Boden.
func _ground_bodies(exclude: Node3D, vehicles := false) -> PackedVector3Array:
	var out := PackedVector3Array()
	if vehicles:
		for r in HangarGeometry.vehicle_rects([exclude]):
			out.append(Vector3((r[0] as Vector2).x, 0.0, (r[0] as Vector2).y))
	var seen := {}
	for a in entries.keys():
		if is_instance_valid(a) and a != exclude:
			seen[a] = true
			out.append(a.global_position)
	for a in AirfieldPhases.fleet():
		if a != exclude and not seen.has(a):
			out.append(a.global_position)
	for w in wrecks:
		if is_instance_valid(w):
			out.append(w.global_position)
	return out


func unregister(aircraft: Node3D) -> void:
	var d = aircraft.get("damage") if is_instance_valid(aircraft) else null
	if d is DamageModel and d.grounded.is_connected(_on_grounded):
		d.grounded.disconnect(_on_grounded)
		d.was_reset.disconnect(_on_reset)
	entries.erase(aircraft)


## M3.5: Neustart erst nach dem Aufschlag (Spieler: Absturz bis zum Boden mit ansehen).
func set_wait_for_impact(aircraft: Node3D, on: bool) -> void:
	if entries.has(aircraft):
		entries[aircraft]["wait_impact"] = on


## true, solange ein abgeschossenes Flugzeug mit Pilot an Bord noch fällt.
static func falling_wreck(aircraft: Node3D) -> bool:
	var d = aircraft.get("damage") if is_instance_valid(aircraft) else null
	return d is DamageModel and d.is_destroyed and d.outcome == DamageModel.Outcome.FLYING \
		and d.pilot_state != DamageModel.PilotState.EJECTED


## Sekunden bis zum Neustart, -1 = keiner geplant.
func time_to_respawn(aircraft: Node3D) -> float:
	return entries[aircraft]["timer"] if entries.has(aircraft) else -1.0


## Sofortiger Neustart (Debugtasten R/T gehen weiter direkt über game.gd).
func respawn_now(aircraft: Node3D) -> void:
	if not Authority.is_server() or not entries.has(aircraft):
		return
	var e: Dictionary = entries[aircraft]
	_leave_wreck(aircraft, e)
	_next_pilot(aircraft)
	e.timer = -1.0
	var cb: Callable = e["respawn"]
	if cb.is_valid():
		cb.call()
	e.timer = -1.0
	e.down_since = -1.0
	e.wait_t = 0.0
	respawned.emit(aircraft)


func _physics_process(dt: float) -> void:
	if not Authority.is_server():
		return
	for a in entries.keys():
		if not is_instance_valid(a):
			entries.erase(a)
			continue
		var e: Dictionary = entries[a]
		if e.down_since >= 0.0:
			e.down_since += dt
		if e.timer >= 0.0:
			if e.get("wait_impact", false) and falling_wreck(a) and e.wait_t < IMPACT_WAIT_MAX:
				e.wait_t += dt
				continue
			e.timer -= dt
			if e.timer <= 0.0:
				if spawn_gate.is_valid() and not bool(spawn_gate.call(a)):
					e.timer = GATE_RETRY_S
					respawn_blocked.emit(a)
					continue
				respawn_now(a)
	for i in range(wrecks.size() - 1, -1, -1):
		if not is_instance_valid(wrecks[i]):
			wrecks.remove_at(i)


func _on_destroyed(victim: Node, _killer: Node, _cause: int) -> void:
	_schedule(victim)


func _on_grounded(outcome: int, aircraft: Node3D) -> void:
	if not entries.has(aircraft):
		return
	var e: Dictionary = entries[aircraft]
	if outcome == DamageModel.Outcome.CRASHED and e.down_since < 0.0:
		e.down_since = 0.0
	_schedule(aircraft)
	if e.get("wait_impact", false) and e.timer >= 0.0 and e.timer < IMPACT_HOLD:
		e.timer = IMPACT_HOLD


## Debug-Neustart (R/T) über Aircraft.place(): geplanten Neustart verwerfen.
func _on_reset(aircraft: Node3D) -> void:
	if entries.has(aircraft):
		entries[aircraft].timer = -1.0


func _schedule(aircraft: Node) -> void:
	if not Authority.is_server() or not entries.has(aircraft):
		return
	var e: Dictionary = entries[aircraft]
	if e.timer >= 0.0:
		return
	e["kind"] = MatchRules.StartKind.AFTER_LOSS
	var dl: Callable = e.get("delay", Callable())
	e.timer = float(dl.call()) if dl.is_valid() else MatchRules.respawn_delay
	var d = aircraft.get("damage")
	if d is DamageModel:
		e.burning = d.is_burning()
	if lost_hook.is_valid():
		lost_hook.call(aircraft)
	respawn_scheduled.emit(aircraft, e.timer)


## M3.5: Abgeschossenes (oder abgestürztes) Flugzeug bleibt als Wrack in der Welt: in der Luft
## stürzt es weiter (Wreck übernimmt Darstellung und Bewegung), am Boden bleibt es liegen.
func _leave_wreck(aircraft: Node3D, e: Dictionary) -> void:
	var d = aircraft.get("damage")
	if not (d is DamageModel):
		return
	if d.outcome != DamageModel.Outcome.CRASHED and not d.is_destroyed:
		return
	if aircraft.get_parent() == null:
		return
	var life := maxf(MatchRules.wreck_lifetime - maxf(e.down_since, 0.0), 0.5)
	wrecks.append(Wreck.spawn_from_aircraft(aircraft, life, e.burning or d.is_burning()))


## Pilot für den nächsten Flug: Überlebende behalten ihren Datensatz.
func _next_pilot(aircraft: Node3D) -> void:
	var rec: PilotRecord = aircraft.get("pilot")
	if rec == null or not rec.alive:
		rec = PilotRecord.new()
	rec.ejected = false
	_assign_pilot(aircraft, rec)


func _assign_pilot(aircraft: Node3D, rec: PilotRecord) -> void:
	aircraft.set("pilot", rec)
	aircraft.set("crew_level", rec.level)
