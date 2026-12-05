class_name StrategyMap
extends Control
## M4 (Paket 0a-Stub, docs/m4_vertrag.md §3.11; Inhalt Strang R, Paket 16/17): Strategiekarte.
## Zeigt NUR, was NationView liefert: eigene Gebäude (Ampel + Engpass), eigene Kolonnen (ETA),
## entdeckte Feindziele mit Alter (verblassen), Plots, Schwerpunkte. Zahlen (Lager, Kriegskraft)
## nur mit MapAccess.PLAN im Reiter der zuständigen Rolle. Aktionen gehen als RoleCommand über
## RoleService.submit(peer, nation, role, cmd) – nie direkt an die Systeme.

signal command_requested(role: int, cmd: Dictionary)

var view: NationView
var access: int = MapAccess.Access.NONE
## Aktiver Reiter (RoleService.Role).
var tab: int = RoleService.Role.COMMAND
var peer := 1


func setup(p_view: NationView, p_access: int, p_peer := 1) -> void:
	view = p_view
	access = p_access
	peer = p_peer


## Einträge, die die Karte gerade zeigen darf: [{id, kind, pos, age_s, own}]. Feinde nur aus Intel.
func visible_entries(now_s: float) -> Array:
	var out := []
	if view == null or not MapAccess.can_view_map(access):
		return out
	for r in view.enemy_known():
		out.append({id = r.entity_id, kind = r.kind, pos = r.position, age_s = r.age_s(now_s), own = false})
	var ne := view.own()
	if ne != null:
		for s in ne.structures:
			out.append({id = s.id, kind = DamageEvent.TargetKind.STRUCTURE, pos = s.position, age_s = 0.0, own = true})
	return out


## Befehl aus einem Reiter. Ohne PLAN-Zugang abgelehnt.
func request(role: int, cmd: Dictionary) -> int:
	if not MapAccess.can_plan(access):
		return RoleService.Result.NOT_ALLOWED
	command_requested.emit(role, cmd)
	if RoleService.current == null:
		return RoleService.Result.INVALID
	return RoleService.current.submit(peer, view.nation_id, role, cmd)
