class_name FieldBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket 14): Platzleitung-KI: Reparatur nach Kriegskraft-Gewicht, Behelf bei Brücken, Neubau an Bauplätzen nach Treffern (Flak), Alarmstart nach der zweiten Postenmeldung, Vektor-Funkspruch.


func _init() -> void:
	role = RoleService.Role.FIELD


## TODO Paket 14: QUEUE_BUILD/REORDER_BUILD/ALARM_START aus Schadenslage und Plots.
func think(_now_s: float) -> Array[Dictionary]:
	return []
