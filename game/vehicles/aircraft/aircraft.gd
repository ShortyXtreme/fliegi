class_name Aircraft
extends RigidBody3D
## Flugzeug: RigidBody mit FlightModel. Wird komplett im Code aufgebaut:
##   var a := Aircraft.create(load("res://vehicles/aircraft/data/fighter_t1.tres"))
## Eingaben kommen ausschließlich über den Pilotensitz (Seat -> PilotIntent).
##
## M2-Vertrag (Paket 0): feste Aufrufstellen für Kampfsysteme, die Inhalte liegen in
## eigenen Dateien (weapons/, vehicles/aircraft/damage/). Reihenfolge pro Physik-Tick:
##   Seat.poll -> damage.filter_intent -> eject-Flanke -> weapons.tick -> damage.tick
## M3-Vertrag (Paket 0b): place(..., refill, service), service_point(marker),
## seat_on_ground()/seat_speed() für SeatService, pilot_seat.entry_offset = svc_entry.
## In _integrate_forces liest FlightModel die FlightModifiers (damage.modifiers).
## M4-Vertrag (Paket 0b, docs/m4_vertrag.md §3.5): stores (StoresState, Außenlasten). Ihre
## Masse geht wie Treibstoff/Munition in mass ein, ihr Widerstand als
## flight.external_drag_area. Abwurf: WeaponSystem.trigger_changed(SECONDARY) -> stores.on_trigger.
## Leere Aufhängungen = Flugverhalten bitgenau wie M3. place() ändert die Belegung nicht.

signal crashed(aircraft: Aircraft)
## Pilot hat Notausstieg verlangt (steigende Flanke von intent.eject).
## allowed = damage.can_eject(); bei false zeigt das HUD „gesperrt“.
signal eject_requested(aircraft: Aircraft, allowed: bool)

static var _next_entity_id := 1

var data: AircraftData
var flight: FlightModel
var assist: FlightAssist
var pilot_seat: Seat
var visual: AircraftVisual
## Nation (core/nations.gd). Freund/Feind nur über Nations.is_hostile().
var nation_id: int = Nations.BLUE
## Eindeutige Kennung je Instanz (Ereignis-Log, Netz, Seeds).
var entity_id: int = 0
## Besatzungslevel für Spotting (PilotRecord.level; bis Paket 6 fest 1).
var crew_level: int = 1
## Aktueller Pilot (characters/pilot_record.gd) oder null. Setzt SpawnManager (Paket 6).
var pilot: PilotRecord = null
## Kampfsysteme (Stubs aus Paket 0).
var weapons: WeaponSystem
var damage: DamageModel
## M4: Außenlasten (Bomben) an den Aufhängungen hardpoint_*.
var stores: StoresState
## M3.11: g-Toleranz des Piloten (Grauschleier/Blackout/Redout), Spieler und KI.
var pilot_g := PilotGTolerance.new()
## M3.5: Teile abtrennen (Flügel, Leitwerk) -> Debris.
var breakup: AircraftBreakup
## Schadensmodell P7: Schadenszustand und Treffer-Spuren fürs Netz (Server sendet).
var damage_net: DamageNet
## Vom Server erlaubte Hilfen-Modi (Lobby-Einstellung).
var allowed_assist_modes: Array[int] = [FlightAssist.Mode.ARCADE, FlightAssist.Mode.REALISTIC]
var assist_mode: int = FlightAssist.Mode.ARCADE

## Treibstoffdichte (kg/l) für die Massenkopplung. data.mass gilt mit vollen Tanks und
## voller Munition (M3.11).
const FUEL_DENSITY := 0.72

var _intent := PilotIntent.new()
var _fuel_mass_applied := 0.0
## M3.11: verschossene Munition (kg) und die zuletzt gesetzte Gesamtminderung (kg).
var _ammo_mass_missing := 0.0
var _mass_applied := 0.0
## Physik-Tick der letzten Platzierung: Kontakte aus der Erzeugungs-/Vorposition in den
## ersten Ticks danach ignorieren (Jolt meldet sie sonst als Aufprall).
var _placed_frame := -100
## M3.16 (Hecke fest): Geschwindigkeit vor dem Physik-Schritt – Kontakte mit Hindernissen der Gruppe
## "solid_obstacle" (Hecke) werden damit gewertet, nicht mit der schon vom Solver gebremsten.
var _v_before := Vector3.ZERO
var _exclude: Array[RID] = []
var _eject_prev := false


static func create(d: AircraftData, with_visual: bool = true) -> Aircraft:
	var a := Aircraft.new()
	a.data = d
	a.entity_id = _next_entity_id
	_next_entity_id += 1
	a._build(with_visual)
	return a


func _build(with_visual: bool) -> void:
	name = "Aircraft"
	mass = data.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	inertia = data.inertia
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.05
	physics_material_override = pm
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = Layers.AIRCRAFT
	collision_mask = Layers.MASK_AIRCRAFT

	_add_box(data.fuselage_box_center, data.fuselage_box_size)
	_add_box(data.wing_box_center, data.wing_box_size)

	flight = FlightModel.new(data)
	assist = FlightAssist.new(data)
	damage = DamageModel.new(self, flight.modifiers)
	weapons = WeaponSystem.new(self)
	stores = StoresState.new(self)
	weapons.trigger_changed.connect(stores.on_trigger)
	damage.grounded.connect(_on_grounded)
	breakup = AircraftBreakup.new()
	breakup.setup(self)
	add_child(breakup)
	damage_net = DamageNet.new()
	damage_net.setup(damage, self)
	add_child(damage_net)

	pilot_seat = Seat.new()
	pilot_seat.name = "PilotSeat"
	pilot_seat.vehicle = self
	# M3: Einstiegspunkt aus Marker svc_entry (sonst Ersatzposition)
	pilot_seat.entry_offset = ServiceMarkers.aircraft_point(self, ServiceMarkers.SVC_ENTRY)
	add_child(pilot_seat)

	if with_visual:
		visual = AircraftVisual.new()
		visual.name = "Visual"
		add_child(visual)
		visual.build(data)


func _add_box(center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = center
	add_child(cs)


## M3.1: Hindernis für die Wegsuche am Boden (GroundNav).
func _enter_tree() -> void:
	GroundNav.add_mover(self)


func _exit_tree() -> void:
	GroundNav.remove_mover(self)


func _ready() -> void:
	_exclude = [get_rid()]
	body_entered.connect(_on_body_entered)


func _physics_process(dt: float) -> void:
	_v_before = linear_velocity
	var i := pilot_seat.poll(dt)
	_intent.copy_from(i)
	damage.filter_intent(_intent, dt)
	if _intent.eject and not _eject_prev:
		eject_requested.emit(self, damage.can_eject())
	_eject_prev = _intent.eject
	weapons.tick(_intent, dt)
	damage.tick(dt)
	_update_fuel(dt)
	if damage.pilot_aboard():
		pilot_g.tick(dt, clampf(flight.telemetry.g_load, -6.0, 12.0),
				assist_mode == FlightAssist.Mode.ARCADE)
	else:
		pilot_g.reset()
	# Server entscheidet, ob der gewünschte Modus erlaubt ist.
	if Authority.is_server() and _intent.assist_mode in allowed_assist_modes:
		assist_mode = _intent.assist_mode
	_intent.assist_mode = assist_mode
	if visual:
		visual.update_controls(flight.telemetry, dt)


## Treibstoffmasse koppeln (verbrauchter/ausgelaufener Treibstoff macht leichter) und
## Füllstand für HUD/KI in der Telemetrie melden.
func _update_fuel(_dt: float) -> void:
	var f := damage.fuel
	var cap := 0.0
	for c in f.capacity:
		cap += c
	var missing := maxf(cap - f.total(), 0.0) * FUEL_DENSITY
	flight.telemetry.fuel_fraction = f.total() / maxf(cap, 1e-3)
	_fuel_mass_applied = missing
	# M3.11: Munitionsmasse wie der Treibstoff (7,92 mm mit Gurtglied 40 g/Schuss)
	_ammo_mass_missing = maxf(weapons.ammo_mass_full_kg() - weapons.ammo_mass_kg(), 0.0) \
			if weapons != null else 0.0
	var total := _fuel_mass_applied + _ammo_mass_missing
	# M4 (Paket 0b): Außenlasten machen schwerer und bremsen (0 ohne Bomben)
	if stores != null:
		total -= stores.stores_mass_kg()
		flight.external_drag_area = stores.stores_drag_area()
	if absf(total - _mass_applied) > 0.5:
		_mass_applied = total
		mass = maxf(data.mass - total, data.mass * 0.5)
		inertia = _current_inertia()


## M3.11: Trägheit mit Beladung: I_voll − Σ Δm·(Abstand zur Achse)² für Tanks und Munition.
func _current_inertia() -> Vector3:
	var di := Vector3.ZERO
	var f := damage.fuel
	var tp := data.fuel_tank_position
	for k in f.capacity.size():
		var dm := maxf(f.capacity[k] - f.liters[k], 0.0) * FUEL_DENSITY
		di += dm * Vector3(tp.y * tp.y + tp.z * tp.z, tp.x * tp.x + tp.z * tp.z,
				tp.x * tp.x + tp.y * tp.y)
	if weapons != null:
		var ms := weapons.mounts()
		for i in ms.size():
			if ms[i].weapon == null:
				continue
			var mg = weapons.magazines[i]
			var dm: float = maxf(mg.capacity - mg.count, 0) * ms[i].weapon.round_mass
			var r: Vector3 = ms[i].position
			di += dm * Vector3(r.y * r.y + r.z * r.z, r.x * r.x + r.z * r.z, r.x * r.x + r.y * r.y)
	# M4 (Integration, §10 A3 Nr. 2): Außenlasten (Bomben + Träger) erhöhen die Trägheit
	var add := stores.stores_inertia() if stores != null else Vector3.ZERO
	return (data.inertia - di).max(data.inertia * 0.5) + add


## Wrack nach Absturz einfrieren (rutscht/rollt nicht weiter); place() hebt das auf.
func _on_grounded(outcome: int) -> void:
	if outcome == DamageModel.Outcome.CRASHED:
		set_deferred("freeze", true)
		# M3.5: Aufschlag – Explosion, Krater, Rauchsäule (bleibt wie das Wrack)
		if is_inside_tree():
			CrashFx.impact(get_parent(), global_position, true, MatchRules.wreck_lifetime)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var cmd := assist.apply(_intent, flight.telemetry, state.step)
	flight.telemetry.assist_mode = assist_mode
	flight.integrate(state, cmd, _exclude)


## Telemetrie für HUD/KI/Tests.
func telemetry() -> FlightTelemetry:
	return flight.telemetry


## Setzt das Flugzeug an eine Position (Server). speed in m/s entlang der Nase.
## M3 (Paket 0b): refill = true (Standard, M2-Verhalten) = neue, volle Maschine.
## refill = false = Schäden, Treibstoff und Munition bleiben (Restzustand); service
## (ServiceState) setzt danach Treibstoff/Munition/Zelle nach der Startregel.
func place(xf: Transform3D, speed: float = 0.0, throttle: float = 0.0,
		gear_down: bool = true, refill: bool = true, service: ServiceState = null) -> void:
	freeze = false
	_placed_frame = Engine.get_physics_frames()
	_fuel_mass_applied = 0.0
	_ammo_mass_missing = 0.0
	_mass_applied = 0.0
	mass = data.mass
	inertia = data.inertia
	global_transform = xf
	linear_velocity = -xf.basis.z * speed
	# M3.8: in der Luft gesetzt: speed ist die Fahrt gegenüber der Luft (mit dem Wind treiben)
	if speed > 0.0:
		linear_velocity += Weather.wind_at(xf.origin)
	angular_velocity = Vector3.ZERO
	flight.reset(gear_down)
	if refill:
		damage.reset()
	weapons.reset(refill)
	if service != null:
		service.apply(self)
	_eject_prev = false
	pilot_g.reset()
	if visual:
		visual.snap_gear(flight.gear.extension)
	flight.engine.throttle_actual = throttle
	# M3.11: in der Luft betriebswarm, am Boden neu = kalt (Lufttemperatur)
	if speed > 0.0:
		flight.engine.coolant_temp = 80.0
	elif refill:
		flight.engine.coolant_temp = FlightModel.air_temperature(xf.origin.y) - 273.15
	reset_physics_interpolation()


## Startposition auf der Piste: Heck unten, Fahrwerk auf dem Boden.
## M3: refill/service wie place() (Abstellplatz-Spawn, Paket 10).
func place_on_ground(pos: Vector3, heading_dir: Vector3, refill: bool = true,
		service: ServiceState = null) -> void:
	var fwd := heading_dir.normalized()
	var b := Basis.looking_at(fwd, Vector3.UP)
	b = b * Basis(Vector3.RIGHT, deg_to_rad(data.ground_pitch_deg))
	place(Transform3D(b, pos + Vector3.UP * data.ground_height), 0.0, 0.0, true, refill, service)


## M3: Lage eines Service-Markers in Weltkoordinaten (ServiceMarkers.SVC_*).
func service_point(marker: String) -> Vector3:
	return global_transform * ServiceMarkers.aircraft_point(self, marker)


## M3.5: Munitionsklappe/Tankdeckel öffnen oder schließen (nur Darstellung, animiert).
## part_name: Marker ohne „svc_“ – "gun_hatch_L", "gun_hatch_R", "fuel_cap".
## Akzeptiert auch den Markernamen ("svc_fuel_cap"). Ohne Visual: false.
func set_service_part_open(part_name: String, open: bool) -> bool:
	if visual == null:
		return false
	return visual.set_service_part_open(part_name.trim_prefix("svc_"), open)


## M3 SeatService: Bodenkontakt und Fahrt für Sitzwechsel.
func seat_on_ground() -> bool:
	return flight.telemetry.on_ground


func seat_speed() -> float:
	return linear_velocity.length()


func is_hostile_to(other: Node) -> bool:
	var n = other.get("nation_id") if other != null else null
	return n is int and Nations.is_hostile(nation_id, n)


func _on_body_entered(body: Node) -> void:
	if Engine.get_physics_frames() - _placed_frame < 3:
		return
	var v := linear_velocity
	if body != null and body.is_in_group(&"solid_obstacle") and _v_before.length() > v.length():
		v = _v_before
	damage.on_impact(body, v)
	var t := flight.telemetry
	if v.length() > 25.0 or t.wheels_in_contact == 0 and absf(t.climb_rate) > 6.0:
		crashed.emit(self)
