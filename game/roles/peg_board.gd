class_name PegBoard
extends RefCounted
## Gefechtsstand (docs/arbeitsplaetze_konzept.md „Rollenwahl“): Logik des Steckbretts am Eingang. Je Rolle ein Haken:
## Namensschild aufhängen = Rolle übernehmen, abnehmen = an die KI abgeben – ausschließlich über RoleService
## (request_take/release, server-autoritativ). Freie Rollen tragen das „KI“-Schild. Jeder sieht dieselben Schilder.

const ROLES: Array[int] = [RoleService.Role.COMMAND, RoleService.Role.SUPPLY, RoleService.Role.FIELD,
	RoleService.Role.WORKSHOP, RoleService.Role.RECON]
const BOARD_NAMES := ["Einsatzleiter", "Nachschub", "Platzleitung", "Werkstatt & Bodenpersonal", "Aufklärung"]
const AI_PLATE := "KI"
## M4.7 (Feedback M4.6 L5, PO 23.12.): Übergabezettel hängt am Steckbrett beim eigenen Namensschild –
## „Während ich fliege: …“ (RoleService.Policy). Vorher eine Auswahlliste oben links am Lagetisch.
const HANDOVER_TEXT := ["wie bisher", "sparsam", "aggressiv"]
const HANDOVER_HINT := ["KI führt meine Rollen weiter wie bisher", "KI spart Sprit, Munition und Bauholz",
	"KI greift an und baut schneller"]


static func role_title(role: int) -> String:
	var i := ROLES.find(role)
	return BOARD_NAMES[i] if i >= 0 else RoleService.ROLE_NAMES[role]


## Text des Schildes am Haken (für alle gleich).
static func plate_text(peer: int) -> String:
	return AI_PLATE if peer <= 0 else ServerRequests.name_of(peer)     # M4.8: Spielername (Steam folgt)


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


## Hält der Peer eine Rolle dieser Nation? (Übergabezettel nur dann)
static func holds_any(rs: RoleService, peer: int, nation: int) -> bool:
	if rs == null or peer <= 0:
		return false
	for r in ROLES:
		if rs.occupant(nation, r) == peer:
			return true
	return false


static func handover_text(policy: int) -> String:
	return HANDOVER_TEXT[clampi(policy, 0, HANDOVER_TEXT.size() - 1)]


## Nächste Übergabe-Anweisung (rundum).
static func next_handover(policy: int) -> int:
	return posmod(policy + 1, RoleService.Policy.size())


## Übergabezettel ausfüllen: gilt sofort für alle Rollen des Peers (RoleService.handover) und beim nächsten
## Einsteigen ins Cockpit (MatchSetup.handover_policy → RoleDesk.begin_flight). Rückgabe RoleService.Result.
static func set_handover(rs: RoleService, peer: int, nation: int, policy: int) -> int:
	if rs == null:
		return RoleService.Result.INVALID
	if not holds_any(rs, peer, nation):
		return RoleService.Result.NOT_OCCUPANT
	rs.handover(peer, clampi(policy, 0, RoleService.Policy.size() - 1))
	return RoleService.Result.OK
