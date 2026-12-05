class_name WarPower
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.7; gehört Strang W, Paket 4): Kriegskraft einer Nation.
##   KK = 100 × (0,4·Industrie + 0,2·Lager + 0,3·Flugzeuge + 0,1·Forschung) + Tier-II-Bonus
## Jeder Anteil liegt in 0..1 (Industrie: Σ Gewicht×output_mul / Σ Gewicht; Lager: mittlerer
## Füllstand der Schlüsselwaren; Flugzeuge: einsatzbereit / Referenz; Forschung: verbraucht /
## Meilenstein-Summe). PO-Antwort 4: Die Zahl sieht man NUR am Planungstisch und in der
## Lagebesprechung; im Flug gibt es nur die grobe Funkmeldung (RadioReports.coarse_change).
## Nur der Server rechnet; Clients bekommen den Wert repliziert (EconomyEvents.war_power).

const WEIGHTS := {industry = 0.4, stocks = 0.2, aircraft = 0.3, research = 0.1}
## PO-Antwort 8: „großer Kriegskraft-Bonus“ für Übergang Tier II (Startwert, Balance Paket 4).
const TIER2_BONUS := 15.0
## Referenz für den Flugzeug-Anteil (plan_m4 §6: Start 7, Hangar max. 10).
const AIRCRAFT_REF := 7.0
## Referenz für den Forschungs-Anteil (3 × 60 + 180 FP).
const RESEARCH_REF := 360.0


## Anteile (je 0..1) + Bonus -> Kriegskraft. parts: {industry, stocks, aircraft, research, bonus}.
static func combine(parts: Dictionary) -> float:
	var v := 0.0
	for k in WEIGHTS:
		v += float(WEIGHTS[k]) * clampf(float(parts.get(k, 0.0)), 0.0, 1.0)
	return 100.0 * v + float(parts.get("bonus", 0.0))


## Anteile einer Nation aus ihrer Wirtschaft. TODO Paket 4: Lager-Schlüsselwaren, Gewichtung.
static func parts_of(ne: NationEconomy) -> Dictionary:
	var wsum := 0.0
	var wout := 0.0
	for s in ne.structures:
		if s.def == null or s.def.war_power_weight <= 0.0:
			continue
		wsum += s.def.war_power_weight
		wout += s.def.war_power_weight * s.output_mul()
	return {
		industry = wout / wsum if wsum > 0.0 else 0.0,
		stocks = ne.stock_fill_fraction(),
		aircraft = ne.aircraft.operational() / AIRCRAFT_REF if ne.aircraft != null else 0.0,
		research = ne.research.spent / RESEARCH_REF if ne.research != null else 0.0,
		bonus = TIER2_BONUS if ne.research != null and ne.research.tier >= 2 else 0.0,
	}


static func value_of(ne: NationEconomy) -> float:
	return combine(parts_of(ne))
