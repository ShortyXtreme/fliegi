class_name ServiceRecord
extends RefCounted
## M4 (Paket 0a-Stub, docs/m4_vertrag.md §3.9; Inhalt Strang R, Pakete R2/R6): Dienstbilanz je
## Nation und Rolle (Recherche 3.0 A/B): Kennzahlen, alle 10 min eine Highlight-Zeile je Rolle,
## Kettenkredit light (jede Lieferung trägt Rolle und Peer, die sie veranlasst haben:
## Convoy.ordered_by_role/peer). Keine Zahlen im Flug – die Bilanz zeigt der Tisch bzw. das Partieende.

const HIGHLIGHT_EVERY_S := 600.0
## Kennzahl -> Text für die Highlight-Zeile (Mehrzahl).
const LABELS := {&"deliveries": "Lieferungen ans Ziel gebracht", &"repairs": "Bauaufträge fertig",
	&"focus_set": "Schwerpunkte gesetzt", &"focus_met": "Schwerpunktziele erfüllt", &"major_raids": "Großangriffe",
	&"alarms": "Alarmstarts", &"briefings_accepted": "Vorschläge umgesetzt", &"discoveries": "Feindziele entdeckt",
	&"plots": "Feindverbände gemeldet", &"loadouts": "Maschinen umgerüstet", &"command_points": "Befehlspunkte eingesetzt",
	&"enemy_hits": "Treffer auf Feindziele", &"convoys_lost": "Kolonnen verloren"}

var nation_id: int = Nations.NONE
## role -> {kennzahl: wert}
var stats := {}
## [{t, role, text}]
var highlights: Array = []
## Stand der Kennzahlen bei der letzten Highlight-Zeile (Zuwachs je Zeitraum).
var _last := {}


func add(role: int, key: StringName, amount := 1.0) -> void:
	if not stats.has(role):
		stats[role] = {}
	stats[role][key] = float(stats[role].get(key, 0.0)) + amount


func get_stat(role: int, key: StringName) -> float:
	return float(stats.get(role, {}).get(key, 0.0))


## Ereigniszeile ins Protokoll (z. B. „Schwerpunkt erfüllt“).
func note(t: float, role: int, text: String) -> void:
	highlights.append({t = t, role = role, text = text})
	while highlights.size() > 100:
		highlights.pop_front()


## Highlight-Zeile einer Rolle für den letzten Zeitraum (größter Zuwachs), "" = nichts passiert.
func highlight(role: int, now_s: float) -> String:
	var cur: Dictionary = stats.get(role, {})
	var prev: Dictionary = _last.get(role, {})
	var best_k: StringName = &""
	var best_v := 0.0
	var keys := cur.keys()
	keys.sort()
	for k in keys:
		var dv := float(cur[k]) - float(prev.get(k, 0.0))
		if dv > best_v + 1e-6:
			best_v = dv
			best_k = k
	_last[role] = cur.duplicate()
	if best_k == &"":
		return ""
	var txt := "%s: %d %s" % [RoleService.ROLE_NAMES[role], roundi(best_v), LABELS.get(best_k, String(best_k))]
	note(now_s, role, txt)
	return txt


func to_array() -> Array:
	return [nation_id, stats.duplicate(true), highlights.duplicate(true)]
