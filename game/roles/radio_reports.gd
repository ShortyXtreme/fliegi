class_name RadioReports
extends Node
## M4 (Paket 0a, docs/m4_vertrag.md §3.12; Inhalt Strang R, Paket 18): Funkmeldungen der
## Wirtschaft an eine Nation – grob, ohne Zahlen (Realismus-HUD, funk_konzept §4). Hört auf
## EconomyEvents (nur Server), baut RadioReport-Daten und meldet EconomyEvents.radio_report.
## Der Text entsteht beim Empfänger (text()), damit später Übersetzung und Replikation einfach
## bleiben. Nur entdeckte Feindziele werden namentlich genannt (Intel).

## Kanäle: 0 = alle (Meilenstein), 5 Werkstatt, 6 Nachschub, 7 Platzleitung, 8 Einsatzleiter.
const CHANNEL_ALL := 0

static var current: RadioReports = null


class RadioReport:
	var id := 0
	var nation: int = Nations.NONE
	var channel := 0
	## 0 Routine, 1 wichtig, 2 Alarm (Sirene/Hinweis im Flug)
	var priority := 0
	## Textschlüssel (&"convoy_arrived", &"structure_hit", &"war_power_change", &"tier_reached" …)
	var key: StringName = &""
	var args := {}
	var sim_s := 0.0


var _next := 0
var reports: Array[RadioReport] = []
const KEEP := 50


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Meldung absetzen (nur Server). Rückgabe: Id.
func post(nation: int, channel: int, key: StringName, args: Dictionary = {}, priority := 0) -> int:
	if not Authority.is_server():
		return 0
	_next += 1
	var r := RadioReport.new()
	r.id = _next
	r.nation = nation
	r.channel = channel
	r.priority = priority
	r.key = key
	r.args = args.duplicate()
	r.sim_s = SimClock.now_s()
	reports.append(r)
	while reports.size() > KEEP:
		reports.pop_front()
	EconomyEvents.bus().radio_report.emit(nation, r.id)
	return r.id


func get_report(id: int) -> RadioReport:
	for r in reports:
		if r.id == id:
			return r
	return null


## Grobe Veränderung (Anteil, z. B. −0,2 = −20 %) als Wort – ohne Zahl (PO-Antwort 4).
static func coarse_change(frac: float) -> String:
	if frac <= -0.15:
		return "deutlich gesunken"
	if frac <= -0.04:
		return "gesunken"
	if frac < 0.04:
		return "kaum verändert"
	if frac < 0.15:
		return "gestiegen"
	return "deutlich gestiegen"


## Füllstand grob (IntelRecord.Stock bzw. Anteil 0..1).
static func coarse_stock(fill: float) -> String:
	if fill <= 0.02:
		return "leer"
	if fill < 0.3:
		return "knapp"
	if fill < 0.8:
		return "gut gefüllt"
	return "voll"


## Text einer Meldung für den Empfänger. TODO Paket 18: alle Schlüssel, Sprecher je Kanal.
static func text(r: RadioReport) -> String:
	match r.key:
		&"war_power_change":
			return "Feind-Kriegskraft %s" % coarse_change(float(r.args.get("frac", 0.0)))
		&"convoy_arrived":
			return "Kolonne %d ist durch, Lager %s" % [int(r.args.get("number", 0)),
				coarse_stock(float(r.args.get("fill", 0.5)))]
		&"tier_reached":
			return "%s hat den Übergang zu Stufe II geschafft" % Nations.display_name(int(r.args.get("nation", -1)))
	return String(r.key)
