class_name SquadronPlanner
extends RefCounted
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket 13): verteilt die KI-Piloten
## einer Nation auf Sorties nach den Vorgaben des Einsatzleiters (Mensch oder CommandBrain):
## Angriffe ab Ende der Schutzphase alle 8–12 min, Sammeln 2–5 min vorher (EconomyEvents.
## raid_announced, für Posten sichtbar), Reaktion nach Treffer (Patrouille 15 min + Flak-Wunsch
## an die Platzleitung), Mindestreserve 2 Jäger. Maschinen nur aus dem AircraftPool.

const MIN_RESERVE := 2
const RAID_INTERVAL_S := Vector2(480.0, 720.0)
const RALLY_S := Vector2(120.0, 300.0)

var nation_id: int = Nations.NONE
var view: NationView
var rng: RandomNumberGenerator
var sorties: Array[Sortie] = []
var _next := 0


func setup(nation: int) -> SquadronPlanner:
	nation_id = nation
	view = NationView.new(nation)
	rng = SimRng.make(&"squadron", nation)
	return self


## Sortie aufnehmen (nur wenn validate() passt). Rückgabe: Id oder 0.
func add(s: Sortie) -> int:
	if not Authority.is_server() or s == null or not s.validate(view):
		return 0
	_next += 1
	s.id = _next
	s.nation_id = nation_id
	sorties.append(s)
	return s.id


func active() -> Array[Sortie]:
	var out: Array[Sortie] = []
	for s in sorties:
		if s.state != Sortie.State.DONE and s.state != Sortie.State.ABORTED:
			out.append(s)
	return out


## Ein Schritt (SimClock Phase BRAINS, nach NationAI). TODO Paket 13.
func tick(_step_index: int) -> void:
	pass
