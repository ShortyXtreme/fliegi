class_name RequestPrompt
extends Control
## M4 (Strang R, Paket R6): Anfragen im Flug mit Kurzbefehl (Recherche 3.0 C): zeigt die älteste offene
## Anfrage an den Piloten bzw. an eine Rolle, die er hält, mit Frist („Begleitschutz für Kolonne 2? –
## Y annehmen · N ablehnen · U KI entscheidet“, Tasten aus der Belegung). Keine Zahlen außer Kolonnennummern, kein Balken.
## Tasten (Integration): request_accept / request_decline / request_ai (Standard Y / N / U) -> answer().
## M4.9: am Controller beantwortet man über das Funkmenü (im Flug L3, am Boden LB; RadioPanel.request_rows).

var nation_id: int = Nations.BLUE
var peer := 1
## Aktion, die im aktuellen Kontext das Funkmenü öffnet (MatchHud setzt sie).
var radio_action: StringName = &"radio_flight"


## Offene Anfragen an diesen Spieler: Rolle PILOT seiner Nation und alle Rollen, die er hält.
func open_requests() -> Array:
	var out: Array = []
	var bus := RequestBus.current
	if bus == null:
		return out
	var rs := RoleService.current
	for r in RoleService.Role.size():
		if r == RoleService.Role.PILOT or (rs != null and rs.occupant(nation_id, r) == peer):
			out.append_array(bus.open_for(nation_id, r))
	out.sort_custom(func(a, b): return a.id < b.id)
	return out


func current_request() -> RequestBus.Request:
	var o := open_requests()
	return o[0] if not o.is_empty() else null


## Kurzbefehl: älteste Anfrage beantworten. Rückgabe: beantwortet.
func answer(choice: StringName) -> bool:
	var r := current_request()
	if r == null:
		return false
	# M4.11 M10: offline/Server direkt, Client per RPC (der Server prüft, ob der Absender antworten darf)
	var res := ServerRequests.request_answer(peer, r.id, choice)
	return res == RoleService.Result.OK or res == ServerRequests.PENDING


## Worum es geht („Begleitschutz für Kolonne 2“).
static func subject(r: RequestBus.Request) -> String:
	if r == null:
		return ""
	match r.kind:
		&"escort":
			var c: Convoy = ConvoyService.current.get_convoy(int(r.payload.get("convoy_id", 0))) if ConvoyService.current != null else null
			return "Begleitschutz für Kolonne %d" % (c.number if c != null else 0)
		&"alarm_start":
			return "Alarmstart"
		&"recon_flight":
			return "Aufklärungsflug"
		&"flak_wish":
			return "Flak an getroffenem Ziel"
		&"radio":
			return String(r.payload.get("label", "Funkspruch"))
	return String(r.payload.get("label", String(r.kind)))


## Einblendung; pad = zuletzt am Controller bedient, radio_action = Funkmenü im aktuellen Kontext.
static func describe(r: RequestBus.Request, pad := false, radio_action := &"radio_flight") -> String:
	if r == null:
		return ""
	var left := r.deadline_s - SimClock.now_s()
	var urg := "gleich entscheidet die KI" if left < 20.0 else "Zeit zum Antworten"
	if SquadronPlanner.blocked_reason(r) == &"no_aircraft":
		urg = "keine Maschine frei"
	var how: String
	if pad:
		var t := KeyGlyphs.token(radio_action, true) if InputMap.has_action(radio_action) else ""
		how = "%s (Funkmenü): annehmen / ablehnen" % (t if t != "" else "L3")
	else:
		how = "%s annehmen · %s ablehnen · %s KI entscheidet" % [
			_key(&"request_accept", "Y"), _key(&"request_decline", "N"), _key(&"request_ai", "U")]
	return "%s: %s? – %s (%s)" % [RoleService.ROLE_NAMES[r.from_role], subject(r), how, urg]


## Taste aus der aktuellen Belegung (Integration: request_accept/decline/ai, InputBindings).
static func _key(action: StringName, fallback: String) -> String:
	var t := KeyGlyphs.token(action, false) if InputMap.has_action(action) else ""
	return t if t != "" else fallback


func _process(_dt: float) -> void:
	visible = current_request() != null
	if visible:
		queue_redraw()


func _draw() -> void:
	var t := describe(current_request(), KeyGlyphs.pad, radio_action)
	if t == "":
		return
	draw_rect(Rect2(0, 0, 560, 30), Color(0.1, 0.12, 0.08, 0.85))
	draw_string(get_theme_default_font(), Vector2(10, 20), t, HORIZONTAL_ALIGNMENT_LEFT, 540, 14, Color(1.0, 0.85, 0.5))
