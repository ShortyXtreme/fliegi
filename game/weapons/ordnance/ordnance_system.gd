class_name OrdnanceSystem
extends Node
## M4 Paket A2 (docs/m4_vertrag.md §3.5): fallende Bomben als Struct-of-Arrays wie
## ProjectileSystem (keine Nodes, keine Physikkörper). Fall mit Luftwiderstand wie Ballistics
## (a = g − k(ρ)·|v|·v, SUBSTEPS Teilschritte je Tick), deterministisch im Physik-Tick.
## Aufschlag: Bodenziel-Box (Gebäude/Brücke/Lkw, GroundTargetRegistry.intersect_segment) vor
## Wasser vor Gelände (WorldGround). Nach fuse_delay_s Explosion an der Aufschlagstelle:
##   blast(pos, def, attacker) -> GroundTargetRegistry.query_radius -> DamageEvent (BLAST) je Ziel,
##   Abstand = Sprengpunkt zum nächsten Punkt der Zielboxen (Volltreffer = 0 m), linearer Abfall
##   (OrdnanceDef.damage_at); Flugzeuge ≤ aircraft_radius_m über DamageModel.apply_damage_event
##   (eigene Maschine bei zu tiefem Abwurf eingeschlossen).
## Blindgänger (armed = false, Stufe Authentisch: Zünder vergessen): Aufschlag ohne Explosion.
## Genau eine Instanz unter Game (OrdnanceSystem.current). Nur der Server erzeugt/sprengt; die
## Darstellung (OrdnanceFx) hängt an den Signalen und an positions().

## Neue Bombe unterwegs (Darstellung).
signal released(bomb_id: int, def: OrdnanceDef, shooter: Node)
## Aufschlag (vor Zünderverzögerung). surface: &"ground", &"water", &"bridge", &"structure".
signal impacted(bomb_id: int, position: Vector3, surface: StringName)
## Explosion (Effekte: CrashFx/Krater, Funk „Treffer“, Kriegskraft über EconomyEvents).
signal detonated(bomb_id: int, position: Vector3, def: OrdnanceDef, hits: int)

static var current: OrdnanceSystem = null

const CAPACITY := 64
## Bodenziele erst prüfen, wenn die Bombe tiefer als das über Grund ist (wie RAY_HEIGHT).
const TARGET_CHECK_AGL := 60.0
## Höchste Fallzeit (s), danach verfällt die Bombe (aus der Welt gefallen).
const MAX_LIFE := 90.0
## Sprengwirkung auf Flugzeuge: Nennschaden im Abstand 0 je kg Sprengbombe (linear auf 0 am
## aircraft_radius_m). 50 kg -> 150, 250 kg -> 400 (Zone; Flügel 120–160 HP).
const AIRCRAFT_DMG_PER_KG := 3.0
const AIRCRAFT_DMG_MAX := 400.0

enum State { FREE, FALLING, FUSED }

var _next_id := 0
var _state := PackedByteArray()
var _id := PackedInt32Array()
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _k := PackedFloat32Array()
var _age := PackedFloat32Array()
var _fuse := PackedFloat32Array()
var _armed := PackedByteArray()
var _attacker_id := PackedInt32Array()
var _nation := PackedInt32Array()
var _def: Array[OrdnanceDef] = []
var _shooter: Array = []
var _active := 0
## Zähler (Tests, F3).
var released_total := 0
var detonations := 0
var duds := 0


func _init() -> void:
	_state.resize(CAPACITY)
	_id.resize(CAPACITY)
	_pos.resize(CAPACITY)
	_vel.resize(CAPACITY)
	_k.resize(CAPACITY)
	_age.resize(CAPACITY)
	_fuse.resize(CAPACITY)
	_armed.resize(CAPACITY)
	_attacker_id.resize(CAPACITY)
	_nation.resize(CAPACITY)
	_def.resize(CAPACITY)
	_shooter.resize(CAPACITY)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	# Darstellung (Bomben im Fall, Explosion, Außenlasten am Flugzeug) nur mit Bildschirm.
	if DisplayServer.get_name() != "headless" and get_node_or_null("OrdnanceFx") == null:
		add_child(OrdnanceFx.new())


## Abwurf von einer Aufhängung (StoresState.on_trigger). local_pos im Flugzeug-System.
## Rückgabe: bomb_id oder -1.
func release_from(shooter: Node3D, def: OrdnanceDef, local_pos: Vector3, armed := true) -> int:
	if shooter == null:
		return -1
	var v: Vector3 = shooter.get("linear_velocity") if shooter is RigidBody3D else Vector3.ZERO
	return release(shooter, def, shooter.global_transform * local_pos, v, armed)


## Bombe mit Weltposition und Geschwindigkeit erzeugen (nur Server). Rückgabe: bomb_id oder -1.
func release(shooter: Node, def: OrdnanceDef, pos: Vector3, vel: Vector3, armed := true) -> int:
	if not Authority.is_server() or def == null:
		return -1
	var i := _state.find(State.FREE)
	if i < 0:
		return -1
	_next_id += 1
	_state[i] = State.FALLING
	_id[i] = _next_id
	_pos[i] = pos
	_vel[i] = vel
	_k[i] = Ballistics.k_at(def.ballistic_k, pos.y)
	_age[i] = 0.0
	_fuse[i] = def.fuse_delay_s
	_armed[i] = 1 if armed else 0
	_def[i] = def
	_shooter[i] = shooter
	var eid = shooter.get("entity_id") if shooter != null else null
	_attacker_id[i] = eid if eid is int else 0
	var sn = shooter.get("nation_id") if shooter != null else null
	_nation[i] = sn if sn is int else Nations.NONE
	_active += 1
	released_total += 1
	released.emit(_next_id, def, shooter)
	return _next_id


func _physics_process(dt: float) -> void:
	if _active > 0 and Authority.is_server():
		step(dt)


## Ein Physik-Tick für alle Bomben (Server). Feste Slot-Reihenfolge = deterministisch.
func step(dt: float) -> void:
	var reg := GroundTargetRegistry.current
	if reg != null and reg.count() == 0:
		reg = null
	for i in CAPACITY:
		var st := _state[i]
		if st == State.FREE:
			continue
		if st == State.FUSED:
			_fuse[i] -= dt
			if _fuse[i] <= 1e-6:
				_detonate(i)
			continue
		var p0 := _pos[i]
		var r: Array = Ballistics.advance(p0, _vel[i], _k[i], dt, 1)
		var p1: Vector3 = r[0]
		_vel[i] = r[1]
		_age[i] += dt
		var gy := WorldGround.height_at(p1.x, p1.z)
		# 1. Bodenziel (Volltreffer auf Gebäude, Brücke, Lkw)
		if reg != null and p1.y - gy < TARGET_CHECK_AGL:
			var hit := reg.intersect_segment(p0, p1)
			if not hit.is_empty():
				var t := reg.get_target(int(hit.id))
				var surf := &"bridge" if t != null and t.kind == DamageEvent.TargetKind.BRIDGE else &"structure"
				_impact(i, hit.point, surf)
				continue
		# 2. Wasser (Fluss/Bach): Aufschlag am Wasserspiegel
		var wl := WorldGround.water_level_at(p1.x, p1.z)
		if not is_nan(wl) and p1.y <= wl and wl >= gy:
			var f := clampf((p0.y - wl) / maxf(p0.y - p1.y, 1e-6), 0.0, 1.0)
			_impact(i, p0.lerp(p1, f), &"water")
			continue
		# 3. Gelände
		if p1.y <= gy:
			var gy0 := WorldGround.height_at(p0.x, p0.z)
			var f := clampf((p0.y - gy0) / maxf((p0.y - gy0) - (p1.y - gy), 1e-6), 0.0, 1.0)
			var q := p0.lerp(p1, f)
			q.y = WorldGround.height_at(q.x, q.z)
			_impact(i, q, &"ground")
			continue
		_pos[i] = p1
		if _age[i] > MAX_LIFE:
			_free(i)


func _impact(i: int, p: Vector3, surface: StringName) -> void:
	_pos[i] = p
	_vel[i] = Vector3.ZERO
	impacted.emit(_id[i], p, surface)
	if _armed[i] == 0:
		duds += 1
		_free(i)
		return
	_state[i] = State.FUSED
	if _fuse[i] <= 1e-6:
		_detonate(i)


func _detonate(i: int) -> void:
	var p := _pos[i]
	var d := _def[i]
	var id := _id[i]
	var shooter = _shooter[i]
	var an := _nation[i]
	var aid := _attacker_id[i]
	_free(i)
	detonations += 1
	var hits := blast(p, d, aid, an)
	var sh: Node = shooter as Node if shooter != null and is_instance_valid(shooter) else null
	hits += blast_aircraft(p, d, sh, aid, an)
	detonated.emit(id, p, d, hits)


func _free(i: int) -> void:
	if _state[i] != State.FREE:
		_active -= 1
	_state[i] = State.FREE
	_def[i] = null
	_shooter[i] = null


## Kleinster Abstand von p zu den Boxen eines Ziels (0 = innerhalb).
static func box_distance(t: GroundTargetRegistry.GroundTarget, p: Vector3) -> float:
	var local := Basis(Vector3.UP, -t.yaw) * (p - t.position)
	var best := INF
	for b in t.boxes:
		var c: Vector3 = b.center
		var h: Vector3 = b.half
		var q := (local - c).abs() - h
		best = minf(best, Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length())
	return best if best < INF else t.position.distance_to(p)


## Sprengwirkung an pos (nur Server): alle Bodenziele im äußeren Radius bekommen ein
## DamageEvent (BLAST, Abstand zum nächsten Boxpunkt). Rückgabe: Treffer.
func blast(pos: Vector3, def: OrdnanceDef, attacker_id := 0, attacker_nation: int = Nations.NONE) -> int:
	if not Authority.is_server() or def == null:
		return 0
	var reg := GroundTargetRegistry.current
	if reg == null:
		return 0
	var hits := 0
	for id in reg.query_radius(pos, def.blast_outer_m):
		var t := reg.get_target(id)
		var d := box_distance(t, pos)
		var dmg := def.damage_at(d)
		if dmg <= 0.0:
			continue
		var ev := DamageEvent.make(id, DamageEvent.Kind.BLAST, dmg, def.id, attacker_id, attacker_nation)
		ev.world_point = pos
		ev.distance = d
		if reg.apply_damage(ev):
			hits += 1
	return hits


## Nennschaden an einem Flugzeug im Abstand d (0 ab aircraft_radius_m).
static func aircraft_damage_at(def: OrdnanceDef, d: float) -> float:
	if def == null or d >= def.aircraft_radius_m:
		return 0.0
	var full := minf(def.mass_kg * AIRCRAFT_DMG_PER_KG, AIRCRAFT_DMG_MAX)
	return full * (1.0 - d / maxf(def.aircraft_radius_m, 1e-3))


## Flugzeuge im Umkreis aircraft_radius_m (registrierte Ziele des ProjectileSystem) bekommen
## Sprengschaden in der Zone, die der Explosion am nächsten liegt. Eigenbeschuss nach
## MatchRules.friendly_fire_damage, die eigene Maschine des Werfers trifft es immer.
func blast_aircraft(pos: Vector3, def: OrdnanceDef, shooter: Node = null, attacker_id := 0,
		attacker_nation: int = Nations.NONE) -> int:
	if not Authority.is_server() or def == null:
		return 0
	var hits := 0
	for t in ProjectileSystem.targets():
		var n: Node3D = t.node
		if n == null or not is_instance_valid(n) or not n.is_inside_tree():
			continue
		var dm = n.get("damage")
		if not dm is DamageModel:
			continue
		var d := n.global_position.distance_to(pos)
		var dmg := aircraft_damage_at(def, d)
		if dmg <= 0.0:
			continue
		var tn = n.get("nation_id")
		if n != shooter and tn is int and attacker_nation >= 0 and not Nations.is_hostile(attacker_nation, tn) \
				and not MatchRules.friendly_fire_damage:
			continue
		var ev := DamageEvent.make(0, DamageEvent.Kind.BLAST, dmg, def.id, attacker_id, attacker_nation)
		ev.part_index = _nearest_zone(n, pos)
		ev.world_point = pos
		ev.distance = d
		(dm as DamageModel).apply_damage_event(ev, shooter)
		hits += 1
	return hits


## Zone zum Sprengpunkt: unten/vorn Motor, hinten Leitwerk, sonst Flügel der Seite.
static func _nearest_zone(n: Node3D, pos: Vector3) -> int:
	var local := n.global_transform.affine_inverse() * pos
	if local.z > 3.0:
		return DamageModel.Zone.TAIL
	if local.z < -1.5:
		return DamageModel.Zone.ENGINE
	if absf(local.x) > 1.5:
		return DamageModel.Zone.WING_R if local.x > 0.0 else DamageModel.Zone.WING_L
	return DamageModel.Zone.COCKPIT


## Fallzeit aus Höhe h (m) ohne Anfangs-Sinkrate, gleiche Integration wie step() (Meereshöhe).
static func fall_time(def: OrdnanceDef, height_m: float, dt := 1.0 / 60.0) -> float:
	var p := Vector3(0, height_m, 0)
	var v := Vector3.ZERO
	var k := def.ballistic_k if def != null else 0.0
	var t := 0.0
	while t < 120.0:
		var r: Array = Ballistics.advance(p, v, k, dt, 1)
		var p1: Vector3 = r[0]
		if p1.y <= 0.0:
			return t + dt * clampf(p.y / maxf(p.y - p1.y, 1e-6), 0.0, 1.0)
		p = p1
		v = r[1]
		t += dt
	return t


## Aufschlagpunkt vorhersagen (gleiche Integration wie step(), nur Gelände, ohne Ziele):
## {point, time, vel} oder {} wenn nach max_t kein Aufschlag. Für den Abwurfmarker (A3) und
## den KI-Bombenangriff (A5).
static func predict_impact(def: OrdnanceDef, pos: Vector3, vel: Vector3, dt := 1.0 / 60.0,
		max_t := 60.0) -> Dictionary:
	var k := Ballistics.k_at(def.ballistic_k if def != null else 0.0, pos.y)
	var p := pos
	var v := vel
	var t := 0.0
	while t < max_t:
		var r: Array = Ballistics.advance(p, v, k, dt, 1)
		var p1: Vector3 = r[0]
		var gy := WorldGround.height_at(p1.x, p1.z)
		var wl := WorldGround.water_level_at(p1.x, p1.z)
		if not is_nan(wl) and wl > gy:
			gy = wl
		if p1.y <= gy:
			var gy0 := WorldGround.height_at(p.x, p.z)
			var f := clampf((p.y - gy0) / maxf((p.y - gy0) - (p1.y - gy), 1e-6), 0.0, 1.0)
			return {point = p.lerp(p1, f), time = t + dt * f, vel = r[1]}
		p = p1
		v = r[1]
		t += dt
	return {}


func active_count() -> int:
	return _active


## Fallende/gezündete Bomben für die Darstellung: [{id, pos, vel, def, state}].
func bombs() -> Array:
	var out := []
	for i in CAPACITY:
		if _state[i] != State.FREE:
			out.append({id = _id[i], pos = _pos[i], vel = _vel[i], def = _def[i], state = _state[i]})
	return out


## Kompakte Form: [aktive Anzahl, je Bombe: id, Zustand, x, y, z, vx, vy, vz, Zünder, scharf, Typ]
func to_array() -> Array:
	var a := [_active]
	for i in CAPACITY:
		if _state[i] == State.FREE:
			continue
		a.append_array([_id[i], _state[i], _pos[i].x, _pos[i].y, _pos[i].z, _vel[i].x, _vel[i].y, _vel[i].z,
			_fuse[i], _armed[i], String(_def[i].id)])
	return a
