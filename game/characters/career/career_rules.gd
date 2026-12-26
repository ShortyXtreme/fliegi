class_name CareerRules
extends RefCounted
## Piloten-Karriere: Lobby-Einstellungen (für alle Spieler und KI-Kameraden der Partie gleich, PO 25.12.2026).
##  * Härtegrad [m4] haerte = arcade | standard | hart (Standard „standard“), Kommandozeile --haerte=
##  * Fähigkeiten [m4] faehigkeiten = mild | aus (Standard „mild“, PvP ±12 %), --faehigkeiten=
## Zeiten in Partie-s (Tempo Normal).

enum Hardness { ARCADE, STANDARD, HARD }
const HARDNESS_KEYS := ["arcade", "standard", "hart"]
const HARDNESS_NAMES := ["Arcade", "Standard", "Hart"]

static var hardness: int = Hardness.STANDARD
static var skills := true
## Karriere überhaupt aktiv (Tests ohne Karriere / M3-Szenarien).
static var enabled := true

## Arcade: Zeitsprung nach Ausstieg über eigenem Gebiet (s), über Feindgebiet Rückkehr nach (s).
const ARCADE_RETURN_S := 60.0
const ARCADE_ENEMY_RETURN_S := 180.0
## Rettungswettlauf über Feindgebiet (PO): Rettung nur bis RESCUE_BEHIND_M hinter der Front, höchstens RACE_MAX_S.
const RESCUE_BEHIND_M := 3000.0
const RACE_MAX_S := 240.0
## Bergungsfahrzeug: Straße / Gelände (m/s), Aufsitzen.
const RESCUE_ROAD_MPS := 40.0 / 3.6
const RESCUE_FIELD_MPS := 15.0 / 3.6
const RESCUE_PICKUP_S := 30.0
## Suchtrupp des Gegners: gleiches Fahrzeug, braucht erst die Meldung (Reaktion wie Rollen-KI, aber kurz).
const SEARCH_REACT_S := 45.0
## Lazarett (Verwundung) und Sanitätswesen-Forschung.
const HOSPITAL_S := [300.0, 600.0]
const MEDICAL_MUL := 0.7
const MEDICAL_RESCUE_MUL := 1.2
## Ersatzpilot (KI) kommt nach (s); Fliegerschule ×.
const REPLACE_S := 180.0
const FLIGHT_SCHOOL_MUL := 0.6
## Wrack bergen (PO: eigenes Gebiet, ≥ 15 min).
const SALVAGE_S := 900.0
## Verhör: Forschungspunkte für den Gegner.
const INTERROGATION_FP := 8.0


static func parse_hardness(s: String) -> int:
	var i := HARDNESS_KEYS.find(s.strip_edges().to_lower())
	return i if i >= 0 else -1


static func skills_on() -> bool:
	return enabled and skills


static func load_config(path: String = MatchRules.CONFIG_PATH, args: PackedStringArray = OS.get_cmdline_user_args()) -> void:
	var vals := {}
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		for k in ["haerte", "faehigkeiten"]:
			if cf.has_section_key("m4", k):
				vals[k] = str(cf.get_value("m4", k))
	for a in args:
		for k in ["haerte", "faehigkeiten"]:
			if a.begins_with("--%s=" % k):
				vals[k] = a.substr(k.length() + 3)
	if vals.has("haerte") and parse_hardness(vals.haerte) >= 0:
		hardness = parse_hardness(vals.haerte)
	if vals.has("faehigkeiten"):
		skills = String(vals.faehigkeiten).strip_edges().to_lower() != "aus"


static func reset() -> void:
	hardness = Hardness.STANDARD
	skills = true
	enabled = true
