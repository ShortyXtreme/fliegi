class_name OrdnanceSystem
extends Node
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.5; gehört Strang A, Paket 9a): fallende Bomben als
## Struct-of-Arrays wie ProjectileSystem (keine Nodes, keine Physikkörper). Fall mit
## Luftwiderstand (OrdnanceDef.ballistic_k, wie Ballistics), deterministisch im Physik-Tick,
## Aufschlag auf WorldGround.height_at / Wasser / Brückendeck, nach fuse_delay_s Explosion:
##   blast(pos, def, attacker) -> GroundTargetRegistry.query_radius -> DamageEvent (BLAST) je Ziel
##   mit def.damage_at(abstand) -> apply_damage; Flugzeuge ≤ aircraft_radius_m über
##   DamageModel.apply_hit (bis das gemeinsame Schadensformat dort angekommen ist).
## Genau eine Instanz unter Game (OrdnanceSystem.current). Nur der Server erzeugt/sprengt.

## Neue Bombe unterwegs (Darstellung).
signal released(bomb_id: int, def: OrdnanceDef, shooter: Node)
## Aufschlag (vor Zünderverzögerung). surface: &"ground", &"water", &"bridge", &"structure".
signal impacted(bomb_id: int, position: Vector3, surface: StringName)
## Explosion (Effekte: CrashFx/Krater, Funk „Treffer“, Kriegskraft über EconomyEvents).
signal detonated(bomb_id: int, position: Vector3, def: OrdnanceDef, hits: int)

static var current: OrdnanceSystem = null

var _next_id := 0


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Abwurf von einer Aufhängung (StoresState.on_trigger). local_pos im Flugzeug-System.
## Rückgabe: bomb_id oder -1. TODO Paket 9a.
func release_from(shooter: Node3D, def: OrdnanceDef, local_pos: Vector3, armed := true) -> int:
	if shooter == null:
		return -1
	var v: Vector3 = shooter.get("linear_velocity") if shooter is RigidBody3D else Vector3.ZERO
	return release(shooter, def, shooter.global_transform * local_pos, v, armed)


## Bombe mit Weltposition und Geschwindigkeit erzeugen (nur Server). TODO Paket 9a.
func release(shooter: Node, def: OrdnanceDef, pos: Vector3, vel: Vector3, armed := true) -> int:
	if not Authority.is_server() or def == null:
		return -1
	push_error("OrdnanceSystem.release: TODO M4 Paket 9a (pos %s, v %s, scharf %s)" % [pos, vel, armed])
	_next_id += 1
	released.emit(_next_id, def, shooter)
	return _next_id


## Sprengwirkung an pos (nur Server): alle Bodenziele im äußeren Radius bekommen ein
## DamageEvent (BLAST, Abstand zum nächsten Boxpunkt; Paket 9a verfeinert). Rückgabe: Treffer.
func blast(pos: Vector3, def: OrdnanceDef, attacker_id := 0, attacker_nation: int = Nations.NONE) -> int:
	if not Authority.is_server() or def == null:
		return 0
	var reg := GroundTargetRegistry.current
	if reg == null:
		return 0
	var hits := 0
	for id in reg.query_radius(pos, def.blast_outer_m):
		var t := reg.get_target(id)
		var d := maxf(t.position.distance_to(pos) - t.radius * 0.5, 0.0)
		var dmg := def.damage_at(d)
		if dmg <= 0.0:
			continue
		var ev := DamageEvent.make(id, DamageEvent.Kind.BLAST, dmg, def.id, attacker_id, attacker_nation)
		ev.world_point = pos
		ev.distance = d
		if reg.apply_damage(ev):
			hits += 1
	return hits


## Fallzeit aus Höhe h (m) ohne Anfangs-Sinkrate, mit Luftwiderstand (Tests: 1.000 m ≈ 14–15 s).
## TODO Paket 9a: gleiche Integration wie im Tick (Ballistics.SUBSTEPS).
static func fall_time(def: OrdnanceDef, height_m: float, dt := 1.0 / 60.0) -> float:
	var y := 0.0
	var v := 0.0
	var t := 0.0
	var k := def.ballistic_k if def != null else 0.0
	while y < height_m and t < 120.0:
		v += (9.81 - k * v * v) * dt
		y += v * dt
		t += dt
	return t


func active_count() -> int:
	return 0
