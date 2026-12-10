class_name ReconBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket 14): Aufklärungs-KI (in M4 ohne Menschen-Sitz): 5 Beobachtungsposten je Nation, Meldungen mit Unschärfe (Anzahl ±50 %, 3 Höhenbänder, 20–40 s Verzögerung), Sichtmeldung beim Überflug, Feindbild altert, schlägt Aufklärungsflüge vor.


func _init() -> void:
	role = RoleService.Role.RECON


## TODO Paket 14: Posten über IntelService.observe/Plots; Vorschläge RECON_FLIGHT an den Einsatzleiter (RequestBus).
func think(_now_s: float) -> Array[Dictionary]:
	return []
