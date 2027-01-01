class_name CrewVoiceBackend
extends RefCounted
## KI-Sprache (docs/ki_sprache_nobodywho.md §4): Schnittstelle zu einem Sprachmodell. Nur Text hinein, Text heraus –
## keine Werkzeug-Aufrufe, kein Zugriff auf die Simulation. Umsetzungen: CrewVoiceNobodyWho (lokales GGUF-Modell
## über das GDExtension-Plugin), CrewVoiceMock (Attrappe für Tests).


## Bereit für Anfragen?
func is_ready() -> bool:
	return false


## Kurzer Satz zu system/user. Darf warten (Koroutine). "" = kein Ergebnis.
func generate(_system: String, _user: String) -> String:
	return ""


## Eine der choices (Strings) wählen (Ausgabe durch JSON-Schema erzwungen). "" = kein Ergebnis.
func choose(_system: String, _user: String, _choices: Array) -> String:
	return ""


## Laufende Erzeugung abbrechen (Zeitlimit).
func cancel() -> void:
	pass


## Kurzbeschreibung für Protokoll/Einstellungen.
func describe() -> String:
	return "kein Modell"
