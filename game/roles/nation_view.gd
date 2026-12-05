class_name NationView
extends RefCounted
## M4 (Paket 0a, docs/m4_vertrag.md §3.8/§3.10, eingefroren): Sicht EINER Nation auf die Welt –
## die einzige Lese-Schnittstelle für Rollen-KIs, Strategiekarte, Lagebesprechung und Funk-
## meldungen. Eigene Wirtschaft voll, fremde Ziele nur aus dem Intel (PO-Antwort 5, faire KI).
## Kriegskraft-Zahl und Lagerzahlen gibt es nur mit passender Rolle/Zugang (PO-Antwort 4,
## Realismus-HUD); MapAccess entscheidet, ob ein Mensch gerade planen darf.

var nation_id: int = Nations.NONE


func _init(nation := Nations.NONE) -> void:
	nation_id = nation


## Eigene Wirtschaft (null ohne Economy).
func own() -> NationEconomy:
	return Economy.current.nation(nation_id) if Economy.current != null else null


func intel() -> Intel:
	return IntelService.current.intel(nation_id) if IntelService.current != null else null


## Bekannte fremde Ziele (aufsteigende Id), optional nach Art (DamageEvent.TargetKind).
func enemy_known(kind := -1) -> Array[IntelRecord]:
	var out: Array[IntelRecord] = []
	var i := intel()
	if i == null:
		return out
	for id in i.known_ids(Nations.NONE, kind):
		var r := i.record(id)
		if r.owner_nation != nation_id and Nations.is_hostile(nation_id, r.owner_nation):
			out.append(r)
	return out


## Darf diese Nation das Ziel angreifen/einplanen? Nur entdeckte (Abnahme „KI greift nur
## entdeckte Ziele an“).
func can_target(entity_id: int) -> bool:
	var i := intel()
	return i != null and i.knows(entity_id)


func plots() -> Array[Plot]:
	var i := intel()
	return i.plots if i != null else ([] as Array[Plot])


## Lagerzahlen nur für die zuständige Rolle (StockView).
func stock_for(role: int, good: StringName) -> float:
	if not StockView.visible_for(RoleService.ROLE_KEYS[role]):
		return -1.0
	var ne := own()
	return ne.stock(good) if ne != null else -1.0


## Kriegskraft eigener/fremder Nation – nur mit MapAccess.PLAN (Planungstisch, Lagebesprechung).
## Rückgabe -1 ohne Zugang. Fremde Kriegskraft: Schätzung aus dem Intel (TODO Paket 14).
func war_power(access: int) -> float:
	if access != MapAccess.Access.PLAN:
		return -1.0
	var ne := own()
	return ne.war_power if ne != null else -1.0
