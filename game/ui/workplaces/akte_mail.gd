class_name AkteMail
extends RefCounted
## M4.13 v2 (PO 01.01. „Mappe rechts nicht überladen – Laufzettel-Vordrucke als eigener Reiter“): Blatt „Laufzettel“
## an jedem Pult – oben der Eingangskorb (Zettel mit Frist als Balken, Erledigen/Ablehnen/Rückfrage als Stempel), darunter
## die Vordrucke „Laufzettel schreiben“ als rosa Zettel. Befehle wie bisher über Workplace.request (SLIP_SEND/SLIP_ANSWER …).

const SLIP := Color(0.97, 0.88, 0.86)
const MAX_DEADLINE_S := 180.0


## Blatt anhängen, wenn es Zettel oder Vordrucke gibt (opts.mail aus Workplace.akte_opts).
static func append(out: Dictionary, opts: Dictionary) -> void:
	var mail: Dictionary = opts.get("mail", {})
	var inbox: Array = mail.get("inbox", [])
	var slips: Array = mail.get("slips", [])
	if inbox.is_empty() and slips.is_empty():
		return
	if (out.pages as Array).is_empty():
		out.pages = [String(out.get("title", "Akte"))]
	out.pages.append("Laufzettel (%d)" % inbox.size() if not inbox.is_empty() else "Laufzettel")
	out.sections.append({kind = &"mail", page = (out.pages as Array).size() - 1, title = "Eingangskorb und Laufzettel", inbox = inbox, slips = slips})


static func draw(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var yy := y + 10.0
	f.txt(f.font_head, Vector2(x, yy + 10), "EINGANGSKORB", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, OperationsFile.INK)
	yy += 22.0
	var inbox: Array = sec.get("inbox", [])
	if inbox.is_empty():
		f.txt(f.font_type, Vector2(x, yy + 10), "Leer – kein Zettel wartet.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		yy += 24.0
	for i in inbox.size():
		var e: Dictionary = inbox[i]
		var h := 64.0
		if yy + h > y_max:
			break
		var r := Rect2(Vector2(x, yy), Vector2(w, h))
		f.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.10))
		f.draw_rect(r, SLIP)
		f.draw_rect(r, OperationsFile.INK_SOFT, false, 1.0)
		f.txt(f.font_head, r.position + Vector2(10, 19), String(e.label), HORIZONTAL_ALIGNMENT_LEFT, w - 20, 13, OperationsFile.INK)
		var left := float(e.get("left_s", 0.0))
		var bar := Rect2(r.position + Vector2(10, 27), Vector2(w * 0.3, 6))
		f.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(left / MAX_DEADLINE_S, 0.0, 1.0), bar.size.y)), OperationsFile.RED if left < 45.0 else OperationsFile.INK_SOFT)
		f.draw_rect(bar, OperationsFile.INK_SOFT, false, 1.0)
		f.txt(f.font_type, Vector2(bar.end.x + 8, bar.end.y + 2), "Frist %d s – danach entscheidet die KI" % int(left), HORIZONTAL_ALIGNMENT_LEFT, w * 0.6, 10, OperationsFile.INK_SOFT)
		var bx := r.position.x + 10.0
		for k in (e.get("choices", []) as Array).size():
			var ch: Dictionary = e.choices[k]
			var tw := f.font_head.get_string_size(String(ch.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16.0
			var br := Rect2(Vector2(bx, r.position.y + 39), Vector2(tw, 20))
			f.draw_rect(br, OperationsFile.PAPER)
			f.draw_rect(br, OperationsFile.INK_SOFT, false, 1.0)
			f.txt(f.font_head, br.position + Vector2(0, 15), String(ch.label), HORIZONTAL_ALIGNMENT_CENTER, tw, 11, OperationsFile.INK)
			f.spot("korb:%d:%d" % [int(e.id), k], br, {cmd = ch.cmd, label = "%s: %s" % [ch.label, e.label],
				detail = {kind = &"lines", title = "Eingangskorb", sub = String(e.label), lines = ["Frist %d s – danach entscheidet die KI" % int(left), "Enter / A: %s" % ch.label]},
				hint = "%s – %s" % [e.label, ch.label]})
			bx += tw + 6.0
		yy += h + 8.0
	var slips: Array = sec.get("slips", [])
	if slips.is_empty() or yy + 40.0 > y_max:
		return yy
	yy += 8.0
	f.txt(f.font_head, Vector2(x, yy + 10), "LAUFZETTEL SCHREIBEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, OperationsFile.INK)
	yy += 22.0
	var cw := (w - 10.0) * 0.5
	for i in slips.size():
		var s: Dictionary = slips[i]
		var r := Rect2(Vector2(x + (i % 2) * (cw + 10.0), yy + (i / 2) * 58.0), Vector2(cw, 50))
		if r.end.y > y_max:
			break
		var txt := String(s.label).trim_prefix("Laufzettel ")
		f.draw_set_transform(r.get_center(), deg_to_rad(-0.8 + (i % 3) * 0.8))
		var lr := Rect2(-r.size * 0.5, r.size)
		f.draw_rect(Rect2(lr.position + Vector2(2, 2), lr.size), Color(0, 0, 0, 0.10))
		f.draw_rect(lr, SLIP)
		f.draw_rect(lr, OperationsFile.INK_SOFT, false, 1.0)
		var parts := BueroDraw.wrap(f.font_type, txt, 12, cw - 20)
		for k in mini(parts.size(), 2):
			f.txt(f.font_type, lr.position + Vector2(10, 19 + k * 15), parts[k], HORIZONTAL_ALIGNMENT_LEFT, cw - 20, 11, OperationsFile.INK)
		f.draw_set_transform(Vector2.ZERO)
		f.spot("zettel:%d" % i, r, {cmd = s.cmd, label = String(s.label), detail = {kind = &"lines", title = "Laufzettel", sub = txt,
			lines = ["Enter / A: Zettel abschicken (Feldtelefon klingelt dort)", "Hält niemand die Rolle, erledigt die KI ihn nach kurzer Zeit",
				"Das Ergebnis kommt als Funkmeldung zurück"]},
			hint = "%s – Enter / A schickt den Zettel; die KI erledigt ihn, wenn niemand die Rolle hält" % s.label})
	return yy + ceili(slips.size() / 2.0) * 58.0
