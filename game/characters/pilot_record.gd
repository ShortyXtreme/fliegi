class_name PilotRecord
extends RefCounted
## Pilot eines Spielers/KI innerhalb der Partie (GDD §6.1). Nur Datenstruktur
## (Paket 6, Agent B). XP werden erst bei Landung am eigenen Platz gutgeschrieben
## (xp_pending -> xp_banked). Stirbt der Pilot, verfallen die offenen XP.
##
## Piloten-Karriere (docs/piloten_karriere_plan.md, PO 25.12.2026): Name/Dienstgrad, Zustand (aktiv, vermisst,
## Lazarett, gefangen, gefallen), sechs Fähigkeiten, die NUR durch Tun wachsen (Erfahrung je Fähigkeit, erst bei der
## Landung gutgeschrieben), Einsätze/Abschüsse, Verlauf für Ehrentafel und Zeilen. Wirkungen (PilotSkills, mild
## ±12 %, Lobby „aus“) über die Hooks *_mul(); kein Einfluss auf Schaden, Munition oder Tempo.

static var _next_id := 1

var id: int
var level := 1
var xp_banked := 0
## Offene XP-Einträge {"amount": int, "reason": String}.
var xp_pending: Array = []
var alive := true
## Zustand für SpawnManager/HUD.
var ejected := false
## Simulations-Ausfallzeit nach Ausstieg (s), vom SpawnManager gezählt.
var downtime := 0.0

# --- Karriere -------------------------------------------------------------------------------------------------
enum Status { ACTIVE, MISSING, HOSPITAL, CAPTURED, KIA }
const STATUS_NAMES := ["im Dienst", "vermisst", "im Lazarett", "in Gefangenschaft", "gefallen"]

var nation_id: int = Nations.BLUE
var surname := ""
var given := ""
var rank := 1
var human := false
var status: int = Status.ACTIVE
## Bis Partie-s (vermisst: Bergung/Wettlauf, Lazarett: Genesung); −1 = offen.
var status_until_s := -1.0
## Erfahrung je Fähigkeit (gutgeschrieben) und im laufenden Flug (offen).
var skill_xp := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var skill_pending := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var sorties := 0
var kills := 0
var kills_pending := 0
## Verlauf: [Partie-s, Ereignis] (Ehrentafel, Bericht).
var history: Array = []
## Partie-s des Todes/der Gefangennahme, Ort/Ursache (Ehrentafel).
var fate_s := -1.0
var fate_text := ""


func _init() -> void:
	id = _next_id
	_next_id += 1


## Name mit Dienstgrad (Funk, Tafeln). Ohne Namen (M2/M3-Szenarien): leer.
var display_name: String:
	get:
		return "" if surname == "" else "%s %s" % [CrewNames.RANKS[clampi(rank, 0, CrewNames.RANKS.size() - 1)], surname]


func full_name() -> String:
	return "%s %s %s" % [CrewNames.RANK_NAMES[clampi(rank, 0, CrewNames.RANK_NAMES.size() - 1)], given, surname]


func available() -> bool:
	return alive and status == Status.ACTIVE


func skill_level(s: int) -> int:
	return PilotSkills.level_of(skill_xp[s])


func skill_levels() -> PackedInt32Array:
	var out := PackedInt32Array()
	for s in PilotSkills.COUNT:
		out.append(skill_level(s))
	return out


## Rang (Anzeige, keine Wirkung): Rekrut → Ass (5 Abschüsse = Ass, historische Bedeutung).
func rank_level() -> int:
	if kills >= 5:
		return 5
	if sorties >= 6 or kills >= 3:
		return 4
	if sorties >= 3 and kills >= 1:
		return 3
	if sorties >= 1:
		return 2
	return 1


func add_skill(s: int, amount: float) -> void:
	if alive and amount > 0.0 and s >= 0 and s < PilotSkills.COUNT:
		skill_pending[s] = minf(skill_pending[s] + amount, PilotSkills.FLIGHT_CAP[s])


## Landung am eigenen Platz: offene Erfahrung, Abschüsse und Einsatz gutschreiben. Rückgabe: neue Stufen [Fähigkeit].
func bank_flight(now_s := 0.0) -> Array:
	var ups: Array = []
	for s in PilotSkills.COUNT:
		var before := skill_level(s)
		skill_xp[s] += skill_pending[s]
		skill_pending[s] = 0.0
		if skill_level(s) > before:
			ups.append(s)
			history.append([now_s, "%s: Stufe %d" % [PilotSkills.NAMES[s], skill_level(s)]])
	kills += kills_pending
	kills_pending = 0
	sorties += 1
	level = rank_level()
	return ups


func forget_flight() -> void:
	skill_pending.fill(0.0)
	kills_pending = 0


# --- Level-Hooks (Wirkungen der Fähigkeiten, PilotSkills; ohne Lobby-Freigabe 1.0) ---------------------------

func dispersion_mul() -> float:
	return PilotSkills.mul(self, PilotSkills.GUNNERY, -1.0)


## Sichtweite (Spotting.spot_range über den Karriere-Hook).
func spot_range_mul() -> float:
	return PilotSkills.mul(self, PilotSkills.OBSERVE, 1.0)


## G-Schwellen (Grauschleier/Blackout) ×.
func g_tolerance_mul() -> float:
	return PilotSkills.mul(self, PilotSkills.G_TOL, 1.0)


## Verwundungsschwelle × (kleiner = seltener verwundet).
func wound_mul() -> float:
	return PilotSkills.mul(self, PilotSkills.NERVE, -1.0)


## Reparatur der eigenen Maschine am Boden × (genauer Befund).
func repair_mul() -> float:
	return PilotSkills.mul(self, PilotSkills.MECH, 1.0)


## Navigation: Radius (m) des Koppelorts auf der Kniekarte, 0 = keiner.
func nav_radius_m() -> float:
	return PilotSkills.nav_radius(self)


func add_xp(amount: int, reason := "") -> void:
	if alive and amount > 0:
		xp_pending.append({"amount": amount, "reason": reason})


func pending_total() -> int:
	var s := 0
	for e in xp_pending:
		s += int(e.amount)
	return s


## Landung am eigenen Platz: offene XP gutschreiben.
func bank_xp() -> int:
	var s := pending_total()
	xp_banked += s
	xp_pending.clear()
	return s


func on_ejected() -> void:
	ejected = true


func on_killed() -> void:
	alive = false
	xp_pending.clear()
	forget_flight()
	status = Status.KIA


func to_array() -> Array:
	return [nation_id, surname, given, rank, human, status, snappedf(status_until_s, 0.01),
		Array(skill_xp).map(func(v): return snappedf(v, 0.01)), sorties, kills, alive]
