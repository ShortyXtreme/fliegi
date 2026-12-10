class_name IntelRecord
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.8, eingefroren): was eine Nation über eine fremde
## Boden-Entität weiß. Standort bleibt nach der Entdeckung bekannt (PO-Antwort 5); Zustand und
## Füllstand tragen einen Zeitstempel und veralten (age_s). Werte sind grob (kein HP, keine Liter).

## Füllstand grob: unbekannt, leer, knapp, gut, voll.
enum Stock { UNKNOWN = -1, EMPTY, LOW, GOOD, FULL }

var entity_id := 0
var kind: int = DamageEvent.TargetKind.STRUCTURE
var owner_nation: int = Nations.NONE
## Gebäudetyp (StructureDef.id) bzw. &"truck", &"convoy", &"flak" – was der Beobachter erkannt hat.
var type: StringName = &""
var position := Vector3.ZERO
var discovered_s := 0.0
var seen_s := 0.0
## Structure.State oder -1 (unbekannt) und wann zuletzt gesehen.
var state := -1
var state_seen_s := -1.0
var stock: int = Stock.UNKNOWN
## Quelle der letzten Meldung (IntelService.Source) und Güte 0..1 (Unschärfe der Position/Anzahl).
var source := 0
var quality := 1.0


func age_s(now_s: float) -> float:
	return maxf(now_s - seen_s, 0.0)


func state_age_s(now_s: float) -> float:
	return INF if state_seen_s < 0.0 else maxf(now_s - state_seen_s, 0.0)


func to_array() -> Array:
	return [entity_id, kind, owner_nation, String(type), position.x, position.y, position.z,
		discovered_s, seen_s, state, state_seen_s, stock, source, quality]


static func from_array(a: Array) -> IntelRecord:
	var r := IntelRecord.new()
	if a.size() < 14:
		return r
	r.entity_id = a[0]
	r.kind = a[1]
	r.owner_nation = a[2]
	r.type = StringName(a[3])
	r.position = Vector3(a[4], a[5], a[6])
	r.discovered_s = a[7]
	r.seen_s = a[8]
	r.state = a[9]
	r.state_seen_s = a[10]
	r.stock = a[11]
	r.source = a[12]
	r.quality = a[13]
	return r
