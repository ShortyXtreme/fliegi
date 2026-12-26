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


## Kompassrichtung als Wort (keine Gradzahl im Funk).
static func compass(deg: float) -> String:
	const NAMES := ["Nord", "Nordost", "Ost", "Südost", "Süd", "Südwest", "West", "Nordwest"]
	return NAMES[posmod(roundi(fposmod(deg, 360.0) / 45.0), 8)]


## M4.7 (Feedback M4.6 L17 „steht Südwest, aber nicht bei der Basis“): Ort statt nur Kurs – Entfernung und Richtung
## VOM EIGENEN PLATZ aus (wie die Flugwache meldet) und Planquadrat des Lagetischs; dahinter „Richtung Platz“, „fliegt
## nach …“ oder „kreist“ (dann ohne Kurs, der wäre bedeutungslos). Ohne Platzbezug (alte Meldung): Kurs wie bisher.
static func plot_text(a: Dictionary) -> String:
	var head := "Feindverband, %s, Höhe %s" % [a.get("count", "Maschinen"), Plot.ALT_BAND_NAMES[clampi(int(a.get("band", 1)), 0, 2)]]
	if not a.has("dist_km"):
		return "%s, Kurs %s%s" % [head, compass(float(a.get("heading", 0.0))), ", kreist" if a.get("circling", false) else ""]
	var dk := float(a.dist_km)
	var where := "über dem Platz" if dk < 1.5 else "etwa %d km %s vom Platz" % [roundi(dk), compass_adj(float(a.get("bearing", 0.0)))]
	if String(a.get("grid", "")) != "":
		where += " (%s)" % String(a.grid)
	var move := "kreist" if a.get("circling", false) else ("Richtung Platz" if a.get("toward", false) and dk >= 1.5
		else "fliegt nach %s" % compass(float(a.get("heading", 0.0))))
	return "%s – %s, %s" % [head, where, move]


## Himmelsrichtung als Adjektiv („südwestlich“).
static func compass_adj(deg: float) -> String:
	const NAMES := ["nördlich", "nordöstlich", "östlich", "südöstlich", "südlich", "südwestlich", "westlich", "nordwestlich"]
	return NAMES[posmod(roundi(fposmod(deg, 360.0) / 45.0), 8)]


## Lage eines Plots zum eigenen Platz: {dist_km, bearing (Platz → Verband, 0 = Nord), toward (fliegt auf den Platz zu),
## grid (Planquadrat)}. Leer ohne Platz.
static func plot_place(plot_pos: Vector3, heading_deg: float, field: Vector3) -> Dictionary:
	var d := Vector2(plot_pos.x - field.x, plot_pos.z - field.z)
	var bearing := fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
	var to_field := fposmod(bearing + 180.0, 360.0)
	var diff := absf(wrapf(heading_deg - to_field, -180.0, 180.0))
	return {dist_km = d.length() / 1000.0, bearing = bearing, toward = diff <= 45.0, grid = TableView.grid_ref(plot_pos)}


static func _type_name(t: StringName) -> String:
	if t == &"":
		return "Ziel"
	if t == &"post":
		return "Beobachtungsposten"
	var d := Economy.load_def(t)
	return d.display_name if d != null and d.display_name != "" else String(t)


static func _role_word(role: int) -> String:
	return RoleService.ROLE_NAMES[role] if role >= 0 and role < RoleService.ROLE_NAMES.size() else "Leitung"


## Text einer Meldung für den Empfänger (ohne Zahlen außer Kolonnennummern).
static func text(r: RadioReport) -> String:
	var a := r.args
	match r.key:
		&"war_power_change":
			return "Feind-Kriegskraft %s" % coarse_change(float(a.get("frac", 0.0)))
		&"convoy_arrived":
			return "Kolonne %d ist durch, Lager %s" % [int(a.get("number", 0)), coarse_stock(float(a.get("fill", 0.5)))]
		&"convoy_departed":
			return "Kolonne %d rollt" % int(a.get("number", 0))
		&"convoy_attacked":
			return "Kolonne %d wird angegriffen" % int(a.get("number", 0))
		&"convoy_lost":
			return "Kolonne %d verloren" % int(a.get("number", 0))
		&"convoy_rerouted":
			return "Kolonne %d fährt Umweg" % int(a.get("number", 0))
		&"convoy_salvaged":
			return "Kolonne %d birgt Kisten aus einem Wrack" % int(a.get("number", 0))
		&"tier_reached":
			return "%s hat den Übergang zu Stufe II geschafft" % Nations.display_name(int(a.get("nation", -1)))
		&"structure_hit":
			var nm := _type_name(StringName(a.get("type", &""))) if a.get("known", false) else "Ziel"
			var st := "zerstört" if int(a.get("state", 1)) == Structure.State.DESTROYED else "beschädigt"
			return "%s %s %s – Feind-Kriegskraft %s" % [nm, Nations.display_name(int(a.get("owner", -1))), st,
				coarse_change(-0.2 if int(a.get("state", 1)) == Structure.State.DESTROYED else -0.08)]
		&"own_hit":
			var st2 := "zerstört" if int(a.get("state", 1)) == Structure.State.DESTROYED else "beschädigt"
			return "%s getroffen – %s" % [_type_name(StringName(a.get("type", &""))), st2]
		&"repaired":
			return "%s wieder in Betrieb" % _type_name(StringName(a.get("type", &"")))
		&"research_done":
			return "Forschung abgeschlossen: %s" % String(a.get("name", "neues Verfahren"))
		&"plot":
			return plot_text(a)
		&"alarm_start":
			return "Alarmstart! Maschinen sofort starten"
		&"vector":
			return "Feindverband %s, Höhe %s – fliegen Sie %s" % [a.get("count", ""),
				Plot.ALT_BAND_NAMES[clampi(int(a.get("band", 1)), 0, 2)], compass(float(a.get("bearing", 0.0)))]
		&"request":
			return "Anfrage %s: %s" % [_role_word(int(a.get("from_role", 0))), String(a.get("what", ""))]
		&"status":
			return status_text(a)
		&"raid_seen":
			return "Horchdienst: Feind sammelt Maschinen – Angriff erwartet"
		&"raid_planned":
			var when := "in Kürze" if float(a.get("rally_s", 300.0)) < 180.0 else "in wenigen Minuten"
			if bool(a.get("hunt", false)):
				return "Jagd auf Feindkolonne befohlen – Sammeln über dem Platz %s" % when
			return "Angriff auf %s %s befohlen – Sammeln über dem Platz %s" % [_type_name(StringName(a.get("type", &""))),
				Nations.display_name(int(a.get("owner", -1))), when]
		&"recon_planned":
			return "Aufklärer startet Richtung %s" % compass(float(a.get("bearing", 0.0)))
		&"post_lost":
			return "Beobachtungsposten ausgefallen – dort sehen wir nichts mehr"
		&"target_found":
			return "Aufklärung: %s %s entdeckt" % [_type_name(StringName(a.get("type", &""))), Nations.display_name(int(a.get("owner", -1)))]
		&"protection_over":
			return "Schutzphase vorbei – ab jetzt wird angegriffen"
		&"briefing":
			return "Lagebesprechung: neue Vorschläge am Tisch"
		&"council_called":
			return "Glocke – Lagebesprechung am Lagetisch: Abstimmung über %s" % String(a.get("title", "eine Frage"))
		&"council_result":
			return "Lagebesprechung: %s %s%s" % [String(a.get("title", "Frage")), "angenommen" if bool(a.get("accepted", false)) else "abgelehnt",
				" – der Einsatzleiter gab den Ausschlag" if bool(a.get("tie", false)) else ""]
		&"ceasefire":
			if bool(a.get("accepted", false)):
				return "Waffenstillstand angenommen – %d Minuten Angriffsruhe" % roundi(Council.CEASEFIRE_S / 60.0)
			return "Waffenstillstand abgelehnt%s" % ((" – " + String(a.reason)) if String(a.get("reason", "")) != "" else "")
		&"flak_order":
			var m := int(a.get("mode", 0))
			var secs := PackedStringArray()
			for i in 4:
				if int(a.get("sectors", 15)) & (1 << i):
					secs.append(RoleDesk.SECTOR_NAMES[i])
			return "Flak: %s%s" % [RoleDesk.FLAK_MODES[clampi(m, 0, 2)], (" (%s)" % ", ".join(secs)) if m == 2 else ""]
		&"slip_sent":
			return "Laufzettel von %s an %s: %s" % [_role_word(int(a.get("from_role", -1))), _role_word(int(a.get("to_role", -1))),
				Laufzettel.title(StringName(a.get("kind", &"")))]
		&"slip_done":
			return "%s hat den Laufzettel erledigt: %s" % [_role_word(int(a.get("to_role", -1))), Laufzettel.title(StringName(a.get("kind", &"")))]
		&"no_aircraft":
			return "Keine Maschine frei: %s – %s" % [String(a.get("what", "")),
				"Auftrag bleibt offen" if bool(a.get("open", true)) else "entfällt"]
		&"slip_declined":
			return "%s hat den Laufzettel nicht erledigt: %s" % [_role_word(int(a.get("to_role", -1))), Laufzettel.title(StringName(a.get("kind", &"")))]
		# Piloten-Karriere
		&"pilot_missing":
			return "%s ist abgesprungen – %s" % [String(a.get("name", "Ein Pilot")),
				"Bergungswagen fährt los" if bool(a.get("own", true)) else "über Feindgebiet"]
		&"pilot_enemy_land":
			return "%s ist über Feindgebiet unten – %s" % [String(a.get("name", "Ein Pilot")),
				"Rettungstrupp ist unterwegs, es wird knapp" if bool(a.get("rescue", false)) else "zu tief drin, keine Rettung möglich"]
		&"enemy_pilot_down":
			return "Feindpilot abgesprungen – Suchtrupp ist unterwegs"
		&"pilot_rescued":
			return "%s ist geborgen und auf dem Rückweg" % String(a.get("name", "Der Pilot"))
		&"pilot_captured":
			return "%s ist in Gefangenschaft geraten" % String(a.get("name", "Der Pilot"))
		&"prisoner_talks":
			return "Ein gefangener Feindpilot hat beim Verhör geredet – neues Ziel auf dem Lagetisch"
		&"pilot_kia":
			return "%s ist gefallen" % String(a.get("name", "Ein Pilot"))
		&"pilot_hospital":
			return "%s ist verwundet – Lazarett" % String(a.get("name", "Der Pilot"))
		&"pilot_back":
			return "%s ist wieder einsatzbereit" % String(a.get("name", "Der Pilot"))
		&"pilot_exchanged":
			return "%s ist beim Gefangenenaustausch zurückgekommen" % String(a.get("name", "Der Pilot"))
		&"pilot_skill":
			return "%s hat dazugelernt: %s" % [String(a.get("name", "Der Pilot")), String(a.get("skill", ""))]
		&"wreck_salvage":
			return "Bauchlandung im eigenen Gebiet – der Tieflader holt das Wrack"
		&"wreck_salvaged":
			return "Wrack geborgen und instand gesetzt – Maschine wieder im Hangar"
		&"enemy_ace":
			return "Achtung: das Ass %s ist in der Luft" % String(a.get("name", "des Gegners"))
	return String(r.key)


## Status je Rolle (grob).
static func status_text(a: Dictionary) -> String:
	match int(a.get("role", -1)):
		RoleService.Role.SUPPLY, RoleService.Role.WORKSHOP:
			var moving := int(a.get("convoys", 0))
			return "Lager %s, %s" % [coarse_stock(float(a.get("fill", 0.5))),
				"keine Kolonne unterwegs" if moving == 0 else ("eine Kolonne unterwegs" if moving == 1 else "mehrere Kolonnen unterwegs")]
		RoleService.Role.FIELD:
			var d := int(a.get("damaged", 0))
			return "%s, %s" % ["keine Schäden" if d == 0 else ("ein Schaden in Arbeit" if d == 1 else "mehrere Schäden in Arbeit"),
				"Luftlage ruhig" if int(a.get("plots", 0)) == 0 else "Feindverbände gemeldet"]
		RoleService.Role.COMMAND:
			return "Feind-Kriegskraft geschätzt %s" % String(a.get("enemy", "unbekannt"))
	return "Lage ruhig"


# --- R6: Meldungen aus dem Ereignisbus -------------------------------------------------------

var _changed := {}
var _connected := false


## An den Ereignisbus hängen (Hook für I nach dem Anlegen). Meldet im selben SimClock-Schritt.
func attach() -> void:
	if _connected:
		return
	_connected = true
	var bus := EconomyEvents.bus()
	bus.structure_state.connect(_on_state)
	bus.damage_applied.connect(_on_damage)
	bus.convoy_event.connect(_on_convoy)
	bus.research_done.connect(_on_research)
	bus.plot_report.connect(_on_plot)
	bus.request_posted.connect(_on_request)
	bus.raid_announced.connect(_on_raid)
	bus.entity_discovered.connect(_on_discovered)


## M4.2 (Spielerlebnis): Neues Feindgebäude entdeckt (Aufklärung, Pilot, Kolonnenspur) – Einsatzleiter
## meldet es mit Namen (Ziel für die Lagebesprechung). Lkw und Posten nicht (zu häufig).
func _on_discovered(nation: int, entity_id: int, _source: int) -> void:
	var eco := Economy.current
	var s: Structure = eco.structure(entity_id) if eco != null else null
	if s == null or s.def == null or s.nation_id == nation:
		return
	post(nation, 8, &"target_found", {type = s.def.id, owner = s.nation_id}, 1)


## M4.2 (Spielerlebnis): Der Horchdienst bemerkt das Sammeln eines Feindangriffs (75 %, SimRng) – ein
## Ereignis mit Frist für Platzleitung und Piloten (Alarmstart?), auch wenn kein Posten den Verband sieht.
const RAID_SEEN_CHANCE := 0.75


func _on_raid(nation: int, _target_hint: StringName, _eta_s: float) -> void:
	var t := SimClock.now_tick()
	for n in Nations.COUNT:
		if n != nation and SimRng.unit(&"raid_seen", t, n) < RAID_SEEN_CHANCE:
			post(n, 7, &"raid_seen", {}, 1)


func _on_state(id: int, _old: int, new_state: int) -> void:
	var s: Structure = Economy.current.structure(id) if Economy.current != null else null
	if s == null or s.def == null:
		return
	if new_state == Structure.State.INTACT:
		post(s.nation_id, 7, &"repaired", {type = s.def.id})
		return
	_changed[id] = new_state
	post(s.nation_id, 7, &"own_hit", {type = s.def.id, state = new_state}, 2 if s.def.war_power_weight >= 1.0 else 1)


## Angreifer erfährt die Wirkung im selben Schritt (Abnahme 4: ≤ 3 s). Name nur, wenn sein Intel das Ziel kennt.
func _on_damage(ev: DamageEvent) -> void:
	if ev == null or not _changed.has(ev.target_id) or not Nations.is_valid(ev.attacker_nation):
		return
	var st: int = _changed[ev.target_id]
	_changed.erase(ev.target_id)
	var s: Structure = Economy.current.structure(ev.target_id) if Economy.current != null else null
	if s == null or s.nation_id == ev.attacker_nation:
		return
	var known := IntelService.current != null and IntelService.current.intel(ev.attacker_nation).knows(ev.target_id)
	post(ev.attacker_nation, 8, &"structure_hit", {type = s.def.id if known else &"",
		known = known, state = st, owner = s.nation_id}, 1)


func _on_convoy(id: int, kind: StringName) -> void:
	var c: Convoy = ConvoyService.current.get_convoy(id) if ConvoyService.current != null else null
	if c == null or c.kind == Convoy.Kind.BUILD_CREW:
		return
	match kind:
		&"departed":
			post(c.nation_id, 6, &"convoy_departed", {number = c.number})
		&"unloaded":
			var fill := 0.5
			var ne: NationEconomy = Economy.current.nation(c.nation_id) if Economy.current != null else null
			var st: Object = ne.store(c.to_store) if ne != null else null
			if st != null:
				var sum := 0.0
				var n := 0
				for g in Goods.CARGO:
					var cap := NationEconomy.capacity_of(st, g)
					if cap > 0.0 and cap < INF:
						sum += Goods.available(st, g) / cap
						n += 1
				fill = sum / n if n > 0 else 0.5
			post(c.nation_id, 6, &"convoy_arrived", {number = c.number, fill = fill})
		&"attacked":
			post(c.nation_id, 6, &"convoy_attacked", {number = c.number}, 2)
		&"lost":
			post(c.nation_id, 6, &"convoy_lost", {number = c.number}, 2)
		&"rerouted":
			post(c.nation_id, 6, &"convoy_rerouted", {number = c.number}, 1)
		&"salvaged":
			post(c.nation_id, 6, &"convoy_salvaged", {number = c.number}, 0)


func _on_research(nation: int, node_id: StringName) -> void:
	var nm := String(node_id)
	if Economy.current != null:
		var nd := Economy.current.nation(nation).research.node(node_id)
		if nd != null and nd.display_name != "":
			nm = nd.display_name
	post(nation, 8, &"research_done", {name = nm})


func _on_plot(nation: int, plot_id: int) -> void:
	if IntelService.current == null:
		return
	for p in IntelService.current.intel(nation).plots:
		if p.id == plot_id:
			var args := {count = p.count_text(), band = p.alt_band, heading = p.heading_deg, circling = p.circling, plot_id = p.id}
			var af := KneeMap.airfield_of(MapRelief.terrain(), nation)
			if not af.is_empty() and int(af.get("nation", nation)) == nation:
				args.merge(plot_place(p.position, p.heading_deg, af.center))
			post(nation, 7, &"plot", args, 2 if p.circling else 1)
			return


func _on_request(id: int) -> void:
	var rq: RequestBus.Request = RequestBus.current.get_request(id) if RequestBus.current != null else null
	if rq == null:
		return
	var what := String(rq.kind)
	match rq.kind:
		&"escort":
			var c: Convoy = ConvoyService.current.get_convoy(int(rq.payload.get("convoy_id", 0))) if ConvoyService.current != null else null
			what = "Begleitschutz für Kolonne %d" % (c.number if c != null else 0)
		&"alarm_start":
			what = "Alarmstart"
		&"recon_flight":
			what = "Aufklärungsflug"
		&"flak_wish":
			what = "Flak an getroffenem Ziel"
	var ch: int = {RoleService.Role.WORKSHOP: 5, RoleService.Role.SUPPLY: 6, RoleService.Role.FIELD: 7,
		RoleService.Role.COMMAND: 8}.get(rq.from_role, 0)
	post(rq.nation, ch, &"request", {from_role = rq.from_role, what = what, request_id = id}, 1)


## Meldungen einer Nation seit Id (Funkgerät, Ticker): neueste zuletzt.
func reports_for(nation: int, since_id := 0) -> Array[RadioReport]:
	var out: Array[RadioReport] = []
	for r in reports:
		if r.id > since_id and (r.nation == nation or r.channel == CHANNEL_ALL and r.nation < 0):
			out.append(r)
	return out
