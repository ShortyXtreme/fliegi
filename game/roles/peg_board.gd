class_name PegBoard
extends RefCounted
## Gefechtsstand (docs/arbeitsplaetze_konzept.md „Rollenwahl“): Logik des Steckbretts am Eingang. Je Rolle ein Haken:
## Namensschild aufhängen = Rolle übernehmen, abnehmen = an die KI abgeben – ausschließlich über RoleService
## (request_take/release, server-autoritativ). Freie Rollen tragen das „KI“-Schild. Jeder sieht dieselben Schilder.

const ROLES: Array[int] = [RoleService.Role.COMMAND, RoleService.Role.SUPPLY, RoleService.Role.FIELD,
	RoleService.Role.WORKSHOP, RoleService.Role.RECON]
const BOARD_NAMES := ["Einsatzleiter", "Nachschub", "Platzleitung", "Werkstatt & Bodenpersonal", "Aufklärung"]
const AI_PLATE := "KI"


static func role_title(role: int) -> String:
	var i := ROLES.find(role)
	return BOARD_NAMES[i] if i >= 0 else RoleService.ROLE_NAMES[role]


## Text des Schildes am Haken (für alle gleich).
static func plate_text(peer: int) -> String:
	return AI_PLATE if peer <= 0 else "Spieler %d" % peer


## Schilder des Bretts: [{role, title, peer, plate, ai}] in fester Reihenfolge.
static func plates(rs: RoleService, nation: int) -> Array:
	var out: Array = []
	for r in ROLES:
		var p := rs.occupant(nation, r) if rs != null else 0
		out.append({role = r, title = role_title(r), peer = p, plate = plate_text(p), ai = p <= 0})
	return out


## Namensschild aufhängen (übernehmen). Rückgabe RoleService.Result.
static func hang(rs: RoleService, peer: int, nation: int, role: int) -> int:
	if rs == null:
		return RoleService.Result.INVALID
	if not ROLES.has(role):
		return RoleService.Result.BAD_ROLE
	return rs.request_take(peer, nation, role)


## Namensschild abnehmen (abgeben). Rückgabe RoleService.Result.
static func unhang(rs: RoleService, peer: int, nation: int, role: int) -> int:
	if rs == null:
		return RoleService.Result.INVALID
	return rs.release(peer, nation, role)


## Hängt mein Schild an diesem Haken?
static func is_mine(rs: RoleService, peer: int, nation: int, role: int) -> bool:
	return rs != null and peer > 0 and rs.occupant(nation, role) == peer
