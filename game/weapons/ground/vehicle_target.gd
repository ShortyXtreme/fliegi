class_name VehicleTarget
extends Node
## M4 Paket A1 (docs/m4_vertrag.md §3.4, §10 W3 Nr. 7): macht ein Platzfahrzeug (Tankwagen,
## Munitionswagen, später Bombenwagen) zum Bodenziel. Kind eines GroundVehicle; meldet eine
## weiche Box (TargetKind.VEHICLE) im GroundTargetRegistry an und bewegt sie mit dem Wagen.
##
## - Schaden: HP (wie ein Kolonnen-Lkw 80). 0 HP = Wrack (Ziel abgemeldet, Signal destroyed,
##   Meta „wrecked“ am Wagen, Ladung verloren).
## - Brand: Bordwaffen-Treffer zünden einen vollen Tankwagen bzw. einen beladenen Munitionswagen
##   mit FIRE_CHANCE (SimRng.unit(&"vehicle_fire", Tick, Ziel, Treffer), deterministisch).
##   Tankwagen brennt BURN_S aus (Tankinhalt verbrannt), Munitionswagen explodiert nach
##   BLAST_S über OrdnanceSystem.blast (bomb50, Splitter 5–20 m) – wie Kolonnen-Lkw (W2).
## - Splitterschutz (plan_m4 §9): steht der Wagen still, setzt er blast_mul aus
##   Economy.shelter_mul(nation, Position) – 0,2 im eigenen, nicht zerstörten Wall, sonst 1.
## Nur der Server ändert Zustand. Hook für die Integration: VehicleTarget.attach(wagen) beim
## Anlegen der Platzfahrzeuge (game.gd / Bodenbetrieb-Aufbau).

signal destroyed(target_id: int)
signal fire_started(target_id: int)

const HP := 80.0
const FIRE_CHANCE := 0.15
const BURN_S := 20.0
const BLAST_S := 8.0
## Unterstand neu prüfen alle n Physik-Ticks (nur im Stand).
const SHELTER_EVERY := 30
const BLAST_DEF := "res://weapons/ordnance/data/bomb50.tres"

var vehicle: Node3D
var target_id := 0
var hp := HP
var hits := 0
## Brennt seit burn_s Sekunden (−1 = kein Brand).
var burn_s := -1.0
var wrecked := false
## Verbrannter Treibstoff (l) bzw. vernichtete Munition (Schuss) – Bilanz/Tests.
var burned := 0.0
var blast_mul := 1.0

var _tick := 0


## Am Wagen anbringen (einmal). Rückgabe: die Komponente.
static func attach(v: Node3D) -> VehicleTarget:
	for c in v.get_children():
		if c is VehicleTarget:
			return c
	var t := VehicleTarget.new()
	t.name = "VehicleTarget"
	v.add_child(t)
	return t


func _ready() -> void:
	vehicle = get_parent() as Node3D
	_register()


func _exit_tree() -> void:
	var reg := GroundTargetRegistry.current
	if reg != null and target_id != 0:
		reg.unregister(target_id)


func _half() -> Vector3:
	var l: float = vehicle.get("body_length") if vehicle.get("body_length") != null else 6.0
	return Vector3(1.1, 1.3, l * 0.5)


func _register() -> void:
	var reg := GroundTargetRegistry.current
	if reg == null or vehicle == null or target_id != 0:
		return
	var nat = vehicle.get("nation_id")
	var t := reg.register_box(0, DamageEvent.TargetKind.VEHICLE, nat if nat is int else Nations.NONE,
			GroundTargetRegistry.Armor.SOFT, vehicle.global_position, vehicle.global_rotation.y,
			_half(), _on_damage, self)
	target_id = t.id
	_update_shelter()


func _physics_process(dt: float) -> void:
	if target_id == 0:
		_register()
		return
	var reg := GroundTargetRegistry.current
	if reg == null or wrecked:
		return
	reg.move(target_id, vehicle.global_position, vehicle.global_rotation.y)
	_tick += 1
	var spd = vehicle.get("speed")
	var moving: bool = spd is float and absf(spd) > 0.05
	if moving:
		_set_blast_mul(1.0)
	elif _tick % SHELTER_EVERY == 0:
		_update_shelter()
	if burn_s >= 0.0 and Authority.is_server():
		burn(dt)


func _update_shelter() -> void:
	var eco := Economy.current
	var nat = vehicle.get("nation_id")
	_set_blast_mul(eco.shelter_mul(nat, vehicle.global_position) if eco != null and nat is int else 1.0)


func _set_blast_mul(m: float) -> void:
	blast_mul = m
	var reg := GroundTargetRegistry.current
	var t := reg.get_target(target_id) if reg != null else null
	if t != null:
		t.blast_mul = m


func is_burning() -> bool:
	return burn_s >= 0.0


func _is_fuel() -> bool:
	return vehicle is FuelTruck and (vehicle as FuelTruck).tank.total() > 1.0


func _is_ammo() -> bool:
	var st = vehicle.get("store")
	return st is AmmoBunker and (st as AmmoBunker).total() > 0


## Empfänger (GroundTargetRegistry, nur Server).
func _on_damage(ev: DamageEvent) -> void:
	if wrecked:
		return
	var amt := minf(ev.amount, hp)
	hp -= amt
	ev.applied = amt
	hits += 1
	if ev.kind == DamageEvent.Kind.BULLET and burn_s < 0.0 and (_is_fuel() or _is_ammo()) \
			and SimRng.unit(&"vehicle_fire", ev.tick, target_id, hits) < FIRE_CHANCE:
		burn_s = 0.0
		ev.flags |= DamageEvent.FLAG_FIRE
		fire_started.emit(target_id)
	if hp <= 0.0:
		ev.flags |= DamageEvent.FLAG_KILL
		_wreck()


## Brand fortschreiben (Physik-Takt, Server). Öffentlich für Tests.
func burn(dt: float) -> void:
	if burn_s < 0.0 or wrecked:
		return
	burn_s += dt
	if _is_ammo() and burn_s >= BLAST_S:
		var p := vehicle.global_position
		_wreck()
		var os := OrdnanceSystem.current
		if os != null:
			os.blast(p, load(BLAST_DEF), 0, Nations.NONE)
	elif burn_s >= BURN_S:
		_wreck()


func _wreck() -> void:
	if wrecked:
		return
	wrecked = true
	hp = 0.0
	# Ladung verloren (Brand bzw. Wrack)
	if vehicle is FuelTruck:
		var tank: TruckTank = (vehicle as FuelTruck).tank
		var g := tank.grade()
		burned += tank.draw(g, tank.available(g))
	var st = vehicle.get("store")
	if st is AmmoBunker:
		for k in (st as AmmoBunker).stock.keys():
			burned += (st as AmmoBunker).request(k, (st as AmmoBunker).available(k))
	var reg := GroundTargetRegistry.current
	if reg != null:
		reg.set_enabled(target_id, false)
	vehicle.set_meta(&"wrecked", true)
	destroyed.emit(target_id)
