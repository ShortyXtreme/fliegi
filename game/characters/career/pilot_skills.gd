class_name PilotSkills
extends RefCounted
## Piloten-Karriere (docs/piloten_karriere_plan.md §4, PO 25.12.2026): sechs Fähigkeiten, die NUR durch Tun wachsen.
## Erfahrung je Fähigkeit (Punkte) → Stufe 0–3 nach THRESHOLDS; Wirkung „mild“ = 4 % je Stufe, höchstens 12 %
## (PvP-Grenze des PO), Lobby „aus“ = keine Wirkung. Keine Wirkung auf Schaden, Munition oder Tempo.
##
## | Fähigkeit   | verdient durch (je Flug gedeckelt, gutgeschrieben bei Landung) | Wirkung                                   |
## | Beobachtung | Feindmaschinen als Erster in Sichtweite                         | Sichtweite (Spotting) +4 %/Stufe          |
## | G-Toleranz  | Sekunden unter hoher Last ohne Blackout                         | Grauschleier/Blackout-Schwellen +4 %/Stufe|
## | Schießen    | eigene Treffer                                                  | Streuung der Bordwaffen −4 %/Stufe        |
## | Navigation  | Heimkehr nach weitem Flug (> NAV_FAR_M vom Platz)               | Koppelort auf der Kniekarte (Radius)      |
## | Mechanik    | beschädigte Maschine heimgebracht                               | Reparatur der eigenen Maschine +4 %/Stufe |
## | Ruhe        | Treffer eingesteckt und trotzdem gelandet                       | Verwundungsschwelle −4 %/Stufe            |
## KI-Piloten: dieselben Werte, dazu die Abbildung auf AIDifficulty (ai_difficulty_for).

enum { OBSERVE, G_TOL, GUNNERY, NAV, MECH, NERVE }
const COUNT := 6
const NAMES := ["Beobachtung", "G-Toleranz", "Schießen", "Navigation", "Mechanik", "Ruhe unter Beschuss"]
const SHORT := ["Auge", "G", "Schuss", "Navi", "Mech", "Ruhe"]
## Punkte für Stufe 1/2/3.
const THRESHOLDS := [4.0, 12.0, 26.0]
## Höchstens so viel Erfahrung je Fähigkeit und Flug (kein „Farmen“).
const FLIGHT_CAP := [4.0, 4.0, 5.0, 3.0, 3.0, 3.0]
## Wirkung je Stufe (mild) und Obergrenze.
const PER_LEVEL := 0.04
const MAX_EFFECT := 0.12
## Navigation: Koppelort-Radius je Stufe (m) – je besser, desto enger.
const NAV_RADIUS := [0.0, 3000.0, 1800.0, 900.0]
const NAV_FAR_M := 9000.0
## Erfahrung je Ereignis.
const XP_SPOT := 1.0
const XP_G_PER_S := 0.1
const XP_HIT := 0.25
const XP_NAV := 1.5
const XP_MECH := 1.5
const XP_NERVE_PER_HIT := 0.5


static func level_of(xp: float) -> int:
	var l := 0
	for t in THRESHOLDS:
		if xp >= float(t):
			l += 1
	return l


## Multiplikator einer Fähigkeit: 1 + sign × Stufe × 4 % (gedeckelt), Lobby „aus“: 1.
static func mul(rec: PilotRecord, skill: int, sign: float) -> float:
	if rec == null or not CareerRules.skills_on():
		return 1.0
	return 1.0 + sign * minf(rec.skill_level(skill) * PER_LEVEL, MAX_EFFECT)


static func nav_radius(rec: PilotRecord) -> float:
	if rec == null or not CareerRules.skills_on():
		return 0.0
	return float(NAV_RADIUS[clampi(rec.skill_level(NAV), 0, 3)])


## KI-Pilot: eigene Schwierigkeit aus den Fähigkeiten (Anker: Stufe 0 = Grundwert der Lobby, z. B. „erfahren“;
## gleiche Grenze 12 % wie beim Menschen). Rückgabe: neue Ressource (Kopie).
static func ai_difficulty_for(base: AIDifficulty, rec: PilotRecord) -> AIDifficulty:
	if base == null:
		return null
	var d := base.duplicate() as AIDifficulty
	if rec == null or not CareerRules.skills_on():
		return d
	var o := minf(rec.skill_level(OBSERVE) * PER_LEVEL, MAX_EFFECT)
	var gn := minf(rec.skill_level(GUNNERY) * PER_LEVEL, MAX_EFFECT)
	var gt := minf(rec.skill_level(G_TOL) * PER_LEVEL, MAX_EFFECT)
	var nv := minf(rec.skill_level(NERVE) * PER_LEVEL, MAX_EFFECT)
	d.reaction_time = base.reaction_time * (1.0 - o)
	d.aim_error_mrad = base.aim_error_mrad * (1.0 - gn)
	d.g_use = clampf(base.g_use * (1.0 + gt), 0.1, 1.0)
	d.fire_max_error_deg = base.fire_max_error_deg * (1.0 - nv * 0.5)
	return d


## Kurzzeile für Tafeln: „Auge 2 · G 1 · …“ (nur Stufen > 0).
static func summary(rec: PilotRecord) -> String:
	if rec == null:
		return ""
	var parts := PackedStringArray()
	for s in COUNT:
		var l := rec.skill_level(s)
		if l > 0:
			parts.append("%s %d" % [SHORT[s], l])
	return " · ".join(parts) if not parts.is_empty() else "Neuling"
