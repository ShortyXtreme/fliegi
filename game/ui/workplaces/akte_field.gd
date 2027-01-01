class_name AkteField
extends RefCounted
## M4.8 (Teil B Punkt 3 und 10a): Betriebsakte der Flugleitung (Platzleitung), „Formblatt P 4“, zwei Blätter.
##  * Blatt „Bauplan“: Grundriss des Platzes (Blaupause, Norden oben) mit eigenen Anlagen und freien Bauplätzen.
##    Beschädigte Anlage anklicken = gründlich instandsetzen (QUEUE_BUILD REPAIR/REBUILD); Neubau ziehen: Baukarte
##    (Flak-Stellung, Reservelager, Attrappe) auf einen freien Bauplatz legen = QUEUE_BUILD NEW_BUILD. Darunter die
##    Bauliste als Formblatt mit Fortschritt und Sperrgrund (BuildService).
##  * Blatt „Flak und Posten“: Flak-Fernsprecher (Feuer frei / halten / nur Sektoren, Sektoren N/O/S/W an der Kompass-
##    rose umschalten → SET_FLAK), Alarmstart-Glocke (ALARM_START – die Glocke an der Flugleitung läutet), Postenmeldungen
##    als Meldezettel (Feindverbände aus dem Wissen der Nation).
## Nur Daten der Platzleitung (eigene Anlagen, Bauliste, Luftlage) – keine Lager, keine Feindziele am Boden.

const PAGES := ["Bauplan", "Flak und Posten"]
const AREA_M := 1800.0
const KIND_NAMES := ["Instandsetzung", "Wiederaufbau", "Behelf", "Neubau", "Behelfsbrücke"]
const STATE_NAMES := ["wartet", "Trupp fährt", "in Arbeit", "fertig", "gesperrt", "gestrichen"]
const BLOCK_NAMES := {&"no_timber": "kein Bauholz", &"no_crew": "kein Bautrupp", &"site_busy": "Platz belegt", &"route": "kein Weg"}


static func fill(out: Dictionary, view: NationView, now_s: float, opts: Dictionary) -> void:
	var holder := bool(opts.get("holder", false))
	out.pages = PAGES.duplicate()
	out.sections.append(plan(view, holder))
	out.sections.append(build_list(view))
	out.sections.append(flak(view, holder))
	out.sections.append(posts(view, now_s, holder))


static func _queued_targets(n: int) -> Dictionary:
	var q := {}
	if BuildService.current != null:
		for o in BuildService.current.queue_of(n):
			q[o.target_id] = true
			q[o.site_id] = true
	return q


## Grundriss: Anlagen nahe dem Platz und Bauplätze der Nation, Lage relativ zum Platz (Hallen-Mitte).
static func plan(view: NationView, holder: bool) -> Dictionary:
	var sec := {kind = &"plan", page = 0, title = "Bauplan – Baukarte auf einen freien Bauplatz ziehen, Schaden anklicken" if holder \
		else "Bauplan des Platzes", items = [], slots = [], chips = [], radius = 800.0}
	var ne := view.own()
	if ne == null:
		return sec
	var n := view.nation_id
	var home := Briefing._home(view)
	var q := _queued_targets(n)
	var rmax := 600.0
	for s in ne.structures:
		if s.def == null:
			continue
		var rel := s.position - home
		if Vector2(rel.x, rel.z).length() > AREA_M:
			continue
		rmax = maxf(rmax, Vector2(rel.x, rel.z).length())
		var it := {id = s.id, name = s.def.display_name, def = String(s.def.id), x = rel.x, z = rel.z, state = s.state,
			queued = q.has(s.id), label = "%s (%s)" % [s.def.display_name, ["intakt", "beschädigt", "zerstört"][s.state]]}
		if holder and s.state != Structure.State.INTACT and not q.has(s.id):
			var k := BuildOrder.Kind.REBUILD if s.state == Structure.State.DESTROYED else BuildOrder.Kind.REPAIR
			it.cmd = RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = k, target_id = s.id}})
			it.label = "%s gründlich instandsetzen" % s.def.display_name
		sec.items.append(it)
	if Economy.current != null:
		for site in Economy.current.sites_of(&"build_slot", n):
			var rel: Vector3 = (site.pos as Vector3) - home
			if Vector2(rel.x, rel.z).length() > AREA_M:
				continue
			rmax = maxf(rmax, Vector2(rel.x, rel.z).length())
			var free := Economy.current.structure_at(StringName(site.id)) == null and not q.has(StringName(site.id))
			var sl := {id = String(site.id), x = rel.x, z = rel.z, free = free, on_drop = {}}
			if holder and free:
				for def_id in RoleTabs.NEW_BUILDS:
					sl.on_drop["bau:%s" % def_id] = RoleCommand.make(RoleCommand.QUEUE_BUILD,
						{order = {kind = BuildOrder.Kind.NEW_BUILD, site_id = site.id, def_id = def_id}})
			sec.slots.append(sl)
	sec.radius = rmax * 1.1
	if holder:
		for def_id in RoleTabs.NEW_BUILDS:
			var d := Economy.load_def(def_id)
			sec.chips.append({def_id = String(def_id), name = d.display_name if d != null else String(def_id),
				carry = "bau:%s" % def_id, minutes = d.build_min if d != null else 0.0, timber = d.build_timber_t if d != null else 0.0})
	return sec


## Bauliste mit Fortschritt (Arbeit / Dauer) und Sperrgrund.
static func build_list(view: NationView) -> Dictionary:
	var sec := {kind = &"buildlist", page = 0, title = "Bauliste", orders = []}
	var bs := BuildService.current
	var ne := view.own()
	if bs == null or ne == null:
		return sec
	for o in bs.queue_of(view.nation_id):
		var what := ""
		if o.target_id != 0 and ne.structure(o.target_id) != null:
			what = ne.structure(o.target_id).def.display_name
		elif o.def_id != &"":
			var d := Economy.load_def(o.def_id)
			what = "%s (Bauplatz %s)" % [d.display_name if d != null else String(o.def_id), o.site_id]
		var cost := bs.cost_of(view.nation_id, o)
		var dur: float = float(cost[0]) if not cost.is_empty() else 0.0
		sec.orders.append({id = o.id, text = "%s: %s" % [KIND_NAMES[clampi(o.kind, 0, 4)], what],
			state = STATE_NAMES[clampi(o.state, 0, 5)], blocked = String(BLOCK_NAMES.get(o.blocked_reason, "")),
			frac = clampf(o.work_done_s / dur, 0.0, 1.0) if dur > 0.0 else 0.0, minutes = ceili(maxf(dur - o.work_done_s, 0.0) / 60.0)})
	return sec


## Flak-Fernsprecher: Feuerfreigabe und Sektoren.
static func flak(view: NationView, holder: bool) -> Dictionary:
	var d: RoleDesk.NationDesk = RoleDesk.current.desk(view.nation_id) if RoleDesk.current != null else null
	var mode := d.flak_mode if d != null else 0
	var secs := d.flak_sectors if d != null else 15
	var sec := {kind = &"flak", page = 1, title = "Flak-Fernsprecher – Feuerfreigabe", mode = mode, sectors = secs, modes = [], toggles = [],
		guns = 0, ready = 0}
	var ne := view.own()
	if ne != null:
		for s in ne.structures_of(&"flak_position"):
			sec.guns += 1
			if s.state != Structure.State.DESTROYED:
				sec.ready += 1
	if holder:
		for m in 3:
			sec.modes.append(RoleCommand.make(RoleCommand.SET_FLAK, {mode = m, sectors = secs}))
		for i in 4:
			sec.toggles.append(RoleCommand.make(RoleCommand.SET_FLAK, {mode = 2, sectors = secs ^ (1 << i)}))
	return sec


## Postenmeldungen (Meldezettel) und Alarmstart-Glocke.
static func posts(view: NationView, now_s: float, holder: bool) -> Dictionary:
	var sec := {kind = &"posts", page = 1, title = "Postenmeldungen und Alarmstart", slips = []}
	var home := Briefing._home(view)
	for p in view.plots():
		if p.owner_nation == view.nation_id:
			continue
		var pl := RadioReports.plot_place(p.position, p.heading_deg, home)
		sec.slips.append({t = p.seen_s, age_s = maxf(now_s - p.seen_s, 0.0), count = p.count_text(), alt = Plot.ALT_BAND_NAMES[p.alt_band],
			grid = TableView.grid_ref(p.position), source = IntelService.SOURCE_NAMES[clampi(p.source, 0, IntelService.SOURCE_NAMES.size() - 1)],
			where = "etwa %d km %s vom Platz%s" % [roundi(float(pl.dist_km)), RadioReports.compass_adj(float(pl.bearing)),
				" – Richtung Platz" if bool(pl.toward) and not p.circling else ""], circling = p.circling})
	if holder:
		sec.alarm = RoleCommand.make(RoleCommand.ALARM_START, {count = 2})
	return sec


# --- Zeichnen ------------------------------------------------------------------------------------------------

const BLUEPRINT := Color(0.16, 0.27, 0.48)
const CHALK := Color(0.92, 0.94, 0.98)


static func draw(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	match StringName(sec.get("kind", &"")):
		&"plan":
			return _draw_plan(f, sec, x, y, w, y_max)
		&"buildlist":
			return _draw_buildlist(f, sec, x, y, w, y_max)
		&"flak":
			return _draw_flak(f, sec, x, y, w)
		&"posts":
			return _draw_posts(f, sec, x, y, w, y_max)
	return y


static func _draw_plan(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var chips: Array = sec.get("chips", [])
	var pw := w - (128.0 if not chips.is_empty() else 0.0)
	var ph := clampf(y_max - y - 170.0, 160.0, pw * 0.75)
	var r := Rect2(Vector2(x, y + 6), Vector2(pw, ph))
	f.draw_rect(r, BLUEPRINT)
	for k in range(1, 12):                                                 # Raster
		f.draw_line(Vector2(r.position.x + k * r.size.x / 12.0, r.position.y), Vector2(r.position.x + k * r.size.x / 12.0, r.end.y), Color(CHALK, 0.12), 1.0)
	for k in range(1, 9):
		f.draw_line(Vector2(r.position.x, r.position.y + k * r.size.y / 9.0), Vector2(r.end.x, r.position.y + k * r.size.y / 9.0), Color(CHALK, 0.12), 1.0)
	f.draw_rect(r, CHALK, false, 1.5)
	var rad := float(sec.get("radius", 800.0))
	var sc := minf(r.size.x, r.size.y) * 0.5 / rad
	var c := r.get_center()
	# Nordpfeil und Maßstab
	f.draw_line(Vector2(r.end.x - 18, r.position.y + 30), Vector2(r.end.x - 18, r.position.y + 10), CHALK, 2.0)
	f.draw_colored_polygon(PackedVector2Array([Vector2(r.end.x - 22, r.position.y + 16), Vector2(r.end.x - 18, r.position.y + 8), Vector2(r.end.x - 14, r.position.y + 16)]), CHALK)
	f.txt(f.font_type, Vector2(r.end.x - 23, r.position.y + 42), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CHALK)
	var bar := 500.0 * sc
	f.draw_line(Vector2(r.position.x + 10, r.end.y - 12), Vector2(r.position.x + 10 + bar, r.end.y - 12), CHALK, 2.0)
	f.txt(f.font_type, Vector2(r.position.x + 10, r.end.y - 16), "500 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CHALK)
	# Platz (Halle) als Kreuz in der Mitte
	f.draw_line(c - Vector2(8, 0), c + Vector2(8, 0), Color(CHALK, 0.6), 1.0)
	f.draw_line(c - Vector2(0, 8), c + Vector2(0, 8), Color(CHALK, 0.6), 1.0)
	for sl in sec.get("slots", []):
		var p := c + Vector2(float(sl.x), float(sl.z)) * sc
		var sr := Rect2(p - Vector2(12, 12), Vector2(24, 24))
		if bool(sl.free):
			for e in [[sr.position, Vector2(sr.end.x, sr.position.y)], [Vector2(sr.end.x, sr.position.y), sr.end], [sr.end, Vector2(sr.position.x, sr.end.y)], [Vector2(sr.position.x, sr.end.y), sr.position]]:
				f.draw_dashed_line(e[0], e[1], CHALK, 1.2, 3.0)
			f.txt(f.font_type, Vector2(p.x - 30, p.y + 24), "Bauplatz", HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color(CHALK, 0.8))
		if not (sl.on_drop as Dictionary).is_empty():
			f.spot("platz:%s" % sl.id, sr, {on_drop = sl.on_drop, label = "Freier Bauplatz %s" % slot_name(String(sl.id)),
				hint = "Freier Bauplatz %s – erst eine Baukarte (rechts) in die Hand nehmen, dann hier ablegen" % slot_name(String(sl.id))})
	for it in sec.get("items", []):
		var p := c + Vector2(float(it.x), float(it.z)) * sc
		var ir := Rect2(p - Vector2(9, 7), Vector2(18, 14))
		var st := int(it.state)
		if st == Structure.State.INTACT:
			f.draw_rect(ir, Color(CHALK, 0.25))
			f.draw_rect(ir, CHALK, false, 1.2)
		else:
			f.draw_rect(ir, Color(0.85, 0.20, 0.15, 0.55))
			f.draw_rect(ir, Color(1.0, 0.55, 0.45), false, 1.5)
			if st == Structure.State.DESTROYED:
				f.draw_line(ir.position, ir.end, Color(1, 0.7, 0.6), 1.5)
				f.draw_line(Vector2(ir.end.x, ir.position.y), Vector2(ir.position.x, ir.end.y), Color(1, 0.7, 0.6), 1.5)
		if bool(it.queued):
			f.txt(f.font_type, Vector2(p.x + 11, p.y - 4), "Bau", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.85, 0.4))
		if st != Structure.State.INTACT or not _crowded(sec, it):        # dicht stehende Anlagen ohne Beschriftung (Tooltip/Lupe)
			f.txt(f.font_type, Vector2(p.x - 45, p.y + 17), String(it.name), HORIZONTAL_ALIGNMENT_CENTER, 90, 9, CHALK)
		if it.has("cmd"):
			f.spot("anlage:%d" % int(it.id), ir.grow(4.0), {cmd = it.cmd, label = String(it.label),
				hint = "%s – Enter / A setzt den Auftrag auf die Bauliste (Bautrupp fährt hin)" % it.label,
				detail = {kind = &"lines", title = String(it.name), sub = ["intakt", "beschädigt", "zerstört"][clampi(int(it.state), 0, 2)],
					lines = ["!Schaden am Platz", "Enter / A: gründlich instandsetzen (Bauholz, Bautrupp)", "Behelf: in der Mappe rechts (schneller, hält weniger)"]}})
	# Baukarten (rechts)
	var cy := r.position.y
	for ch in chips:
		var cr := Rect2(Vector2(r.end.x + 10, cy), Vector2(118, 48))
		f.draw_rect(Rect2(cr.position + Vector2(2, 2), cr.size), Color(0, 0, 0, 0.12))
		f.draw_rect(cr, Color(0.99, 0.98, 0.94))
		f.draw_rect(cr, BLUEPRINT, false, 1.5)
		f.txt(f.font_head, cr.position + Vector2(6, 17), String(ch.name), HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 10, 13, OperationsFile.INK)
		f.txt(f.font_type, cr.position + Vector2(6, 33), "%d min · %s t Holz" % [roundi(float(ch.minutes)), ResearchCatalog.num(float(ch.timber), 1)],
			HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 10, 10, OperationsFile.INK_SOFT)
		f.txt(f.font_type, cr.position + Vector2(6, 44), "Baukarte", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, OperationsFile.BLUE_PENCIL)
		f.spot("baukarte:%s" % ch.def_id, cr, {carry = ch.carry, label = "Baukarte %s" % ch.name,
			detail = {kind = &"lines", title = "Baukarte %s" % ch.name, sub = "%d min Bauzeit · %s t Bauholz" % [roundi(float(ch.minutes)), ResearchCatalog.num(float(ch.timber), 1)],
				lines = ["Enter / A: Karte in die Hand nehmen", "dann einen gestrichelten freien Bauplatz wählen (gelb markiert)", "Esc / B legt die Karte zurück"]}})
		cy += 56.0
	return r.end.y + 4.0


## M4.13: Bauplatz lesbar benennen („blue_build_air_1“ → „Nr. 1“).
static func slot_name(id: String) -> String:
	var tail := id.get_slice("_", id.get_slice_count("_") - 1)
	return "Nr. %s" % tail if tail.is_valid_int() else id


## Steht eine andere Anlage näher als 6 % des Planradius (Beschriftungen würden sich überdecken)?
static func _crowded(sec: Dictionary, it: Dictionary) -> bool:
	var lim := float(sec.get("radius", 800.0)) * 0.12
	for o in sec.get("items", []):
		if o != it and Vector2(float(o.x) - float(it.x), float(o.z) - float(it.z)).length() < lim:
			return true
	return false


static func _draw_buildlist(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var orders: Array = sec.get("orders", [])
	if orders.is_empty():
		f.txt(f.font_type, Vector2(x, y + 18), "Keine Aufträge.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return y + 24.0
	var yy := y + 4.0
	for i in orders.size():
		var o: Dictionary = orders[i]
		if yy + 18.0 > y_max:
			break
		yy += 18.0
		f.txt(f.font_type, Vector2(x, yy), "%d." % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, OperationsFile.INK)
		f.txt(f.font_type, Vector2(x + 22, yy), String(o.text), HORIZONTAL_ALIGNMENT_LEFT, w * 0.5, 12, OperationsFile.INK)
		var bar := Rect2(Vector2(x + w * 0.56, yy - 10), Vector2(w * 0.2, 10))
		f._hatch(Rect2(bar.position, Vector2(bar.size.x * float(o.frac), bar.size.y)), OperationsFile.GREEN_OK, 4.0)
		f.draw_rect(bar, OperationsFile.INK, false, 1.0)
		var st := String(o.blocked) if String(o.blocked) != "" else ("%s, noch %d min" % [o.state, int(o.minutes)])
		f.txt(f.font_type, Vector2(bar.end.x + 6, yy), st, HORIZONTAL_ALIGNMENT_LEFT, x + w - bar.end.x - 6, 11,
			OperationsFile.RED if String(o.blocked) != "" else OperationsFile.INK_SOFT)
	return yy + 6.0


static func _draw_flak(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float) -> float:
	var mode := int(sec.get("mode", 0))
	var secs := int(sec.get("sectors", 15))
	# Feldtelefon-Kasten mit Kurbel (Zeichnung) und Wahlschaltern
	var box := Rect2(Vector2(x, y + 6), Vector2(w * 0.55, 150))
	f.draw_rect(box, Color(0.30, 0.20, 0.12))
	f.draw_rect(box.grow(-6), Color(0.38, 0.27, 0.16))
	f.txt(f.font_type, box.position + Vector2(12, 22), "FLAK · %d Stellungen, %d bereit" % [int(sec.guns), int(sec.ready)],
		HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 20, 12, Color(0.95, 0.90, 0.75))
	var modes: Array = sec.get("modes", [])
	for m in 3:
		var br := Rect2(box.position + Vector2(12, 34 + m * 36), Vector2(box.size.x - 24, 30))
		var on := m == mode
		f.draw_rect(br, Color(0.92, 0.86, 0.70) if on else Color(0.60, 0.50, 0.36))
		f.draw_rect(br, Color(0.15, 0.10, 0.05), false, 1.5)
		f.draw_circle(br.position + Vector2(16, 15), 7.0, OperationsFile.RED if on else Color(0.25, 0.18, 0.10))
		f.txt(f.font_head, br.position + Vector2(32, 21), RoleDesk.FLAK_MODES[m].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, br.size.x - 40, 15, OperationsFile.INK)
		if m < modes.size():
			f.spot("flak:%d" % m, br, {cmd = modes[m], label = "Flak: %s" % RoleDesk.FLAK_MODES[m]})
	# Kompassrose mit vier Sektoren
	var c := Vector2(box.end.x + (w - box.size.x) * 0.5, box.get_center().y)
	var rad := minf(70.0, (w - box.size.x) * 0.5 - 12.0)
	var toggles: Array = sec.get("toggles", [])
	for i in 4:
		var a0 := -PI * 0.5 + i * PI * 0.5 - PI * 0.25
		var on := (secs & (1 << i)) != 0
		var pts := PackedVector2Array([c])
		for k in 9:
			var a := a0 + k * (PI * 0.5) / 8.0
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
		f.draw_colored_polygon(pts, Color(OperationsFile.RED, 0.35) if on and mode == 2 else (Color(OperationsFile.GREEN_OK, 0.25) if mode == 0 else Color(0.9, 0.9, 0.85)))
		pts.append(c)
		f.draw_polyline(pts, OperationsFile.INK, 1.0, true)
		var lc := c + Vector2(cos(a0 + PI * 0.25), sin(a0 + PI * 0.25)) * rad * 0.62
		f.txt(f.font_head, lc - Vector2(7, -6), ["N", "O", "S", "W"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, OperationsFile.INK)
		if i < toggles.size():
			f.spot("sektor:%d" % i, Rect2(lc - Vector2(18, 18), Vector2(36, 36)), {cmd = toggles[i],
				label = "Sektor %s %s" % [RoleDesk.SECTOR_NAMES[i], "sperren" if on else "freigeben"]})
	f.txt(f.font_type, Vector2(c.x - rad, c.y + rad + 16), "rot = Feuer frei im Sektor" if mode == 2 else ("alle Sektoren frei" if mode == 0 else "Flak schweigt"),
		HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0, 10, OperationsFile.INK_SOFT)
	return box.end.y + 8.0


static func _draw_posts(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var yy := y + 6.0
	if sec.has("alarm"):
		var br := Rect2(Vector2(x, yy), Vector2(w, 40))
		f.draw_rect(br, Color(0.70, 0.13, 0.09, 0.12))
		f.draw_rect(br, OperationsFile.RED, false, 2.0)
		# Glocke
		var bc := br.position + Vector2(26, 20)
		f.draw_colored_polygon(PackedVector2Array([bc + Vector2(-12, 10), bc + Vector2(-8, -8), bc + Vector2(0, -13), bc + Vector2(8, -8), bc + Vector2(12, 10)]), Color(0.75, 0.55, 0.20))
		f.draw_circle(bc + Vector2(0, 12), 3.0, Color(0.3, 0.2, 0.1))
		f.txt(f.font_head, br.position + Vector2(50, 27), "ALARMSTART – GLOCKE LÄUTEN (2 MASCHINEN)", HORIZONTAL_ALIGNMENT_LEFT, w - 60, 17, OperationsFile.RED)
		f.spot("alarm", br, {cmd = sec.alarm, label = "Alarmstart: Glocke läuten"})
		yy = br.end.y + 10.0
	var slips: Array = sec.get("slips", [])
	if slips.is_empty():
		f.txt(f.font_type, Vector2(x, yy + 14), "Keine Postenmeldungen – Luftraum ruhig.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return yy + 24.0
	var sw := (w - 12.0) * 0.5
	for i in slips.size():
		var s: Dictionary = slips[i]
		var r := Rect2(Vector2(x + (i % 2) * (sw + 12.0), yy + (i / 2) * 78.0), Vector2(sw, 70))
		if r.end.y > y_max:
			break
		f.draw_set_transform(r.get_center(), deg_to_rad(-1.5 + (i % 3)))
		var lr := Rect2(-r.size * 0.5, r.size)
		f.draw_rect(Rect2(lr.position + Vector2(2, 2), lr.size), Color(0, 0, 0, 0.12))
		f.draw_rect(lr, Color(0.98, 0.96, 0.86))
		f.draw_rect(lr, OperationsFile.INK_SOFT, false, 1.0)
		var tt := float(s.t)
		f.txt(f.font_head, lr.position + Vector2(6, 15), "MELDUNG %d:%02d" % [int(tt / 3600.0), int(fmod(tt / 60.0, 60.0))], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, OperationsFile.RED)
		f.txt(f.font_type, lr.position + Vector2(6, 15), String(s.source), HORIZONTAL_ALIGNMENT_RIGHT, sw - 12, 10, OperationsFile.INK_SOFT)
		f.txt(f.font_type, lr.position + Vector2(6, 32), "Feindverband %s, Höhe %s, %s" % [s.count, s.alt, s.grid], HORIZONTAL_ALIGNMENT_LEFT, sw - 12, 11, OperationsFile.INK)
		f.txt(f.font_type, lr.position + Vector2(6, 48), String(s.where), HORIZONTAL_ALIGNMENT_LEFT, sw - 12, 11, OperationsFile.INK)
		f.txt(f.font_type, lr.position + Vector2(6, 63), "vor %d s%s" % [int(s.age_s), " · kreist" if bool(s.circling) else ""], HORIZONTAL_ALIGNMENT_LEFT, sw - 12, 10, OperationsFile.INK_SOFT)
		f.draw_set_transform(Vector2.ZERO)
	return yy + ceili(slips.size() / 2.0) * 78.0
