class_name Sortie
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.10, eingefroren): Auftrag an KI-Piloten (und Auftragstafel
## für Menschen). SquadronPlanner (Strang R) erzeugt Sorties aus Schwerpunkten/Befehlen,
## AIPilotBrain (Strang A, Pakete 12a/b) fliegt sie. Ziele müssen im Intel der Nation bekannt
## sein (validate) – die KI greift nur entdeckte Ziele an (PO-Antwort 5).

enum Kind { PATROL, ESCORT, INTERCEPT, CONVOY_HUNT, STRIKE, RECON_FLIGHT }
enum State { PLANNED, RALLY, EN_ROUTE, ATTACK, RETURN, DONE, ABORTED }

var id := 0
var nation_id: int = Nations.NONE
var kind: int = Kind.PATROL
## Ziel: Bodenziel (Intel-Id), Plot-Id (INTERCEPT), Schützling (ESCORT: Sortie-Id) bzw. Ort.
var target_id := 0
var plot_id := 0
var escort_of := 0
var target_pos := Vector3.ZERO
## Zeitfenster (Partie-s) und Sammeln vor dem Angriff über dem eigenen Platz (2–5 min).
var window_start_s := 0.0
var window_end_s := 0.0
var rally_s := 0.0
## Ausrüstung (StoresState.Loadout) und zugeteilte Maschinen (entity_id).
var loadout: int = StoresState.Loadout.FIGHTER
var aircraft_ids := PackedInt32Array()
var state: int = State.PLANNED
## Kopfgeld-Zuschlag (Auftragstafel K3: 0/25/50 %) und Schwerpunkt-Treffer.
var bounty_pct := 0


## Darf diese Sortie so fliegen? Bodenziele nur, wenn das Intel sie kennt.
func validate(view: NationView) -> bool:
	match kind:
		Kind.STRIKE, Kind.CONVOY_HUNT:
			return target_id != 0 and view.can_target(target_id)
		Kind.INTERCEPT:
			return plot_id != 0
		Kind.ESCORT:
			return escort_of != 0
	return true


func to_array() -> Array:
	return [id, nation_id, kind, target_id, plot_id, escort_of, target_pos.x, target_pos.y,
		target_pos.z, window_start_s, window_end_s, rally_s, loadout, aircraft_ids, state, bounty_pct]
