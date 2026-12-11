class_name TtkSim
extends RefCounted
## Schadensmodell P0 (Messbasis): Treffer bis Abschuss als Monte-Carlo-Statistik mit festen
## Seeds (docs/recherche_schadensmodell.md §4.12, §5.1). Genutzt von tests/suites/damage/test_ttk.gd
## (fast: wenige Läufe, slow: 200 Läufe) und tests/diag/ttk_diag.gd (Tabelle).
##
## Ablauf je Lauf: Zielflugzeug heil (damage.reset(), Tanks 60 %), Geschosse als gerade Segmente aus der
## Anflugrichtung mit Gauß-Streukreis (σ je Achse, Standard 1 m ≈ Streuung + Zielfehler bei 250 m)
## gegen HitboxSet.intersect_segment(); Treffer -> DamageModel (neue Kette apply_projectile() mit
## Geschossart aus dem Gurt, sonst Zonen-Treffer apply_hit()). Nach jedem Treffer gilt:
## Abschuss = zerstört ODER kampfunfähig innerhalb von 120 s ohne weitere Treffer (Motor fest,
## Brand, Pilot tot, Steuerung weg). Die 120 s werden mit einer Zustandskopie (get_state/
## set_state) bei Vollgas und 360 km/h im Geradeausflug vorausgerechnet (Kühlmodell M3.11 echt).
## Median: gruppierter Median (Interpolation innerhalb der Klasse), damit Zielwerte wie 2,5
## messbar sind.

const FIGHTER := "res://vehicles/aircraft/data/fighter_t1.tres"
const PROJECT_SECONDS := 120.0
const PROJECT_DT := 1.0
const PROJECT_SPEED := 100.0
const MAX_HITS := 400
const FUEL_FRACTION := 0.6

## Zieltabelle §4.12 (Jäger Tier I): Waffe -> Ziel -> [Median, P10, P90].
const TARGETS := {
	"7.92": {"verteilt": [30.0, 20.0, 45.0], "6uhr": [35.0, 25.0, 50.0], "motor": [10.0, 5.0, 15.0], "cockpit": [10.0, 4.0, 14.0]},
	"12.7": {"verteilt": [11.0, 7.0, 16.0], "6uhr": [13.0, 8.0, 18.0], "motor": [4.0, 2.0, 6.0], "cockpit": [3.0, 2.0, 5.0]},
	"20he": {"verteilt": [4.0, 2.0, 6.0], "6uhr": [4.0, 3.0, 6.0], "motor": [2.0, 1.0, 3.0], "cockpit": [1.5, 1.0, 2.0]},
	"20mine": {"verteilt": [2.5, 1.0, 4.0], "6uhr": [3.0, 2.0, 4.0], "motor": [1.5, 1.0, 2.0], "cockpit": [1.0, 1.0, 1.0]},
}
## Waffe (Spalte der Zieltabelle) -> WeaponDef (Gurt aus der Waffe).
const WEAPONS := {
	"7.92": "res://weapons/data/mg_t1.tres",
	"12.7": "res://weapons/data/hmg_127.tres",
	"20he": "res://weapons/data/mgff_20.tres",
	"20mine": "res://weapons/data/mgff_m_20.tres",
}
## Anflüge: [Richtung (vom Ziel zum Schützen, lokal), Zielpunkt (lokal), σ (m)].
const ASPECTS := {
	"6uhr": [Vector3(0, 0.05, 1), Vector3.ZERO, 1.0],
	"6uhr15": [Vector3(0, 0.26, 1), Vector3.ZERO, 1.0],
	"seitlich": [Vector3(1, 0.05, 0), Vector3.ZERO, 1.0],
	"frontal": [Vector3(0, 0.02, -1), Vector3.ZERO, 1.0],
	"oben": [Vector3(0, 1, 0.2), Vector3.ZERO, 1.0],
	"motor": [Vector3(1, 0.05, 0), Vector3(0, 0.05, -1.8), 0.5],
	"cockpit": [Vector3(1, 0.05, 0), Vector3(0, 0.55, 1.2), 0.5],
}
## „verteilt“ = alle fünf Anflüge zu gleichen Teilen (§4.12).
const DISTRIBUTED := ["6uhr", "6uhr15", "seitlich", "frontal", "oben"]

var aircraft: Aircraft
## Ursachen des letzten run(): Text -> Anzahl.
var causes := {}
## Treffer je Zone (Fassade) des letzten run().
var zone_hits := PackedInt32Array()
var shots_total := 0
var hits_total := 0


## Zielflugzeug ohne Darstellung, eingefroren hoch über dem Boden.
func setup(parent: Node) -> void:
	aircraft = Aircraft.create(load(FIGHTER), false)
	parent.add_child(aircraft)
	# Feste Kennung: der Trefferzufall hängt an hash(entity_id, Schuss) -> unabhängig davon,
	# wie viele Flugzeuge vorher im Lauf erzeugt wurden
	aircraft.entity_id = 9001
	aircraft.set_physics_process(false)
	aircraft.place(Transform3D(Basis(), Vector3(0, 3000, 0)), PROJECT_SPEED, 1.0)
	aircraft.freeze = true


func free_aircraft() -> void:
	if aircraft != null and is_instance_valid(aircraft):
		aircraft.queue_free()
	aircraft = null


static func weapon(key: String) -> WeaponDef:
	var p: String = WEAPONS.get(key, "")
	return load(p) as WeaponDef if p != "" and ResourceLoader.exists(p) else null


## Läufe für ein Ziel der Tabelle („verteilt“ mischt die fünf Anflüge). Rückgabe: Treffer je Lauf.
func run_target(w: WeaponDef, target: String, trials: int, seed_base := 1) -> PackedInt32Array:
	causes = {}
	zone_hits = PackedInt32Array()
	zone_hits.resize(DamageModel.Zone.COUNT)
	shots_total = 0
	hits_total = 0
	var out := PackedInt32Array()
	for trial in trials:
		var asp: String = DISTRIBUTED[trial % DISTRIBUTED.size()] if target == "verteilt" else target
		out.append(_trial(w, ASPECTS[asp], hash([seed_base, target, trial])))
	return out


func _trial(w: WeaponDef, spec: Array, seed: int) -> int:
	var dm := aircraft.damage
	dm.reset()
	# Modell-Zufall (Brand, klemmendes Ruder) je Lauf fest, unabhängig von der Zahl der resets
	dm.rng.seed = hash([seed, &"dm"])
	_last_sig = []
	# Kampfzustand: Tanks 60 % (Anflug verbraucht, Dampfanteil wirkt auf die Brandchance §4.3)
	dm.fuel.set_fraction(FUEL_FRACTION)
	aircraft.flight.engine.coolant_temp = 85.0
	aircraft.flight.engine.throttle_actual = 1.0
	var hb := dm.hitboxes
	var from: Vector3 = (spec[0] as Vector3).normalized()
	var aim: Vector3 = spec[1]
	var sig: float = spec[2]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var up := Vector3.UP if absf(from.y) < 0.9 else Vector3.RIGHT
	var r := from.cross(up).normalized()
	var u := r.cross(from).normalized()
	var v_imp := Ballistics.speed_at(250.0, w.muzzle_velocity, w.ballistic_k)
	var hits := 0
	var shots := 0
	var use_new := dm.has_method("apply_projectile") and w.get("belt") != null
	while hits < MAX_HITS and shots < MAX_HITS * 40:
		shots += 1
		var off := aim + r * rng.randfn(0.0, sig) + u * rng.randfn(0.0, sig)
		var h := hb.intersect_segment(from * 30.0 + off, -from * 30.0 + off)
		if h.is_empty():
			continue
		hits += 1
		zone_hits[int(h.zone)] += 1
		if use_new:
			dm.call("apply_projectile", h, w.call("ammo_for", shots), null, hash([seed, shots]), v_imp)
		else:
			dm.apply_hit(int(h.zone), w.damage * float(h.get("damage_mul", 1.0)), null)
		if disabled_within(PROJECT_SECONDS):
			break
	shots_total += shots
	hits_total += hits
	var c := cause_text()
	causes[c] = causes.get(c, 0) + 1
	return hits


## Ist das Flugzeug kampfunfähig oder wird es ohne weitere Treffer binnen `secs` (Zustandskopie)?
func disabled_within(secs: float) -> bool:
	var dm := aircraft.damage
	if dm.is_disabled():
		return true
	if not dm.has_pending_threat():
		return false
	# Gleiche Bedrohungslage wie bei der letzten (negativen) Prognose -> Ergebnis gilt weiter
	var sig := dm.threat_signature()
	if sig == _last_sig:
		return false
	var st := dm.get_state()
	var eng := aircraft.flight.engine
	var ct := eng.coolant_temp
	var thr := eng.throttle_actual
	var res := false
	var t := 0.0
	while t < secs:
		virtual_tick(PROJECT_DT)
		t += PROJECT_DT
		if dm.is_disabled():
			res = true
			break
	_last_projection_cause = cause_text() if res else ""
	dm.set_state(st)
	_last_sig = [] if res else sig
	eng.coolant_temp = ct
	eng.throttle_actual = thr
	return res


var _last_projection_cause := ""
var _last_sig: Array = []


## Ein Schritt Geradeausflug bei Vollgas (Telemetrie von Hand, Kühlung aus PropEngine).
func virtual_tick(dt: float) -> void:
	var dm := aircraft.damage
	var eng := aircraft.flight.engine
	var t := aircraft.flight.telemetry
	eng.update(dt, 1.0, PROJECT_SPEED, 1.0, dm.modifiers)
	eng.update_cooling(dt, PROJECT_SPEED, 15.0, 15.0)
	t.airspeed = PROJECT_SPEED
	t.g_load = 1.0
	t.coolant_temp = eng.coolant_temp
	t.engine_power_fraction = eng.power_fraction
	t.throttle_actual = eng.throttle_actual
	t.height_agl = 3000.0
	t.belly_contact = false
	t.gear_extension = 0.0
	t.wheels_in_contact = 0
	dm.tick(dt)


## Ursache in Worten (Statistik): Abschussursache, sonst Grund der Kampfunfähigkeit.
func cause_text() -> String:
	var dm := aircraft.damage
	if _last_projection_cause != "" and not dm.is_disabled():
		var c := _last_projection_cause
		_last_projection_cause = ""
		return c + " (verzögert)"
	if dm.has_method("disable_reason"):
		return dm.call("disable_reason")
	if dm.is_destroyed:
		return CombatEvents.Cause.keys()[dm.destroy_cause]
	if dm.modifiers.engine_failed:
		return "ENGINE"
	return "-"


## Gruppierter Median ganzzahliger Werte (L + (n/2 − F)/f).
static func median(v: PackedInt32Array) -> float:
	if v.is_empty():
		return 0.0
	var s := v.duplicate()
	s.sort()
	var n := s.size()
	var m := s[n / 2]
	var below := 0
	var same := 0
	for x in s:
		if x < m:
			below += 1
		elif x == m:
			same += 1
	return float(m) - 0.5 + (n * 0.5 - below) / float(maxi(same, 1))


static func percentile(v: PackedInt32Array, p: float) -> int:
	if v.is_empty():
		return 0
	var s := v.duplicate()
	s.sort()
	return s[clampi(int(floor(p * (s.size() - 1) + 0.5)), 0, s.size() - 1)]


## Zeile für Log/Diagnose.
func summary(key: String, target: String, v: PackedInt32Array) -> String:
	var goal: Array = TARGETS.get(key, {}).get(target, [0.0, 0.0, 0.0])
	var med := median(v)
	var dev: float = (med - goal[0]) / maxf(goal[0], 1e-3) * 100.0
	var cs := ""
	var keys := causes.keys()
	keys.sort_custom(func(a, b): return causes[a] > causes[b])
	for c in keys:
		cs += "%s %d%% " % [c, roundi(100.0 * causes[c] / maxf(v.size(), 1))]
	var zs := ""
	for z in DamageModel.Zone.COUNT:
		zs += "%s %d " % [DamageModel.ZONE_NAMES[z].left(4), roundi(100.0 * zone_hits[z] / maxf(hits_total, 1))]
	return "%-6s %-8s Median %5.1f (Ziel %4.1f, %+4.0f %%) P10 %3d P90 %3d (Ziel %d–%d) | %s| Zonen %% %s" % [key, target,
			med, goal[0], dev, percentile(v, 0.1), percentile(v, 0.9), goal[1], goal[2], cs, zs]
