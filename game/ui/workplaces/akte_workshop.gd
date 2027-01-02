class_name AkteWorkshop
extends RefCounted
## M4.8 (Teil B Punkt 4): Werkstattbüro – zweites Blatt „Zeichenbrett“ der Betriebsakte (Formblatt W 3). Je wählbarer
## Forschungsknoten eine Entwurfszeichnung (Blaupause mit Wirkung und Kosten); „Vorschlag an die Lagebesprechung“ stellt
## die Forschungsrichtung zur Abstimmung (Council.PROPOSE, Thema RESEARCH – entschieden wird am Lagetisch; die Glocke
## ruft). Dazu die laufende Forschung mit Fortschritt und eine offene Abstimmung. Wartungskarten (Blatt „Maschinen“) zeigen
## seit M4.8 die Reparaturzeit je Maschine (OperationsFile.repair_estimate).
## Personal ausbilden: im Vertrag nicht vorbereitet (plan_m4 Frage 10: „später, zusammen mit dem Anwerben“) – kein Blatt.

const PAGES := ["Maschinen", "Forschung", "Wünsche"]
## M4.9 (PO-Zusatzauftrag 25.12.): Blatt „Wünsche“ – Bewaffnungswünsche der Piloten (ArmsWishes) mit Bestätigen,
## anderem Satz (Vorschlag der Werkstatt) oder Ablehnen (Grund Lager/Forschung). Pseudo-Befehl am Pult:
const ARMS_DECIDE := &"arms_decide"          ## {aircraft_id, choice, gun, loadout, reason}
const MAX_WISHES := 6
const MAX_DRAFTS := 6


static func fill(out: Dictionary, view: NationView, _now_s: float, opts: Dictionary) -> void:
	var holder := bool(opts.get("holder", false))
	var ui: Dictionary = opts.get("ui", {})
	out.pages = PAGES.duplicate()
	var ne := view.own()
	var sec := {kind = &"drafting", page = 1, title = "Ordner und Karteikarten" + (" · Enter = vorschlagen" if holder else ""),
		drafts = [], current = "", progress = 0.0, points = 0.0, vote = "", cards = [], folders = [], folder = "", tree = {}, rate = 0.0,
		compare = "", holder = holder}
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
	sec.rate = ResearchCatalog.rate_per_min(ne)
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
	# M4.13: Ordner und Karteikarten (ResearchCatalog) – offener Ordner und Vergleich sind nur Oberfläche (opts.ui)
	var all := ResearchCatalog.cards(ne)
	var cmd_of := {}
	for dr in sec.drafts:
		if dr.has("cmd"):
			cmd_of[dr.id] = dr.cmd
	for c in all:
		if cmd_of.has(c.id) and String(c.state) != "running":     # läuft schon: kein zweiter Vorschlag
			c.cmd = cmd_of[c.id]
	var folder := String(ui.get("folder", ""))
	if folder == "":
		folder = String(ResearchCatalog.folder_of(StringName(sec.drafts[0].id))) if not (sec.drafts as Array).is_empty() else String(ResearchCatalog.FOLDERS[0][0])
	sec.folder = folder
	for f in ResearchCatalog.FOLDERS:
		var inside := all.filter(func(c): return String(c.folder) == String(f[0]))
		sec.folders.append({id = String(f[0]), name = f[1], sketch = f[2], total = inside.size(),
			done = inside.filter(func(c): return String(c.state) == "done").size(),
			open = inside.filter(func(c): return String(c.state) == "open").size(),
			running = inside.any(func(c): return String(c.state) == "running")})
	sec.cards = all
	sec.tree = ResearchCatalog.tree(ne)
	sec.compare = String(ui.get("compare", ""))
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
		f.txt(f.font_type, Vector2(x, yy + 12), "Keine Wünsche angeheftet – die Piloten heften sie an die Bewaffnungstafel im Anbau.",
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
		f.txt(f.font_head, card.position + Vector2(8, 16), "%s · %s" % [String(r.aircraft), String(r.pilot)], HORIZONTAL_ALIGNMENT_LEFT, w * 0.5, 13, OperationsFile.INK)
		var col := OperationsFile.GREEN_OK if String(r.state) in ["bestätigt", "eingerüstet", "geändert"] else (OperationsFile.RED if String(r.state) == "abgelehnt" else OperationsFile.BLUE_PENCIL)
		f.txt(f.font_head, card.position + Vector2(w * 0.62, 16), String(r.state).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w * 0.36, 13, col)
		var sub := "Wunsch: %s" % String(r.wish)
		if String(r.result) != "":
			sub += "  →  %s" % String(r.result)
		elif String(r.blocker) != "":
			sub += "  (%s)" % String(r.blocker)
		f.txt(f.font_type, card.position + Vector2(8, 32), sub, HORIZONTAL_ALIGNMENT_LEFT, w - 16, 11, OperationsFile.INK)
		for k in (r.choices as Array).size():
			var c: Dictionary = r.choices[k]
			var br := Rect2(card.position + Vector2(8, 40 + k * 20), Vector2(w * 0.7, 16))
			f.draw_rect(br, Color(0.99, 0.98, 0.94, 0.9))
			f.draw_rect(br, OperationsFile.INK_SOFT, false, 1.0)
			f.txt(f.font_type, br.position + Vector2(4, 12), String(c.label), HORIZONTAL_ALIGNMENT_LEFT, br.size.x - 8, 10,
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
	if f.flat:
		return draw_flat(f, sec, x, y, w, y_max)
	var yy := y + 8.0
	# In Arbeit (Balken), Vorrat und Institutstempo
	f.txt(f.font_type, Vector2(x, yy + 6), "In Arbeit: %s" % (String(sec.current) if String(sec.current) != "" else "nichts gewählt"),
		HORIZONTAL_ALIGNMENT_LEFT, w * 0.5, 13, OperationsFile.INK)
	var bar := Rect2(Vector2(x + w * 0.5, yy - 4), Vector2(w * 0.22, 12))
	f._hatch(Rect2(bar.position, Vector2(bar.size.x * float(sec.progress), bar.size.y)), OperationsFile.BLUE_PENCIL, 4.0)
	f.draw_rect(bar, OperationsFile.INK, false, 1.0)
	f.txt(f.font_type, Vector2(bar.end.x + 6, yy + 6), "%d %% · %s FP/min" % [roundi(float(sec.progress) * 100.0), ResearchCatalog.num(float(sec.rate), 1)],
		HORIZONTAL_ALIGNMENT_LEFT, x + w - bar.end.x - 6, 12, OperationsFile.INK_SOFT)
	yy += 20.0
	if String(sec.vote) != "":
		f.txt(f.font_head, Vector2(x, yy + 6), String(sec.vote), HORIZONTAL_ALIGNMENT_LEFT, w, 14, OperationsFile.RED)
		yy += 20.0
	yy = _draw_folders(f, sec, x, yy + 4, w)
	yy = _draw_cards(f, sec, x, yy + 8, w, y_max - 110.0)
	yy = _draw_tree(f, sec, x, yy + 8, w, y_max)
	return yy


const FOLDER_H := 58.0


## Ordnerleiste: je Bereich ein Aktenordner mit Skizze, Name und Stand (erforscht/gesamt); der offene liegt höher.
static func _draw_folders(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float) -> float:
	var fl: Array = sec.get("folders", [])
	if fl.is_empty():
		return y
	var gap := 6.0
	var fw := (w - gap * (fl.size() - 1)) / fl.size()
	for i in fl.size():
		var e: Dictionary = fl[i]
		var sel := String(e.id) == String(sec.folder)
		var r := Rect2(Vector2(x + i * (fw + gap), y + (0.0 if sel else 6.0)), Vector2(fw, FOLDER_H - (0.0 if sel else 6.0)))
		var tab := Rect2(r.position + Vector2(4, -7), Vector2(fw * 0.5, 9))
		var body := OperationsFile.PAPER if sel else OperationsFile.MANILA
		f.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.18))
		f.draw_rect(tab, OperationsFile.MANILA_DARK if not sel else OperationsFile.MANILA)
		f.draw_rect(r, body)
		f.draw_rect(r, OperationsFile.MANILA_DARK, false, 1.5 if sel else 1.0)
		if sel:
			f.draw_rect(Rect2(Vector2(r.position.x, r.end.y - 4), Vector2(r.size.x, 4)), OperationsFile.RED)
		ResearchSketch.draw(f, Rect2(r.position + Vector2(4, 4), Vector2(34, 24)), StringName(e.sketch), OperationsFile.INK, 1.0)
		var badge := "%d/%d" % [int(e.done), int(e.total)]
		f.txt(f.font_type, Vector2(r.position.x + 40, r.position.y + 17), badge, HORIZONTAL_ALIGNMENT_LEFT, fw - 42, 11,
			OperationsFile.GREEN_OK if int(e.done) == int(e.total) and int(e.total) > 0 else OperationsFile.INK_SOFT)
		if bool(e.running) or int(e.open) > 0:
			f.draw_circle(Vector2(r.end.x - 7, r.position.y + 8), 3.5, OperationsFile.BLUE_PENCIL if bool(e.running) else OperationsFile.RED)
		var nl := BueroDraw.wrap(f.font_head, String(e.name), 12, fw - 8)
		for k in mini(nl.size(), 2):
			f.txt(f.font_head, Vector2(r.position.x + 4, r.position.y + 40 + k * 13), nl[k], HORIZONTAL_ALIGNMENT_LEFT, fw - 6, 11, OperationsFile.INK)
		var what := "%d Forschung%s, %d verfügbar%s" % [int(e.total), "" if int(e.total) == 1 else "en", int(e.open), ", eine läuft" if bool(e.running) else ""]
		f.spot("ordner:%s" % e.id, r, {ui = {folder = String(e.id)}, label = "Ordner %s: %s" % [e.name, what],
			hint = "Ordner „%s“ öffnen – %s" % [e.name, what],
			detail = {kind = &"lines", title = "Ordner %s" % e.name, sub = what, lines = _folder_lines(sec, String(e.id))}})
	return y + FOLDER_H


static func _folder_lines(sec: Dictionary, folder: String) -> Array:
	var out: Array = []
	for c in sec.get("cards", []):
		if String(c.folder) == folder:
			out.append("%s – %s%s" % [c.name, c.state_name, (" (%s)" % c.lock_reason) if String(c.lock_reason) != "" else ""])
	return out


const CARD_H := 170.0


## Karteikarten des offenen Ordners (2 Spalten): Skizze, Name, Zustand, Kosten/Dauer, Voraussetzung, je eine Zeile
## besser/schlechter, Fortschritt; Büroklammer (Maus) heftet zum Vergleich an.
static func _draw_cards(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var cards: Array = (sec.get("cards", []) as Array).filter(func(c): return String(c.folder) == String(sec.folder))
	if cards.is_empty():
		f.txt(f.font_type, Vector2(x, y + 14), "Dieser Ordner ist leer.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return y + 24.0
	var by_id := {}
	for c in sec.cards:
		by_id[String(c.id)] = c
	var cmp := String(sec.get("compare", ""))
	var cw := (w - 12.0) * 0.5
	var rows := 0
	for i in cards.size():
		var c: Dictionary = cards[i]
		var r := Rect2(Vector2(x + (i % 2) * (cw + 12.0), y + (i / 2) * (CARD_H + 10.0)), Vector2(cw, CARD_H))
		if r.end.y > y_max and i > 0:
			break
		rows = i / 2 + 1
		var st := BueroDraw.state_style(String(c.state))
		var locked := String(c.state) == "locked"
		f.draw_rect(Rect2(r.position + Vector2(3, 3), r.size), Color(0, 0, 0, 0.15))
		f.draw_rect(r, Color(0.99, 0.98, 0.94) if not locked else Color(0.93, 0.92, 0.89))
		f.draw_line(Vector2(r.position.x, r.position.y + 24), Vector2(r.end.x, r.position.y + 24), Color(OperationsFile.RED, 0.5), 1.0)
		f.draw_rect(r, st[0] if String(c.state) != "open" else OperationsFile.INK_SOFT, false, 2.0 if String(c.state) == "running" else 1.0)
		f.txt(f.font_head, r.position + Vector2(8, 18), String(c.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, cw - 40, 14, OperationsFile.INK)
		# Skizze (Blaupause)
		var sk := Rect2(r.position + Vector2(6, 30), Vector2(74, 56))
		f.draw_rect(sk, AkteField.BLUEPRINT if not locked else Color(0.40, 0.42, 0.46))
		f.draw_rect(sk.grow(-3), Color(AkteField.CHALK, 0.6), false, 1.0)
		ResearchSketch.draw(f, sk.grow(-6), StringName(c.sketch), AkteField.CHALK, 1.2)
		var tx := sk.end.x + 8.0
		var tw := r.end.x - tx - 6.0
		f.txt(f.font_head, Vector2(tx, r.position.y + 42), String(st[1]), HORIZONTAL_ALIGNMENT_LEFT, tw, 12, st[0])
		var dur := ("≈ %d min" % int(c.minutes)) if int(c.minutes) >= 0 else ("fertig" if String(c.state) == "done" else "–")
		f.txt(f.font_type, Vector2(tx, r.position.y + 58), "%d FP · %s" % [int(c.cost), dur], HORIZONTAL_ALIGNMENT_LEFT, tw, 11, OperationsFile.INK)
		var ly := r.position.y + 74.0
		if locked:
			f.txt(f.font_type, Vector2(tx, ly), String(c.lock_reason), HORIZONTAL_ALIGNMENT_LEFT, tw, 11, OperationsFile.RED)
		elif bool(c.flow):
			f.txt(f.font_type, Vector2(tx, ly), "Gegner hat es: −30 %", HORIZONTAL_ALIGNMENT_LEFT, tw, 11, OperationsFile.BLUE_PENCIL)
		# je zwei Zeilen besser/schlechter in Kurzform (alles mit Zahlen in der Detailkarte rechts)
		ly = maxf(ly, r.position.y + 74.0)
		var lx := r.position.x + 8.0
		var lw := cw - 16.0
		ly = maxf(ly, sk.end.y + 14.0)
		for pair in [[c.better_short, 1, OperationsFile.GREEN_OK], [c.worse_short, -1, OperationsFile.RED]]:
			for k in mini((pair[0] as Array).size(), 2):
				if ly > r.end.y - 26:
					break
				BueroDraw.arrow(f, Vector2(lx + 4, ly - 4), int(pair[1]), pair[2], 4.0)
				f.txt(f.font_type, Vector2(lx + 12, ly), String(pair[0][k]), HORIZONTAL_ALIGNMENT_LEFT, lw - 12, 10, pair[2])
				ly += 14.0
		# Fortschritt bzw. Handlung unten
		var foot := Rect2(Vector2(r.position.x + 6, r.end.y - 22), Vector2(cw - 12, 16))
		if String(c.state) == "running":
			f.draw_rect(Rect2(foot.position, Vector2(foot.size.x * float(c.progress), foot.size.y)), Color(OperationsFile.BLUE_PENCIL, 0.35))
			f.draw_rect(foot, OperationsFile.BLUE_PENCIL, false, 1.0)
			f.txt(f.font_type, foot.position + Vector2(4, 12), "in Arbeit · %d %%" % roundi(float(c.progress) * 100.0), HORIZONTAL_ALIGNMENT_LEFT, foot.size.x - 8, 10, OperationsFile.BLUE_PENCIL)
		elif c.has("cmd"):
			f.draw_rect(foot, OperationsFile.PAPER)
			f.draw_rect(foot, OperationsFile.INK_SOFT, false, 1.0)
			f.txt(f.font_type, foot.position + Vector2(4, 12), "Enter: vorschlagen", HORIZONTAL_ALIGNMENT_LEFT, foot.size.x - 8, 10, OperationsFile.INK)
		elif String(c.state) == "done":
			f.draw_set_transform(foot.position + Vector2(foot.size.x - 96, 12), deg_to_rad(-6.0))
			f.draw_rect(Rect2(Vector2(-4, -13), Vector2(92, 18)), OperationsFile.GREEN_OK, false, 1.5)
			f.txt(f.font_head, Vector2(0, 0), "ERFORSCHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, OperationsFile.GREEN_OK)
			f.draw_set_transform(Vector2.ZERO)
		# Büroklammer: zum Vergleich angeheftet?
		var clip := Rect2(Vector2(r.end.x - 24, r.position.y + 3), Vector2(18, 20))
		var pinned := cmp == String(c.id)
		f.draw_rect(Rect2(clip.position + Vector2(5, 1), Vector2(7, 17)), OperationsFile.BLUE_PENCIL if pinned else OperationsFile.INK_SOFT, false, 1.5)
		f.draw_rect(Rect2(clip.position + Vector2(7, 4), Vector2(3, 11)), OperationsFile.BLUE_PENCIL if pinned else OperationsFile.INK_SOFT, false, 1.0)
		f.spot("heften:%s" % c.id, clip, {compare_toggle = String(c.id), mouse_only = true,
			label = ("Vergleich lösen" if pinned else "Zum Vergleich anheften: %s" % c.name)})
		var tip := "Enter / A: Vorschlag an die Lagebesprechung – entschieden wird am Lagetisch" if c.has("cmd") else \
			("Vorschlagen kann der Inhaber der Werkstatt-Rolle" if String(c.state) == "open" and not bool(sec.get("holder", false)) \
			else ("Während einer Abstimmung kein neuer Vorschlag" if String(c.state) == "open" else ""))
		var det := {kind = &"research", card = c, compare = by_id.get(cmp, {}) if cmp != "" and cmp != String(c.id) else {}, tip = tip}
		var item := {label = "%s (%s)" % [c.name, c.state_name], compare_id = String(c.id), detail = det,
			hint = "%s – %s · V / X: zum Vergleich anheften%s" % [c.name, c.state_name, (" · Enter / A: vorschlagen" if c.has("cmd") else "")]}
		if c.has("cmd"):
			item.cmd = c.cmd
			item.label = "Vorschlag an die Lagebesprechung: %s" % c.name
		f.spot("entwurf:%s" % c.id, r, item)
		if pinned:
			f.txt(f.font_type, Vector2(r.end.x - 90, r.end.y + 9), "angeheftet", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.BLUE_PENCIL)
	return y + rows * (CARD_H + 10.0)


## Stammbaum: Kästchen je Forschung in der Spalte ihres Ordners, Linien von der Voraussetzung zum Knoten; Legende.
static func _draw_tree(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var t: Dictionary = sec.get("tree", {})
	var nodes: Array = t.get("nodes", [])
	if nodes.is_empty() or y + 86.0 > y_max:
		return y
	f.txt(f.font_type, Vector2(x, y + 10), "STAMMBAUM", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, OperationsFile.INK)
	f.draw_line(Vector2(x, y + 14), Vector2(x + w, y + 14), OperationsFile.INK_SOFT, 1.0)
	var fl: Array = ResearchCatalog.FOLDERS
	var gap := 6.0
	var fw := (w - gap * (fl.size() - 1)) / fl.size()
	var pos := {}
	var rows := {}
	for n in nodes:
		var col := 0
		for i in fl.size():
			if String(fl[i][0]) == String(n.folder):
				col = i
		var row := int(rows.get(col, 0))
		rows[col] = row + 1
		pos[String(n.id)] = Rect2(Vector2(x + col * (fw + gap), y + 22 + row * 28), Vector2(fw, 22))
	var maxr := 0
	for k in rows:
		maxr = maxi(maxr, int(rows[k]))
	var bus := y + 22 + maxr * 28 + 2.0
	for e in t.get("edges", []):
		if pos.has(String(e[0])) and pos.has(String(e[1])):
			var a: Rect2 = pos[String(e[0])]
			var b: Rect2 = pos[String(e[1])]
			var lc := Color(OperationsFile.INK, 0.45)
			if absf(a.position.x - b.position.x) < 1.0:          # gleicher Ordner: senkrecht
				f.draw_line(Vector2(a.get_center().x, a.end.y), Vector2(b.get_center().x, b.position.y), lc, 1.5, true)
			else:                                                # über die Sammelleitung unter dem Stammbaum
				var pa := Vector2(a.get_center().x, a.end.y)
				var pb := Vector2(b.get_center().x + 6.0, b.end.y)
				f.draw_polyline(PackedVector2Array([pa, Vector2(pa.x, bus), Vector2(pb.x, bus), pb]), lc, 1.2, true)
				BueroDraw.arrow(f, pb + Vector2(0, 4), 1, lc, 3.5)
	for n in nodes:
		var r: Rect2 = pos[String(n.id)]
		var st := BueroDraw.state_style(String(n.state))
		var fill: Color = {"done": Color(0.86, 0.93, 0.84), "running": Color(0.85, 0.89, 0.97), "open": Color(0.99, 0.98, 0.94)}.get(String(n.state), Color(0.88, 0.87, 0.85))
		f.draw_rect(r, fill)
		f.draw_rect(r, st[0], false, 2.0 if String(n.folder) == String(sec.folder) else 1.0)
		f.txt(f.font_type, r.position + Vector2(3, 15), String(n.name), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6, 9, st[0])
	var maxrow := 0
	for k in rows:
		maxrow = maxi(maxrow, int(rows[k]))
	var ly := y + 22 + maxrow * 28 + 20
	var lx := x
	for s in ["locked", "open", "running", "done"]:
		var st := BueroDraw.state_style(s)
		f.draw_rect(Rect2(Vector2(lx, ly - 9), Vector2(10, 10)), st[0])
		var lt := String(ResearchCatalog.STATE_NAMES[StringName(s)])
		f.txt(f.font_type, Vector2(lx + 14, ly), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, OperationsFile.INK)
		lx += f.font_type.get_string_size(lt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 30.0
	BueroDraw.arrow(f, Vector2(lx + 4, ly - 4), 1, OperationsFile.GREEN_OK, 4.0)
	f.txt(f.font_type, Vector2(lx + 12, ly), "besser", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, OperationsFile.INK)
	lx += 70.0
	BueroDraw.arrow(f, Vector2(lx + 4, ly - 4), -1, OperationsFile.RED, 4.0)
	f.txt(f.font_type, Vector2(lx + 12, ly), "schlechter", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, OperationsFile.INK)
	return ly + 8.0



# --- M4.13 Büro 3D (Richtung A „Registratur“): Forschung als Register mit Signalreitern -----------------------------

## Registerleiste oben (ein Reiter je Bereich, Signalreiter: Gelb läuft, Blau wählbar, Grün alles erforscht), darunter
## die Forschungen des offenen Registers als ruhige Zeilen (Tuschezeichnung, Name, Kosten/Dauer bzw. Sperrgrund,
## Zustand rechts), die Reihenfolge als eine Zeile „A → B“ und die Legende der Signalreiter. Gleiche Stellen wie im
## Kachel-Blatt (ordner:, entwurf:, heften:) – Bedienung und Befehle unverändert; die große Karte steht rechts.
static func draw_flat(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var ink := OperationsFile.INK
	var soft := OperationsFile.INK_SOFT
	var yy := y + 6.0
	var cur := String(sec.current)
	f.txt(f.font_type, Vector2(x, yy + 8), ("In Arbeit: %s" % cur) if cur != "" else "Noch keine Forschung in Arbeit", HORIZONTAL_ALIGNMENT_LEFT, w * 0.56, 14, ink)
	var bar := Rect2(Vector2(x + w * 0.58, yy), Vector2(w * 0.2, 6))
	f.draw_rect(bar, Color(DeskPaper.SIG_RUN, 0.25))
	f.draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(sec.progress), bar.size.y)), DeskPaper.SIG_RUN)
	f.txt(f.font_type, Vector2(bar.end.x + 8, yy + 8), "%d %%, %s FP/min" % [roundi(float(sec.progress) * 100.0), ResearchCatalog.num(float(sec.rate), 1)],
		HORIZONTAL_ALIGNMENT_LEFT, x + w - bar.end.x - 8, 12, soft)
	yy += 26.0
	if String(sec.vote) != "":
		f.txt(f.font_head, Vector2(x, yy + 6), String(sec.vote), HORIZONTAL_ALIGNMENT_LEFT, w, 15, OperationsFile.RED)
		yy += 24.0
	# Registerleiste
	var fl: Array = sec.get("folders", [])
	var n := fl.size()
	var tw := w / maxf(n, 1)
	var th := 40.0
	var base := yy + th
	for i in n:
		var e: Dictionary = fl[i]
		var on := String(e.id) == String(sec.folder)
		var r := Rect2(Vector2(x + i * tw + 1, yy + (0.0 if on else 5.0)), Vector2(tw - 3, th - (0.0 if on else 5.0)))
		var poly := PackedVector2Array([Vector2(r.position.x, r.end.y), Vector2(r.position.x + 6, r.position.y), Vector2(r.end.x - 6, r.position.y), Vector2(r.end.x, r.end.y)])
		f.draw_colored_polygon(poly, Color(1, 1, 1, 0.55) if on else Color(0.80, 0.69, 0.48, 0.55))
		f.draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3]]), Color(ink, 0.6 if on else 0.35), 1.2, true)
		var nl := BueroDraw.wrap(f.font_head, String(e.name).get_slice(" & ", 0), 14, r.size.x - 10)
		f.txt(f.font_head, Vector2(r.position.x + 6, r.position.y + 18), nl[0] if not nl.is_empty() else "", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10, 13, ink)
		f.txt(f.font_type, Vector2(r.position.x + 6, r.position.y + 33), "%d/%d" % [int(e.done), int(e.total)], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 22, 10, soft)
		var sc := DeskPaper.SIG_RUN if bool(e.running) else (DeskPaper.SIG_OPEN if int(e.open) > 0 else (DeskPaper.SIG_DONE if int(e.done) == int(e.total) and int(e.total) > 0 else Color(0, 0, 0, 0)))
		if sc.a > 0.0:
			f.draw_rect(Rect2(Vector2(r.end.x - 16, r.position.y - 4), Vector2(9, 13)), sc)
		var what := "%d Forschung%s, %d verfügbar%s" % [int(e.total), "" if int(e.total) == 1 else "en", int(e.open), ", eine läuft" if bool(e.running) else ""]
		f.spot("ordner:%s" % e.id, r, {ui = {folder = String(e.id)}, label = "Register %s: %s" % [e.name, what],
			hint = "Register „%s“ aufschlagen – %s" % [e.name, what],
			detail = {kind = &"lines", title = "Register %s" % e.name, sub = what, lines = _folder_lines(sec, String(e.id))}})
	f.draw_line(Vector2(x, base), Vector2(x + w, base), Color(ink, 0.6), 1.2)
	yy = base + 14.0
	# Forschungen des offenen Registers
	var cards: Array = (sec.get("cards", []) as Array).filter(func(c): return String(c.folder) == String(sec.folder))
	var by_id := {}
	for c in sec.cards:
		by_id[String(c.id)] = c
	var cmp := String(sec.get("compare", ""))
	var rh := 78.0
	for c in cards:
		if yy + rh > y_max - 70.0:
			break
		var r := Rect2(Vector2(x, yy), Vector2(w, rh - 6))
		var st := String(c.state)
		var locked := st == "locked"
		var col := ink if not locked else Color(ink, 0.5)
		ResearchSketch.draw(f, Rect2(r.position + Vector2(2, 10), Vector2(70, 50)), StringName(c.sketch), col, 1.5)
		f.txt(f.font_head, Vector2(x + 86, yy + 26), String(c.name), HORIZONTAL_ALIGNMENT_LEFT, w - 210, 20, col)
		var dur := ("etwa %d min" % int(c.minutes)) if int(c.minutes) >= 0 else "fertig"
		var sub := String(c.lock_reason) if locked and String(c.lock_reason) != "" else "%d FP, %s" % [int(c.cost), dur]
		if bool(c.flow) and not locked:
			sub += ", Gegner hat es: −30 %"
		f.txt(f.font_type, Vector2(x + 86, yy + 48), sub, HORIZONTAL_ALIGNMENT_LEFT, w - 210, 12, OperationsFile.RED if locked else soft)
		# rechts: Zustand
		var sx := x + w - 118.0
		match st:
			"running":
				var b2 := Rect2(Vector2(sx, yy + 18), Vector2(110, 6))
				f.draw_rect(b2, Color(DeskPaper.SIG_RUN, 0.25))
				f.draw_rect(Rect2(b2.position, Vector2(b2.size.x * float(c.progress), b2.size.y)), DeskPaper.SIG_RUN)
				f.txt(f.font_type, Vector2(sx, yy + 42), "in Arbeit %d %%" % roundi(float(c.progress) * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, 110, 12, ink)
			"done":
				f.txt(f.font_head, Vector2(sx, yy + 30), "erforscht", HORIZONTAL_ALIGNMENT_RIGHT, 110, 15, DeskPaper.GOOD)
			"open":
				if c.has("cmd"):
					var fr := Rect2(Vector2(sx, yy + 12), Vector2(110, 34))
					for e2 in [[fr.position, Vector2(fr.end.x, fr.position.y)], [Vector2(fr.end.x, fr.position.y), fr.end], [fr.end, Vector2(fr.position.x, fr.end.y)], [Vector2(fr.position.x, fr.end.y), fr.position]]:
						f.draw_dashed_line(e2[0], e2[1], soft, 1.0, 4.0)
					f.txt(f.font_type, Vector2(sx, yy + 34), "vorschlagen", HORIZONTAL_ALIGNMENT_CENTER, 110, 12, ink)
				else:
					f.txt(f.font_type, Vector2(sx, yy + 34), "verfügbar", HORIZONTAL_ALIGNMENT_RIGHT, 110, 13, ink)
		f.draw_line(Vector2(x, r.end.y + 2), Vector2(x + w, r.end.y + 2), Color(ink, 0.14), 1.0)
		# Büroklammer (Maus): zum Vergleich daneben legen
		var pinned := cmp == String(c.id)
		var clip := Rect2(Vector2(x + 60, yy + 2), Vector2(14, 20))
		f.draw_rect(Rect2(clip.position + Vector2(3, 1), Vector2(7, 17)), DeskPaper.MARK if pinned else soft, false, 1.5)
		f.spot("heften:%s" % c.id, clip, {compare_toggle = String(c.id), mouse_only = true,
			label = ("Vergleich lösen" if pinned else "Zum Vergleich daneben legen: %s" % c.name)})
		var tip := "Enter / A: Vorschlag an die Lagebesprechung – entschieden wird am Lagetisch" if c.has("cmd") else \
			("Vorschlagen kann der Inhaber der Werkstatt-Rolle" if st == "open" and not bool(sec.get("holder", false)) \
			else ("Während einer Abstimmung kein neuer Vorschlag" if st == "open" else ""))
		var det := {kind = &"research", card = c, compare = by_id.get(cmp, {}) if cmp != "" and cmp != String(c.id) else {}, tip = tip}
		var item := {label = "%s (%s)" % [c.name, c.state_name], compare_id = String(c.id), detail = det,
			hint = "%s – %s. V / X: zum Vergleich daneben legen%s" % [c.name, c.state_name, (". Enter / A: vorschlagen" if c.has("cmd") else "")]}
		if c.has("cmd"):
			item.cmd = c.cmd
			item.label = "Vorschlag an die Lagebesprechung: %s" % c.name
		f.spot("entwurf:%s" % c.id, r, item)
		if pinned:
			f.txt(f.font_type, Vector2(x + 86, yy + 64), "liegt rechts daneben", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DeskPaper.MARK)
		yy += rh
	if cards.is_empty():
		f.txt(f.font_type, Vector2(x, yy + 16), "Dieses Register ist leer.", HORIZONTAL_ALIGNMENT_LEFT, w, 13, soft)
		yy += 30.0
	# Reihenfolge im Register (eine Zeile)
	var t: Dictionary = sec.get("tree", {})
	var ids := cards.map(func(c): return String(c.id))
	var edges: Array = (t.get("edges", []) as Array).filter(func(e): return ids.has(String(e[1])) and ids.has(String(e[0])))
	if not edges.is_empty() and yy + 50.0 < y_max - 30.0:
		yy += 10.0
		f.txt(f.font_type, Vector2(x, yy + 10), "Reihenfolge", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, soft)
		var lx := x
		var ly := yy + 34.0
		for k in cards.size():
			var c: Dictionary = cards[k]
			var nm := String(c.name)
			var tw2 := f.font_type.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0
			var br := Rect2(Vector2(lx, ly - 16), Vector2(tw2, 24))
			f.draw_rect(br, Color(ink, 0.6 if String(c.state) != "locked" else 0.3), false, 1.0)
			f.txt(f.font_type, Vector2(lx + 8, ly), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink if String(c.state) != "locked" else Color(ink, 0.5))
			lx = br.end.x
			if k + 1 < cards.size():
				f.draw_line(Vector2(lx + 4, ly - 4), Vector2(lx + 22, ly - 4), ink, 1.2)
				BueroDraw.arrow(f, Vector2(lx + 26, ly - 4), 0, ink, 4.0)
				lx += 34.0
			if lx > x + w - 60.0:
				break
		yy = ly + 14.0
	# Legende der Signalreiter (Regel 14: nie Farbe allein – Wort dazu)
	var gy := y_max - 8.0
	var gx := x
	for pr in [[DeskPaper.SIG_OPEN, "verfügbar"], [DeskPaper.SIG_RUN, "in Arbeit"], [DeskPaper.SIG_DONE, "alles erforscht"]]:
		f.draw_rect(Rect2(Vector2(gx, gy - 11), Vector2(8, 12)), pr[0])
		f.txt(f.font_type, Vector2(gx + 14, gy), String(pr[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, soft)
		gx += f.font_type.get_string_size(String(pr[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 34.0
	f.txt(f.font_type, Vector2(gx, gy), "Signalreiter am Register", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, soft)
	return maxf(yy, gy)
