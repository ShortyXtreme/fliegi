class_name AkteBoard
extends RefCounted
## M4.8 (Teil B Punkt 5 und 10a): Einsatztafel der Piloten (Bereitschaft), „Formblatt F 1“, zwei Blätter.
##  * Blatt „Einsatztafel“: Aufträge des Staffelplaners mit Kreide (Art, Ziel/Raum, Sammelzeit, Maschinen, Stand),
##    Kopfgelder des Einsatzleiters, Begleitschutz-Anfragen, Anfragen an die Piloten als Zettel mit „Annehmen“ /
##    „Ablehnen“ (RequestBus, Workplace.PILOT_ANSWER – jeder Flugzeugführer darf).
##  * Blatt „Bericht“: Bericht nach der Landung als Formular (RoleDesk.last_reports des Peers: Flugdauer und was die KI
##    in seinen Rollen getan hat) und die Schwerpunkte des Stabs.
## Nur Daten der Piloten (Schwerpunkte, Aufträge, Luftlage) – keine Lager.

const PAGES := ["Einsatztafel", "Bericht"]
const SORTIE_NAMES := ["Streife", "Begleitschutz", "Abfangen", "Kolonnenjagd", "Angriff", "Aufklärung"]
const STATE_NAMES := ["geplant", "Sammeln", "Anflug", "Angriff", "Rückflug", "erledigt", "abgebrochen"]


static func fill(out: Dictionary, view: NationView, now_s: float, opts: Dictionary) -> void:
	out.pages = PAGES.duplicate()
	var n := view.nation_id
	var it := view.intel()
	var orders: Array = []
	var sp := SquadronPlanner.of(n)
	if sp != null:
		for s in sp.active():
			var target := "Raum %s" % TableView.grid_ref(s.target_pos)
			if s.target_id != 0 and it != null and it.knows(s.target_id):
				target = "%s (%s)" % [Knowledge.target_name(it.record(s.target_id)), TableView.grid_ref(s.target_pos)]
			orders.append({id = s.id, kind = SORTIE_NAMES[clampi(s.kind, 0, SORTIE_NAMES.size() - 1)], target = target,
				rally = "%d:%02d" % [int(s.rally_s / 3600.0), int(fmod(s.rally_s / 60.0, 60.0))] if s.rally_s > 0.0 else "sofort",
				rally_in_min = ceili((s.rally_s - now_s) / 60.0) if s.rally_s > now_s else 0,
				state = STATE_NAMES[clampi(s.state, 0, STATE_NAMES.size() - 1)], want = int(sp.want.get(s.id, 0)),
				bounty = int(s.bounty_pct)})
	out.sections.append({kind = &"chalkboard", page = 0, title = "Einsatztafel – Aufträge", orders = orders,
		bounties = bounties(view), escorts = escorts(view)})
	var reqs: Array = []
	var bus := RequestBus.current
	if bus != null:
		for r in bus.open_for(n, RoleService.Role.PILOT):
			var what := String(r.payload.get("label", String(r.kind)))
			reqs.append({id = r.id, label = what, left_s = maxf(r.deadline_s - now_s, 0.0),
				accept = {kind = Workplace.PILOT_ANSWER, request_id = r.id, choice = &"accept"},
				decline = {kind = Workplace.PILOT_ANSWER, request_id = r.id, choice = &"decline"}})
	out.sections.append({kind = &"requests", page = 0, title = "Anfragen an die Piloten", requests = reqs})
	var peer := int(opts.get("peer", 0))
	var rep: Dictionary = RoleDesk.current.last_reports.get(peer, {}) if RoleDesk.current != null else {}
	out.sections.append({kind = &"report", page = 1, title = "Bericht nach der Landung", report = rep})
	out.sections.append({kind = &"lines", page = 1, title = "Schwerpunkte des Stabs",
		lines = Workplaces.category_lines(Workplaces.FOCUS, view, now_s)})


static func bounties(view: NationView) -> Array:
	var out: Array = []
	var d: RoleDesk.NationDesk = RoleDesk.current.desk(view.nation_id) if RoleDesk.current != null else null
	var it := view.intel()
	if d == null:
		return out
	var ids := d.bounties.keys()
	ids.sort()
	for id in ids:
		var nm := Knowledge.target_name(it.record(id)) if it != null and it.knows(id) else "Ziel %d" % id
		out.append({id = id, name = nm, pct = int(d.bounties[id])})
	return out


## Offene Begleitschutz-Anfragen (Kolonnen, an den Einsatzleiter) – zur Kenntnis für die Piloten.
static func escorts(view: NationView) -> Array:
	var out: Array = []
	var bus := RequestBus.current
	if bus == null:
		return out
	for r in bus.open_of_kind(view.nation_id, &"escort"):
		var c: Convoy = ConvoyService.current.get_convoy(int(r.payload.get("convoy_id", 0))) if ConvoyService.current != null else null
		out.append({id = r.id, text = "Kolonne %d sucht Begleitschutz%s" % [c.number if c != null else 0,
			(" (Raum %s)" % TableView.grid_ref(c.trucks[0].position)) if c != null and not c.trucks.is_empty() else ""]})
	return out


# --- Zeichnen ------------------------------------------------------------------------------------------------

const SLATE := Color(0.14, 0.20, 0.17)
const CHALK := Color(0.93, 0.93, 0.88)


static func draw(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	match StringName(sec.get("kind", &"")):
		&"chalkboard":
			return _draw_board(f, sec, x, y, w, y_max)
		&"requests":
			return _draw_requests(f, sec, x, y, w, y_max)
		&"report":
			return _draw_report(f, sec, x, y, w, y_max)
	return y


static func _draw_board(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var orders: Array = sec.get("orders", [])
	var bounties: Array = sec.get("bounties", [])
	var escorts: Array = sec.get("escorts", [])
	var rows := maxi(orders.size(), 1) + bounties.size() + escorts.size() + (2 if not bounties.is_empty() or not escorts.is_empty() else 0)
	var r := Rect2(Vector2(x, y + 6), Vector2(w, minf(44.0 + rows * 22.0, y_max - y - 120.0)))
	f.draw_rect(r.grow(5.0), Color(0.45, 0.30, 0.17))
	f.draw_rect(r, SLATE)
	for k in 5:                                                            # Wischspuren
		f.draw_line(Vector2(r.position.x + 20 + k * 90, r.position.y + 8), Vector2(r.position.x + 70 + k * 95, r.end.y - 8), Color(1, 1, 1, 0.03), 18.0)
	var cols := [0.0, 0.17, 0.52, 0.70, 0.84]
	var heads := ["Auftrag", "Ziel", "Sammeln", "Masch.", "Stand"]
	for i in heads.size():
		f.txt(f.font_head, Vector2(r.position.x + 10 + cols[i] * (w - 20), r.position.y + 22), heads[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CHALK)
	f.draw_line(Vector2(r.position.x + 8, r.position.y + 28), Vector2(r.end.x - 8, r.position.y + 28), Color(CHALK, 0.7), 1.5)
	var yy := r.position.y + 48.0
	if orders.is_empty():
		f.txt(f.font_head, Vector2(r.position.x + 10, yy), "keine Aufträge – Bereitschaft", HORIZONTAL_ALIGNMENT_LEFT, w - 20, 15, Color(CHALK, 0.7))
		yy += 22.0
	for o in orders:
		if yy > r.end.y - 4:
			break
		var vals := [String(o.kind), String(o.target), "%s%s" % [o.rally, " (in %d min)" % int(o.rally_in_min) if int(o.rally_in_min) > 0 else ""],
			str(int(o.want)), String(o.state)]
		for i in vals.size():
			var cw: float = ((cols[i + 1] if i + 1 < cols.size() else 1.0) - cols[i]) * (w - 20) - 6.0
			f.txt(f.font_head, Vector2(r.position.x + 10 + cols[i] * (w - 20), yy), vals[i], HORIZONTAL_ALIGNMENT_LEFT, cw, 14, CHALK)
		if int(o.bounty) > 0:
			f.txt(f.font_head, Vector2(r.end.x - 60, yy), "+%d %%" % int(o.bounty), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.75, 0.4))
		f.spot("auftrag:%d" % int(o.id), Rect2(Vector2(r.position.x + 4, yy - 16), Vector2(w - 8, 21)), {label = "%s: %s" % [o.kind, o.target],
			hint = "Auftrag %s auf %s – Sammeln %s, %d Maschinen" % [o.kind, o.target, o.rally, int(o.want)],
			detail = {kind = &"lines", title = "%s" % o.kind, sub = String(o.target), lines = ["Sammeln: %s%s" % [o.rally, (" (in %d min)" % int(o.rally_in_min)) if int(o.rally_in_min) > 0 else ""],
				"Maschinen: %d" % int(o.want), "Stand: %s" % o.state] + (["Kopfgeld +%d %% Dienst" % int(o.bounty)] if int(o.bounty) > 0 else [])}})
		yy += 22.0
	if not bounties.is_empty() or not escorts.is_empty():
		yy += 8.0
		f.txt(f.font_head, Vector2(r.position.x + 10, yy), "Kopfgelder und Begleitschutz", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.85, 0.5))
		yy += 22.0
		for b in bounties:
			f.txt(f.font_head, Vector2(r.position.x + 16, yy), "Kopfgeld %s: +%d %% Dienst" % [b.name, int(b.pct)], HORIZONTAL_ALIGNMENT_LEFT, w - 30, 14, CHALK)
			yy += 22.0
		for e in escorts:
			f.txt(f.font_head, Vector2(r.position.x + 16, yy), String(e.text), HORIZONTAL_ALIGNMENT_LEFT, w - 30, 14, CHALK)
			yy += 22.0
	return r.end.y + 10.0


static func _draw_requests(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var reqs: Array = sec.get("requests", [])
	if reqs.is_empty():
		f.txt(f.font_type, Vector2(x, y + 18), "Keine Anfragen offen.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return y + 24.0
	var yy := y + 6.0
	for q in reqs:
		var r := Rect2(Vector2(x, yy), Vector2(w, 34))
		if r.end.y > y_max:
			break
		f.draw_rect(r, Color(0.98, 0.96, 0.86))
		f.draw_rect(r, OperationsFile.INK_SOFT, false, 1.0)
		f.txt(f.font_type, r.position + Vector2(8, 21), "%s (Frist %d s)" % [q.label, int(q.left_s)], HORIZONTAL_ALIGNMENT_LEFT, w - 200, 12, OperationsFile.INK)
		var a := Rect2(Vector2(r.end.x - 186, r.position.y + 7), Vector2(86, 20))
		var d := Rect2(Vector2(r.end.x - 94, r.position.y + 7), Vector2(86, 20))
		AkteRecon._stamp_btn(f, a, "ANNEHMEN", OperationsFile.GREEN_OK)
		AkteRecon._stamp_btn(f, d, "ABLEHNEN", OperationsFile.RED)
		f.spot("annehmen:%d" % int(q.id), a, {cmd = q.accept, label = "Annehmen: %s" % q.label})
		f.spot("ablehnen:%d" % int(q.id), d, {cmd = q.decline, label = "Ablehnen: %s" % q.label})
		yy = r.end.y + 6.0
	return yy


static func _draw_report(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var rep: Dictionary = sec.get("report", {})
	var r := Rect2(Vector2(x, y + 6), Vector2(w, 0))
	var yy := r.position.y + 20.0
	var fields := [["Flug von", "–"], ["gelandet", "–"], ["Flugdauer", "–"]]
	if not rep.is_empty():
		var a := float(rep.since_s)
		var b := float(rep.landed_s)
		fields = [["Flug von", "%d:%02d" % [int(a / 3600.0), int(fmod(a / 60.0, 60.0))]], ["gelandet", "%d:%02d" % [int(b / 3600.0), int(fmod(b / 60.0, 60.0))]],
			["Flugdauer", "%d min" % roundi((b - a) / 60.0)]]
	for fl in fields:
		f.txt(f.font_type, Vector2(x, yy), "%s:" % fl[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, OperationsFile.INK_SOFT)
		f.draw_line(Vector2(x + 90, yy + 3), Vector2(x + 250, yy + 3), OperationsFile.INK_SOFT, 0.8)
		f.txt(f.font_head, Vector2(x + 96, yy), String(fl[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, OperationsFile.BLUE_PENCIL)
		yy += 22.0
	f.txt(f.font_type, Vector2(x, yy + 6), "Während des Fluges (Übergabe an die KI):", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK)
	yy += 10.0
	var lines: Array = Array(rep.get("lines", []))
	if rep.is_empty():
		lines = ["Noch kein Flug – der Bericht füllt sich nach der Landung."]
	elif lines.is_empty():
		lines = ["Die KI hat in Ihren Rollen nichts geändert."]
	for l in lines:
		for part in TurnaroundDisplay.wrap_lines(String(l), 12, w - 20.0):
			yy += 17.0
			if yy > y_max - 60.0:
				return yy
			f.txt(f.font_type, Vector2(x + 12, yy), part, HORIZONTAL_ALIGNMENT_LEFT, w - 16, 12, OperationsFile.BLUE_PENCIL)
	return yy + 10.0
