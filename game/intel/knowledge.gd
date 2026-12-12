class_name Knowledge
extends RefCounted
## M4 (Strang R, Paket R1): Lese-Helfer auf dem Wissen EINER Nation (ergänzt die eingefrorene
## NationView). Alles hier liest fremde Ziele nur aus dem Intel der Nation bzw. aus den
## Gebietshinweisen des IntelService – nie aus der Wahrheit (faire KI, MP-Regel 4).
##  * enemy_estimate(): feindliche Kriegskraft grob („stark / mittel / schwach“, PO 05.12.) aus den
##    bekannten Feindgebäuden (Zustand aus dem Intel, unbekannter Zustand zählt als intakt),
##    gewichtet nach dem Kriegskraft-Gewicht ihres Typs (StructureDef, statische Daten).
##  * hints()/next_search_point(): grobe Richtung des Gegners und das nächste nicht aufgeklärte
##    Gebiet (Aufklärungsflüge von Mensch und KI).

const ESTIMATE_TEXT := {&"strong": "stark", &"medium": "mittel", &"weak": "schwach", &"unknown": "unbekannt"}


## Grobe Schätzung der Kriegskraft einer Feindnation: {label: StringName, text, known: int,
## frac: float, age_s: float (Alter der ältesten Zustandsinfo der gewerteten Gebäude, INF = keine)}.
static func enemy_estimate(view: NationView, enemy: int, now_s: float) -> Dictionary:
	var wsum := 0.0
	var wout := 0.0
	var known := 0
	var newest := INF
	if view != null:
		for r in view.enemy_known(DamageEvent.TargetKind.STRUCTURE) + view.enemy_known(DamageEvent.TargetKind.BRIDGE):
			if r.owner_nation != enemy or r.type == &"":
				continue
			var d := Economy.load_def(r.type)
			if d == null or d.war_power_weight <= 0.0:
				continue
			known += 1
			wsum += d.war_power_weight
			var mul := 1.0
			match r.state:
				Structure.State.DAMAGED:
					mul = 0.5
				Structure.State.DESTROYED:
					mul = 0.0
			wout += d.war_power_weight * mul
			newest = minf(newest, r.state_age_s(now_s))
	var frac := wout / wsum if wsum > 0.0 else 0.0
	var label := WarPower.coarse_estimate(frac, known)
	return {label = label, text = String(ESTIMATE_TEXT.get(label, "unbekannt")), known = known, frac = frac, age_s = newest}


## Grobe Feindgebiete (Startwissen) der Nation.
static func hints(view: NationView) -> Array:
	var svc := IntelService.current
	return svc.hints(view.nation_id) if svc != null and view != null else []


## Nächster Suchpunkt für einen Aufklärungsflug: nicht (oder vor max_age_s nicht mehr) gesehenes
## Raster im ersten Gebietshinweis, nächster zu from. Vector3.INF = nichts mehr offen.
static func next_search_point(view: NationView, from: Vector3, now_s: float, max_age_s := 1800.0) -> Vector3:
	var svc := IntelService.current
	if svc == null or view == null:
		return Vector3.INF
	for h in svc.hints(view.nation_id):
		var pts := svc.unexplored_points(view.nation_id, h, from, now_s, max_age_s, 1)
		if not pts.is_empty():
			return pts[0]
	return Vector3.INF


## Bekannte Feindgebäude eines Typs (aufsteigende Id).
static func known_of_type(view: NationView, type: StringName) -> Array[IntelRecord]:
	var out: Array[IntelRecord] = []
	if view == null:
		return out
	for r in view.enemy_known():
		if r.type == type:
			out.append(r)
	return out


## Lesbarer Name eines bekannten Feindziels (Typ aus dem Intel, Nation) – Funk und Karte.
static func target_name(r: IntelRecord) -> String:
	if r == null:
		return "unbekanntes Ziel"
	var nm := "Ziel"
	if r.type == &"truck":
		nm = "Kolonne"
	elif r.type != &"":
		var d := Economy.load_def(r.type)
		nm = d.display_name if d != null and d.display_name != "" else String(r.type)
	return "%s %s" % [nm, Nations.display_name(r.owner_nation)]
