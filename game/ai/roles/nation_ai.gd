class_name NationAI
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.10, eingefroren; Inhalt Strang R, Paket 14): Nations-KI =
## Summe der Rollen-KIs (GDD-Entscheidung 4). Für JEDE Nation (auch die des Spielers) gibt es
## eine NationAI; sie lässt je Rolle die RoleBrain entscheiden, wenn die Rolle unbesetzt ist
## (oder der Mensch fliegt und Automatik ≥ ROUTINE). Keine Ressourcenboni, gleiche Daten für
## beide Nationen (Abnahme 6). Läuft im SimClock (Phase BRAINS, Reihenfolge nach Rolle).

var nation_id: int = Nations.NONE
## Rolle -> RoleBrain (ohne PILOT: KI-Piloten führt der SquadronPlanner/AIPilotBrain).
var brains := {}


static func create(nation: int) -> NationAI:
	var n := NationAI.new()
	n.nation_id = nation
	n.brains[RoleService.Role.COMMAND] = CommandBrain.new().setup(nation, RoleService.Role.COMMAND)
	n.brains[RoleService.Role.SUPPLY] = SupplyBrain.new().setup(nation, RoleService.Role.SUPPLY)
	n.brains[RoleService.Role.FIELD] = FieldBrain.new().setup(nation, RoleService.Role.FIELD)
	n.brains[RoleService.Role.WORKSHOP] = WorkshopBrain.new().setup(nation, RoleService.Role.WORKSHOP)
	n.brains[RoleService.Role.RECON] = ReconBrain.new().setup(nation, RoleService.Role.RECON)
	return n


## Soll die KI diese Rolle gerade führen?
static func ai_drives(nation: int, role: int) -> bool:
	var rs := RoleService.current
	if rs == null:
		return true
	return rs.ai_drives(nation, role)


## Ein Schritt: alle Rollen in fester Reihenfolge. Rückgabe: eingereichte Befehle.
func tick(step_index: int) -> int:
	var n := 0
	var keys := brains.keys()
	keys.sort()
	for r in keys:
		if ai_drives(nation_id, r):
			n += (brains[r] as RoleBrain).tick(step_index)
	return n


## Im SimClock anmelden (Phase BRAINS, id = 0).
func register(clock: SimClock) -> void:
	clock.register(SimClock.Phase.BRAINS, nation_id, 0, tick)
