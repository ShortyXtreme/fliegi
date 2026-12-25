class_name FlakGun
extends Node3D
## M4 Paket A6 (plan_m4 §6, GDD-Antwort 8 „Flak stört/beschädigt, ersetzt keine Jäger“): ein
## 2-cm-Geschütz an einer Flak-Stellung (Structure flak_position). Server-Takt im Physik-Tick:
## nächstes feindliches Flugzeug ≤ RANGE über Grund in der Luft wählen (nach REACTION_S Erfassung),
## Vorhalt über LeadSolver, Feuer mit 280 Schuss/min, 900 m/s, 90 Schaden je Treffer, Streuung
## 8 mrad (× Forschung flak.dispersion). Geschosse fliegen im gemeinsamen ProjectileSystem
## (Treffer, Leuchtspur, Funken wie Bordwaffen). Zufall nur aus SimRng (je Nation/Geschütz).
## Vorrat: AMMO am Geschütz, nachgeladen aus dem Flak-Lager der Nation (Goods.take, Verbrauch).
## Zerstörte Stellung schweigt, beschädigte schießt mit halber Kadenz.

const WEAPON := "res://weapons/flak/data/flak_20.tres"
const RANGE := 2000.0
const AMMO_MAX := 600
const RELOAD_FROM := 200
const REACTION_S := 2.0
const BURST_S := 3.0
const PAUSE_S := 1.5
const MUZZLE_H := 1.6
## Richtfehler des Richtschützen je Feuerstoß (mrad, Standardabweichung je Achse): Entfernung
## und Fahrt geschätzt, nicht gemessen. Mit der Streuung zusammen: 1–3 Treffer je Anflug.
const AIM_ERR_MRAD := 22.0

var nation_id: int = Nations.NONE
var structure: Structure = null
var weapon: WeaponDef
var ammo := AMMO_MAX
var shots := 0
## Aktuelles Ziel und seit wann erfasst.
var target: Node3D = null
var track_s := 0.0
var dispersion_mul := 1.0
## Optional: Vorrat zum Nachladen (Flak-Lager, GoodsStore); sonst Economy der Nation.
var supply: Object = null
var _cool := 0.0
var _burst := 0.0
var _pause := 0.0
var _rng: RandomNumberGenerator
var _bias := Vector2.ZERO
var _pivot: Node3D


static func create(s: Structure) -> FlakGun:
	var g := FlakGun.new()
	g.structure = s
	g.nation_id = s.nation_id if s != null else Nations.NONE
	g.name = "Flak_%d" % (s.id if s != null else 0)
	return g


func _ready() -> void:
	weapon = load(WEAPON)
	_rng = SimRng.make(&"flak", nation_id, structure.id if structure != null else get_index())
	if structure != null:
		global_position = Vector3(structure.position.x, WorldGround.height_at(structure.position.x, structure.position.z),
			structure.position.z)
	if DisplayServer.get_name() != "headless":
		_build_model()


func _build_model() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.32, 0.27)
	var base := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.2
	cm.height = 0.8
	cm.material = m
	base.mesh = cm
	base.position.y = 0.4
	add_child(base)
	_pivot = Node3D.new()
	_pivot.position.y = MUZZLE_H
	add_child(_pivot)
	var barrel := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.05
	bm.bottom_radius = 0.07
	bm.height = 2.2
	bm.material = m
	barrel.mesh = bm
	barrel.rotation.x = -PI / 2
	barrel.position.z = -1.1
	_pivot.add_child(barrel)


func muzzle() -> Vector3:
	return global_position + Vector3.UP * MUZZLE_H


func active() -> bool:
	return structure == null or structure.state != Structure.State.DESTROYED


func _physics_process(dt: float) -> void:
	if Authority.is_server():
		tick(dt)


## Ziel wählen: nächstes feindliches Flugzeug in der Luft (feste Reihenfolge, Abstand).
func pick_target() -> Node3D:
	var best: Node3D = null
	var best_d := RANGE
	var p := muzzle()
	for t in ProjectileSystem.targets():
		var n: Node3D = t.node
		if n == null or not is_instance_valid(n) or not n.is_inside_tree():
			continue
		var tn = n.get("nation_id")
		if not tn is int or not Nations.is_hostile(nation_id, tn):
			continue
		var dm = n.get("damage")
		if dm is DamageModel and (dm as DamageModel).is_destroyed:
			continue
		if n.has_method("seat_on_ground") and n.seat_on_ground():
			continue
		var d := p.distance_to(n.global_position)
		if d < best_d and RoleDesk.flak_allows(nation_id, p, n.global_position):   # M4.8: Flak-Fernsprecher
			best_d = d
			best = n
	return best


func tick(dt: float) -> void:
	_cool = maxf(_cool - dt, 0.0)
	_resupply()
	if not active() or weapon == null:
		target = null
		return
	var t := pick_target()
	if t != target:
		target = t
		track_s = 0.0
	if target == null:
		return
	track_s += dt
	if track_s < REACTION_S:
		return
	var tv: Vector3 = target.get("linear_velocity") if target is RigidBody3D else Vector3.ZERO
	var sol := LeadSolver.quick(muzzle(), Vector3.ZERO, target.global_position, tv, weapon.muzzle_velocity, weapon.ballistic_k)
	var dir: Vector3 = sol.dir
	if _pivot != null:
		_pivot.look_at(muzzle() + dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	# Feuerstöße
	if _pause > 0.0:
		_pause -= dt
		return
	if _burst <= 0.0:
		_bias = Vector2(_rng.randfn(0.0, AIM_ERR_MRAD), _rng.randfn(0.0, AIM_ERR_MRAD)) * 0.001
	_burst += dt
	if _burst > BURST_S:
		_burst = 0.0
		_pause = PAUSE_S
		return
	var interval := weapon.shot_interval() * (2.0 if structure != null and structure.state == Structure.State.DAMAGED else 1.0)
	while _cool <= 0.0 and ammo > 0:
		_fire(dir)
		_cool += interval


func _fire(dir: Vector3) -> void:
	var ps := ProjectileSystem.current
	if ps == null:
		return
	var sigma := weapon.dispersion_mrad * 0.001 * dispersion_mul * _research_mul()
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	var d := (b * Vector3(_bias.x + _rng.randfn(0.0, sigma), _bias.y + _rng.randfn(0.0, sigma), -1.0)).normalized()
	ps.spawn(self, 0, shots, muzzle() + dir * 1.5, d * weapon.muzzle_velocity, weapon)
	shots += 1
	ammo -= 1


func _research_mul() -> float:
	var eco := Economy.current
	var ne := eco.nation(nation_id) if eco != null else null
	return ne.research.mul(&"flak", &"dispersion") if ne != null and ne.research != null else 1.0


## Nachladen aus dem Flak-Lager (Server): Verbrauch, Mengen-Erhalt über Goods.take.
func _resupply() -> void:
	if ammo > RELOAD_FROM or not Authority.is_server():
		return
	var st: Object = supply
	if st == null:
		var eco := Economy.current
		var ne := eco.nation(nation_id) if eco != null else null
		if ne != null:
			for s in ne.structures_of(&"flak_store"):
				if s.state != Structure.State.DESTROYED:
					st = eco.store_of(s.id)
					break
	if st == null:
		return
	ammo += int(Goods.take(st, Goods.AMMO_20, float(AMMO_MAX - ammo)))
