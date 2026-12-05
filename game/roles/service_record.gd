class_name ServiceRecord
extends RefCounted
## M4 (Paket 0a-Stub, docs/m4_vertrag.md §3.9; Inhalt Strang R, Paket 18): Dienstbilanz je
## Nation und Rolle (Recherche 3.0 A/B): Kennzahlen, alle 10 min eine Highlight-Zeile mit
## Folgekette, Kettenkredit light (jede Lieferung trägt Rolle und Peer, die sie veranlasst haben).

const HIGHLIGHT_EVERY_S := 600.0

var nation_id: int = Nations.NONE
## role -> {kennzahl: wert}
var stats := {}
## [{t, role, text}]
var highlights: Array = []


func add(role: int, key: StringName, amount := 1.0) -> void:
	if not stats.has(role):
		stats[role] = {}
	stats[role][key] = float(stats[role].get(key, 0.0)) + amount


func get_stat(role: int, key: StringName) -> float:
	return float(stats.get(role, {}).get(key, 0.0))


## Highlight-Zeile bauen. TODO Paket 18.
func highlight(_role: int, _now_s: float) -> String:
	return ""
