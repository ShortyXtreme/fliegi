class_name CommandBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket 14): Einsatzleiter-KI. Persönlichkeit „Industrieller“: Ziel-Graph mit Prioritäten nach Kriegskraft-Gewicht ÷ Abwehr (Raffinerie, dann Kolonnen, dann Brücke), Schwerpunkte, Befehlspunkte, Lagebesprechung mit 3 Vorschlägen, Forschungswahl. Ziele NUR aus view.enemy_known() (faire KI).


func _init() -> void:
	role = RoleService.Role.COMMAND


## TODO Paket 14: SET_FOCUS/ORDER_MAJOR_RAID/CHOOSE_RESEARCH aus Intel und eigener Lage; Aufklärungsflüge anfordern, solange wenig bekannt ist.
func think(_now_s: float) -> Array[Dictionary]:
	return []
