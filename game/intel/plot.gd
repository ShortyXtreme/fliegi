class_name Plot
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.8): Luftlage-Meldung (Posten, Sichtmeldung) – unscharf.
## Anzahl als Spanne (±50 %), Höhe in 3 Bändern, Kurs grob. Plot-Tisch (Platzleitung) und
## FieldBrain/SquadronPlanner arbeiten nur mit Plots, nie mit echten Flugzeugpositionen.

enum AltBand { LOW, MID, HIGH }

var id := 0
var position := Vector3.ZERO
var heading_deg := 0.0
var count_min := 1
var count_max := 1
var alt_band: int = AltBand.MID
var seen_s := 0.0
var source := 0
## Kreisen über einem Platz (Sammeln vor einem Angriff, plan_m4 §3.5).
var circling := false


func to_array() -> Array:
	return [id, position.x, position.y, position.z, heading_deg, count_min, count_max, alt_band,
		seen_s, source, 1 if circling else 0]
