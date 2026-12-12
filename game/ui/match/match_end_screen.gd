class_name MatchEndScreen
extends Control
## M4 (Strang R, Paket R6): Partieende (Sieg nach Kriegskraft, Kapitulation, Zeitlimit) mit Kriegskraft
## beider Nationen (am Ende offen), Dienstbilanz je Rolle und Auszeichnungen (plan_m4 Paket 18:
## Stratege, Rückgrat, Wiederaufbau, Boxencrew). Daten aus MatchDirector, Economy, RoleDesk.
## Dazu time_text(): Partieuhr für Tisch/HUD („Schutzphase“, „noch 12 min“).

const REASONS := {&"capitulation": "Kapitulation", &"time_limit": "Zeitlimit", &"abort": "Abbruch"}
const AWARDS := [[RoleService.Role.COMMAND, &"focus_met", "Stratege"], [RoleService.Role.SUPPLY, &"deliveries", "Rückgrat"],
	[RoleService.Role.FIELD, &"repairs", "Wiederaufbau"], [RoleService.Role.WORKSHOP, &"loadouts", "Boxencrew"]]

var nation_id: int = Nations.BLUE


## Partieuhr (Minuten ganzzahlig, keine Lagerzahl).
static func time_text(now_s: float) -> String:
	var md := MatchDirector.current
	if md == null:
		return ""
	if md.phase == MatchDirector.Phase.ENDED:
		return "Partie beendet"
	var left := md.time_left_s(now_s)
	var prot := now_s < MatchRules.protection_min * 60.0 and md.phase == MatchDirector.Phase.PROTECTION
	var t := "noch %d min" % ceili(left / 60.0) if left < INF else "ohne Zeitlimit"
	return ("Schutzphase · " if prot else "") + t


## Zeilen des Partieende-Bildschirms.
static func lines(nation: int) -> PackedStringArray:
	var out := PackedStringArray()
	var md := MatchDirector.current
	if md == null:
		return out
	var head := "Unentschieden" if md.winner < 0 else ("Sieg!" if md.winner == nation else "Niederlage")
	out.append("%s – %s gewinnt (%s)" % [head, Nations.display_name(md.winner) if md.winner >= 0 else "niemand",
		REASONS.get(md.end_reason, String(md.end_reason))])
	if Economy.current != null:
		for ne in Economy.current.nations:
			out.append("Kriegskraft %s: %d (Höchstwert %d)" % [Nations.display_name(ne.nation_id), roundi(ne.war_power),
				roundi(ne.war_power_peak)])
	if RoleDesk.current != null:
		var rec := RoleDesk.current.desk(nation).record
		for r in RoleService.HUMAN_ROLES:
			var st: Dictionary = rec.stats.get(r, {})
			var bits := PackedStringArray()
			var keys := st.keys()
			keys.sort()
			for k in keys:
				bits.append("%s %d" % [ServiceRecord.LABELS.get(k, String(k)), roundi(float(st[k]))])
			out.append("%s: %s" % [RoleService.ROLE_NAMES[r], ", ".join(bits) if not bits.is_empty() else "ruhige Partie"])
		for a in awards(nation):
			out.append("Auszeichnung %s (%s)" % [a.name, RoleService.ROLE_NAMES[a.role]])
	return out


## Auszeichnungen: je Rolle, wenn ihre Kennzahl > 0.
static func awards(nation: int) -> Array:
	var out: Array = []
	if RoleDesk.current == null:
		return out
	var rec := RoleDesk.current.desk(nation).record
	for a in AWARDS:
		if rec.get_stat(a[0], a[1]) > 0.0:
			out.append({role = a[0], key = a[1], name = a[2]})
	return out


func show_end() -> void:
	for c in get_children():
		c.queue_free()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.04, 0.9)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var l := Label.new()
	l.position = Vector2(60, 60)
	l.add_theme_font_size_override("font_size", 20)
	l.text = "\n".join(lines(nation_id))
	add_child(l)
	visible = true


## Hook für I: anlegen und an match_ended hängen.
func attach() -> void:
	visible = false
	EconomyEvents.bus().match_ended.connect(func(_w, _r): show_end())
