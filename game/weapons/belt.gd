class_name Belt
extends Resource
## Schadensmodell P1: Gurtung = wiederkehrende Folge von Geschossarten (§2.2). Schuss n einer
## Waffe nutzt rounds[n % size] (shot_id aus WeaponSystem, deterministisch auf allen Rechnern).

@export var display_name := ""
@export var rounds: Array[AmmoDef] = []


func round_at(shot_id: int) -> AmmoDef:
	if rounds.is_empty():
		return null
	return rounds[posmod(shot_id, rounds.size())]


func is_tracer(shot_id: int) -> bool:
	var r := round_at(shot_id)
	return r != null and r.tracer


## Anteil einer Geschossart im Gurt (Statistik/Anzeige).
func share(kind: int) -> float:
	if rounds.is_empty():
		return 0.0
	var n := 0
	for r in rounds:
		if r.kind == kind:
			n += 1
	return float(n) / rounds.size()
