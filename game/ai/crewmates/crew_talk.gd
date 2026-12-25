class_name CrewTalk
extends RefCounted
## KI-Mitspieler (docs/ki_mitspieler_plan.md §6.2): Zeilen-Datenbank nach Ruskin (Valve „Dynamic Dialog“). Jede Regel
## hat ein Konzept, Bedingungen und Zeilen; die spezifischste passende Regel gewinnt, unter gleich spezifischen und
## unter den Zeilen wählt SimRng. Gedächtnis-Fakten (Persona.memory) sperren Wiederholungen. Gesprächigkeit (Lobby,
## PO F6): gesprächig / normal / still – bestimmt den Abstand von Plaudereien; wichtige Zeilen (Stimme, Vertretung,
## Alarm, Flug) kommen immer, bei „still“ nur Stimme und Alarm.
## Texte ohne Ziffern (Realismus-HUD), Feindziele nur über den vom Fachhirn gelieferten Grund (aus NationView).

enum Level { CHATTY, NORMAL, QUIET }
const LEVEL_KEYS := ["gespraechig", "normal", "still"]
const LEVEL_NAMES := ["gesprächig", "normal", "still"]
## Mindestabstand (s) zwischen zwei Plaudereien einer Nation je Stufe.
const CHAT_GAP_S := [25.0, 60.0, 1.0e9]
## Konzepte, die immer gesprochen werden (bei „still“ nur ALWAYS_QUIET).
const IMPORTANT: Array[StringName] = [&"vote", &"bell", &"deputy_take", &"deputy_back", &"sortie", &"alarm", &"landed",
	&"lost", &"yield_seat", &"answer", &"desk_decision", &"slip"]
const ALWAYS_QUIET: Array[StringName] = [&"vote", &"alarm", &"answer"]
## Wie lange ein Sprechzettel steht (s).
const SHOW_S := 4.5

static var level: int = Level.NORMAL

## Regeln: [concept, {Bedingungen}, [Zeilen]]. Bedingungen: post (Array von Persona.Post), choice (StringName),
## human (bool: Hörer ist ein Mensch), kind (StringName).
const RULES := [
	[&"bell", {}, ["Lagebesprechung, meine Herren!", "Alle an den Lagetisch, bitte.", "Zur Besprechung – es gibt etwas zu entscheiden."]],
	[&"vote", {"choice": &"ja"}, ["Ich bin dafür – {reason}.", "Ja. {reason}.", "Dafür. {reason}, das sehe ich auch so."]],
	[&"vote", {"choice": &"nein"}, ["Dagegen – {reason}.", "Nein. {reason}.", "Ich halte nichts davon: {reason}."]],
	[&"vote", {}, ["Ich enthalte mich.", "Kann ich nicht beurteilen – Enthaltung."]],
	[&"desk_decision", {}, ["{what} – {reason}.", "Erledigt: {what}.", "{what}. {reason}, also los."]],
	[&"desk_decision", {"post": [Persona.Post.SUPPLY]}, ["{what} – {reason}.", "Fahrbefehl raus: {what}.", "{what}. Die Lkw rollen gleich."]],
	[&"desk_decision", {"post": [Persona.Post.FIELD]}, ["{what} – {reason}.", "Bautrupp ist informiert: {what}.", "{what}. Die Männer sind unterwegs."]],
	[&"sortie", {}, ["Ich fliege – {kind}.", "Bin weg, {kind}.", "{kind}? Ich nehme die Maschine."]],
	[&"sortie", {"post": [Persona.Post.COMMAND, Persona.Post.SUPPLY, Persona.Post.FIELD, Persona.Post.WORKSHOP, Persona.Post.RECON]},
		["Ich fliege selbst mit – {kind}. {who} übernimmt mein Pult.", "Ich sehe mir das von oben an. {who}, Sie vertreten mich.",
		"{kind} – da fliege ich mit. {who} hat das Pult."]],
	[&"deputy_take", {}, ["Ich übernehme das Pult {role}, solange {who} fliegt.", "Pult {role} ist bei mir, bis {who} zurück ist."]],
	[&"deputy_back", {}, ["Pult {role} wieder an {who} – alles ruhig.", "Pult zurück, {who}. Nichts Besonderes.", "Willkommen zurück, {who}. Das Pult {role} gehört wieder Ihnen."]],
	[&"landed", {}, ["Zurück. Die Maschine braucht Sprit.", "Gelandet – war nicht ruhig da oben.", "Wieder unten. Kaffee, bitte."]],
	[&"alarm", {}, ["Alarm! Los, los!", "Alarmstart – zu den Maschinen!", "Da kommen sie. Rauf!"]],
	[&"lost", {}, ["{who} ist nicht zurückgekommen.", "Von {who} keine Spur …", "{who} – verdammt."]],
	[&"slip", {}, ["Zettel fürs Pult {role}.", "Laufzettel, bitte sehr.", "Hier, fürs Pult {role} – eilt."]],
	[&"yield_seat", {}, ["Bitte, setzen Sie sich.", "Bitte sehr – das Pult gehört Ihnen.", "Oh – bitte, ich mache Platz."]],
	[&"answer", {"kind": &"follow"}, ["Jawohl, ich komme mit.", "Gehen Sie vor, ich folge.", "Bin dabei."]],
	[&"answer", {"kind": &"help"}, ["Ich helfe Ihnen hier.", "Sagen Sie, wo ich anfassen soll.", "Gern, ich bleibe hier."]],
	[&"answer", {"kind": &"deputy"}, ["Ich vertrete Sie, wenn Sie fliegen.", "Geht klar – Ihr Pult ist in guten Händen.", "Jawohl, ich übernehme, sobald Sie oben sind."]],
	[&"answer", {"kind": &"deputy_off"}, ["Gut, dann bleibt das Pult bei Ihnen.", "Verstanden, keine Vertretung."]],
	[&"answer", {"kind": &"busy"}, ["Geht gerade nicht – ich vertrete schon ein Pult.", "Später, ich bin beschäftigt."]],
	[&"answer", {"kind": &"no"}, ["Das kann ich nicht.", "Dafür bin ich nicht da."]],
	[&"chat", {}, ["Der Kaffee ist schon wieder kalt.", "Hält das Wetter?", "Ruhig heute … zu ruhig.", "Hat jemand Feuer?",
		"Die Lampe flackert schon wieder.", "Wer hat meinen Bleistift?", "Wenn das so weitergeht, schlafen wir hier."]],
	[&"chat", {"post": [Persona.Post.PILOT]}, ["Wann geht's endlich los?", "Die Kiste zieht nach links, sag ich dir.",
		"Noch ein Einsatz, dann schreibe ich nach Hause.", "Hast du die Wolken gesehen? Gut zum Verstecken."]],
]


## Zeile auswählen. facts: {post, choice, human, kind, …, Platzhalter}. Rückgabe Text oder "".
static func line_for(concept: StringName, facts: Dictionary, rng: RandomNumberGenerator) -> String:
	var best: Array = []
	var best_score := -1
	for r in RULES:
		if r[0] != concept:
			continue
		var crit: Dictionary = r[1]
		var ok := true
		for k in crit:
			var want = crit[k]
			var have = facts.get(k, null)
			if want is Array:
				ok = have != null and (want as Array).has(have)
			else:
				ok = have != null and have == want
			if not ok:
				break
		if not ok:
			continue
		var sc := crit.size()
		if sc > best_score:
			best_score = sc
			best = [r]
		elif sc == best_score:
			best.append(r)
	if best.is_empty():
		return ""
	var rule: Array = best[rng.randi_range(0, best.size() - 1)]
	var lines: Array = rule[2]
	var t: String = lines[rng.randi_range(0, lines.size() - 1)]
	for k in facts:
		t = t.replace("{%s}" % k, String(str(facts[k])))
	return _strip_digits(t).strip_edges()


## Wird dieses Konzept bei der aktuellen Gesprächigkeit gesprochen?
static func allowed(concept: StringName) -> bool:
	if level == Level.QUIET:
		return ALWAYS_QUIET.has(concept)
	return true


## Realismus-HUD: keine Ziffern in Sprechzetteln.
static func _strip_digits(t: String) -> String:
	var out := ""
	for ch in t:
		if ch < "0" or ch > "9":
			out += ch
	return out.replace("  ", " ")


static func parse_level(s: String) -> int:
	var k := s.strip_edges().to_lower().replace("ä", "ae")
	var i := LEVEL_KEYS.find(k)
	return i if i >= 0 else Level.NORMAL
