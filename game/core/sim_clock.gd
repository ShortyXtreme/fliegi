class_name SimClock
extends Node
## M4 (Paket 0a, docs/m4_vertrag.md §2.3): Wirtschaftstakt. Ein Schritt = 1 s Partiezeit =
## TICKS_PER_STEP Physik-Ticks. Zählt Ticks, nie Uhrzeit (deterministisch, unabhängig von
## Bildrate, Kamera und Grafikstufe). Alle Wirtschafts-, Konvoi-, Bau-, Intel- und Rollen-KIs
## laufen in step() in fester Reihenfolge: Phase, dann Nation, dann Id (register()).
## Genau eine Instanz unter Game (SimClock.current). Nur der Server taktet; Clients bekommen
## später den Zustand repliziert. Tests takten ohne Szenenbaum mit advance_steps(n).

## Reihenfolge innerhalb eines Schritts (kleiner zuerst).
enum Phase { COMMANDS, PRODUCTION, CONVOY, BUILD, RESEARCH, INTEL, WAR_POWER, BRAINS, MATCH, REPORTS }

const TICKS_PER_STEP := 60
## M4.11: Namen der Phasen für die Ursachen-Marken der Bild-Spitzen (FrameProbe)
const PHASE_NAMES := ["Befehle", "Produktion", "Kolonnen", "Bau", "Forschung", "Aufklärung", "Kriegskraft",
	"KI-Führung", "Partie", "Meldungen"]

## Nach jedem Schritt (nach allen Teilnehmern). step_index beginnt bei 1.
signal stepped(step_index: int)

static var current: SimClock = null

## Physik-Ticks seit Partiebeginn (nur dieser Takt zählt).
var tick := 0
## Abgeschlossene Schritte = Partiezeit in s.
var step_index := 0
## Angehalten (Pause-Menü, Partieende): tick zählt nicht weiter.
var paused := false
## Teilnehmer: [{phase, nation, id, call: Callable}] sortiert.
var _subs: Array = []


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Partiezeit in s (ganzzahlige Schritte).
func sim_time() -> float:
	return float(step_index)


## Aktueller Tick des laufenden Takts (0 ohne SimClock) – für Ereignis-Logs.
static func now_tick() -> int:
	return current.tick if current != null else 0


## Partiezeit in s (0 ohne SimClock).
static func now_s() -> float:
	return current.sim_time() if current != null else 0.0


## Teilnehmer anmelden. call: func(step_index: int) -> void. Gleiche (phase, nation, id) ersetzt.
func register(phase: int, nation: int, id: int, call: Callable) -> void:
	unregister(phase, nation, id)
	_subs.append({phase = phase, nation = nation, id = id, call = call})
	_subs.sort_custom(_less)


func unregister(phase: int, nation: int, id: int) -> void:
	for i in range(_subs.size() - 1, -1, -1):
		var s: Dictionary = _subs[i]
		if s.phase == phase and s.nation == nation and s.id == id:
			_subs.remove_at(i)


func subscriber_count() -> int:
	return _subs.size()


static func _less(a: Dictionary, b: Dictionary) -> bool:
	if a.phase != b.phase:
		return a.phase < b.phase
	if a.nation != b.nation:
		return a.nation < b.nation
	return a.id < b.id


func _physics_process(_dt: float) -> void:
	if not Authority.is_server():
		return
	advance_ticks(1)


## n Physik-Ticks weiterzählen; jeder volle Schritt ruft step().
func advance_ticks(n: int) -> void:
	if paused:
		return
	for i in n:
		tick += 1
		if tick % TICKS_PER_STEP == 0:
			_step()


## n ganze Schritte bis zur n-ten Schrittgrenze (Tests, Balance-Skript, Zeitraffer im Selbsttest).
func advance_steps(n: int) -> void:
	if n > 0:
		advance_ticks(n * TICKS_PER_STEP - tick % TICKS_PER_STEP)


func _step() -> void:
	step_index += 1
	for s in _subs.duplicate():
		var c: Callable = s.call
		if c.is_valid():
			var t0 := Time.get_ticks_usec()
			c.call(step_index)
			FrameProbe.add("Takt-" + PHASE_NAMES[s.phase], Time.get_ticks_usec() - t0)
	var t1 := Time.get_ticks_usec()
	stepped.emit(step_index)
	FrameProbe.add("Takt-Folgen", Time.get_ticks_usec() - t1)


func to_array() -> PackedInt64Array:
	return PackedInt64Array([tick, step_index, 1 if paused else 0])


func from_array(a: PackedInt64Array) -> void:
	if a.size() >= 3:
		tick = a[0]
		step_index = a[1]
		paused = a[2] != 0
