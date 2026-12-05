class_name MapAccess
extends RefCounted
## M4 (Paket 0a, docs/m4_vertrag.md §3.11, eingefroren): Wer darf wo was sehen und planen?
## PO-Antwort 6: Planen nur am Planungstisch (Halle/Gefechtsstand); am Boden überall die Karte
## ansehen und funken; im Flug nur funken. PO-Antwort 4: Kriegskraft nur am Planungstisch.
## Realismus-HUD: Lagerzahlen nur die zuständige Rolle an ihrer Tafel (StockView).

enum Access { NONE, VIEW, PLAN }


## Zugang aus Steuerkontext (InputBindings.Context) und ob die Figur am Tisch steht.
static func access_for(context: int, at_table: bool) -> int:
	if context == InputBindings.Context.FLIGHT:
		return Access.NONE
	if at_table:
		return Access.PLAN
	return Access.VIEW


static func can_plan(access: int) -> bool:
	return access == Access.PLAN


static func can_view_map(access: int) -> bool:
	return access >= Access.VIEW


static func can_see_war_power(access: int) -> bool:
	return access == Access.PLAN


## Lagerzahlen: nur am Tisch und nur im Reiter der zuständigen Rolle.
static func can_see_stocks(access: int, role: int) -> bool:
	return access == Access.PLAN and StockView.visible_for(RoleService.ROLE_KEYS[role])
