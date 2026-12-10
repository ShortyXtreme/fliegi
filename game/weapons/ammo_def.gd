class_name AmmoDef
extends Resource
## Schadensmodell P1: eine Geschossart (docs/recherche_schadensmodell.md §2.2, §4.2, §4.3).
## Wirkung im Ziel rechnet DamageModel.apply_projectile(). Werte mit (A) sind Gestaltungswerte.
## Wirkungsindex nach Williams/Gustin [H4]: 7,92 mm = 10, 12,7 mm API ≈ 46, 20 mm HE ≈ 90, Mine ≈ 206.

enum Kind { BALL, AP, INCENDIARY, TRACER, OBSERVATION, HE, MINE, API, HEI }
## NONE = kein Zünder, CONTACT = zündet an der Haut, DELAY = zündet fuse_delay_m hinter dem Eintritt.
enum Fuse { NONE, CONTACT, DELAY }

@export var id: StringName = &""
@export var display_name := ""
@export var kind: Kind = Kind.BALL
@export var caliber_mm := 7.92
@export var mass_kg := 0.0128
## Wucht (Schadenspunkte) bei ref_speed gegen Systeme/Struktur; skaliert mit (v/ref_speed)².
@export var impact_damage := 10.0
## Bezugsgeschwindigkeit (m/s, etwa Auftreffgeschwindigkeit auf 100–250 m).
@export var ref_speed := 700.0
## Durchschlag Panzerstahl (mm, senkrecht) bei ref_speed; skaliert mit (v/ref_speed)^1,4.
@export var pen_mm := 3.0
## Sprengstoff (g). > 0: Sprengwirkung mit Radius 0,12 · he_g^(1/3) m (§4.3).
@export var he_g := 0.0
## Brandwahrscheinlichkeit je Tanktreffer (vor Füllstandsfaktor), z. B. Brand 0,10 [H6].
@export var fire_mul := 0.01
## Splitterwirkung auf Systeme (Sprenggranate 1; Minengeschoss dünnwandig, wirkt über Druck
## auf Haut/Struktur statt über Splitter [H1]).
@export var frag_mul := 1.0
@export var fuse: Fuse = Fuse.NONE
@export var fuse_delay_m := 0.0
## Leuchtspur (sichtbare Bahn) und Lichtblitz beim Treffer (B-Patrone/De Wilde [H3]).
@export var tracer := false
@export var flash := false
## Lochdurchmesser Ein-/Austritt (cm) für Aerodynamik und Darstellung (§2.6).
@export var hole_in_cm := 0.9
@export var hole_out_cm := 1.5


func speed_factor(v: float) -> float:
	return clampf(v / maxf(ref_speed, 1.0), 0.2, 1.4) if v > 0.0 else 1.0


## Durchschlag (mm) bei Auftreffgeschwindigkeit v (m/s, ≤ 0 = Bezugswert).
func pen_at(v: float) -> float:
	return pen_mm * pow(speed_factor(v), 1.4)


## Wucht bei Auftreffgeschwindigkeit v.
func impact_at(v: float) -> float:
	var f := speed_factor(v)
	return impact_damage * f * f


func is_explosive() -> bool:
	return he_g > 0.0


## Radius der Sprengwirkung (m): 6 g -> 0,22 m, 18 g -> 0,31 m.
func blast_radius() -> float:
	return 0.12 * pow(he_g, 1.0 / 3.0) if he_g > 0.0 else 0.0


## Lochfläche (m²) eines Ein- bzw. Austritts.
func hole_area(entry := true) -> float:
	var d := (hole_in_cm if entry else hole_out_cm) * 0.01
	return PI * d * d * 0.25


## Ersatz für Waffen ohne Gurt: Vollgeschoss mit dem alten Nennschaden (WeaponDef.damage).
static func legacy(damage: float, caliber: float, ammo_type: StringName) -> AmmoDef:
	var a := AmmoDef.new()
	a.id = ammo_type
	a.display_name = "Vollgeschoss"
	a.kind = Kind.BALL
	a.caliber_mm = caliber
	a.impact_damage = damage
	a.hole_in_cm = caliber * 0.12
	a.hole_out_cm = caliber * 0.2
	return a
