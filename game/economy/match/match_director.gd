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


## Wirtschaft (Kriegskraft je Nation); ohne Economy kein Kapitulations-/Zeitlimit-Sieger.
var economy: Economy = null
## Partie-s des letzten Schritts.
var now_s := 0.0


## An Wirtschaft und SimClock hängen (Phase MATCH); hört auf Bodentreffer (Schutzphase endet für den
## Angreifer, sobald er ein feindliches Bodenziel trifft).
func setup(eco: Economy, clock: SimClock = null) -> void:
	economy = eco
	if clock != null:
		clock.register(SimClock.Phase.MATCH, Nations.NONE, 0, tick)
	var bus := EconomyEvents.bus()
	if not bus.damage_applied.is_connected(_on_damage):
		bus.damage_applied.connect(_on_damage)


func _on_damage(ev: DamageEvent) -> void:
	if ev == null or ev.attacker_nation < 0 or ev.has_flag(DamageEvent.FLAG_FRIENDLY):
		return
	notify_attack(ev.attacker_nation)


## Ein Schritt (SimClock Phase MATCH): Schutzphase, Kapitulationsuhr, Zeitlimit.
func tick(step_index: int) -> void:
	if not Authority.is_server() or phase == Phase.ENDED:
		return
	now_s = float(step_index)
	if phase == Phase.PROTECTION and now_s >= MatchRules.protection_min * 60.0:
		phase = Phase.RUNNING
	if economy == null:
		return
	# Kapitulation: so lange unter capitulation_frac des eigenen Höchstwerts
	for ne in economy.nations:
		var n := ne.nation_id
		if ne.war_power_peak > 0.0 and ne.war_power < MatchRules.capitulation_frac * ne.war_power_peak:
			below_s[n] = float(below_s.get(n, 0.0)) + 1.0
		else:
			below_s[n] = 0.0
		if float(below_s[n]) >= MatchRules.capitulation_min * 60.0:
			end_match(_strongest(n), &"capitulation")
			return
	if MatchRules.time_limit_min > 0.0 and now_s >= MatchRules.time_limit_min * 60.0:
		end_match(_strongest(Nations.NONE), &"time_limit")


## Nation mit der höchsten Kriegskraft (ohne except); Gleichstand = NONE.
func _strongest(except: int) -> int:
	var best := Nations.NONE
	var bv := -INF
	var tie := false
	for ne in economy.nations:
		if ne.nation_id == except:
			continue
		if ne.war_power > bv + 1e-6:
			bv = ne.war_power
			best = ne.nation_id
			tie = false
		elif absf(ne.war_power - bv) <= 1e-6:
			tie = true
	return Nations.NONE if tie else best


## Partie beenden (Server). reason aus EconomyEvents.END_REASONS.
func end_match(p_winner: int, reason: StringName) -> void:
	if not Authority.is_server() or phase == Phase.ENDED:
		return
	phase = Phase.ENDED
	winner = p_winner
	end_reason = reason
	EconomyEvents.bus().match_ended.emit(p_winner, reason)
