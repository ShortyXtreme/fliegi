class_name OrdnanceDef
extends Resource
## M4 (Paket 0b, docs/m4_vertrag.md §3.5, eingefroren): Daten einer Abwurfwaffe (.tres in
## weapons/ordnance/data/). Werte aus plan_m4 §6. Strang A darf Felder ergänzen.

## = Goods.BOMB50 / Goods.BOMB250 (Lagertyp im AmmoBunker, Warenname der Kette).
@export var id: StringName = &"bomb50"
@export var display_name := "SC 50"
## Masse der Bombe (kg) und Masse des Trägers/Schlosses (kg, bleibt nach dem Abwurf am Flugzeug).
@export var mass_kg := 50.0
@export var rack_mass_kg := 5.0
## Zusatzwiderstand Cd·A am Flugzeug (m²) solange angehängt (je Stück).
@export var drag_area := 0.01
## Fall: a = g − k·|v|·v (wie Ballistics), k bei Meereshöhe (1/m).
@export var ballistic_k := 1.2e-4
## Sprengwirkung: voller Schaden bis blast_inner_m, linear auf 0 bei blast_outer_m.
@export var damage := 400.0
@export var blast_inner_m := 5.0
@export var blast_outer_m := 20.0
## Flugzeuge in diesem Umkreis (m) werden beschädigt (eigene Maschine bei Tiefabwurf).
@export var aircraft_radius_m := 30.0
## Zünderverzögerung nach Aufschlag (s, Tiefangriff-Selbstschutz).
@export var fuse_delay_s := 0.5
## Modell (Paket 19a). Passt nur an Aufhängungen mit hardpoint_max_kg ≥ mass_kg.
@export var model_path := ""


## Schaden im Abstand d (linearer Abfall zwischen innerem und äußerem Radius).
func damage_at(d: float) -> float:
	if d <= blast_inner_m:
		return damage
	if d >= blast_outer_m:
		return 0.0
	return damage * (blast_outer_m - d) / maxf(blast_outer_m - blast_inner_m, 1e-3)
