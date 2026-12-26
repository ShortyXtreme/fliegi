class_name HonorBoard
extends Node3D
## Piloten-Karriere (PO 25.12.2026): Ehrentafel im Büro-Anbau – Messingschild-Tafel an der Hallenwand über den
## Regalen. Oben die Gefallenen, Gefangenen und Vermissten dieser Partie (Nation), darunter „Frühere Partien“ aus der
## lokalen Chronik (HonorRoll). Liest CareerService/HonorRoll (nur Anzeige). Ursprung = Wandmitte, Vorderseite +Z.

const W := 2.2
const H := 0.95
const REFRESH_S := 2.0

var nation_id: int = Nations.BLUE
var text: Label3D
var _t := 0.0


func _ready() -> void:
	name = "Ehrentafel"
	var b := HallProps.board(self, W, H, Color(0.20, 0.13, 0.08), "EHRENTAFEL", Vector3.ZERO)
	HallProps.board_cleats(b, W, H, 0.04)
	text = HallProps.label(b, "", Vector3(-W * 0.5 + 0.08, H * 0.5 - 0.16, 0.02), 0.0019, 28, Color(0.86, 0.74, 0.46))
	text.name = "Gravur"
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.visibility_range_end = 30.0
	text.set_meta("keep", true)
	refresh()


func _process(dt: float) -> void:
	_t += dt
	if _t >= REFRESH_S:
		_t = 0.0
		refresh()


func refresh() -> void:
	if text != null:
		text.text = "\n".join(lines(nation_id))


## Zeilen (Tests): diese Partie, dann frühere Partien.
static func lines(nation: int) -> PackedStringArray:
	var out := PackedStringArray()
	var cs := CareerService.current
	var now: Array = []
	if cs != null:
		for e in cs.honor:
			if int(e.nation) == nation:
				now.append(e)
		for rec: PilotRecord in cs.pilots.get(nation, []):
			if rec.status == PilotRecord.Status.MISSING:
				now.append({name = rec.full_name(), fate = "vermisst", sorties = rec.sorties, kills = rec.kills})
	if now.is_empty():
		out.append("Diese Partie: noch niemand verloren.")
	else:
		for i in range(now.size() - 1, maxi(now.size() - 7, -1), -1):
			out.append(HonorRoll.line(now[i]))
	var old := HonorRoll.recent(5)
	if not old.is_empty():
		out.append("")
		out.append("Frühere Partien:")
		for e in old:
			out.append(HonorRoll.line(e))
	return out
