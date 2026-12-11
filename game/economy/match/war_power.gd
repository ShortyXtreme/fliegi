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


## Anteile einer Nation aus ihrer Wirtschaft (Lager: mittlerer Füllstand der Schlüsselwaren über alle
## nicht zerstörten Lager mit Kapazität; Flugzeuge: einsatzbereit / 7; Forschung: verbraucht / 360).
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
		stocks = ne.stock_fill_cached(),
		aircraft = ne.aircraft.operational() / AIRCRAFT_REF if ne.aircraft != null else 0.0,
		research = minf(ne.research.spent / RESEARCH_REF, 1.0) if ne.research != null else 0.0,
		bonus = TIER2_BONUS if ne.research != null and ne.research.tier >= 2 else 0.0,
	}


static func value_of(ne: NationEconomy) -> float:
	return combine(parts_of(ne))


## Schritt (SimClock Phase WAR_POWER): Wert und Höchstwert der Nation setzen; Ereignis war_power nur,
## wenn sich der gerundete Wert ändert (Log/Netz schonen).
static func update(ne: NationEconomy) -> float:
	if not Authority.is_server():
		return ne.war_power
	return update_raw(ne)


## Ohne Autoritätsprüfung (Economy.tick prüft einmal je Schritt).
static func update_raw(ne: NationEconomy) -> float:
	var v := value_of(ne)
	var changed := roundi(v) != roundi(ne.war_power)
	ne.war_power = v
	ne.war_power_peak = maxf(ne.war_power_peak, v)
	if changed:
		EconomyEvents.bus().war_power.emit(ne.nation_id, snappedf(v, 0.1))
	return v


## Grobe Schätzung der feindlichen Kriegskraft aus dem eigenen Wissen (PO 05.12.: „stark / mittel /
## schwach“ am Planungstisch). known_frac = Anteil (0..1) der bekannten, nicht zerstörten Industrie
## am bekannten Bestand; ohne Wissen &"unknown".
static func coarse_estimate(known_frac: float, known_count: int) -> StringName:
	if known_count <= 0:
		return &"unknown"
	if known_frac >= 0.7:
		return &"strong"
	return &"medium" if known_frac >= 0.4 else &"weak"
