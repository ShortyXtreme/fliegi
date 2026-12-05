class_name MatchDirector
extends Node
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.7; gehört Strang W, Paket 4): Partiebogen.
## Schutzphase (MatchRules.protection_min; endet für eine Nation vorzeitig, wenn sie selbst ein
## Kerngebiet angreift: notify_attack), Zeitlimit (MatchRules.time_limit_min, Sieger = höchste
## Kriegskraft), Kapitulation (MatchRules.capitulation_min unter capitulation_frac des eigenen
## Höchstwerts). Läuft im SimClock (Phase MATCH). Ende -> EconomyEvents.match_ended.

enum Phase { PROTECTION, RUNNING, ENDED }

static var current: MatchDirector = null

var phase: int = Phase.PROTECTION
## Nation -> Schutz vorzeitig beendet (selbst angegriffen).
var protection_broken := {}
## Nation -> Sekunden unter der Kapitulationsschwelle.
var below_s := {}
var winner: int = Nations.NONE
var end_reason: StringName = &""


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Darf ein Angriff von attacker auf Ziele von defender stattfinden? (KI-Planer, Auftragstafel)
func is_protected(defender: int, attacker: int) -> bool:
	if phase != Phase.PROTECTION:
		return false
	# Nur der Verteidiger zählt: Wer selbst angegriffen hat, verliert seinen Schutz (attacker egal).
	return not protection_broken.get(defender, false) and attacker != defender


## Nation hat angegriffen: ihre eigene Schutzphase endet (GDD §2).
func notify_attack(attacker: int) -> void:
	if Authority.is_server():
		protection_broken[attacker] = true


## Partiezeit übrig (s), INF ohne Zeitlimit.
func time_left_s(sim_time_s: float) -> float:
	if MatchRules.time_limit_min <= 0.0:
		return INF
	return maxf(MatchRules.time_limit_min * 60.0 - sim_time_s, 0.0)


## Ein Schritt (SimClock Phase MATCH). TODO Paket 4: Schutzphase, Kapitulationsuhr, Zeitlimit.
func tick(_step_index: int) -> void:
	pass


## Partie beenden (Server). reason aus EconomyEvents.END_REASONS.
func end_match(p_winner: int, reason: StringName) -> void:
	if not Authority.is_server() or phase == Phase.ENDED:
		return
	phase = Phase.ENDED
	winner = p_winner
	end_reason = reason
	EconomyEvents.bus().match_ended.emit(p_winner, reason)
