class_name RoleBrain
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.10, eingefroren; Inhalt Strang R, Paket 14): Basis der
## Rollen-KIs. GDD-Entscheidung 4: Nations-KI = Summe der Rollen-KIs – Rot benutzt dieselben
## Klassen wie die freien Sitze von Blau. Eine Rollen-KI
##   * liest die Welt NUR über ihre NationView (eigene Wirtschaft + Intel, keine Allwissenheit),
##   * handelt NUR über RoleService.submit(0, nation, role, cmd) (wie ein Mensch),
##   * entscheidet höchstens alle reaction_s (60–120 s, P10), Zufall nur aus SimRng,
##   * legt ihren nächsten Schritt als Vorschlag mit Begründung ab (suggestion), den ein
##     Mensch am Tisch übernehmen oder ändern kann.

var nation_id: int = Nations.NONE
var role: int = RoleService.Role.COMMAND
var view: NationView
var rng: RandomNumberGenerator
## Reaktionszeit je Entscheidung (s Partiezeit).
var reaction_min_s := 60.0
var reaction_max_s := 120.0
var next_decision_s := 0.0
## Letzter Vorschlag: {cmd: Dictionary, reason: String} oder {}.
var suggestion := {}
## Übergabezettel (RoleService.Policy) – beeinflusst die Entscheidungen.
var policy: int = RoleService.Policy.AS_BEFORE


func setup(p_nation: int, p_role: int) -> RoleBrain:
	nation_id = p_nation
	role = p_role
	view = NationView.new(p_nation)
	rng = SimRng.make(StringName("brain_%s" % RoleService.ROLE_KEYS[p_role]), p_nation)
	next_decision_s = rng.randf_range(reaction_min_s, reaction_max_s)
	return self


## Ein Schritt (NationAI, SimClock Phase BRAINS). Entscheidet nur, wenn die Reaktionszeit um ist.
## Rückgabe: Anzahl eingereichter Befehle.
func tick(step_index: int) -> int:
	var now := float(step_index)
	if now < next_decision_s:
		return 0
	next_decision_s = now + rng.randf_range(reaction_min_s, reaction_max_s)
	var n := 0
	var rs := RoleService.current
	for cmd in think(now):
		suggestion = {cmd = cmd, reason = reason_for(cmd)}
		if rs != null and rs.submit(0, nation_id, role, cmd) == RoleService.Result.OK:
			n += 1
	return n


## Die eigentliche Entscheidung: Liste von RoleCommand-Dictionaries. Unterklassen überschreiben.
func think(_now_s: float) -> Array[Dictionary]:
	return []


## Kurze Begründung für die Vorschlagsleiste („Raffinerie Ost: hohes Gewicht, Abwehr schwach“).
func reason_for(_cmd: Dictionary) -> String:
	return ""
