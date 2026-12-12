class_name Plot
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.8): Luftlage-Meldung (Posten, Sichtmeldung) – unscharf.
## Anzahl als Spanne (±50 %), Höhe in 3 Bändern, Kurs grob. Plot-Tisch (Platzleitung) und
## FieldBrain/SquadronPlanner arbeiten nur mit Plots, nie mit echten Flugzeugpositionen.

enum AltBand { LOW, MID, HIGH }
const ALT_BAND_NAMES := ["tief", "mittel", "hoch"]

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
## R1: Nation der gemeldeten Flugzeuge (Feind) und erste Meldung (Plot-Tisch: „seit“).
var owner_nation: int = Nations.NONE
var first_s := 0.0


## R1: Höhenband aus der Flughöhe über NN (m): tief < 1.000 m, mittel < 3.000 m, sonst hoch.
static func band_of(alt_m: float) -> int:
	if alt_m < 1000.0:
		return AltBand.LOW
	return AltBand.MID if alt_m < 3000.0 else AltBand.HIGH


func age_s(now_s: float) -> float:
	return maxf(now_s - seen_s, 0.0)


## Grobe Anzahl als Text („2–4 Maschinen“) – Funk/Plot-Tisch, ohne genaue Zahl.
func count_text() -> String:
	if count_min == count_max:
		return "%d Maschine%s" % [count_min, "" if count_min == 1 else "n"]
	return "%d–%d Maschinen" % [count_min, count_max]


func to_array() -> Array:
	return [id, position.x, position.y, position.z, heading_deg, count_min, count_max, alt_band,
		seen_s, source, 1 if circling else 0, owner_nation, first_s]


static func from_array(a: Array) -> Plot:
	var p := Plot.new()
	if a.size() < 11:
		return p
	p.id = a[0]
	p.position = Vector3(a[1], a[2], a[3])
	p.heading_deg = a[4]
	p.count_min = a[5]
	p.count_max = a[6]
	p.alt_band = a[7]
	p.seen_s = a[8]
	p.source = a[9]
	p.circling = a[10] != 0
	if a.size() >= 13:
		p.owner_nation = a[11]
		p.first_s = a[12]
	return p
