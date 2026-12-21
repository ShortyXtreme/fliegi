class_name WorkplaceContext
extends RefCounted
## Gefechtsstand: Was RoleTabs von einer Karte braucht, für einen Arbeitsplatz ohne Karte (gleiche Felder wie
## StrategyMap: view, access, tab, peer, Auswahl, nation_ai, is_occupant()). workplace = true schaltet RoleTabs auf
## die Tagesarbeit der Rolle (ohne große Entscheidungen).

var view: NationView
var access: int = MapAccess.Access.PLAN
var tab := 0
var peer := 1
var selected_id := 0
var selected_plot := 0
var selected_pos := Vector3.INF
var nation_ai: NationAI = null
var workplace := true


func _init(p_view: NationView = null, p_role := 0, p_peer := 1) -> void:
	view = p_view
	tab = p_role
	peer = p_peer


func is_occupant() -> bool:
	return RoleService.current != null and view != null and RoleService.current.occupant(view.nation_id, tab) == peer
