extends RefCounted
## Prototyp „Büro 3D“: was auf dem Papier steht (gezeichnet in SubViewports, dann als Textur auf 3D-Blätter gelegt).
## Drei Stilrichtungen (docs/buero_3d_konzept.md §3):
##   A „Registratur“   – Aktenmappe mit Registerlaschen, Blauschwarz-Tinte, Kopierstift-Violett markiert, Rotstempel.
##   B „Zeichenbüro“   – Lichtpause-Blatt mit Schriftfeld (DIN), Maßlinien, Rotstift für Änderungen, Pauspapier.
##   C „Kartei“        – Karteikarten A5 mit Signalreitern (Zustand = Reiterfarbe), strenges Raster, große Ziffern.
## Gemeinsam: Lageplan im Stil der Lagetisch-Karte (PaperMap): Schummerung aus den Geländehöhen, Planquadrate mit
## Randbeschriftung, Doppelrahmen, Kartusche, Nordpfeil, Maßstab, Faltkanten. Daten nur aus ResearchCatalog bzw.
## AkteFieldMap (eigene Nation). Keine Spiellogik.

const OSWALD := "res://ui/theme/fonts/Oswald-Variable.ttf"
const INTER_M := "res://ui/combat/fonts/Inter-Medium.otf"
const INTER_SB := "res://ui/combat/fonts/Inter-SemiBold.otf"
const MINUS := "−"

static var _fonts := {}


static func font(key: String) -> Font:
	if _fonts.has(key):
		return _fonts[key]
	var f: Font
	match key:
		"head":
			var v := FontVariation.new()
			v.base_font = load(OSWALD)
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 480}
			f = v
		"head_bold":
			var v2 := FontVariation.new()
			v2.base_font = load(OSWALD)
			v2.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 640}
			f = v2
		"head_light":
			var v3 := FontVariation.new()
			v3.base_font = load(OSWALD)
			v3.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 300}
			f = v3
		"body":
			f = load(INTER_M)
		"bold":
			f = load(INTER_SB)
	_fonts[key] = f
	return f


# --- Farben je Richtung ------------------------------------------------------------------------------------

const A := {paper = Color("ece5d2"), ink = Color("1d2330"), soft = Color(0.114, 0.137, 0.188, 0.72), rule = Color(0.114, 0.137, 0.188, 0.22),
	mark = Color("4a3c8f"), red = Color("a3261c"), good = Color("2f5d3a"), bad = Color("a3261c"), cover = Color("c6a468")}
const B := {paper = Color("e6e8e2"), ink = Color("1e3e74"), soft = Color(0.118, 0.243, 0.455, 0.72), rule = Color(0.118, 0.243, 0.455, 0.25),
	mark = Color("b5322a"), red = Color("b5322a"), good = Color("1e3e74"), bad = Color("b5322a"), graphite = Color("2a2c2e")}
const C := {paper = Color("efe9d8"), ink = Color("202020"), soft = Color(0.125, 0.125, 0.125, 0.70), rule = Color(0.125, 0.125, 0.125, 0.18),
	mark = Color("2e5b8c"), red = Color("b0382a"), good = Color("3f6e34"), bad = Color("b0382a"),
	sig_open = Color("2e5b8c"), sig_run = Color("d4a02a"), sig_done = Color("4d7a3c"), sig_lock = Color("8a877e")}


# --- Grundwerkzeuge ----------------------------------------------------------------------------------------

static func text(ci: CanvasItem, p: Vector2, s: String, f: String, size: int, col: Color, w := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	ci.draw_string(font(f), p, s, align, w, size, col)


static func width(s: String, f: String, size: int) -> float:
	return font(f).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Mehrzeiliger Text (Blocksatz links), gibt die Höhe zurück.
static func para(ci: CanvasItem, p: Vector2, s: String, f: String, size: int, col: Color, w: float, lh := 1.4) -> float:
	var words := s.split(" ")
	var line := ""
	var y := p.y
	for wd in words:
		var t := wd if line == "" else line + " " + wd
		if width(t, f, size) > w and line != "":
			text(ci, Vector2(p.x, y), line, f, size, col)
			y += size * lh
			line = wd
		else:
			line = t
	if line != "":
		text(ci, Vector2(p.x, y), line, f, size, col)
		y += size * lh
	return y - p.y


static func hline(ci: CanvasItem, a: Vector2, l: float, col: Color, w := 2.0) -> void:
	ci.draw_line(a, a + Vector2(l, 0), col, w, true)


static func dashed(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w := 2.0, dash := 14.0, gap := 9.0) -> void:
	var d := b - a
	var L := d.length()
	if L < 1.0:
		return
	var u := d / L
	var t := 0.0
	while t < L:
		ci.draw_line(a + u * t, a + u * minf(t + dash, L), col, w, true)
		t += dash + gap


static func dashed_circle(ci: CanvasItem, c: Vector2, r: float, col: Color, w := 2.0, n := 28) -> void:
	for i in n:
		if i % 2 == 1:
			continue
		ci.draw_arc(c, r, TAU * i / n, TAU * (i + 1) / n, 6, col, w, true)


## Handgezogener Kreis/Oval (Kopierstift), leicht unrund und mit Überlauf.
static func hand_oval(ci: CanvasItem, r: Rect2, col: Color, w := 4.0, seed_i := 3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	var pts := PackedVector2Array()
	var c := r.get_center()
	var a0 := rng.randf_range(-0.4, 0.2)
	for i in 64:
		var t := a0 + (TAU + 0.5) * i / 63.0
		var j := 1.0 + rng.randf_range(-0.012, 0.012) + 0.03 * sin(t * 2.0 + 1.0)
		pts.append(c + Vector2(cos(t) * r.size.x * 0.5, sin(t) * r.size.y * 0.5) * j)
	ci.draw_polyline(pts, col, w, true)


## Handgezogene Unterstreichung.
static func hand_line(ci: CanvasItem, a: Vector2, l: float, col: Color, w := 4.0, seed_i := 5) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	var pts := PackedVector2Array()
	for i in 24:
		var t := float(i) / 23.0
		pts.append(a + Vector2(t * l, sin(t * 3.0) * 2.0 + rng.randf_range(-0.8, 0.8) - t * 4.0))
	ci.draw_polyline(pts, col, w, true)


static func hatch(ci: CanvasItem, r: Rect2, col: Color, step := 9.0, w := 1.5) -> void:
	var x := -r.size.y
	while x < r.size.x:
		var a := Vector2(maxf(x, 0.0), 0.0)
		a.y = a.x - x
		var b := Vector2(minf(x + r.size.y, r.size.x), 0.0)
		b.y = b.x - x
		ci.draw_line(r.position + Vector2(a.x, r.size.y - a.y), r.position + Vector2(b.x, r.size.y - b.y), col, w, true)
		x += step


## Gummistempel (gedreht, ausgefranst): Rahmen + Text.
static func rubber_stamp(ci: CanvasItem, c: Vector2, s: String, col: Color, size := 46, angle := -0.12, sub := "") -> void:
	var w := width(s, "head_bold", size) + 44.0
	var h := size * 1.45 + (size * 0.6 if sub != "" else 0.0)
	ci.draw_set_transform(c, angle, Vector2.ONE)
	var r := Rect2(-w * 0.5, -h * 0.5, w, h)
	var c2 := Color(col, 0.82)
	ci.draw_rect(r, c2, false, 5.0)
	ci.draw_rect(r.grow(-9.0), Color(col, 0.6), false, 2.0)
	text(ci, Vector2(r.position.x, r.position.y + size * 1.12), s, "head_bold", size, c2, w, HORIZONTAL_ALIGNMENT_CENTER)
	if sub != "":
		text(ci, Vector2(r.position.x, r.position.y + size * 1.12 + size * 0.62), sub, "bold", int(size * 0.42), c2, w, HORIZONTAL_ALIGNMENT_CENTER)
	# Fehlstellen im Abdruck
	var rng := RandomNumberGenerator.new()
	rng.seed = s.hash()
	for i in 70:
		var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
		ci.draw_circle(p, rng.randf_range(1.0, 3.2), Color(1, 1, 1, 0.0))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Papierrand: leichte Vergilbung/Griffspuren.
static func paper_edge(ci: CanvasItem, sz: Vector2, col := Color(0.45, 0.33, 0.16)) -> void:
	for k in 10:
		ci.draw_rect(Rect2(k * 2.0, k * 2.0, sz.x - k * 4.0, sz.y - k * 4.0), Color(col, 0.018 * (10 - k) * 0.35), false, 2.0)


static func sketch(ci: CanvasItem, r: Rect2, kind: StringName, col: Color, lw: float) -> void:
	ResearchSketch.draw(ci, r, kind, col, lw)


# --- Zahlen ----------------------------------------------------------------------------------------------

static func val(row: Dictionary) -> Array:
	if String(row.get("text", "")) != "":
		var t := String(row.text)
		var parts := t.split(" → ")
		return [parts[0], parts[parts.size() - 1], "", "", true, true]
	if bool(row.get("flag", false)):
		return ["", "ja", "", "", true, true]
	var u := String(row.get("unit", ""))
	var dec := int(row.get("dec", 0))
	var o := ResearchCatalog.num(float(row.old), dec)
	var n := ResearchCatalog.num(float(row.new), dec)
	var d := float(row.new) - float(row.old)
	var pct := ""
	if absf(float(row.old)) > 1e-6:
		pct = ResearchCatalog.pct(d / absf(float(row.old)) * 100.0)
	var good := (d > 0.0) == bool(row.get("high_good", true))
	return [o, n, u, pct, good, absf(d) > 1e-6]


static func state_word(st: StringName) -> String:
	return {&"locked": "gesperrt", &"open": "verfügbar", &"running": "in Arbeit", &"done": "erforscht"}.get(st, String(st))


# ===========================================================================================================
# A „Registratur“: linke Seite = Inhaltsverzeichnis des Registers, rechte Seite = große Karteikarte
# ===========================================================================================================

static func a_index(ci: CanvasItem, sz: Vector2, folder_name: String, cards: Array, sel: String, rate: float) -> void:
	var k := A
	ci.draw_rect(Rect2(Vector2.ZERO, sz), k.paper)
	paper_edge(ci, sz)
	var x := 110.0
	var w := sz.x - 190.0
	text(ci, Vector2(x, 150), "Register", "body", 32, k.soft)
	text(ci, Vector2(x, 262), folder_name, "head", 104, k.ink)
	hline(ci, Vector2(x, 306), w, k.ink, 3.0)
	text(ci, Vector2(x, 360), "%d Forschungen, Institut %s FP in der Minute" % [cards.size(), ResearchCatalog.num(rate, 1)], "body", 30, k.soft)
	var y := 470.0
	var i := 0
	for c in cards:
		var st: StringName = c.state
		var dim := st == &"locked"
		var col: Color = Color(k.ink, 0.45) if dim else k.ink
		sketch(ci, Rect2(x - 6, y - 70, 150, 112), c.sketch, col, 2.6)
		text(ci, Vector2(x + 180, y - 14), c.name, "head", 58, col)
		var sub := "%d FP, etwa %d min" % [c.cost, c.minutes] if st != &"done" else "erforscht"
		if dim and String(c.lock_reason) != "":
			sub = String(c.lock_reason)
		text(ci, Vector2(x + 182, y + 34), sub, "body", 28, Color(col, 0.7))
		# Zustand rechts als Wort, „in Arbeit“ mit Fortschrittsbalken
		if st == &"running":
			var br := Rect2(x + w - 190, y - 34, 190, 14)
			ci.draw_rect(br, Color(k.mark, 0.18))
			ci.draw_rect(Rect2(br.position, Vector2(br.size.x * float(c.progress), br.size.y)), k.mark)
			text(ci, Vector2(x + w - 190, y + 18), "in Arbeit %d %%" % roundi(float(c.progress) * 100.0), "bold", 26, k.mark, 190, HORIZONTAL_ALIGNMENT_RIGHT)
		elif st == &"done":
			text(ci, Vector2(x + w - 240, y - 6), "erforscht", "bold", 28, k.good, 240, HORIZONTAL_ALIGNMENT_RIGHT)
		elif st == &"open":
			text(ci, Vector2(x + w - 240, y - 6), "verfügbar", "body", 28, k.ink, 240, HORIZONTAL_ALIGNMENT_RIGHT)
		if String(c.id) == sel:
			hand_oval(ci, Rect2(x - 40, y - 96, w + 80, 166), k.mark, 5.0, i + 7)
		hline(ci, Vector2(x, y + 74), w, k.rule, 1.5)
		y += 196.0
		i += 1
	# Abhängigkeiten dieses Registers als einfache Linie (Verfügbares zuerst)
	var yt := sz.y - 360.0
	text(ci, Vector2(x, yt), "Reihenfolge", "body", 30, k.soft)
	var nx := x
	for j in cards.size():
		var c2: Dictionary = cards[j]
		var lw := width(c2.name, "body", 30) + 40.0
		var r := Rect2(nx, yt + 30, lw, 64)
		ci.draw_rect(r, k.ink if c2.state != &"locked" else Color(k.ink, 0.35), false, 2.0)
		text(ci, Vector2(nx + 20, yt + 74), c2.name, "body", 30, k.ink if c2.state != &"locked" else Color(k.ink, 0.5))
		if j + 1 < cards.size():
			ci.draw_line(Vector2(r.end.x, r.get_center().y), Vector2(r.end.x + 60, r.get_center().y), k.ink, 2.0)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(r.end.x + 60, r.get_center().y - 9), Vector2(r.end.x + 76, r.get_center().y), Vector2(r.end.x + 60, r.get_center().y + 9)]), k.ink)
		nx = r.end.x + 80
		if nx > sz.x - 300:
			nx = x
			yt += 100
	text(ci, Vector2(x, sz.y - 90), "Formblatt W 3", "body", 24, k.soft)


static func a_card(ci: CanvasItem, sz: Vector2, c: Dictionary) -> void:
	var k := A
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("f3eee0"))
	# Karteikarten-Linierung: roter Kopfstrich, zarte blaue Linien
	ci.draw_line(Vector2(0, 250), Vector2(sz.x, 250), Color(0.70, 0.22, 0.18, 0.55), 3.0)
	var y0 := 330.0
	while y0 < sz.y - 40:
		ci.draw_line(Vector2(0, y0), Vector2(sz.x, y0), Color(0.35, 0.50, 0.70, 0.16), 1.5)
		y0 += 64.0
	var x := 80.0
	var w := sz.x - 160.0
	text(ci, Vector2(x, 112), ResearchCatalog.folder_name(c.folder), "body", 30, k.soft)
	text(ci, Vector2(x, 212), c.name, "head", 96 if width(c.name, "head", 96) < w else 80, k.ink)
	# Zeichnung groß, frei stehend
	sketch(ci, Rect2(x + 80, 300, w - 160, 330), c.sketch, k.ink, 4.4)
	# Wirkung: Zahl groß, Bezeichnung klein (höchstens vier Werte, der Rest auf der Rückseite)
	var y := 730.0
	var shown := 0
	var total := 0
	for row in c.rows:
		if bool(val(row)[5]):
			total += 1
	text(ci, Vector2(x, y - 20), "Wirkung gegenüber heute", "body", 30, k.soft)
	y += 52.0
	for row in c.rows:
		var v := val(row)
		if not bool(v[5]):
			continue
		text(ci, Vector2(x, y + 44), String(row.label), "body", 34, k.ink)
		var big := "%s %s" % [v[1], v[2]]
		var bw := width(big, "head", 64)
		text(ci, Vector2(x + w - bw, y + 50), big, "head", 64, k.ink)
		var small := "bisher %s" % v[0]
		if String(v[3]) != "":
			small += ", %s" % v[3]
		text(ci, Vector2(x, y + 88), small, "body", 28, k.good if bool(v[4]) else k.bad)
		y += 124.0
		shown += 1
		if shown >= 3:
			break
	if total > shown:
		text(ci, Vector2(x, y + 20), "%d weitere Werte auf der Rückseite" % (total - shown), "body", 28, k.soft)
	# Kosten und Dauer als zwei ruhige Zahlen
	var yb := sz.y - 200.0
	hline(ci, Vector2(x, yb - 74), w, k.rule, 2.0)
	text(ci, Vector2(x, yb), "%d FP" % c.cost, "head", 60, k.ink)
	text(ci, Vector2(x, yb + 40), "Kosten", "body", 26, k.soft)
	var dur := "%d min" % c.minutes if int(c.minutes) >= 0 else "–"
	text(ci, Vector2(x + 300, yb), dur, "head", 60, k.ink)
	text(ci, Vector2(x + 300, yb + 40), "beim jetzigen Tempo", "body", 26, k.soft)
	# Zustand als Stempel
	match StringName(c.state):
		&"running":
			rubber_stamp(ci, Vector2(sz.x - 250, yb - 6), "In Arbeit", k.mark, 50, -0.10, "%d %% erledigt" % roundi(float(c.progress) * 100.0))
		&"done":
			rubber_stamp(ci, Vector2(sz.x - 250, yb - 6), "Erforscht", k.red, 54, -0.14)
		&"open":
			# leeres Stempelfeld: hier wird vorgeschlagen
			var r := Rect2(sz.x - 420, yb - 74, 340, 120)
			dashed(ci, r.position, Vector2(r.end.x, r.position.y), k.soft, 2.0)
			dashed(ci, Vector2(r.end.x, r.position.y), r.end, k.soft, 2.0)
			dashed(ci, r.end, Vector2(r.position.x, r.end.y), k.soft, 2.0)
			dashed(ci, Vector2(r.position.x, r.end.y), r.position, k.soft, 2.0)
			text(ci, Vector2(r.position.x, r.position.y + 72), "Stempel: vorschlagen", "body", 28, k.soft, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_:
			text(ci, Vector2(sz.x - 460, yb), String(c.lock_reason), "bold", 30, k.soft, 380, HORIZONTAL_ALIGNMENT_RIGHT)


## Aufkleber/Beschriftung auf einer Registerlasche (klein, für die Laschen-Textur).
static func a_tab(ci: CanvasItem, sz: Vector2, s: String, active: bool, n: int) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("f3eee0") if active else Color("d9c596"))
	text(ci, Vector2(0, sz.y * 0.5 + 26), s, "head_bold" if active else "head", 74, A.ink, sz.x, HORIZONTAL_ALIGNMENT_CENTER)
	if n > 0:
		text(ci, Vector2(0, sz.y - 16), "%d" % n, "body", 24, A.soft, sz.x - 14, HORIZONTAL_ALIGNMENT_RIGHT)


## Aktendeckel (Pappe): Grundton, Fasern, dunklere Griffkante, gedruckter Rahmen und Titel in Tinte.
static func cover(ci: CanvasItem, sz: Vector2, base: Color, title: String, sub := "") -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, sz), base)
	var rng := RandomNumberGenerator.new()
	rng.seed = title.hash()
	for i in 1400:
		var p := Vector2(rng.randf() * sz.x, rng.randf() * sz.y)
		var l := rng.randf_range(3.0, 14.0)
		var a := rng.randf() * TAU
		var dk := rng.randf() < 0.6
		ci.draw_line(p, p + Vector2(cos(a), sin(a)) * l, Color(0.3, 0.2, 0.1, 0.10) if dk else Color(1, 0.95, 0.85, 0.10), 1.5)
	for q in 14:
		ci.draw_rect(Rect2(q * 3, q * 3, sz.x - q * 6, sz.y - q * 6), Color(0.35, 0.24, 0.12, 0.035), false, 3.0)
	if title == "":
		return
	var fr := Rect2(sz.x * 0.16, sz.y * 0.14, sz.x * 0.68, sz.y * 0.2)
	ci.draw_rect(fr, Color(A.ink, 0.75), false, 3.0)
	ci.draw_rect(fr.grow(-8), Color(A.ink, 0.5), false, 1.5)
	text(ci, Vector2(fr.position.x, fr.position.y + fr.size.y * 0.62), title, "head", int(fr.size.y * 0.42), A.ink, fr.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if sub != "":
		text(ci, Vector2(fr.position.x, fr.end.y + 50), sub, "body", 30, Color(A.ink, 0.7), fr.size.x, HORIZONTAL_ALIGNMENT_CENTER)


# ===========================================================================================================
# B „Zeichenbüro“: Lichtpause mit großer Zeichnung, Maßlinien, Änderungstabelle und DIN-Schriftfeld
# ===========================================================================================================

static func b_drawing(ci: CanvasItem, sz: Vector2, c: Dictionary, nr: String) -> void:
	var k := B
	ci.draw_rect(Rect2(Vector2.ZERO, sz), k.paper)
	paper_edge(ci, sz, Color(0.3, 0.35, 0.4))
	var fr := Rect2(60, 50, sz.x - 110, sz.y - 100)
	ci.draw_rect(fr, k.ink, false, 4.0)
	# Faltmarken / Randteilung
	for i in 8:
		var xx := fr.position.x + fr.size.x * (i + 0.5) / 8.0
		ci.draw_line(Vector2(xx, fr.position.y), Vector2(xx, fr.position.y + 18), k.ink, 2.0)
		text(ci, Vector2(xx - 20, fr.position.y - 12), str(i + 1), "body", 22, k.soft, 40, HORIZONTAL_ALIGNMENT_CENTER)
	# Zeichnung groß mit Mittellinien und Maßen
	var dr := Rect2(fr.position + Vector2(140, 150), Vector2(fr.size.x * 0.60, fr.size.y * 0.58))
	var cx := dr.get_center()
	for seg in range(-14, 15):
		if seg % 3 == 2:
			continue
		ci.draw_line(Vector2(dr.position.x - 40 + (seg + 14) * (dr.size.x + 80) / 29.0, cx.y),
			Vector2(dr.position.x - 40 + (seg + 14.6) * (dr.size.x + 80) / 29.0, cx.y), Color(k.ink, 0.45), 1.5)
	sketch(ci, dr, c.sketch, k.ink, 5.0)
	# Maßlinie unten
	var my := dr.end.y + 60
	ci.draw_line(Vector2(dr.position.x, my), Vector2(dr.end.x, my), k.ink, 2.0)
	for xx in [dr.position.x, dr.end.x]:
		ci.draw_line(Vector2(xx, my - 30), Vector2(xx, my + 12), k.ink, 1.5)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(xx, my), Vector2(xx + (16 if xx == dr.position.x else -16), my - 6),
			Vector2(xx + (16 if xx == dr.position.x else -16), my + 6)]), k.ink)
	var first: Dictionary = {}
	for row in c.rows:
		if bool(val(row)[5]):
			first = row
			break
	if not first.is_empty():
		var v := val(first)
		text(ci, Vector2(dr.position.x, my - 14), "%s %s" % [v[1], v[2]], "head", 40, k.ink, dr.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	# Änderungstabelle rechts oben
	var tx := fr.end.x - 620
	var ty := fr.position.y + 60
	text(ci, Vector2(tx, ty + 44), "Änderung gegenüber Bestand", "head", 38, k.ink)
	ty += 74
	for row in c.rows:
		var v := val(row)
		if not bool(v[5]):
			continue
		ci.draw_rect(Rect2(tx, ty, 580, 96), k.ink, false, 1.5)
		text(ci, Vector2(tx + 18, ty + 38), String(row.label), "body", 28, k.ink)
		text(ci, Vector2(tx + 18, ty + 78), "%s  auf  %s %s" % [v[0], v[1], v[2]], "head", 36, k.ink)
		if String(v[3]) != "":
			text(ci, Vector2(tx + 420, ty + 78), String(v[3]), "head_bold", 40, k.good if bool(v[4]) else k.red, 140, HORIZONTAL_ALIGNMENT_RIGHT)
		ty += 96
		if ty > fr.position.y + fr.size.y * 0.55:
			break
	# Schriftfeld unten rechts (DIN-Art): Benennung, Nr., Kosten, Dauer, Freigabe
	var sw := 900.0
	var sh := 300.0
	var s := Rect2(fr.end.x - sw, fr.end.y - sh, sw, sh)
	ci.draw_rect(s, k.ink, false, 4.0)
	ci.draw_line(Vector2(s.position.x, s.position.y + 100), Vector2(s.end.x, s.position.y + 100), k.ink, 2.0)
	ci.draw_line(Vector2(s.position.x, s.position.y + 200), Vector2(s.end.x, s.position.y + 200), k.ink, 2.0)
	ci.draw_line(Vector2(s.position.x + 560, s.position.y), Vector2(s.position.x + 560, s.end.y), k.ink, 2.0)
	ci.draw_line(Vector2(s.position.x + 280, s.position.y + 200), Vector2(s.position.x + 280, s.end.y), k.ink, 2.0)
	text(ci, s.position + Vector2(16, 30), "Benennung", "body", 20, k.soft)
	text(ci, s.position + Vector2(16, 84), c.name, "head", 52, k.ink, 540)
	text(ci, s.position + Vector2(576, 30), "Zeichnung Nr.", "body", 20, k.soft)
	text(ci, s.position + Vector2(576, 84), nr, "head", 48, k.ink)
	text(ci, s.position + Vector2(16, 130), "Bereich", "body", 20, k.soft)
	text(ci, s.position + Vector2(16, 182), ResearchCatalog.folder_name(c.folder), "head", 40, k.ink)
	text(ci, s.position + Vector2(576, 130), "Freigabe", "body", 20, k.soft)
	var pr := Rect2(s.position.x + 576, s.position.y + 150, 300, 30)
	ci.draw_rect(pr, k.ink, false, 2.0)
	hatch(ci, Rect2(pr.position, Vector2(pr.size.x * float(c.progress), pr.size.y)), k.ink, 8.0, 2.0)
	text(ci, s.position + Vector2(16, 230), "Kosten", "body", 20, k.soft)
	text(ci, s.position + Vector2(16, 284), "%d FP" % c.cost, "head", 44, k.ink)
	text(ci, s.position + Vector2(296, 230), "Dauer", "body", 20, k.soft)
	text(ci, s.position + Vector2(296, 284), "%d min" % c.minutes if int(c.minutes) >= 0 else "–", "head", 44, k.ink)
	text(ci, s.position + Vector2(576, 230), "Zustand", "body", 20, k.soft)
	text(ci, s.position + Vector2(576, 284), state_word(c.state), "head", 44, k.red if c.state == &"running" else k.ink)
	# Rotstift-Vermerk des Werkmeisters (nur bei „läuft“)
	if c.state == &"running":
		ci.draw_set_transform(Vector2(fr.position.x + 200, fr.end.y - 120), -0.05, Vector2.ONE)
		text(ci, Vector2.ZERO, "in Arbeit, %d %% – weiter so" % roundi(float(c.progress) * 100.0), "head_light", 52, k.red)
		hand_line(ci, Vector2(0, 16), 560, k.red, 3.5)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Kopfleiste der Blätter in der Zeichnungsablage (nur Nummer + Name, am Blattrand lesbar).
static func b_sheet_edge(ci: CanvasItem, sz: Vector2, nr: String, nm: String, st: StringName) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, sz), B.paper.darkened(0.03))
	ci.draw_rect(Rect2(30, 20, sz.x - 60, sz.y - 40), B.ink, false, 3.0)
	text(ci, Vector2(60, sz.y * 0.5 + 20), nr, "head", 54, B.ink)
	text(ci, Vector2(300, sz.y * 0.5 + 20), nm, "head_light", 54, B.ink)
	if st == &"done":
		text(ci, Vector2(0, sz.y * 0.5 + 20), "freigegeben", "bold", 34, B.ink, sz.x - 70, HORIZONTAL_ALIGNMENT_RIGHT)
	elif st == &"locked":
		text(ci, Vector2(0, sz.y * 0.5 + 20), "gesperrt", "body", 34, B.soft, sz.x - 70, HORIZONTAL_ALIGNMENT_RIGHT)


## Pauspapier zum Vergleich: nur die geänderten Werte der zweiten Karte, in Rotstift.
static func b_tracing(ci: CanvasItem, sz: Vector2, c: Dictionary, other: Dictionary) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 1, 1))
	var k := B
	text(ci, Vector2(70, 120), "Vergleich: %s" % other.name, "head", 60, k.red)
	hand_line(ci, Vector2(70, 146), 640, k.red, 3.5, 11)
	sketch(ci, Rect2(80, 200, sz.x - 160, 360), other.sketch, Color(k.red, 0.85), 4.0)
	var y := 660.0
	var rows := ResearchCatalog.compare(c, other)
	var n := 0
	for r in rows:
		if String(r.get("a", "")) == String(r.get("b", "")):
			continue
		text(ci, Vector2(70, y), String(r.get("label", "")), "body", 34, k.red)
		text(ci, Vector2(70, y + 58), String(r.get("b", "")), "head", 58, k.red)
		y += 150
		n += 1
		if n >= 4:
			break


# ===========================================================================================================
# C „Kartei“: Karteikarte A5 quer, Signalreiter oben, Raster 12 Spalten
# ===========================================================================================================

static func sig_color(st: StringName) -> Color:
	return {&"open": C.sig_open, &"running": C.sig_run, &"done": C.sig_done}.get(st, C.sig_lock)


static func c_card(ci: CanvasItem, sz: Vector2, c: Dictionary, vs: Dictionary = {}) -> void:
	var k := C
	ci.draw_rect(Rect2(Vector2.ZERO, sz), k.paper)
	paper_edge(ci, sz, Color(0.4, 0.35, 0.25))
	var col := sz.x / 12.0
	var m := 70.0
	# Kopf: Nummer links, Name groß, Zustand rechts als Wort in Reiterfarbe
	text(ci, Vector2(m, 120), ResearchCatalog.folder_name(c.folder), "body", 30, k.soft)
	text(ci, Vector2(m, 232), c.name, "head_bold", 100, k.ink, sz.x - 2 * m)
	var sc := sig_color(c.state)
	text(ci, Vector2(0, 120), state_word(c.state), "bold", 32, sc.darkened(0.2), sz.x - m, HORIZONTAL_ALIGNMENT_RIGHT)
	ci.draw_line(Vector2(m, 272), Vector2(sz.x - m, 272), k.ink, 4.0)
	# linke 5 Spalten: Zeichnung; rechte 7: Zahlen
	var left := Rect2(m, 310, col * 5 - m, sz.y - 310 - 190)
	sketch(ci, left.grow(-20), c.sketch, k.ink, 4.0)
	var x := col * 5 + 40
	var w := sz.x - x - m
	var y := 350.0
	for row in c.rows:
		var v := val(row)
		if not bool(v[5]):
			continue
		text(ci, Vector2(x, y), String(row.label), "body", 30, k.soft)
		var big := "%s" % v[1]
		text(ci, Vector2(x, y + 92), big, "head_bold", 96, k.ink)
		var bw := width(big, "head_bold", 96)
		text(ci, Vector2(x + bw + 14, y + 92), String(v[2]), "head", 44, k.ink)
		if String(v[3]) != "":
			text(ci, Vector2(x, y + 92), String(v[3]), "head", 54, k.good if bool(v[4]) else k.bad, w, HORIZONTAL_ALIGNMENT_RIGHT)
		text(ci, Vector2(x, y + 134), "bisher %s %s" % [v[0], v[2]], "body", 28, k.soft)
		y += 190
		if y > sz.y - 340:
			break
	# Fußleiste: Kosten, Dauer, Voraussetzung – drei Felder im Raster
	var fy := sz.y - 150.0
	ci.draw_line(Vector2(m, fy - 40), Vector2(sz.x - m, fy - 40), k.rule, 2.0)
	text(ci, Vector2(m, fy + 30), "%d FP" % c.cost, "head", 58, k.ink)
	text(ci, Vector2(m, fy + 72), "Kosten", "body", 26, k.soft)
	text(ci, Vector2(col * 3, fy + 30), "%d min" % c.minutes if int(c.minutes) >= 0 else "–", "head", 58, k.ink)
	text(ci, Vector2(col * 3, fy + 72), "Dauer beim jetzigen Tempo", "body", 26, k.soft)
	var req := String(c.requires_text) if String(c.requires_text) != "" else "keine Voraussetzung"
	para(ci, Vector2(col * 7, fy + 10), req.capitalize() if false else req, "body", 30, k.ink, sz.x - col * 7 - m, 1.3)
	if c.state == &"running":
		var br := Rect2(col * 7, fy + 48, sz.x - col * 7 - m, 18)
		ci.draw_rect(br, Color(sc, 0.25))
		ci.draw_rect(Rect2(br.position, Vector2(br.size.x * float(c.progress), br.size.y)), sc)


## Leitkarte (Trennkarte im Kasten) mit Reiter: nur die Reiterfläche trägt Schrift.
static func c_guide(ci: CanvasItem, sz: Vector2, s: String, n: int) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color("cdbf9c"))
	text(ci, Vector2(0, sz.y * 0.62), s, "head", int(sz.y * 0.42), C.ink, sz.x, HORIZONTAL_ALIGNMENT_CENTER)
	if n > 0:
		text(ci, Vector2(0, sz.y * 0.9), "%d" % n, "body", int(sz.y * 0.2), C.soft, sz.x - 16, HORIZONTAL_ALIGNMENT_RIGHT)


# ===========================================================================================================
# Baukarte (Vordruck für einen Neubau) – klein, wird in die Hand genommen und auf einen Bauplatz gelegt
# ===========================================================================================================

static func build_card(ci: CanvasItem, sz: Vector2, chip: Dictionary, k: Dictionary, kind: StringName, held := false) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, sz), k.paper)
	paper_edge(ci, sz)
	text(ci, Vector2(50, 110), String(chip.name), "head", 72, k.ink, sz.x - 100)
	ci.draw_line(Vector2(50, 140), Vector2(sz.x - 50, 140), k.ink, 3.0)
	# kleiner Grundriss-Stempel
	var c := Vector2(sz.x * 0.5, sz.y * 0.5 + 20)
	match kind:
		&"flak":
			ci.draw_arc(c, 90, 0, TAU, 40, k.ink, 5.0, true)
			ci.draw_circle(c, 16, k.ink)
			ci.draw_line(c, c + Vector2(70, -70), k.ink, 8.0, true)
		&"store":
			for i in 3:
				ci.draw_arc(c + Vector2(-110 + i * 110, 0), 44, 0, TAU, 30, k.ink, 5.0, true)
		_:
			ci.draw_rect(Rect2(c - Vector2(110, 60), Vector2(220, 120)), k.ink, false, 5.0)
			ci.draw_line(c - Vector2(110, 60), c + Vector2(110, 60), k.ink, 3.0)
	text(ci, Vector2(50, sz.y - 110), "%d min" % roundi(float(chip.minutes)), "head", 56, k.ink)
	text(ci, Vector2(50, sz.y - 66), "Bauzeit", "body", 26, k.soft)
	text(ci, Vector2(sz.x * 0.5, sz.y - 110), "%s t" % ResearchCatalog.num(float(chip.timber), 1), "head", 56, k.ink)
	text(ci, Vector2(sz.x * 0.5, sz.y - 66), "Bauholz", "body", 26, k.soft)
	if held:
		ci.draw_rect(Rect2(Vector2(8, 8), sz - Vector2(16, 16)), k.mark, false, 8.0)


# ===========================================================================================================
# Lageplan im Stil der Lagetisch-Karte
# ===========================================================================================================

## Schummerung des Platzumfelds aus den Geländehöhen (wie MapRelief, aber lokal und feiner). world = Rechteck in
## Sim-Koordinaten (x, z). Wald dunkler, Wasser blaugrau.
static func local_relief(td: TerrainData, world: Rect2, res: Vector2i) -> ImageTexture:
	var h := td.decode_heights()
	var n := td.samples
	var mask := td.decode_mask()
	var half := td.size_m * 0.5
	var cellw := td.size_m / float(n - 1)
	var H := func(x: float, z: float) -> float:
		var gx := clampf((x + half) / cellw, 0.0, n - 1.001)
		var gz := clampf((z + half) / cellw, 0.0, n - 1.001)
		var ix := int(gx)
		var iz := int(gz)
		var fx := gx - ix
		var fz := gz - iz
		var a := h[iz * n + ix]
		var b := h[iz * n + ix + 1]
		var c := h[(iz + 1) * n + ix]
		var d := h[(iz + 1) * n + ix + 1]
		return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)
	var img := Image.create(res.x, res.y, false, Image.FORMAT_RGB8)
	var light := Vector3(-0.55, 0.62, -0.55).normalized()
	var px := world.size.x / res.x
	var hs := PackedFloat32Array()
	hs.resize(res.x * res.y)
	for z in res.y:
		for x in res.x:
			hs[z * res.x + x] = H.call(world.position.x + (x + 0.5) * px, world.position.y + (z + 0.5) * px)
	var mw := mask.get_width()
	var mh := mask.get_height()
	for z in res.y:
		for x in res.x:
			var hx := hs[z * res.x + mini(x + 1, res.x - 1)] - hs[z * res.x + maxi(x - 1, 0)]
			var hz := hs[mini(z + 1, res.y - 1) * res.x + x] - hs[maxi(z - 1, 0) * res.x + x]
			var nrm := Vector3(-hx * 4.0, 2.0 * px, -hz * 4.0).normalized()
			var shade := clampf(nrm.dot(light), 0.0, 1.0)
			var wx := world.position.x + (x + 0.5) * px
			var wz := world.position.y + (z + 0.5) * px
			var mu := clampi(int((wx + half) / td.size_m * mw), 0, mw - 1)
			var mv := clampi(int((wz + half) / td.size_m * mh), 0, mh - 1)
			var m := mask.get_pixel(mu, mv)
			var base := Color(0.90, 0.87, 0.78)
			if m.b > 0.5:
				base = Color(0.70, 0.78, 0.82)
			elif m.r > 0.5:
				base = Color(0.58, 0.64, 0.50)
			img.set_pixel(x, z, base * (0.50 + 0.62 * shade))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Kartenrechteck (Welt, x/z) um den Lageplan, auf das Seitenverhältnis des Blatts gebracht.
static func plan_world(sec: Dictionary, aspect: float) -> Rect2:
	var bb := Rect2()
	var first := true
	var pts: Array = []
	for it in sec.get("items", []):
		pts.append(Vector2(float(it.x), float(it.z)))
	for sl in sec.get("slots", []):
		pts.append(Vector2(float(sl.x), float(sl.z)))
	var lay: Dictionary = sec.get("layout", {})
	if not lay.is_empty():
		pts.append((lay.field as Rect2).position)
		pts.append((lay.field as Rect2).end)
	for p in pts:
		bb = Rect2(p, Vector2.ZERO) if first else bb.expand(p)
		first = false
	bb = bb.grow(220.0)
	if bb.size.x / bb.size.y < aspect:
		var w := bb.size.y * aspect
		bb = Rect2(bb.get_center().x - w * 0.5, bb.position.y, w, bb.size.y)
	else:
		var hh := bb.size.x / aspect
		bb = Rect2(bb.position.x, bb.get_center().y - hh * 0.5, bb.size.x, hh)
	var o: Vector3 = sec.get("origin", Vector3.ZERO)
	return Rect2(bb.position + Vector2(o.x, o.z), bb.size)


## Der Lageplan selbst. inner = Kartenfeld auf dem Blatt (px), world = Weltrechteck. k = Farbsatz (Tinte).
## Gibt die Abbildung lokal (relativ zu origin) → Blatt-Pixel zurück.
static func plan(ci: CanvasItem, sz: Vector2, sec: Dictionary, td: TerrainData, world: Rect2, relief: Texture2D, k: Dictionary,
		title := "Lageplan Platz Blau", pencil_slots := true) -> Callable:
	var paper := Color("ebe4cf")
	ci.draw_rect(Rect2(Vector2.ZERO, sz), paper)
	var m := 110.0
	var inner := Rect2(m, m, sz.x - 2 * m, sz.y - 2 * m)
	var ink := Color(0.20, 0.14, 0.09)
	# Papierfaser (wie PaperMap)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1938
	for i in 1800:
		var p := Vector2(rng.randf() * sz.x, rng.randf() * sz.y)
		var l := rng.randf_range(4.0, 18.0)
		var a := rng.randf() * TAU
		ci.draw_line(p, p + Vector2(cos(a), sin(a)) * l, Color(0.45, 0.35, 0.2, rng.randf_range(0.03, 0.07)), 1.0)
	if relief != null:
		ci.draw_texture_rect(relief, inner, false, Color(1, 1, 1, 0.9))
	var o: Vector3 = sec.get("origin", Vector3.ZERO)
	var to_px := func(local: Vector2) -> Vector2:
		var wpt := local + Vector2(o.x, o.z)
		return inner.position + (wpt - world.position) / world.size * inner.size
	var w2px := func(wpt: Vector2) -> Vector2:
		return inner.position + (wpt - world.position) / world.size * inner.size
	var s := inner.size.x / world.size.x
	# Gewässer und Straßen aus den Kartendaten (wie auf der Lagekarte)
	for ch in td.waters:
		var line := PackedVector2Array()
		for p in RiverNet.map_line(ch, 10.0):
			line.append(w2px.call(p))
		if line.size() > 1:
			ci.draw_polyline(line, Color(0.20, 0.38, 0.58, 0.3), 14.0, true)
			ci.draw_polyline(line, Color(0.20, 0.38, 0.58), 6.0, true)
	var roads: Array = []
	for l in RoadShape.map_lines(td.road_data(), 10.0):
		var px := PackedVector2Array()
		for p: Vector2 in l.pts:
			px.append(w2px.call(p))
		roads.append([px, int(l.kind) == RoadNet.EdgeKind.TRACK])
	for l in roads:
		if l[1]:
			dashed_poly(ci, l[0], Color(0.45, 0.22, 0.10, 0.7), 3.0)
	for l in roads:
		if not l[1]:
			ci.draw_polyline(l[0], Color(ink, 0.85), 11.0, true)
	for l in roads:
		if not l[1]:
			ci.draw_polyline(l[0], Color(0.93, 0.80, 0.55), 6.0, true)
	# Platz: Umriss, Piste, Rollwege, Vorfeld
	var lay: Dictionary = sec.get("layout", {})
	if not lay.is_empty():
		var fr: Rect2 = lay.field
		var a0: Vector2 = to_px.call(fr.position)
		var a1: Vector2 = to_px.call(fr.end)
		var fpx := Rect2(a0, a1 - a0).abs()
		ci.draw_rect(fpx, Color(0.62, 0.70, 0.50, 0.28))
		dashed(ci, fpx.position, Vector2(fpx.end.x, fpx.position.y), Color(ink, 0.6), 2.5, 10, 6)
		dashed(ci, Vector2(fpx.end.x, fpx.position.y), fpx.end, Color(ink, 0.6), 2.5, 10, 6)
		dashed(ci, fpx.end, Vector2(fpx.position.x, fpx.end.y), Color(ink, 0.6), 2.5, 10, 6)
		dashed(ci, Vector2(fpx.position.x, fpx.end.y), fpx.position, Color(ink, 0.6), 2.5, 10, 6)
		for t in lay.taxi:
			ci.draw_line(to_px.call(t[0]), to_px.call(t[1]), Color(ink, 0.55), maxf(14.0 * s, 3.0), true)
		var ra: Vector2 = to_px.call(lay.rw_a)
		var rb: Vector2 = to_px.call(lay.rw_b)
		var rw := maxf(float(lay.rw_w) * s, 10.0)
		ci.draw_line(ra, rb, ink, rw + 5.0, true)
		ci.draw_line(ra, rb, Color(0.80, 0.80, 0.70), rw, true)
		dashed(ci, ra, rb, Color(ink, 0.7), 2.5, 26, 20)
		var ap: Rect2 = lay.apron
		if ap.size != Vector2.ZERO:
			var p0: Vector2 = to_px.call(ap.position)
			var p1: Vector2 = to_px.call(ap.end)
			ci.draw_rect(Rect2(p0, p1 - p0).abs(), Color(0.82, 0.78, 0.66))
			ci.draw_rect(Rect2(p0, p1 - p0).abs(), Color(ink, 0.6), false, 2.0)
	# Anlagen: Grundriss in Tusche (die Miniatur steht darauf), Schaden rot schraffiert
	var font_n := "body"
	for it in sec.get("items", []):
		var c: Vector2 = to_px.call(Vector2(float(it.x), float(it.z)))
		var fw := maxf(float(it.get("fw", 20.0)) * s, 26.0)
		var fd := maxf(float(it.get("fd", 20.0)) * s, 26.0)
		var r := Rect2(c - Vector2(fw, fd) * 0.5, Vector2(fw, fd))
		ci.draw_rect(r, Color(ink, 0.14))
		ci.draw_rect(r, Color(ink, 0.8), false, 2.0)
		if int(it.state) != Structure.State.INTACT:
			hatch(ci, r.grow(6), Color(0.62, 0.15, 0.10, 0.9), 8.0, 2.5)
	# Bauplätze: Bleistift gestrichelt mit Nummer
	var nr := 0
	for sl in sec.get("slots", []):
		nr += 1
		var c2: Vector2 = to_px.call(Vector2(float(sl.x), float(sl.z)))
		var rr := maxf(float(sl.r) * s, 34.0)
		if bool(sl.free):
			if pencil_slots:
				dashed_circle(ci, c2, rr, k.mark, 4.0, 24)
			text(ci, c2 + Vector2(-rr, rr + 40), String(sl.name), "bold", 30, k.mark, rr * 2, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			ci.draw_arc(c2, rr, 0, TAU, 32, Color(ink, 0.7), 3.0, true)
			var od: Dictionary = sl.get("order", {})
			if not od.is_empty():
				ci.draw_arc(c2, rr + 10, -PI * 0.5, -PI * 0.5 + TAU * float(od.get("frac", 0.0)), 32, k.mark, 8.0, true)
				text(ci, c2 + Vector2(-140, rr + 46), "im Bau, %d min" % int(od.get("minutes", 0)), "bold", 28, k.mark, 280, HORIZONTAL_ALIGNMENT_CENTER)
	# Planquadrate (Buchstabe/Zahl am Rand) wie auf der Lagekarte, 250-m-Raster
	var step := 250.0 * s
	var gx := inner.position.x
	var i := 0
	while gx <= inner.end.x + 1:
		ci.draw_line(Vector2(gx, inner.position.y), Vector2(gx, inner.end.y), Color(ink, 0.22), 1.5)
		if gx + step <= inner.end.x + 1:
			text(ci, Vector2(gx, m - 28), "abcdefghijklmnop"[i], "head", 40, ink, step, HORIZONTAL_ALIGNMENT_CENTER)
			text(ci, Vector2(gx, inner.end.y + 60), "abcdefghijklmnop"[i], "head", 40, ink, step, HORIZONTAL_ALIGNMENT_CENTER)
		gx += step
		i += 1
	var gy := inner.position.y
	i = 0
	while gy <= inner.end.y + 1:
		ci.draw_line(Vector2(inner.position.x, gy), Vector2(inner.end.x, gy), Color(ink, 0.22), 1.5)
		if gy + step <= inner.end.y + 1:
			text(ci, Vector2(m - 74, gy + step * 0.5 + 14), str(i + 1), "head", 40, ink, 50, HORIZONTAL_ALIGNMENT_CENTER)
			text(ci, Vector2(inner.end.x + 24, gy + step * 0.5 + 14), str(i + 1), "head", 40, ink, 50, HORIZONTAL_ALIGNMENT_CENTER)
		gy += step
		i += 1
	# Rahmen doppelt, Kartusche, Nordpfeil, Maßstab, Faltkanten
	ci.draw_rect(inner, ink, false, 5.0)
	ci.draw_rect(inner.grow(16), ink, false, 2.0)
	var cart := Rect2(inner.end.x - 640, inner.end.y - 200, 610, 170)
	ci.draw_rect(cart, Color(paper, 0.94))
	ci.draw_rect(cart, ink, false, 3.0)
	ci.draw_rect(cart.grow(-8), ink, false, 1.0)
	text(ci, cart.position + Vector2(0, 76), title, "head", 56, ink, cart.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	text(ci, cart.position + Vector2(0, 128), "Planquadrat 250 m, Maßstab 1 : %d" % (roundi(world.size.x / (inner.size.x / 4096.0 * 0.0) if false else 10000)),
		"body", 28, ink, cart.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var np := inner.position + Vector2(110, 170)
	ci.draw_colored_polygon(PackedVector2Array([np + Vector2(0, -110), np + Vector2(-30, 24), np]), ink)
	ci.draw_polyline(PackedVector2Array([np + Vector2(0, -110), np + Vector2(30, 24), np, np + Vector2(0, -110)]), ink, 3.0)
	text(ci, np + Vector2(-24, 80), "N", "head", 52, ink, 48, HORIZONTAL_ALIGNMENT_CENTER)
	var sb := Vector2(inner.position.x + 70, inner.end.y - 70)
	var seg := 100.0 * s
	for q in 5:
		ci.draw_rect(Rect2(sb + Vector2(q * seg, 0), Vector2(seg, 14)), ink if q % 2 == 0 else paper)
	ci.draw_rect(Rect2(sb, Vector2(5 * seg, 14)), ink, false, 2.0)
	text(ci, sb + Vector2(0, -16), "0", "body", 26, ink)
	text(ci, sb + Vector2(5 * seg - 70, -16), "500 m", "body", 26, ink)
	for f in [sz.x * 0.5]:
		ci.draw_line(Vector2(f, 0), Vector2(f, sz.y), Color(1, 1, 1, 0.14), 4.0)
		ci.draw_line(Vector2(f + 4, 0), Vector2(f + 4, sz.y), Color(0.3, 0.2, 0.1, 0.09), 4.0)
	ci.draw_line(Vector2(0, sz.y * 0.5), Vector2(sz.x, sz.y * 0.5), Color(1, 1, 1, 0.12), 4.0)
	ci.draw_line(Vector2(0, sz.y * 0.5 + 4), Vector2(sz.x, sz.y * 0.5 + 4), Color(0.3, 0.2, 0.1, 0.08), 4.0)
	for q in 8:
		ci.draw_rect(Rect2(q * 3, q * 3, sz.x - q * 6, sz.y - q * 6), Color(0.42, 0.30, 0.15, 0.045), false, 3.0)
	return to_px


static func dashed_poly(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	for i in pts.size() - 1:
		if i % 2 == 0:
			ci.draw_line(pts[i], pts[i + 1], col, w, true)
