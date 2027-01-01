class_name CrewVoice
extends Node
## KI-Sprache (docs/ki_sprache_nobodywho.md §4): optionale Sprechschicht der Kameraden. Nimmt die schon von
## CrewRoster/CrewTalk (deterministisch) gewählte Zeile und lässt sie vom lokalen Sprachmodell kurz, deutsch, im
## Funkton der späten 1930er umformulieren – nur für die Anzeige auf diesem Rechner (Sprechzettel, Funkzeile).
## Nichts fließt in die Simulation zurück (kein SimRng, nicht in to_array()/Partie-Hash, talk_log bleibt der
## Textbaustein). Zeitlimit TIMEOUT_S; fehlt das Modell, ist es zu langsam oder fällt die Prüfung durch, gilt der
## Textbaustein. Dazu: Spielerbefehl in eigenen Worten → fester Befehl (CrewVoiceCommands).
## Einstellung [ki] ki_sprache = aus|an (Standard aus). Bei Aus gibt es keinen Knoten (current == null).

signal backend_ready(ok: bool)

const TIMEOUT_S := 2.5
const CMD_TIMEOUT_S := 4.0
const MAX_LEN := 120
## Wie lange eine Umformulierung zur Zeile gemerkt wird (ms).
const KEEP_MS := 8000
## Konzepte, die umformuliert werden dürfen (Abstimmung/Glocke bleiben wörtlich).
const CONCEPTS: Array[StringName] = [&"answer", &"deputy_take", &"deputy_back", &"landed", &"sortie", &"lost",
	&"desk_decision", &"alarm", &"chat", &"slip", &"yield_seat"]
const CONCEPT_NAMES := {&"answer": "Antwort auf einen Befehl", &"deputy_take": "übernimmt ein Pult in Vertretung",
	&"deputy_back": "gibt ein Pult zurück", &"landed": "zurück von einem Flug", &"sortie": "startet zu einem Einsatz",
	&"lost": "Kamerad vermisst", &"desk_decision": "Entscheidung am Pult", &"alarm": "Alarmstart",
	&"chat": "Plauderei in der Pause", &"slip": "überbringt einen Laufzettel", &"yield_seat": "macht am Pult Platz"}
const SYSTEM := "Du sprichst als Soldat einer fiktiven Fliegertruppe um 1938. Formuliere die gegebene Meldung " \
	+ "neu: ein einziger kurzer deutscher Satz, knapper Funk- und Kasernenton jener Zeit, höchstens fünfzehn Wörter. " \
	+ "Inhalt genau beibehalten. Keine Zahlen, keine neuen Namen, Orte oder Tatsachen. Nur den Satz ausgeben."
## Englisch-Verdacht: so viele dieser Wörter → verwerfen.
const ENGLISH := [" the ", " and ", " you ", " is ", " are ", " i ", " we ", " to ", " of ", " my ", " it ", " yes "]

static var enabled := false
static var current: CrewVoice = null

var backend: CrewVoiceBackend = null
var busy := false
## key → {src, out, t}
var done_lines := {}
## "key|src" → Array[Callable]
var _pending := {}
var _queue: Array = []
var stats := {requests = 0, ok = 0, fallback = 0, timeouts = 0, rejected = 0, last_ms = 0, max_ms = 0}


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Knoten anlegen (nur wenn KI-Sprache an). parent: Knoten der Partie. Lädt das echte Modell im Hintergrund,
## außer ein Backend wird mitgegeben (Tests).
static func ensure(parent: Node, p_backend: CrewVoiceBackend = null) -> CrewVoice:
	if not enabled or parent == null:
		return null
	if current != null and is_instance_valid(current) and current.is_inside_tree():
		if p_backend != null:
			current.backend = p_backend
		return current
	var v := CrewVoice.new()
	v.name = "CrewVoice"
	v.backend = p_backend
	parent.add_child(v)
	if p_backend == null:
		v._load_real.call_deferred()
	return v


func _load_real() -> void:
	var nw := CrewVoiceNobodyWho.new()
	nw.use_gpu = not OS.get_cmdline_user_args().has("--ki_sprache_cpu")
	var ok: bool = await nw.load_async(CrewVoiceNobodyWho.find_dir())
	if not is_inside_tree():
		return
	if ok:
		backend = nw
		print("KI-Sprache: %s geladen in %d ms" % [nw.describe(), nw.load_ms])
	else:
		print("KI-Sprache: aus (%s) – Textbausteine" % nw.error)
	backend_ready.emit(ok)


func is_ready() -> bool:
	return backend != null and backend.is_ready()


static func key_of(nation: int, pid: int) -> int:
	return nation * 100000 + pid


## Anzeige-Text für den Sprechzettel: Umformulierung, wenn sie zur aktuellen Zeile (src) gehört, sonst src.
static func shown(nation: int, pid: int, src: String) -> String:
	if src == "" or current == null:
		return src
	var d: Dictionary = current.done_lines.get(key_of(nation, pid), {})
	if d.is_empty() or String(d.src) != src:
		return src
	return String(d.out)


## Zeile umformulieren. done(text) wird genau einmal gerufen: mit der geprüften Umformulierung oder mit text.
## ctx: name, posten, tut (Beschreibung der Tätigkeit) – nur Anzeige-Kontext, keine Feinddaten.
func rephrase(nation: int, pid: int, concept: StringName, text: String, ctx: Dictionary, done: Callable) -> void:
	var key := key_of(nation, pid)
	var d: Dictionary = done_lines.get(key, {})
	if not d.is_empty() and String(d.src) == text and Time.get_ticks_msec() - int(d.t) < KEEP_MS:
		done.call(String(d.out))
		return
	if not CONCEPTS.has(concept) or not is_ready():
		done.call(text)
		return
	var pk := "%d|%s" % [key, text]
	if _pending.has(pk):
		(_pending[pk] as Array).append(done)
		return
	_pending[pk] = [done]
	if busy:
		# höchstens eine wartende Anfrage; ältere fallen auf den Textbaustein zurück
		for q in _queue:
			_finish_pending(q[0], String(q[3]), String(q[3]))
		_queue.clear()
		_queue.append([key, concept, ctx, text])
		return
	_run(key, concept, ctx, text)


func _run(key: int, concept: StringName, ctx: Dictionary, text: String) -> void:
	busy = true
	stats.requests += 1
	var t0 := Time.get_ticks_msec()
	var state := {fired = false}
	var tm := get_tree().create_timer(TIMEOUT_S)
	tm.timeout.connect(func() -> void:
		if not state.fired:
			state.fired = true
			stats.timeouts += 1
			backend.cancel()
			_finish_pending(key, text, text))
	var out: String = await backend.generate(SYSTEM, user_prompt(concept, text, ctx))
	var ms := Time.get_ticks_msec() - t0
	stats.last_ms = ms
	stats.max_ms = maxi(int(stats.max_ms), ms)
	busy = false
	if not state.fired:
		state.fired = true
		var clean := sanitize(out, String(ctx.get("name", "")))
		if clean == "":
			stats.rejected += 1
			stats.fallback += 1
			_finish_pending(key, text, text)
		else:
			stats.ok += 1
			done_lines[key] = {src = text, out = clean, t = Time.get_ticks_msec()}
			_finish_pending(key, text, clean)
	if not _queue.is_empty() and is_inside_tree():
		var q: Array = _queue.pop_front()
		_run(q[0], q[1], q[2], q[3])


func _finish_pending(key: int, src: String, text: String) -> void:
	var pk := "%d|%s" % [key, src]
	var cbs: Array = _pending.get(pk, [])
	_pending.erase(pk)
	for cb in cbs:
		(cb as Callable).call(text)


static func user_prompt(concept: StringName, text: String, ctx: Dictionary) -> String:
	return "Sprecher: %s (%s). Tätigkeit: %s. Anlass: %s. Meldung: „%s“" % [String(ctx.get("name", "Kamerad")),
		String(ctx.get("posten", "")), String(ctx.get("tut", "")), String(CONCEPT_NAMES.get(concept, "Meldung")),
		text]


## Modell-Ausgabe prüfen: eine Zeile, 2…MAX_LEN Zeichen, keine Ziffern (Realismus-HUD), kein Englisch.
## Rückgabe bereinigter Satz oder "".
static func sanitize(out: String, speaker := "") -> String:
	var s := out
	var th := s.find("</think>")
	if th >= 0:
		s = s.substr(th + 8)
	s = s.strip_edges()
	var nl := s.find("\n")
	if nl >= 0:
		s = s.left(nl).strip_edges()
	for pre in ["Meldung:", "Antwort:", "Satz:"]:
		if s.begins_with(pre):
			s = s.substr(pre.length()).strip_edges()
	if speaker != "" and s.begins_with(speaker + ":"):
		s = s.substr(speaker.length() + 1).strip_edges()
	s = s.trim_prefix("„").trim_prefix("\"").trim_suffix("“").trim_suffix("\"").strip_edges()
	if s.length() < 2 or s.length() > MAX_LEN:
		return ""
	for ch in s:
		if ch >= "0" and ch <= "9":
			return ""
	var low := " " + s.to_lower().replace(",", " ").replace(".", " ").replace("!", " ").replace("?", " ") + " "
	var eng := 0
	for w in ENGLISH:
		if low.contains(w):
			eng += 1
	if eng >= 2:
		return ""
	return s


## Spielerbefehl in eigenen Worten → kind aus options (oder &""). done(kind) genau einmal. Erst Stichwörter,
## dann (wenn bereit) das Modell mit erzwungener Auswahl. Der Aufrufer schickt das Ergebnis über ServerRequests.
func parse_command(text: String, options: Array, done: Callable) -> void:
	var k := CrewVoiceCommands.match_keywords(text, options)
	if k != &"" or not is_ready() or busy or text.strip_edges() == "":
		done.call(k)
		return
	busy = true
	var state := {fired = false}
	var tm := get_tree().create_timer(CMD_TIMEOUT_S)
	tm.timeout.connect(func() -> void:
		if not state.fired:
			state.fired = true
			backend.cancel()
			done.call(&""))
	var choices: Array = CrewVoiceCommands.kinds_of(options).map(func(x): return String(x))
	choices.append("keiner")
	var ans: String = await backend.choose(CrewVoiceCommands.SYSTEM, CrewVoiceCommands.prompt_for(text, options), choices)
	busy = false
	if not state.fired:
		state.fired = true
		done.call(CrewVoiceCommands.accept(ans, options))
