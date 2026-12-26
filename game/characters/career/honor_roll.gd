class_name HonorRoll
extends RefCounted
## Piloten-Karriere: Ehrentafel über Partien – lokal (PO: nur zum Ansehen, keine Spielwirkung). Datei
## user://ehrentafel.cfg, Abschnitt je Eintrag: Name, Schicksal, Einsätze, Abschüsse, Datum der Partie.

const MAX_KEEP := 60
static var path := "user://ehrentafel.cfg"


## Einträge der Partie anhängen: [{name, fate, sorties, kills}]. date = Partie-Datum (Text).
static func append(entries: Array, date: String) -> int:
	var cf := ConfigFile.new()
	cf.load(path)
	var list: Array = cf.get_value("ehrentafel", "eintraege", [])
	for e in entries:
		list.append({name = String(e.get("name", "")), fate = String(e.get("fate", "")), sorties = int(e.get("sorties", 0)),
			kills = int(e.get("kills", 0)), date = date})
	while list.size() > MAX_KEEP:
		list.pop_front()
	cf.set_value("ehrentafel", "eintraege", list)
	return cf.save(path)


## Letzte Einträge (neueste zuerst).
static func recent(n := 8) -> Array:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return []
	var list: Array = cf.get_value("ehrentafel", "eintraege", [])
	var out: Array = []
	for i in range(list.size() - 1, maxi(list.size() - 1 - n, -1), -1):
		out.append(list[i])
	return out


static func line(e: Dictionary) -> String:
	return "%s – %s (%s Einsätze, %s Abschüsse)" % [String(e.get("name", "")), String(e.get("fate", "")),
		_word(int(e.get("sorties", 0))), _word(int(e.get("kills", 0)))]


## Zahlen als Wort (Kreideschrift im Zeitstil, keine Ziffern auf der Tafel).
static func _word(n: int) -> String:
	var w := ["keine", "ein", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn", "elf", "zwölf"]
	return w[n] if n >= 0 and n < w.size() else "viele"
