class_name TableEpoch
extends RefCounted
## Planungstisch 3D (docs/planungstisch_konzept.md §3): Epochen-Stufen des Tisches als Daten. Der Tisch wird mit der
## Forschung bzw. dem künftigen Einsatzleiter-Upgrade „Planungstisch“ moderner:
##   Tier I   „Kartentisch“: Papierkarte, Holzfiguren, Bankierslampe, Kreidetafel, Zettel (jetzt).
##   Tier II  „Plotting-Board“: Plexiglas über der Karte, lackierte Figuren mit Messing, Plotter-Rechen, Telefon.
##   Tier III „Lagetisch beleuchtet“: Mattglas von unten beleuchtet (Seeburg-artig) – nur Daten, noch nicht gebaut.
## tier_for() liest NUR den Forschungsstand der eigenen Nation (keine neue Logik, kein neuer Forschungsknoten).

const TIERS := {
	1: {id = 1, name = "Kartentisch", wood = Color(0.40, 0.26, 0.15), paper = Color(0.86, 0.84, 0.78),
		glass = false, lit_from_below = false, lamp_color = Color(1.0, 0.94, 0.85), lamp_energy = 0.95,
		figure_roughness = 0.62, figure_metallic = 0.0, phone = false, rake = false, slide_s = 0.55,
		folder = Color(0.80, 0.69, 0.48), board = Color(0.13, 0.16, 0.13)},
	2: {id = 2, name = "Plotting-Board", wood = Color(0.33, 0.20, 0.11), paper = Color(0.90, 0.88, 0.81),
		glass = true, lit_from_below = false, lamp_color = Color(1.0, 0.95, 0.87), lamp_energy = 1.0,
		figure_roughness = 0.32, figure_metallic = 0.15, phone = true, rake = true, slide_s = 0.38,
		folder = Color(0.74, 0.70, 0.56), board = Color(0.12, 0.14, 0.13)},
	3: {id = 3, name = "Lagetisch beleuchtet", wood = Color(0.22, 0.22, 0.22), paper = Color(0.80, 0.86, 0.82),
		glass = true, lit_from_below = true, lamp_color = Color(0.85, 0.95, 1.0), lamp_energy = 2.0,
		figure_roughness = 0.25, figure_metallic = 0.3, phone = true, rake = true, slide_s = 0.25,
		folder = Color(0.66, 0.68, 0.64), board = Color(0.10, 0.12, 0.12)},
}
## Forschungsknoten, die eine Stufe freischalten (einer genügt). `planning_table_2/3` = künftiges
## Einsatzleiter-Upgrade „Planungstisch“ (Entscheidungslog 22.11.2026); gibt es den Knoten nicht, zählt er nicht.
const UPGRADE_NODES := {2: [&"tier2", &"planning_table_2"], 3: [&"planning_table_3"]}
## Höchste Stufe, die schon gebaut ist (Tier III nur Daten).
const BUILT_MAX := 2

## Für Bilder/Tests: feste Stufe (0 = aus dem Forschungsstand).
static var override_tier := 0


## Stufe des Tisches einer Nation aus ihrem Forschungsstand.
static func tier_for(ne: NationEconomy) -> int:
	if override_tier > 0:
		return clampi(override_tier, 1, BUILT_MAX)
	var t := 1
	if ne == null or ne.research == null:
		return t
	for tier in [2, 3]:
		for id in UPGRADE_NODES[tier]:
			if ne.research.is_done(id):
				t = maxi(t, tier)
	return mini(t, BUILT_MAX)


static func style(tier: int) -> Dictionary:
	return TIERS.get(clampi(tier, 1, 3), TIERS[1])


static func tier_name(tier: int) -> String:
	return "Tier %s – %s" % ["I".repeat(clampi(tier, 1, 3)) if tier < 3 else "III", String(style(tier).name)]
