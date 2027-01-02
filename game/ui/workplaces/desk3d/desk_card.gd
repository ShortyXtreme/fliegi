class_name DeskCard
extends RefCounted
## M4.13 Büro 3D (Richtung A „Registratur“, PO 02.01.): Detailkarte auf der rechten Seite der offenen Mappe.
##  * Forschung: eine große Karteikarte – Bereich klein, Name groß, Tuschezeichnung, höchstens vier Werte (neuer Wert
##    groß rechts, „bisher …, +N %“ klein in Grün/Rot), Rest als Hinweis „weitere Werte“. Unten rechts immer das
##    **Schriftfeld** (aus B): Kosten | Dauer | Zustand mit Signalreiter-Farbe; Zustand zusätzlich als Stempel.
##  * Vergleich (aus C): zwei Karten **nebeneinander**, gleiche Zeilen auf gleicher Höhe, die bessere Zahl grün mit ▲.
##  * Sonst: Überschrift und kurze Zeilen ohne Kasten.
## Reine Anzeige aus den Kartendaten (ResearchCatalog) bzw. dem Detail der markierten Stelle.

const MAX_ROWS := 4


static func draw_detail(ci: CanvasItem, d: Dictionary, sz: Vector2, head: Font, body: Font) -> void:
	match StringName(d.get("kind", &"")):
		&"research":
			var c: Dictionary = d.get("card", {})
			var cmp: Dictionary = d.get("compare", {})
			if c.is_empty():
				return
			if cmp.is_empty():
				card(ci, Rect2(Vector2(4, 4), sz - Vector2(8, 8)), c, head, body, MAX_ROWS)
				var tip := String(d.get("tip", ""))
				if tip != "":
					ci.draw_string(body, Vector2(8, sz.y - 6), BueroDraw.fit(body, tip, 13, sz.x * 0.5), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DeskPaper.MARK)
			else:
				compare(ci, sz, c, cmp, head, body)
		_:
			lines(ci, sz, d, head, body)


static func lines(ci: CanvasItem, sz: Vector2, d: Dictionary, head: Font, body: Font) -> void:
	var ink := DeskPaper.INK
	ci.draw_string(head, Vector2(4, 28), BueroDraw.fit(head, String(d.get("title", "Lage")), 26, sz.x - 8), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
	var y := 56.0
	var sub := String(d.get("sub", ""))
	if sub != "":
		for l in BueroDraw.wrap(body, sub, 14, sz.x - 8).slice(0, 2):
			ci.draw_string(body, Vector2(4, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DeskPaper.INK_SOFT)
			y += 20.0
		y += 6.0
	for l in d.get("lines", []):
		var col := ink
		var t := String(l)
		if t.begins_with("!"):
			col = DeskPaper.RED
			t = t.substr(1)
		var parts := BueroDraw.wrap(body, t, 15, sz.x - 26)
		for k in parts.size():
			if y > sz.y - 6.0:
				return
			if k == 0:
				ci.draw_line(Vector2(6, y - 5), Vector2(12, y - 5), col, 2.0)
			ci.draw_string(body, Vector2(20, y), parts[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
			y += 21.0
		y += 4.0


static func sig_of(state: String) -> Color:
	return {"open": DeskPaper.SIG_OPEN, "running": DeskPaper.SIG_RUN, "done": DeskPaper.SIG_DONE}.get(state, Color(0.55, 0.54, 0.5))


static func state_word(state: String) -> String:
	return {"locked": "gesperrt", "open": "verfügbar", "running": "in Arbeit", "done": "erforscht"}.get(state, state)


## Werte einer Karte: [{label, new, old_text, good, changed}] – Textzeilen (Waffe) zuerst.
static func values(c: Dictionary) -> Array:
	var out: Array = []
	for row in c.get("rows", []):
		if String(row.get("text", "")) != "":
			var parts := String(row.text).split(" → ")
			out.append({label = String(row.label), new = parts[parts.size() - 1], old = "bisher " + parts[0], good = true})
			continue
		if bool(row.get("flag", false)):
			out.append({label = String(row.label), new = "ja", old = "", good = true})
			continue
		var o := float(row.old)
		var n := float(row.new)
		if absf(n - o) < 1e-6:
			continue
		var dec := int(row.get("dec", 0))
		var u := String(row.get("unit", ""))
		var us := (" " + u) if u != "" and u != "%" else u
		var old := "bisher %s%s" % [ResearchCatalog.num(o, dec), us]
		if absf(o) > 1e-6 and u != "%":
			old += ", %s" % ResearchCatalog.pct((n - o) / absf(o) * 100.0)
		out.append({label = String(row.label), new = ResearchCatalog.num(n, dec) + us, old = old, good = (n > o) == bool(row.get("high_good", true))})
	return out


## Eine Karteikarte in r. rows = höchstens so viele Werte.
static func card(ci: CanvasItem, r: Rect2, c: Dictionary, head: Font, body: Font, rows := MAX_ROWS, compact := false) -> void:
	var ink := DeskPaper.INK
	var x := r.position.x
	var w := r.size.x
	var y := r.position.y
	var st := String(c.get("state", ""))
	ci.draw_string(body, Vector2(x, y + 14), ResearchCatalog.folder_name(StringName(c.get("folder", &""))), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DeskPaper.INK_SOFT)
	var nfs := 22 if compact else 30
	var nl := BueroDraw.wrap(head, String(c.get("name", "")), nfs, w)
	for k in mini(nl.size(), 2):
		ci.draw_string(head, Vector2(x, y + 16 + nfs * (k + 1)), nl[k], HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, ink if st != "locked" else Color(ink, 0.55))
	y += 24.0 + nfs * mini(nl.size(), 2)
	ci.draw_line(Vector2(x, y), Vector2(x + w, y), Color(DeskPaper.RED, 0.5), 1.5)
	# Zeichnung: frei stehend, Tusche
	var skh := 64.0 if compact else 96.0
	var sk := Rect2(Vector2(x + w * 0.5 - skh * 0.75, y + 8), Vector2(skh * 1.5, skh))
	ResearchSketch.draw(ci, sk, StringName(c.get("sketch", &"")), ink if st != "locked" else Color(ink, 0.5), 2.2 if not compact else 1.6)
	y = sk.end.y + 14.0
	var vals := values(c)
	var shown := 0
	var vfs := 18 if compact else 22
	for v in vals:
		if shown >= rows or y > r.end.y - (112.0 if not compact else 96.0):
			break
		ci.draw_string(body, Vector2(x, y + 14), BueroDraw.fit(body, String(v.label), 14, w * 0.5), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
		var nv := BueroDraw.fit(head, String(v.new), vfs, w * 0.5)
		ci.draw_string(head, Vector2(x, y + 18), nv, HORIZONTAL_ALIGNMENT_RIGHT, w, vfs, ink)
		if String(v.old) != "":
			ci.draw_string(body, Vector2(x, y + 33), BueroDraw.fit(body, String(v.old), 12, w), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				DeskPaper.GOOD if bool(v.good) else DeskPaper.RED)
		y += 40.0 if not compact else 36.0
		shown += 1
	if vals.size() > shown:
		ci.draw_string(body, Vector2(x, y + 8), "%d weitere Werte in der Liste links" % (vals.size() - shown),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DeskPaper.INK_SOFT)
	schriftfeld(ci, Rect2(r.end.x - minf(w, 330.0), r.end.y - 58.0, minf(w, 330.0), 56.0), c, head, body)
	# Zustand als Stempel links neben dem Schriftfeld (nur „in Arbeit“/„erforscht“), sonst Voraussetzung
	if st == "running" or st == "done":
		var txt := "In Arbeit %d %%" % roundi(float(c.get("progress", 0.0)) * 100.0) if st == "running" else "Erforscht"
		stamp(ci, Vector2(r.position.x + 70, r.end.y - 92), txt, DeskPaper.MARK if st == "running" else DeskPaper.RED, head, 18 if not compact else 14)
	elif String(c.get("lock_reason", "")) != "" and w > 360.0:
		ci.draw_string(body, Vector2(x, r.end.y - 70), BueroDraw.fit(body, String(c.lock_reason), 13, w - 340), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DeskPaper.RED)


## Schriftfeld (DIN-Art): Kosten | Dauer | Zustand; Zustand mit Signalreiter-Farbe. Immer unten rechts.
static func schriftfeld(ci: CanvasItem, r: Rect2, c: Dictionary, head: Font, body: Font) -> void:
	var ink := DeskPaper.INK
	ci.draw_rect(r, Color(1, 1, 1, 0.22))
	ci.draw_rect(r, ink, false, 1.5)
	var cw := r.size.x / 3.0
	for i in [1, 2]:
		ci.draw_line(Vector2(r.position.x + cw * i, r.position.y), Vector2(r.position.x + cw * i, r.end.y), ink, 1.0)
	var st := String(c.get("state", ""))
	var dur := "%d min" % int(c.minutes) if int(c.get("minutes", -1)) >= 0 else "–"
	var cells := [["Kosten", "%d FP" % int(c.get("cost", 0))], ["Dauer", dur], ["Zustand", state_word(st)]]
	for i in 3:
		var x := r.position.x + cw * i + 8.0
		ci.draw_string(body, Vector2(x, r.position.y + 15), cells[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DeskPaper.INK_SOFT)
		ci.draw_string(head, Vector2(x, r.end.y - 9), BueroDraw.fit(head, cells[i][1], 19, cw - 14), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, ink)
	# Signalreiter am Zustandsfeld
	var sc := sig_of(st)
	if st != "locked":
		ci.draw_rect(Rect2(r.end.x - 16, r.position.y - 6, 10, 14), sc)
	if st == "running":
		var bar := Rect2(r.position.x + cw * 2 + 8, r.end.y - 6, cw - 16, 3)
		ci.draw_rect(bar, Color(sc, 0.3))
		ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(c.get("progress", 0.0)), bar.size.y)), sc)


static func stamp(ci: CanvasItem, c: Vector2, text: String, col: Color, head: Font, fs := 18) -> void:
	var w := head.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22.0
	ci.draw_set_transform(c, deg_to_rad(-7.0))
	var r := Rect2(-w * 0.5, -fs * 0.9, w, fs * 1.8)
	ci.draw_rect(r, Color(col, 0.85), false, 2.5)
	ci.draw_rect(r.grow(-4), Color(col, 0.55), false, 1.0)
	ci.draw_string(head, Vector2(r.position.x, fs * 0.38), text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(col, 0.9))
	ci.draw_set_transform(Vector2.ZERO)


## Vergleich: zwei Karten nebeneinander (markierte links, angeheftete rechts), die bessere Zahl jeder Zeile grün mit ▲.
static func compare(ci: CanvasItem, sz: Vector2, a: Dictionary, b: Dictionary, head: Font, body: Font) -> void:
	var ink := DeskPaper.INK
	var gap := 18.0
	var cw := (sz.x - gap) * 0.5
	ci.draw_string(body, Vector2(0, 12), "markiert", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DeskPaper.MARK)
	ci.draw_string(body, Vector2(cw + gap, 12), "daneben gelegt (V / X löst)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DeskPaper.MARK)
	var y0 := 20.0
	for k in 2:
		var c: Dictionary = a if k == 0 else b
		var x := k * (cw + gap)
		ci.draw_rect(Rect2(x, y0, cw, sz.y - y0 - 2), Color(1, 1, 1, 0.16))
		ci.draw_rect(Rect2(x, y0, cw, sz.y - y0 - 2), Color(ink, 0.35), false, 1.0)
		var nl := BueroDraw.wrap(head, String(c.get("name", "")), 20, cw - 16)
		for i in mini(nl.size(), 2):
			ci.draw_string(head, Vector2(x + 8, y0 + 24 + i * 22), nl[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
		ResearchSketch.draw(ci, Rect2(Vector2(x + cw * 0.5 - 45, y0 + 56), Vector2(90, 56)), StringName(c.get("sketch", &"")), ink, 1.6)
	var y := y0 + 132.0
	for e in ResearchCatalog.compare(a, b):
		if y > sz.y - 18:
			break
		for k in 2:
			var x := k * (cw + gap) + 8.0
			var side := "a" if k == 0 else "b"
			var v := String(e.a if k == 0 else e.b)
			var win := String(e.better) == side
			ci.draw_string(body, Vector2(x, y), BueroDraw.fit(body, String(e.label), 12, cw - 16), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DeskPaper.INK_SOFT)
			var t := BueroDraw.fit(head, v, 18, cw - 34)
			ci.draw_string(head, Vector2(x, y + 20), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, DeskPaper.GOOD if win else ink)
			if win:
				var tw := head.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
				BueroDraw.arrow(ci, Vector2(x + tw + 10, y + 13), 1, DeskPaper.GOOD, 5.0)
		y += 38.0
