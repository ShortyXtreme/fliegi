class_name AkteWorkshop
extends RefCounted
## M4.8 (Teil B Punkt 4): Werkstattbüro – zweites Blatt „Zeichenbrett“ der Betriebsakte (Formblatt W 3). Je wählbarer
## Forschungsknoten eine Entwurfszeichnung (Blaupause mit Wirkung und Kosten); „Vorschlag an die Lagebesprechung“ stellt
## die Forschungsrichtung zur Abstimmung (Council.PROPOSE, Thema RESEARCH – entschieden wird am Lagetisch; die Glocke
## ruft). Dazu die laufende Forschung mit Fortschritt und eine offene Abstimmung. Wartungskarten (Blatt „Maschinen“) zeigen
## seit M4.8 die Reparaturzeit je Maschine (OperationsFile.repair_estimate).
## Personal ausbilden: im Vertrag nicht vorbereitet (plan_m4 Frage 10: „später, zusammen mit dem Anwerben“) – kein Blatt.

const PAGES := ["Maschinen", "Zeichenbrett", "Wünsche"]
## M4.9 (PO-Zusatzauftrag 25.12.): Blatt „Wünsche“ – Bewaffnungswünsche der Piloten (ArmsWishes) mit Bestätigen,
## anderem Satz (Vorschlag der Werkstatt) oder Ablehnen (Grund Lager/Forschung). Pseudo-Befehl am Pult:
const ARMS_DECIDE := &"arms_decide"          ## {aircraft_id, choice, gun, loadout, reason}
const MAX_WISHES := 6
const MAX_DRAFTS := 6


static func fill(out: Dictionary, view: NationView, _now_s: float, opts: Dictionary) -> void:
	var holder := bool(opts.get("holder", false))
	out.pages = PAGES.duplicate()
	var ne := view.own()
	var sec := {kind = &"drafting", page = 1, title = "Zeichenbrett – Entwicklung" + (" · Vorschlag geht an die Lagebesprechung" if holder else ""),
		drafts = [], current = "", progress = 0.0, points = 0.0, vote = ""}
	if ne == null:
		out.sections.append(sec)
		return
	var r := ne.research
	if r.current != &"":
		var nd := r.node(r.current)
		sec.current = nd.display_name if nd != null and nd.display_name != "" else String(r.current)
		var c := r.current_cost(r.current)
		sec.progress = clampf(r.progress / c, 0.0, 1.0) if c > 0.0 else 0.0
	sec.points = r.points
	var co := Council.current
	var open: Council.Session = co.session(view.nation_id) if co != null else null
	if open != null:
		sec.vote = "Abstimmung läuft: %s (Ja %d, Nein %d)" % [open.title(), open.count(Council.YES), open.count(Council.NO)]
	for id in r.choosable():
		if (sec.drafts as Array).size() >= MAX_DRAFTS:
			break
		var nd := r.node(id)
		var dr := {id = String(id), name = nd.display_name if nd != null and nd.display_name != "" else String(id),
			cost = roundi(r.current_cost(id)), effects = effects_text(nd), tier = nd != null and nd.grants_tier > 0}
		if holder and open == null:
			dr.cmd = {kind = Council.PROPOSE, topic = Council.Topic.RESEARCH,
				cmd = RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = id})}
		sec.drafts.append(dr)
	out.sections.append(sec)
	out.sections.append(wishes_section(view.nation_id, holder))


## Abschnitt „Wünsche“ (Blatt 3): je Wunsch Maschine, Pilot, Wunsch, Stand, und – für den Rolleninhaber bei offenen
## Wünschen – Knöpfe Bestätigen / anderer Satz / Ablehnen (mit Grund, wenn Forschung oder Lager fehlen).
static func wishes_section(nation: int, holder: bool) -> Dictionary:
	var sec := {kind = &"wishes", page = 2, title = "Bewaffnungswünsche der Piloten" + (" · Sie entscheiden" if holder else " · die KI entscheidet nach Lager und Forschung"), rows = []}
	var aw := ArmsWishes.current
	if aw == null:
		return sec
	for w in aw.list(nation):
		if (sec.rows as Array).size() >= MAX_WISHES:
			break
		var st := int(w.state)
		var row := {aircraft = ArmsBoard._aircraft_name(int(w.aircraft_id)), pilot = ServerRequests.name_of(int(w.peer)),
			wish = ArmsWishes.wish_text(w.gun, int(w.loadout)), state = ArmsWishes.STATE_NAMES[st],
			result = ArmsWishes.wish_text(w.gun_out, int(w.loadout_out)) if st in [ArmsWishes.State.CONFIRMED, ArmsWishes.State.CHANGED, ArmsWishes.State.APPLIED] else String(w.reason),
			blocker = aw.blocker(nation, w.gun, int(w.loadout)), choices = []}
		if holder and st == ArmsWishes.State.OPEN:
			var aid := int(w.aircraft_id)
			if String(row.blocker) == "":
				row.choices.append({label = "Bestätigen", cmd = {kind = ARMS_DECIDE, aircraft_id = aid, choice = ArmsWishes.CONFIRM}})
			var alt := _alternative(nation, w)
			if not alt.is_empty():
				row.choices.append({label = "Anderer Satz: %s" % ArmsWishes.wish_text(alt.gun, int(alt.loadout)),
					cmd = {kind = ARMS_DECIDE, aircraft_id = aid, choice = ArmsWishes.CHANGE, gun = alt.gun, loadout = int(alt.loadout)}})
			var why := String(row.blocker) if String(row.blocker) != "" else "Werkstatt braucht die Maschine anders"
			row.choices.append({label = "Ablehnen (%s)" % why, cmd = {kind = ARMS_DECIDE, aircraft_id = aid, choice = ArmsWishes.REJECT, reason = why}})
		sec.rows.append(row)
	return sec


## Vorschlag der Werkstatt: stärkste erforschte Waffe bzw. ohne Bomben, wenn der Wunsch so nicht geht.
static func _alternative(nation: int, w: Dictionary) -> Dictionary:
	var gun: StringName = w.gun
	var lo := int(w.loadout)
	var best := WeaponUpgrades.best_wing_gun(nation)
	var g2: StringName = best if gun != &"" and gun != best else (&"" if gun == &"" else gun)
	if gun != &"" and not WeaponCatalog.is_available(nation, gun):
		g2 = best
	var l2 := lo
	if ArmsWishes.BOMBS.has(lo) and ArmsWishes.current != null and ArmsWishes.current.blocker(nation, &"", lo) != "":
		l2 = StoresState.Loadout.FIGHTER
	if g2 == gun and l2 == lo:
		return {}
	return {gun = g2, loadout = l2}


static func draw_wishes(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var yy := y + 8.0
	var rows: Array = sec.get("rows", [])
	if rows.is_empty():
		f.draw_string(f.font_type, Vector2(x, yy + 12), "Keine Wünsche angeheftet – die Piloten heften sie an die Bewaffnungstafel im Anbau.",
			HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return yy + 24.0
	for i in rows.size():
		var r: Dictionary = rows[i]
		var h := 44.0 + 20.0 * ((r.choices as Array).size())
		if yy + h > y_max:
			break
		var card := Rect2(Vector2(x, yy), Vector2(w, h - 6.0))
		f.draw_rect(Rect2(card.position + Vector2(2, 2), card.size), Color(0, 0, 0, 0.12))
		f.draw_rect(card, Color(0.98, 0.95, 0.86))
		f.draw_rect(card, OperationsFile.INK_SOFT, false, 1.0)
		f.draw_string(f.font_head, card.position + Vector2(8, 16), "%s · %s" % [String(r.aircraft), String(r.pilot)], HORIZONTAL_ALIGNMENT_LEFT, w * 0.5, 13, OperationsFile.INK)
		var col := OperationsFile.GREEN_OK if String(r.state) in ["bestätigt", "eingerüstet", "geändert"] else (OperationsFile.RED if String(r.state) == "abgelehnt" else OperationsFile.BLUE_PENCIL)
		f.draw_string(f.font_head, card.position + Vector2(w * 0.62, 16), String(r.state).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w * 0.36, 13, col)
		var sub := "Wunsch: %s" % String(r.wish)
		if String(r.result) != "":
			sub += "  →  %s" % String(r.result)
		elif String(r.blocker) != "":
			sub += "  (%s)" % String(r.blocker)
		f.draw_string(f.font_type, card.position + Vector2(8, 32), sub, HORIZONTAL_ALIGNMENT_LEFT, w - 16, 11, OperationsFile.INK)
		for k in (r.choices as Array).size():
			var c: Dictionary = r.choices[k]
			var br := Rect2(card.position + Vector2(8, 40 + k * 20), Vector2(w * 0.7, 16))
			f.draw_rect(br, Color(0.99, 0.98, 0.94, 0.9))
			f.draw_rect(br, OperationsFile.INK_SOFT, false, 1.0)
			f.draw_string(f.font_type, br.position + Vector2(4, 12), String(c.label), HORIZONTAL_ALIGNMENT_LEFT, br.size.x - 8, 10,
				OperationsFile.RED if String(c.label).begins_with("Ablehnen") else OperationsFile.BLUE_PENCIL)
			f.spot("wunsch:%d:%d" % [i, k], br, {cmd = c.cmd, label = String(c.label)})
		yy += h
	return yy


static func effects_text(nd: ResearchNodeDef) -> String:
	if nd == null:
		return ""
	if nd.grants_tier > 0:
		return "Übergang Stufe %d" % nd.grants_tier
	var bits := PackedStringArray()
	for e in nd.effects:
		var t := String(e.get("target", ""))
		var d := Economy.load_def(StringName(t)) if t != "" and t != "convoy" and t != "build_crew" and t != "flak" else null
		var who: String = d.display_name if d != null else {"convoy": "Kolonnen", "build_crew": "Bautrupps", "flak": "Flak"}.get(t, t)
		var field := String(e.get("field", "")).replace("output.", "Ausstoß ")
		if e.has("mul") and float(e.mul) != 1.0:
			bits.append("%s %s ×%s" % [who, field, String.num(float(e.mul), 2).replace(".", ",")])
		elif e.has("add") and float(e.add) != 0.0:
			bits.append("%s %s +%s" % [who, field, String.num(float(e.add), 1).replace(".", ",")])
	return ", ".join(bits)


static func draw(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var yy := y + 6.0
	var bar := Rect2(Vector2(x, yy + 4), Vector2(w * 0.45, 12))
	f.draw_string(f.font_type, Vector2(x, yy), "In Arbeit: %s" % (String(sec.current) if String(sec.current) != "" else "nichts gewählt"),
		HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK)
	f._hatch(Rect2(bar.position + Vector2(0, 6), Vector2(bar.size.x * float(sec.progress), bar.size.y)), OperationsFile.BLUE_PENCIL, 4.0)
	f.draw_rect(Rect2(bar.position + Vector2(0, 6), bar.size), OperationsFile.INK, false, 1.0)
	f.draw_string(f.font_type, Vector2(bar.end.x + 8, bar.position.y + 16), "%d %% · Vorrat %d FP" % [roundi(float(sec.progress) * 100.0), roundi(float(sec.points))],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, OperationsFile.INK_SOFT)
	yy += 32.0
	if String(sec.vote) != "":
		f.draw_string(f.font_head, Vector2(x, yy + 4), String(sec.vote), HORIZONTAL_ALIGNMENT_LEFT, w, 14, OperationsFile.RED)
		yy += 18.0
	var drafts: Array = sec.get("drafts", [])
	if drafts.is_empty():
		f.draw_string(f.font_type, Vector2(x, yy + 14), "Keine Entwicklung wählbar.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return yy + 24.0
	var cw := (w - 12.0) * 0.5
	var ch := 118.0
	for i in drafts.size():
		var d: Dictionary = drafts[i]
		var r := Rect2(Vector2(x + (i % 2) * (cw + 12.0), yy + (i / 2) * (ch + 10.0)), Vector2(cw, ch))
		if r.end.y > y_max:
			break
		f.draw_rect(Rect2(r.position + Vector2(3, 3), r.size), Color(0, 0, 0, 0.15))
		f.draw_rect(r, AkteField.BLUEPRINT)
		for k in range(1, 8):
			f.draw_line(Vector2(r.position.x + k * r.size.x / 8.0, r.position.y), Vector2(r.position.x + k * r.size.x / 8.0, r.end.y), Color(AkteField.CHALK, 0.10), 1.0)
		f.draw_rect(r.grow(-4), Color(AkteField.CHALK, 0.8), false, 1.0)
		f.draw_string(f.font_head, r.position + Vector2(10, 20), String(d.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, cw - 20, 14, AkteField.CHALK)
		_sketch(f, Rect2(r.position + Vector2(10, 28), Vector2(70, 50)), i, bool(d.tier))
		var parts := TurnaroundDisplay.wrap_lines(String(d.effects), 10, cw - 100.0)
		for k in mini(parts.size(), 4):
			f.draw_string(f.font_type, r.position + Vector2(88, 40 + k * 12), parts[k], HORIZONTAL_ALIGNMENT_LEFT, cw - 96, 10, AkteField.CHALK)
		f.draw_string(f.font_type, r.position + Vector2(10, 94), "%d Forschungspunkte" % int(d.cost), HORIZONTAL_ALIGNMENT_LEFT, cw - 20, 11, AkteField.CHALK)
		if d.has("cmd"):
			var br := Rect2(Vector2(r.position.x + 8, r.end.y - 22), Vector2(cw - 16, 16))
			f.draw_rect(br, Color(0.99, 0.98, 0.94, 0.9))
			f.draw_string(f.font_type, br.position + Vector2(4, 12), "Vorschlag an die Lagebesprechung", HORIZONTAL_ALIGNMENT_LEFT, br.size.x - 8, 10, OperationsFile.RED)
			f.spot("entwurf:%s" % d.id, r, {cmd = d.cmd, label = "Vorschlag an die Lagebesprechung: %s" % d.name})
	return yy + ceili(drafts.size() / 2.0) * (ch + 10.0)


## Entwurfsskizze (Zahnrad bzw. Treppe für den Stufen-Übergang), weiße Linien.
static func _sketch(f: OperationsFile, r: Rect2, i: int, tier: bool) -> void:
	var c := r.get_center()
	if tier:
		for k in 4:
			f.draw_rect(Rect2(Vector2(r.position.x + k * 16, r.end.y - (k + 1) * 11), Vector2(16, (k + 1) * 11)), AkteField.CHALK, false, 1.0)
		return
	var rad := minf(r.size.x, r.size.y) * 0.38
	var teeth := 8 + (i % 3) * 2
	var pts := PackedVector2Array()
	for k in teeth * 2 + 1:
		var a := k * PI / teeth
		pts.append(c + Vector2(cos(a), sin(a)) * (rad if k % 2 == 0 else rad * 0.78))
	f.draw_polyline(pts, AkteField.CHALK, 1.0, true)
	f.draw_arc(c, rad * 0.3, 0.0, TAU, 20, AkteField.CHALK, 1.0, true)
	f.draw_line(c + Vector2(-rad * 1.2, rad + 4), c + Vector2(rad * 1.2, rad + 4), Color(AkteField.CHALK, 0.6), 1.0)
