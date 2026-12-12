class_name RequestPrompt
extends Control
## M4 (Strang R, Paket R6): Anfragen im Flug mit Kurzbefehl (Recherche 3.0 C): zeigt die älteste offene
## Anfrage an den Piloten bzw. an eine Rolle, die er hält, mit Frist („Begleitschutz für Kolonne 2? –
## Y annehmen · N ablehnen · U KI entscheidet“, Tasten aus der Belegung). Keine Zahlen außer Kolonnennummern, kein Balken.
## Tasten (Integration): request_accept / request_decline / request_ai (Standard Y / N / U) -> answer().

var nation_id: int = Nations.BLUE
var peer := 1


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
	return r != null and RequestBus.current.answer(r.id, choice, peer)


static func describe(r: RequestBus.Request) -> String:
	if r == null:
		return ""
	var what := String(r.kind)
	match r.kind:
		&"escort":
			var c: Convoy = ConvoyService.current.get_convoy(int(r.payload.get("convoy_id", 0))) if ConvoyService.current != null else null
			what = "Begleitschutz für Kolonne %d" % (c.number if c != null else 0)
		&"alarm_start":
			what = "Alarmstart"
		&"recon_flight":
			what = "Aufklärungsflug"
		&"flak_wish":
			what = "Flak an getroffenem Ziel"
		&"radio":
			what = String(r.payload.get("label", "Funkspruch"))
	var left := r.deadline_s - SimClock.now_s()
	var urg := "gleich entscheidet die KI" if left < 20.0 else "Zeit zum Antworten"
	return "%s: %s? – %s annehmen · %s ablehnen · %s KI entscheidet (%s)" % [RoleService.ROLE_NAMES[r.from_role], what,
		_key(&"request_accept", "Y"), _key(&"request_decline", "N"), _key(&"request_ai", "U"), urg]


## Taste aus der aktuellen Belegung (Integration: request_accept/decline/ai, InputBindings).
static func _key(action: StringName, fallback: String) -> String:
	var t := KeyGlyphs.token(action, false) if InputMap.has_action(action) else ""
	return t if t != "" else fallback


func _process(_dt: float) -> void:
	visible = current_request() != null
	if visible:
		queue_redraw()


func _draw() -> void:
	var t := describe(current_request())
	if t == "":
		return
	draw_rect(Rect2(0, 0, 560, 30), Color(0.1, 0.12, 0.08, 0.85))
	draw_string(get_theme_default_font(), Vector2(10, 20), t, HORIZONTAL_ALIGNMENT_LEFT, 540, 14, Color(1.0, 0.85, 0.5))
