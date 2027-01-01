class_name CrewVoiceCommands
extends RefCounted
## KI-Sprache (docs/ki_sprache_nobodywho.md §4): Spielerbefehl in eigenen Worten → einer der FESTEN Befehle, die das
## Menü gerade anbietet (Ansprechen: follow/help/deputy/deputy_off; Funk: Optionsliste des Kanals). Erst fester
## Stichwort-Abgleich (ohne Modell, deterministisch), sonst optional das Modell mit erzwungener Auswahl. Das
## Ergebnis ist nur ein Vorschlag: der Aufrufer schickt ihn wie einen Tastendruck über ServerRequests, der Server
## prüft wie immer.

## Stichwörter je Befehl (klein, Umlaute als ae/oe/ue/ss). Längster Treffer gewinnt.
const KEYWORDS := {
	&"deputy_off": ["vertretung beenden", "vertretung aufheben", "keine vertretung", "nicht mehr vertreten",
		"beende die vertretung", "ich mach selbst", "pult zurueck"],
	&"deputy": ["vertritt mich", "vertreten sie mich", "vertreten", "vertretung", "uebernimm mein pult",
		"uebernehmen sie mein pult", "uebernimm", "wenn ich fliege", "halt die stellung"],
	&"follow": ["komm mit", "kommen sie mit", "mitkommen", "folge mir", "folgen sie mir", "folg mir", "hinterher",
		"begleite mich", "begleiten sie mich", "mir nach", "komm"],
	&"help": ["hilf", "helfen sie", "hilfe", "pack mit an", "pack mal mit an", "packen sie mit an", "anpacken", "fass mit an", "mit anfassen",
		"unterstuetz", "zur hand"],
}

const SYSTEM := "Du ordnest einen Befehl an einen Kameraden einer Fliegerstaffel einem festen Befehl zu. " \
	+ "Antworte nur mit dem passenden Befehl; passt keiner, mit \"keiner\"."


static func normalize(t: String) -> String:
	var s := t.to_lower().strip_edges()
	for p in [["ä", "ae"], ["ö", "oe"], ["ü", "ue"], ["ß", "ss"], ["!", " "], ["?", " "], [".", " "], [",", " "]]:
		s = s.replace(p[0], p[1])
	while s.contains("  "):
		s = s.replace("  ", " ")
	return " " + s.strip_edges() + " "


## Erlaubte Befehle aus einer Optionsliste [[kind, Beschriftung], …].
static func kinds_of(options: Array) -> Array:
	return options.map(func(o): return StringName(o[0]))


## Stichwort-Abgleich. Rückgabe ein kind aus options oder &"" (kein oder mehrdeutiger Treffer).
static func match_keywords(text: String, options: Array) -> StringName:
	var s := normalize(text)
	var allowed := kinds_of(options)
	var best: StringName = &""
	var best_len := 0
	var tie := false
	for kind in KEYWORDS:
		for kw in KEYWORDS[kind]:
			if not s.contains(String(kw)):
				continue
			var l := String(kw).length()
			if l > best_len:
				best_len = l
				best = kind
				tie = false
			elif l == best_len and kind != best:
				tie = true
	# Beschriftung der Option wörtlich getroffen („Hilf hier“) zählt wie ein Stichwort
	for o in options:
		var lab := normalize(String(o[1])).strip_edges()
		if lab != "" and s.contains(lab) and lab.length() > best_len:
			best_len = lab.length()
			best = StringName(o[0])
			tie = false
	if tie or not allowed.has(best):
		return &""
	return best


## Nutzertext für das Modell: Befehl + erlaubte Auswahl mit Beschriftung.
static func prompt_for(text: String, options: Array) -> String:
	var lst: Array[String] = []
	for o in options:
		lst.append("%s = %s" % [o[0], o[1]])
	return "Befehle: %s. Spieler sagt: „%s“" % ["; ".join(lst), text.strip_edges().left(160)]


## Modell-Antwort prüfen: nur ein erlaubtes kind, sonst &"".
static func accept(answer: String, options: Array) -> StringName:
	var k := StringName(answer.strip_edges())
	return k if kinds_of(options).has(k) else &""
