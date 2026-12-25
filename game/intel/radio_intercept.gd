class_name RadioIntercept
extends Node
## M4.8 (Teil B Punkt 2, Quelle IntelService.Source.RADIO_INTERCEPT): Horchfunk-Empfänger der Auswertung. Der
## Funkhorchdienst einer Nation fängt in festen Abständen Sammelmeldungen des Gegners auf:
##  * Staffelfunk: eine geplante oder fliegende Sortie des Gegners (Art, grober Raum) – nur Text, kein Ziel im Wissen.
##  * Kolonnenfunk: eine fahrende Kolonne des Gegners verrät ihr Ziellager. Das Lager geht als UNSICHERE Meldung
##    (Güte INTERCEPT_Q < ReconPins.UNSURE_Q, ohne Zustand) ins Wissen der Nation – die Auswertung bestätigt (steckt) oder
##    verwirft sie; ein Aufklärungsflug macht sie sicher.
## Die Wahrheit liest nur dieser Dienst (wie IntelService); alle anderen sehen nur log() und das Intel. Server-autoritativ,
## deterministisch (SimClock, SimRng je Nation, feste Reihenfolge). Läuft im SimClock (Phase INTEL, Id 5).

const INTERVAL_S := 90
const CHANCE := 0.6
const INTERCEPT_Q := 0.35
const LOG_MAX := 24
const SORTIE_NAMES := ["Streife", "Begleitschutz", "Abfangeinsatz", "Jagd auf Kolonnen", "Angriff", "Aufklärung"]

static var current: RadioIntercept = null

## [nation] -> [{t, kind: &"staffel"|&"kolonne", text, pos, target_id}]
var _log: Array = []
var _rngs: Array = []
var _last_step := -1


func _init() -> void:
	for n in Nations.COUNT:
		_log.append([])
		_rngs.append(SimRng.make(&"intercept", n))


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func setup(clock: SimClock = null) -> void:
	if clock != null:
		clock.register(SimClock.Phase.INTEL, Nations.NONE, 5, tick)


## Abgehörte Meldungen der Nation (neueste zuletzt).
func log_of(nation: int) -> Array:
	return (_log[nation] as Array).duplicate() if Nations.is_valid(nation) else []


func tick(step_index := 0) -> void:
	if not Authority.is_server():
		return
	if step_index % INTERVAL_S != INTERVAL_S - 1:
		return
	listen_all()


## Ein Abhördurchgang für alle Nationen (Tests rufen ihn direkt).
func listen_all() -> void:
	for n in Nations.COUNT:
		for m in Nations.COUNT:
			if m != n and Nations.is_hostile(n, m):
				listen(n, m)


func listen(n: int, enemy: int) -> void:
	var rng: RandomNumberGenerator = _rngs[n]
	if rng.randf() >= CHANCE:
		return
	var now := SimClock.now_s()
	var cands: Array = []
	var sp := SquadronPlanner.of(enemy)
	if sp != null:
		for s in sp.active():
			cands.append(["staffel", s])
	var cs := ConvoyService.current
	if cs != null:
		for c in cs.convoys(enemy):
			if c.kind == Convoy.Kind.TRUCKS and c.is_moving() and c.leg == Convoy.Leg.OUT:
				cands.append(["kolonne", c])
	if cands.is_empty():
		return
	var pick: Array = cands[rng.randi() % cands.size()]
	var e := {t = now, kind = StringName(pick[0]), text = "", pos = Vector3.ZERO, target_id = 0}
	if pick[0] == "staffel":
		var s: Sortie = pick[1]
		var fuzz := Vector3(rng.randf_range(-2500.0, 2500.0), 0, rng.randf_range(-2500.0, 2500.0))
		e.pos = s.target_pos + fuzz
		e.text = "Staffelfunk: %s angekündigt, Raum %s (grob)" % [SORTIE_NAMES[clampi(s.kind, 0, SORTIE_NAMES.size() - 1)],
			_grid(e.pos)]
	else:
		var c: Convoy = pick[1]
		var eco := Economy.current
		var st: Structure = eco.nation(enemy).structure(c.to_store) if eco != null and eco.nation(enemy) != null else null
		if st == null:
			return
		e.pos = st.position
		e.target_id = st.id
		e.text = "Kolonnenfunk: Kolonne %d fährt nach %s – Lager im Planquadrat %s (unsicher)" % [c.number,
			st.def.display_name if st.def != null else "?", _grid(st.position)]
		var it: Intel = IntelService.current.intel(n) if IntelService.current != null else null
		if it != null and (not it.knows(st.id) or it.record(st.id).quality <= INTERCEPT_Q):
			if it.report(st.id, DamageEvent.TargetKind.STRUCTURE, enemy, st.def.id if st.def != null else &"", st.position,
					IntelService.Source.RADIO_INTERCEPT, INTERCEPT_Q, now):
				EconomyEvents.bus().entity_discovered.emit(n, st.id, IntelService.Source.RADIO_INTERCEPT)
	var l: Array = _log[n]
	l.append(e)
	while l.size() > LOG_MAX:
		l.pop_front()


static func _grid(p: Vector3) -> String:
	return TableView.grid_ref(p)


func to_array() -> Array:
	var out: Array = []
	for n in Nations.COUNT:
		out.append((_log[n] as Array).map(func(e): return [e.t, String(e.kind), e.text, e.target_id]))
	return out
