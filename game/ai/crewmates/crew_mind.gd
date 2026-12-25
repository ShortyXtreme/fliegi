class_name CrewMind
extends RefCounted
## KI-Mitspieler (docs/ki_mitspieler_plan.md §4.4): Entscheidung „was tue ich jetzt, wo bin ich“ – Ebene 2 (Utility).
## Ebene 1 (Vorrang: Flug, Alarm, Lagebesprechung, Ansprechen, Vertretung, Melder) liegt im CrewRoster.
##  * Kandidaten je Posten mit Gewicht aus wenigen Gründen (Rollenarbeit, Ermüdung, Neuigkeiten, Abwechslung).
##  * Die laufende Tätigkeit bekommt STICKY Bonus (kein Zappeln), Mindestdauer DWELL je Tätigkeit.
##  * Gewählt wird gewichtet unter den besten drei (Sims-Lehre: nicht zu gut, menschlich) – Zufall nur aus SimRng.
## PO 25.12.: KEINE Persönlichkeiten – alle Personen eines Postens haben dieselben Gewichte.
## Fachentscheidungen trifft dieser Teil nie (RoleBrain bleibt zuständig).

const ACT_DESK := &"desk"              ## am eigenen Pult arbeiten (Rolleninhaber)
const ACT_DEPUTY := &"deputy"          ## Pult einer fliegenden Person vertreten (Melder/Kamerad)
const ACT_TABLE := &"table"            ## Lage am Lagetisch ansehen
const ACT_BOARD := &"board"            ## an der Einsatztafel lesen (Piloten)
const ACT_BENCH := &"bench"            ## Bereitschaft auf der Bank im Anbau
const ACT_STOVE := &"stove"            ## Kaffee am Ofen
const ACT_PEG := &"peg"                ## Melder wartet an der Tür/Steckbrett
const ACT_ASIDE := &"aside"            ## Rolle hält ein Mensch: neben dem Pult, hilft/schaut zu
const ACT_BRIEFING := &"briefing"      ## Lagebesprechung am Lagetisch (Stimme)
const ACT_TO_AIRCRAFT := &"to_aircraft"
const ACT_FLYING := &"flying"
const ACT_RETURN := &"return"          ## nach der Landung zurück in den Anbau
const ACT_STANDBY := &"standby"        ## Bereitschaftsrotte an der Maschine (PO F2)
const ACT_COCKPIT := &"cockpit"        ## Sitzbereitschaft nach Alarm
const ACT_MELDER_RUN := &"melder_run"  ## Zettel zum Pult tragen
const ACT_FOLLOW := &"follow"          ## Ansprechen „Komm mit“
const ACT_HELP := &"help"              ## Ansprechen „Hilf hier“
const ACT_AWAY := &"away"              ## vermisst/verloren
const ACT_IDLE := &"idle"

const ACT_NAMES := {
	&"desk": "arbeitet am Pult", &"deputy": "vertritt am Pult", &"table": "studiert die Lage", &"board": "liest die Einsatztafel",
	&"bench": "wartet in Bereitschaft", &"stove": "holt Kaffee", &"peg": "wartet auf Laufzettel", &"aside": "hilft am Pult",
	&"briefing": "bei der Lagebesprechung", &"to_aircraft": "geht zur Maschine", &"flying": "fliegt", &"return": "kommt vom Flug zurück",
	&"standby": "Bereitschaft an der Maschine", &"cockpit": "sitzt in der Maschine (Sitzbereitschaft)", &"melder_run": "bringt einen Laufzettel",
	&"follow": "kommt mit", &"help": "hilft hier", &"away": "nicht da", &"idle": "steht",
}
## Mindestdauer (s) je Tätigkeit [min, max] – danach wird neu entschieden.
const DWELL := {
	&"desk": [50.0, 110.0], &"table": [20.0, 45.0], &"board": [15.0, 35.0], &"bench": [40.0, 90.0],
	&"stove": [20.0, 40.0], &"peg": [30.0, 70.0], &"aside": [30.0, 60.0], &"idle": [5.0, 10.0],
}
const STICKY := 1.15
const TOP_N := 3


## Kandidaten [act, gewicht] für eine Person. ctx: {role_busy: bool, human_holds: bool, news: bool}.
static func candidates(p: Persona, ctx: Dictionary) -> Array:
	var out: Array = []
	var tired := clampf(p.fatigue, 0.0, 1.0)
	if p.is_role_holder():
		if bool(ctx.get("human_holds", false)):
			out.append([ACT_ASIDE, 0.30])
			out.append([ACT_TABLE, 0.30 + (0.2 if ctx.get("news", false) else 0.0)])
			out.append([ACT_STOVE, 0.15 + 0.3 * tired])
			out.append([ACT_BOARD, 0.20])
		else:
			out.append([ACT_DESK, 0.62 + (0.35 if ctx.get("role_busy", false) else 0.0)])
			out.append([ACT_TABLE, 0.16 + (0.2 if ctx.get("news", false) else 0.0)])
			out.append([ACT_STOVE, 0.07 + 0.25 * tired])
			out.append([ACT_BOARD, 0.05])
	elif p.post == Persona.Post.MELDER:
		out.append([ACT_PEG, 0.40])
		out.append([ACT_TABLE, 0.20])
		out.append([ACT_STOVE, 0.15 + 0.2 * tired])
		out.append([ACT_BOARD, 0.10])
	else:
		out.append([ACT_BENCH, 0.40 + 0.3 * tired])
		out.append([ACT_BOARD, 0.25 + (0.15 if ctx.get("news", false) else 0.0)])
		out.append([ACT_STOVE, 0.18])
		out.append([ACT_TABLE, 0.10 + (0.15 if ctx.get("news", false) else 0.0)])
	for c in out:
		if c[0] == p.activity:
			c[1] = float(c[1]) * STICKY
	return out


## Gewichtete Wahl unter den besten TOP_N (deterministisch über rng).
static func choose(cands: Array, rng: RandomNumberGenerator) -> StringName:
	if cands.is_empty():
		return ACT_IDLE
	var s := cands.duplicate()
	s.sort_custom(func(a, b): return float(a[1]) > float(b[1]) or (float(a[1]) == float(b[1]) and String(a[0]) < String(b[0])))
	var top := s.slice(0, mini(TOP_N, s.size()))
	var sum := 0.0
	for c in top:
		sum += float(c[1])
	var r := rng.randf() * sum
	for c in top:
		r -= float(c[1])
		if r <= 0.0:
			return c[0]
	return top[top.size() - 1][0]


static func dwell_s(act: StringName, rng: RandomNumberGenerator) -> float:
	var d: Array = DWELL.get(act, [20.0, 40.0])
	return rng.randf_range(float(d[0]), float(d[1]))


static func describe(act: StringName) -> String:
	return String(ACT_NAMES.get(act, String(act)))
