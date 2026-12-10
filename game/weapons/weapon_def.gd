class_name WeaponDef
extends Resource
## Daten einer Waffe (Plan M2 §2). Alle Werte in SI-Einheiten.

@export var display_name := "MG"
@export var caliber_mm := 7.92
## Kadenz (Schuss/min) je Waffe.
@export var rpm := 1150.0
## Mündungsgeschwindigkeit (m/s) relativ zum Schützen.
@export var muzzle_velocity := 800.0
## Geschossmasse (kg).
@export var projectile_mass := 0.0128
## Masse je Schuss im Gurt (kg: Patrone + Gurtglied; 7,92 × 57: 35,5 g + ≈ 4 g).
@export var round_mass := 0.040
## Luftwiderstands-Faktor k = ½·ρ·Cd·A/m (1/m) bei Meereshöhe; a = g − k·|v|·v.
## In der Höhe skaliert Ballistics.k_at() mit der Luftdichte.
@export var ballistic_k := 7.0e-4
## Streuung (Standardabweichung je Achse, mrad).
@export var dispersion_mrad := 1.5
## Schaden je Treffer (Zonen-HP, DamageModel).
@export var damage := 10.0
## Leuchtspur jeder n-te Schuss (0 = keine).
@export var tracer_every := 5
## Maximale Reichweite (m); danach verschwindet das Geschoss.
@export var max_range := 1500.0
## Munitionsart für AmmoStore.request().
@export var ammo_type: StringName = &"7.92mm"
## Schadensmodell P1: Gurtung (Geschossarten). null = altes Verhalten (ein Vollgeschoss mit
## damage, Leuchtspur jeder tracer_every-te Schuss).
@export var belt: Belt
## Forschung/Upgrade (P1): Schlüssel der Freischaltung (leer = immer verfügbar), siehe WeaponCatalog.
@export var research_key: StringName = &""
## Optional (Paket 15): Hitze je Schuss, Abkühlung je s, Ladehemmung bei Hitze.
@export var heat_per_shot := 0.0
@export var cool_rate := 0.0
@export var jam_chance_hot := 0.0


## Abstand zweier Schüsse derselben Waffe (s).
func shot_interval() -> float:
	return 60.0 / maxf(rpm, 1.0)


## Lebensdauer eines Geschosses (s), konservativ über die abgebremste Flugzeit.
func lifetime() -> float:
	return Ballistics.time_of_flight(max_range, muzzle_velocity, ballistic_k) + 0.25


var _legacy_ammo: AmmoDef


## Geschossart des Schusses shot_id (Gurt oder Ersatz aus damage).
func ammo_for(shot_id: int) -> AmmoDef:
	if belt != null and not belt.rounds.is_empty():
		return belt.round_at(shot_id)
	if _legacy_ammo == null:
		_legacy_ammo = AmmoDef.legacy(damage, caliber_mm, ammo_type)
	return _legacy_ammo


## Leuchtspur? Mit Gurt aus der Geschossart, sonst jeder tracer_every-te Schuss.
func is_tracer_shot(shot_id: int) -> bool:
	if belt != null and not belt.rounds.is_empty():
		return belt.is_tracer(shot_id)
	return tracer_every > 0 and shot_id % tracer_every == 0
