class_name ResearchBoard
extends Node3D
## M4.9 (PO-Zusatzauftrag 25.12.2026): Forschungstafel an der Rückwand des Büro-Anbaus – für alle lesbar, was die
## eigene Nation schon erforscht hat und was gerade läuft (mit Fortschritt). Kreideschrift auf grüner Tafel, je
## Forschungsknoten eine Zeile: „✓“ erforscht, „▶ 45 %“ in Arbeit, „·“ offen. Liest Economy (nur Anzeige).
## Ursprung = Boden an der Wand, Vorderseite +Z.

const W := 2.0
const H := 1.3
const Y := 1.72
const REFRESH_S := 2.0

var nation_id: int = Nations.BLUE
var text: Label3D
var _t := 0.0


func _ready() -> void:
	name = "Forschungstafel"
	var b := HallProps.board(self, W, H, Color(0.14, 0.20, 0.17), "FORSCHUNG", Vector3(0, Y, 0))
	HallProps.board_cleats(b, W, H, 0.04)
	text = HallProps.label(b, "", Vector3(-W * 0.5 + 0.1, H * 0.5 - 0.22, 0.02), 0.0024, 30, Color(0.93, 0.93, 0.88))
	text.name = "Kreide"
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.line_spacing = 3.0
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


## Zeilen der Tafel (Tests): je Knoten Zeichen, Name, Fortschritt.
static func lines(nation: int) -> PackedStringArray:
	var out := PackedStringArray()
	var eco := Economy.current
	var ne = eco.nation(nation) if eco != null else null
	if ne == null or ne.research == null:
		out.append("(keine Forschung)")
		return out
	var r: Research = ne.research
	# M4.13: nach Ordnern der Werkstatt sortiert (ResearchCatalog), mit Ordner in Klammern und Restdauer
	var rate := ResearchCatalog.rate_per_min(ne)
	for f in ResearchCatalog.FOLDERS:
		for id in Research.NODE_IDS:
			if ResearchCatalog.folder_of(id) != f[0]:
				continue
			var nd := r.node(id)
			if nd == null:
				continue
			var nm: String = nd.display_name if nd.display_name != "" else String(id)
			if r.is_done(id):
				out.append("✓  %s  (%s)" % [nm, f[1]])
			elif r.current == id:
				var c := r.current_cost(id)
				var left := ceili((c - r.progress) / rate) if rate > 0.0 else -1
				out.append("▶  %s – %d %%%s" % [nm, roundi(100.0 * clampf(r.progress / c, 0.0, 1.0)) if c > 0.0 else 0,
					(" · noch ≈ %d min" % left) if left >= 0 else ""])
			elif r.can_choose(id):
				out.append("·  %s  (%s)" % [nm, f[1]])
			else:
				out.append("–  %s  (gesperrt)" % nm)
	return out
