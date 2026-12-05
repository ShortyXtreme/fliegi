class_name SupplyBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket 14): Nachschub-KI: Standardfahrplan nach Mindestbeständen (Abfahrt, sobald ein Ziellager darunter fällt, frühestens alle 6 min je Kolonne), Begleitschutz bei Feindsichtung, Wald-Halt bei Postenmeldung, Ersatzanteil bei knappem Flugbenzin.


func _init() -> void:
	role = RoleService.Role.SUPPLY


## TODO Paket 14: DISPATCH_CONVOY/REQUEST_ESCORT/CONVOY_HALT nach Lagerständen und Plots.
func think(_now_s: float) -> Array[Dictionary]:
	return []
