class_name WorkshopBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket 14): Werkstatt-KI: Ausrüstung je Sortie (Jäger/Jabo leicht/schwer), Vorbestellungen, Forschungsvorschlag an den Einsatzleiter. Dispatch des Bodenpersonals bleibt in GroundCrewDispatch (M3).


func _init() -> void:
	role = RoleService.Role.WORKSHOP


## TODO Paket 14: SET_LOADOUT je geplanter Sortie (SquadronPlanner).
func think(_now_s: float) -> Array[Dictionary]:
	return []
