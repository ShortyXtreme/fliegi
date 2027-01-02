class_name AkteFieldMap
extends RefCounted
## M4.13 v2 (PO 01.01. 16:19 „kleine Karte vom Flugplatz bzw. den einzelnen Fabriken … wo was platziert werden kann“):
## Lageplan der Flugleitung im Papier-Stil. Umschaltbar: Flugplatz (Piste, Rollwege, Vorfeld, Abstellplätze, Hallen,
## Lager, Buchten, Flak mit Sektoren, Flugleitung, Posten als Randpfeile) und die Werksgruppen der eigenen Nation
## (Industriegebiet, Holzwirtschaft, Flugzeugwerk) mit Zustand und Ausstoß je Werk. Freie Bauplätze als gestrichelte
## Felder (was dort baubar ist, Dauer, Bauholz); Baukarte in die Hand → passende Plätze leuchten → Platz wählen = Bauauftrag
## (QUEUE_BUILD über Workplace.request). Schäden rot schraffiert (zerstört: Kreuz), laufende Bauten mit Fortschritt.
## Zoom/Verschieben: Mausrad/Ziehen, +/−, ⇧+Pfeile, Controller LT/RT und rechter Stick (nur Oberfläche, opts.ui).
## Reine Anzeige aus NationView.own()/Economy/BuildService/RoleDesk – keine Feindlage, kein Zustand im Server.

const MAPS := [
	["platz", "Flugplatz", &"airfield"],
	["industrie", "Industriegebiet", &"industry"],
	["holz", "Holzwirtschaft", &"forest"],
	["werk", "Flugzeugwerk", &"factory"],
]
const AREA_M := 1800.0
const ZOOMS := [1.0, 1.6, 2.5, 4.0]
const STATE_NAMES := ["intakt", "beschädigt", "zerstört"]
const KIND_NAMES := ["Instandsetzung", "Wiederaufbau", "Behelf", "Neubau", "Behelfsbrücke"]
## Lageplan-Farben (zurückhaltend, Tusche und Buntstift)
const PAPER := Color(0.955, 0.935, 0.870)
const GRASS := Color(0.84, 0.87, 0.74)
const RUNWAY := Color(0.74, 0.77, 0.66)
const SAND := Color(0.86, 0.80, 0.64)
const ROOF := Color(0.80, 0.76, 0.68)
const INK := Color(0.16, 0.12, 0.08)
const INK_SOFT := Color(0.16, 0.12, 0.08, 0.55)
const RED := Color(0.62, 0.15, 0.10)
const PENCIL := Color(0.20, 0.30, 0.50)
const AMBER := Color(0.78, 0.55, 0.15)
const GREEN := Color(0.24, 0.40, 0.22)


# --- Daten ---------------------------------------------------------------------------------------------------

## Abschnitt „plan“ (Blatt Lageplan): Karte, Umschalter, Anlagen, Bauplätze, Baukarten, Flak, Posten, Zoom.
static func build(view: NationView, holder: bool, ui: Dictionary) -> Dictionary:
	var key := String(ui.get("map", "platz"))
	var sec := {kind = &"plan", page = 0, title = "Lageplan – Baukarte wählen, dann einen leuchtenden Bauplatz" if holder else "Lageplan",
		map = key, maps = [], items = [], slots = [], chips = [], layout = {}, posts = [], radius = 800.0, holder = holder,
		zoom = clampf(float(ui.get("zoom", 1.0)), 1.0, 4.0), pan = Vector2(float(ui.get("pan_x", 0.0)), float(ui.get("pan_y", 0.0))),
		flak_mode = 0, flak_sectors = 15, orders = 0, blocked = 0}
	var ne := view.own()
	if ne == null:
		return sec
	var n := view.nation_id
	var eco := Economy.current
	var home := Briefing._home(view)
	var af := _airfield(n, home)
	var origin: Vector3 = af.get("center", home)
	var base := origin                  # Bezug für die Zuordnung nach Entfernung (bleibt der Platz)
	var groups := {}
	for s in ne.structures:
		if s.def == null:
			continue
		var g := _group_of(s.site_id, s.position, origin)
		if g != &"":
			groups[g] = true
	for m in MAPS:
		if m[2] == &"airfield" or groups.has(m[2]):
			sec.maps.append({key = m[0], name = m[1], sel = String(m[0]) == key})
	var group: StringName = &"airfield"
	for m in MAPS:
		if String(m[0]) == key:
			group = m[2]
	if group != &"airfield":
		var sum := Vector3.ZERO
		var cnt := 0
		for s in ne.structures:
			if s.def != null and _group_of(s.site_id, s.position, base) == group:
				sum += s.position
				cnt += 1
		origin = sum / cnt if cnt > 0 else origin
	sec.origin = origin
	# Bauaufträge je Ziel/Bauplatz
	var by_target := {}
	var by_site := {}
	var bs := BuildService.current
	if bs != null:
		for o in bs.queue_of(n):
			var cost := bs.cost_of(n, o)
			var dur: float = float(cost[0]) if not cost.is_empty() else 0.0
			var e := {kind = KIND_NAMES[clampi(o.kind, 0, 4)], frac = clampf(o.work_done_s / dur, 0.0, 1.0) if dur > 0.0 else 0.0,
				minutes = ceili(maxf(dur - o.work_done_s, 0.0) / 60.0), blocked = String(AkteField.BLOCK_NAMES.get(o.blocked_reason, "")),
				def = String(o.def_id)}
			sec.orders += 1
			if e.blocked != "":
				sec.blocked += 1
			if o.target_id != 0:
				by_target[o.target_id] = e
			if o.site_id != &"":
				by_site[String(o.site_id)] = e
	var rmax := 300.0
	for s in ne.structures:
		if s.def == null or _group_of(s.site_id, s.position, base) != group:
			continue
		var rel := s.position - origin
		rmax = maxf(rmax, Vector2(rel.x, rel.z).length() + 60.0)
		var it := {id = s.id, name = s.def.display_name, def = String(s.def.id), x = rel.x, z = rel.z, state = s.state,
			fw = s.def.footprint.x, fd = s.def.footprint.z, queued = by_target.has(s.id), order = by_target.get(s.id, {}),
			label = "%s (%s)" % [s.def.display_name, STATE_NAMES[clampi(s.state, 0, 2)]], output = output_text(ne, s),
			reason = Bottleneck.text(ne.bottleneck(s.id)) if not s.def.outputs.is_empty() or not s.def.modes.is_empty() else ""}
		if holder and s.state != Structure.State.INTACT and not by_target.has(s.id):
			var k := BuildOrder.Kind.REBUILD if s.state == Structure.State.DESTROYED else BuildOrder.Kind.REPAIR
			it.cmd = RoleCommand.make(RoleCommand.QUEUE_BUILD, {order = {kind = k, target_id = s.id}})
			it.label = "%s gründlich instandsetzen" % s.def.display_name
		sec.items.append(it)
	if eco != null:
		var nr := 0
		for site in eco.sites_of(&"build_slot", n):
			var rel: Vector3 = (site.pos as Vector3) - origin
			if _group_of(StringName(site.id), site.pos, base) != group:
				continue
			nr += 1
			rmax = maxf(rmax, Vector2(rel.x, rel.z).length() + 60.0)
			var built := eco.structure_at(StringName(site.id))
			var free := built == null and not by_site.has(String(site.id))
			var sl := {id = String(site.id), name = AkteField.slot_name(String(site.id)), x = rel.x, z = rel.z, free = free,
				r = float(site.get("radius", 25.0)), on_drop = {}, builds = [], order = by_site.get(String(site.id), {}),
				built = built.def.display_name if built != null and built.def != null else ""}
			for def_id in RoleTabs.NEW_BUILDS:
				var d := Economy.load_def(def_id)
				if d == null:
					continue
				sl.builds.append({def_id = String(def_id), name = d.display_name, minutes = d.build_min, timber = d.build_timber_t})
				if holder and free:
					sl.on_drop["bau:%s" % def_id] = RoleCommand.make(RoleCommand.QUEUE_BUILD,
						{order = {kind = BuildOrder.Kind.NEW_BUILD, site_id = site.id, def_id = def_id}})
			sec.slots.append(sl)
		if group == &"airfield":
			for site in eco.sites_of(&"post_slot", n):
				var rel2: Vector3 = (site.pos as Vector3) - origin
				var d2 := Vector2(rel2.x, rel2.z)
				if d2.length() > rmax:
					sec.posts.append({name = "Posten %s" % AkteField.slot_name(String(site.id)).trim_prefix("Nr. "), dir = d2.normalized(),
						km = roundi(d2.length() / 1000.0)})
	sec.radius = rmax
	if group == &"airfield" and not (af.get("layout", null) == null):
		sec.layout = _layout(af.layout)
	var d := RoleDesk.current.desk(n) if RoleDesk.current != null else null
	if d != null:
		sec.flak_mode = d.flak_mode
		sec.flak_sectors = d.flak_sectors
	if holder:
		for def_id in RoleTabs.NEW_BUILDS:
			var dd := Economy.load_def(def_id)
			sec.chips.append({def_id = String(def_id), name = dd.display_name if dd != null else String(def_id),
				carry = "bau:%s" % def_id, minutes = dd.build_min if dd != null else 0.0, timber = dd.build_timber_t if dd != null else 0.0})
	return sec


## Gruppe einer Anlage/eines Bauplatzes: aus den Kartendaten (TerrainData.sites[].group), sonst nach Entfernung zum Platz.
static func _group_of(site_id: StringName, pos: Vector3, origin: Vector3) -> StringName:
	var eco := Economy.current
	var g: StringName = &""
	if eco != null and site_id != &"":
		g = StringName(eco.site(site_id).get("group", &""))
	if g == &"airfield" or g == &"industry" or g == &"forest" or g == &"factory":
		return g
	if g != &"":
		return &""            # Straße, Front (Brücken, Posten) gehören auf keinen Lageplan
	var rel := pos - origin
	return &"airfield" if Vector2(rel.x, rel.z).length() <= AREA_M else &"industry"


## Eigener Flugplatz aus den Kartendaten (nur wenn die Karte schon geladen ist und der Hangar dazu passt).
static func _airfield(nation: int, home: Vector3) -> Dictionary:
	if not ResourceLoader.has_cached(TerrainWorld.DATA_PATH):
		return {}
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	if td == null:
		return {}
	for i in td.airfields.size():
		var a: Dictionary = td.airfields[i]
		if int(a.get("nation", -1)) != nation:
			continue
		var c: Vector3 = a.center
		if home != Vector3.ZERO and Vector2(home.x - c.x, home.z - c.z).length() > 1500.0:
			continue
		var p := TerrainWorld.AIRFIELD_LAYOUT_PATH % i
		var lay: AirfieldLayout = load(p) if ResourceLoader.exists(p) else null
		return {center = Vector3(c.x, home.y, c.z), layout = lay}
	return {}


## Platzgeometrie (lokal, Meter): Piste, Rollwege, Abstellplätze, Vorfeld, Platzrand, Flugleitung, Schuppen.
static func _layout(l: AirfieldLayout) -> Dictionary:
	var taxi: Array = []
	for i in range(0, l.taxi_edges.size() - 1, 2):
		var a := l.taxi_nodes[l.taxi_edges[i]]
		var b := l.taxi_nodes[l.taxi_edges[i + 1]]
		taxi.append([Vector2(a.x, a.z), Vector2(b.x, b.z)])
	var park: Array = []
	var pr := Rect2()
	for i in l.parking_positions.size():
		var p := Vector2(l.parking_positions[i].x, l.parking_positions[i].z)
		park.append(p)
		pr = Rect2(p, Vector2.ZERO) if i == 0 else pr.expand(p)
	var sz := l.runway_start.z
	return {rw_a = Vector2(l.runway_start.x, l.runway_start.z), rw_b = Vector2(l.runway_end.x, l.runway_end.z), rw_w = l.runway_width,
		taxi = taxi, park = park, apron = pr.grow(18.0) if not park.is_empty() else Rect2(),
		field = Rect2(Vector2(AirfieldDressing.HEDGE_X.x, -AirfieldDressing.HEDGE_Z), Vector2(AirfieldDressing.HEDGE_X.y - AirfieldDressing.HEDGE_X.x, AirfieldDressing.HEDGE_Z * 2.0)),
		tower = Vector2(AirfieldDressing.TOWER_POS.x, sz + AirfieldDressing.TOWER_POS.z), shed = Vector2(AirfieldDressing.SHED_POS.x, sz + AirfieldDressing.SHED_POS.z)}


## Ausstoß eines Werks je Minute (Betriebsart, Zustand, Sonderschicht, Forschung, Tempo) – wie NationEconomy._recipe.
static func output_text(ne: NationEconomy, s: Structure) -> String:
	var outs := s.def.output_of(s.mode)
	if outs.is_empty():
		return ""
	var keys := outs.keys()
	keys.sort()
	var bits := PackedStringArray()
	for g in keys:
		var v := float(outs[g]) * s.output_mul() * ne.shift_mul(s.id) * MatchRules.tempo_mul() \
			* ne.research.mul(s.def.id, StringName("output." + String(g))) * ne.research.mul(s.def.id, &"output")
		bits.append("%s %s %s/min" % [Goods.display_name(g), ResearchCatalog.num(v, 1 if v < 10.0 else 0), String(Goods.UNITS.get(g, ""))])
	return ", ".join(bits)


# --- Maßstab ---------------------------------------------------------------------------------------------------

## Abbildung lokal (x Ost, z Süd) → Karte. Lange Nord-Süd-Plätze werden gedreht (Norden rechts), damit die Piste quer
## liegt. Maßstab passt alles ein (Umriss der Anlagen, Bauplätze, Platzrand), × Zoom, + Verschiebung.
static func transform(sec: Dictionary, r: Rect2) -> Dictionary:
	var bb := Rect2()
	var first := true
	var pts: Array = []
	for it in sec.get("items", []):
		pts.append(Vector2(float(it.x), float(it.z)))
	for sl in sec.get("slots", []):
		pts.append(Vector2(float(sl.x), float(sl.z)))
	var lay: Dictionary = sec.get("layout", {})
	if not lay.is_empty():
		var fr: Rect2 = lay.field
		pts.append(fr.position)
		pts.append(fr.end)
	if pts.is_empty():
		pts = [Vector2(-300, -300), Vector2(300, 300)]
	for p in pts:
		bb = Rect2(p, Vector2.ZERO) if first else bb.expand(p)
		first = false
	bb = bb.grow(70.0)
	var rot := bb.size.y > bb.size.x * 1.2 and r.size.x > r.size.y
	var ext := Vector2(bb.size.y, bb.size.x) if rot else bb.size
	var s := minf(r.size.x / maxf(ext.x, 1.0), r.size.y / maxf(ext.y, 1.0)) * float(sec.get("zoom", 1.0))
	var mid := bb.get_center()
	return {c = r.get_center() + (sec.get("pan", Vector2.ZERO) as Vector2), s = s, rot = rot, mid = mid, rect = r, zoom = float(sec.get("zoom", 1.0))}


static func to_screen(tf: Dictionary, p: Vector2) -> Vector2:
	var q := p - (tf.mid as Vector2)
	var v := Vector2(-q.y, q.x) if bool(tf.rot) else q
	return (tf.c as Vector2) + v * float(tf.s)


## Richtung lokal → Karte (für Sektoren und Nordpfeil).
static func dir_screen(tf: Dictionary, d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x) if bool(tf.rot) else d


# --- Stellen (in der Akte registriert) ---------------------------------------------------------------------------

## Bedienbare Stellen der Karte anmelden (Akte-Koordinaten): Hintergrund (Maus: Rad/Ziehen), Anlagen, Bauplätze.
static func register(f: OperationsFile, sec: Dictionary, r: Rect2) -> void:
	var tf := transform(sec, r)
	f.spot("karte:flaeche", r, {map_bg = true, mouse_only = true, label = "Lageplan – Mausrad zoomt, Ziehen verschiebt"})
	for sl in sec.get("slots", []):
		var p := to_screen(tf, Vector2(float(sl.x), float(sl.z)))
		var h := maxf(float(sl.r) * float(tf.s), 11.0)
		var sr := Rect2(p - Vector2(h, h), Vector2(h, h) * 2.0)
		if not r.encloses(sr):
			continue
		var builds := PackedStringArray()
		for b in sl.builds:
			builds.append("%s (%d min, %s t Holz)" % [b.name, roundi(float(b.minutes)), ResearchCatalog.num(float(b.timber), 1)])
		var lines: Array = []
		if bool(sl.free):
			lines.append("frei – hier baubar:")
			for b in builds:
				lines.append(b)
			lines.append("Baukarte unten in die Hand nehmen (Enter / A), dann diesen Platz wählen.")
		elif not (sl.order as Dictionary).is_empty():
			lines.append("im Bau: %s – %d %%, noch ≈ %d min%s" % [Economy.load_def(StringName(sl.order.def)).display_name if Economy.load_def(StringName(sl.order.def)) != null else "Neubau",
				roundi(float(sl.order.frac) * 100.0), int(sl.order.minutes), (" · %s" % sl.order.blocked) if String(sl.order.blocked) != "" else ""])
		else:
			lines.append("belegt: %s" % sl.built)
		var item := {label = ("Freier Bauplatz %s" % sl.name) if bool(sl.free) else "Bauplatz %s" % sl.name,
			hint = ("Freier Bauplatz %s – baubar: %s" % [sl.name, ", ".join(builds)]) if bool(sl.free) else "Bauplatz %s – %s" % [sl.name, lines[0]],
			detail = {kind = &"lines", title = "Bauplatz %s" % sl.name, sub = "frei" if bool(sl.free) else "belegt", lines = lines}}
		if not (sl.on_drop as Dictionary).is_empty():
			item.on_drop = sl.on_drop
		f.spot("platz:%s" % sl.id, sr, item)
	for it in sec.get("items", []):
		var p := to_screen(tf, Vector2(float(it.x), float(it.z)))
		var hs := _size(tf, it) * 0.5 + Vector2(3, 3)
		var ir := Rect2(p - hs, hs * 2.0)
		if not r.encloses(ir):
			continue
		var lines: Array = []
		var st := int(it.state)
		lines.append(("!" if st != Structure.State.INTACT else "") + "Zustand: %s" % STATE_NAMES[clampi(st, 0, 2)])
		if String(it.output) != "":
			lines.append("Ausstoß: %s" % it.output)
		if String(it.reason) != "":
			lines.append("Betrieb: %s" % it.reason)
		if not (it.order as Dictionary).is_empty():
			lines.append("%s: %d %%, noch ≈ %d min%s" % [it.order.kind, roundi(float(it.order.frac) * 100.0), int(it.order.minutes),
				(" · %s" % it.order.blocked) if String(it.order.blocked) != "" else ""])
		if it.has("cmd"):
			lines.append("Enter / A: gründlich instandsetzen (Bautrupp, Bauholz)")
		var item := {label = String(it.label), detail = {kind = &"lines", title = String(it.name), sub = STATE_NAMES[clampi(st, 0, 2)], lines = lines},
			hint = "%s – %s%s" % [it.name, STATE_NAMES[clampi(st, 0, 2)], (" · Enter / A: instandsetzen" if it.has("cmd") else (" · " + String(it.output) if String(it.output) != "" else ""))]}
		if it.has("cmd"):
			item.cmd = it.cmd
		f.spot("anlage:%d" % int(it.id), ir, item)


static func _size(tf: Dictionary, it: Dictionary) -> Vector2:
	var s := float(tf.s)
	var v := Vector2(float(it.fw), float(it.fd)) * s
	if bool(tf.rot):
		v = Vector2(v.y, v.x)
	return Vector2(maxf(v.x, 9.0), maxf(v.y, 9.0))


# --- Zeichnen (auf der Kartenfläche, AkteMapView) -------------------------------------------------------------

static func draw_map(ci: CanvasItem, sec: Dictionary, r: Rect2, carry: Dictionary, font: Font, head: Font) -> void:
	var tf := transform(sec, r)
	ci.draw_rect(r, PAPER)
	# M4.13 Büro 3D: Gelände wie auf der Lagetisch-Karte – Schummerung, Wald, Gewässer, Straßen (PlanRelief)
	var rel := PlanRelief.for_origin(sec.get("origin", Vector3.ZERO))
	if rel.tex != null:
		var xf := Transform2D().translated(-(tf.mid as Vector2)).scaled(Vector2(float(tf.s), float(tf.s))) \
			.rotated(PI * 0.5 if bool(tf.rot) else 0.0).translated(tf.c as Vector2)
		ci.draw_set_transform_matrix(xf)
		ci.draw_texture_rect(rel.tex, rel.rect, false)
		ci.draw_set_transform_matrix(Transform2D())
	for wl in rel.waters:
		var pts := PackedVector2Array()
		for q in wl[0]:
			pts.append(to_screen(tf, q))
		ci.draw_polyline(pts, Color(0.20, 0.38, 0.58, 0.28), 7.0 if wl[1] else 4.0, true)
		ci.draw_polyline(pts, Color(0.20, 0.38, 0.58), 2.6 if wl[1] else 1.4, true)
	for rl in rel.roads:
		var pts2 := PackedVector2Array()
		for q in rl[0]:
			pts2.append(to_screen(tf, q))
		if rl[1]:
			for i in range(0, pts2.size() - 1, 2):
				ci.draw_line(pts2[i], pts2[i + 1], Color(0.45, 0.22, 0.10, 0.6), 1.2, true)
		else:
			ci.draw_polyline(pts2, Color(INK, 0.8), 4.0, true)
			ci.draw_polyline(pts2, Color(0.93, 0.80, 0.55), 2.2, true)
	_grid(ci, r, tf, font)
	var lay: Dictionary = sec.get("layout", {})
	if not lay.is_empty():
		_draw_airfield(ci, tf, lay, font)
	_draw_flak(ci, tf, sec)
	var labels: Array = []              # belegte Rechtecke (Beschriftungen, Symbole) – nichts überdeckt sich
	for it in sec.get("items", []):
		var sz := _size(tf, it)
		labels.append(Rect2(to_screen(tf, Vector2(float(it.x), float(it.z))) - sz * 0.5, sz))
	for sl in sec.get("slots", []):
		_draw_slot(ci, tf, sl, carry, font)
	var order: Array = (sec.get("items", []) as Array).duplicate()
	order.sort_custom(func(x, y): return int(x.state) > int(y.state))      # Schäden zuerst beschriften
	for it in order:
		_draw_item(ci, tf, it, font, labels)
	var used: Array = []
	for p in sec.get("posts", []):
		_draw_post(ci, r, tf, p, font, used)
	_north_and_scale(ci, r, tf, font)
	ci.draw_rect(r, INK, false, 2.0)
	ci.draw_rect(r.grow(-5.0), Color(INK, 0.6), false, 1.0)


## Planquadrate (250 m) wie auf der Lagekarte: feine Linien, Buchstaben oben, Zahlen links (am Kartenrand).
static func _grid(ci: CanvasItem, r: Rect2, tf: Dictionary, font: Font) -> void:
	var step := 250.0 * float(tf.s)
	if step < 24.0:
		return
	var o := to_screen(tf, Vector2.ZERO)
	var letters := "abcdefghijklmnopqrstuvwxyz"
	var gx := fposmod(o.x - r.position.x, step) + r.position.x
	var i0 := int(floor((r.position.x - o.x) / step))
	var i := 0
	while gx < r.end.x:
		ci.draw_line(Vector2(gx, r.position.y), Vector2(gx, r.end.y), Color(INK, 0.16), 1.0)
		if gx + step * 0.5 < r.end.x - 10.0:
			ci.draw_string(font, Vector2(gx + step * 0.5 - 6, r.position.y + 18), letters[posmod(i0 + i + 13, 26)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.7))
		gx += step
		i += 1
	var gy := fposmod(o.y - r.position.y, step) + r.position.y
	var j0 := int(floor((r.position.y - o.y) / step))
	var j := 0
	while gy < r.end.y:
		ci.draw_line(Vector2(r.position.x, gy), Vector2(r.end.x, gy), Color(INK, 0.16), 1.0)
		if gy + step * 0.5 < r.end.y - 20.0:
			ci.draw_string(font, Vector2(r.position.x + 9, gy + step * 0.5 + 5), str(posmod(j0 + j + 20, 99) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.7))
		gy += step
		j += 1


static func _draw_airfield(ci: CanvasItem, tf: Dictionary, lay: Dictionary, font: Font) -> void:
	var fr: Rect2 = lay.field
	_poly_fill(ci, tf, [fr.position, Vector2(fr.end.x, fr.position.y), fr.end, Vector2(fr.position.x, fr.end.y)], Color(GRASS, 0.42), Color(GREEN, 0.6), 1.2)
	# Piste
	var a: Vector2 = lay.rw_a
	var b: Vector2 = lay.rw_b
	var side := (b - a).normalized().orthogonal() * float(lay.rw_w) * 0.5
	_poly_fill(ci, tf, [a + side, b + side, b - side, a - side], RUNWAY, INK, 1.2)
	var k := 0.04
	while k < 0.97:
		ci.draw_line(to_screen(tf, a.lerp(b, k)), to_screen(tf, a.lerp(b, k + 0.025)), Color(1, 1, 1, 0.8), 1.2)
		k += 0.05
	for e in [a, b]:
		ci.draw_line(to_screen(tf, e + side * 0.9), to_screen(tf, e - side * 0.9), INK, 2.0)
	var mid := to_screen(tf, a.lerp(b, 0.5))
	ci.draw_string(font, mid + Vector2(-40, 4), "PISTE", HORIZONTAL_ALIGNMENT_CENTER, 80, 11, INK_SOFT)
	# Rollwege und Vorfeld
	var tw := maxf(12.0 * float(tf.s), 2.5)
	var ap: Rect2 = lay.apron
	if ap.size != Vector2.ZERO:
		_poly_fill(ci, tf, [ap.position, Vector2(ap.end.x, ap.position.y), ap.end, Vector2(ap.position.x, ap.end.y)], SAND, Color(INK, 0.35), 1.0)
		if float(tf.s) > 0.7:
			var ac := to_screen(tf, ap.get_center())
			ci.draw_string(font, ac + Vector2(-40, 4), "VORFELD", HORIZONTAL_ALIGNMENT_CENTER, 80, 10, INK_SOFT)
	for e in lay.taxi:
		ci.draw_line(to_screen(tf, e[0]), to_screen(tf, e[1]), SAND.darkened(0.08), tw, true)
	for p in lay.park:
		var q := to_screen(tf, p)
		ci.draw_line(q - Vector2(3, 0), q + Vector2(3, 0), INK_SOFT, 1.0)
		ci.draw_line(q - Vector2(0, 3), q + Vector2(0, 3), INK_SOFT, 1.0)
	for pair in [[lay.tower, "Flugleitung"], [lay.shed, "Schuppen"]]:
		var q := to_screen(tf, pair[0])
		ci.draw_rect(Rect2(q - Vector2(4, 4), Vector2(8, 8)), ROOF)
		ci.draw_rect(Rect2(q - Vector2(4, 4), Vector2(8, 8)), INK, false, 1.0)
		if float(tf.s) > 0.5:
			ci.draw_string(font, q + Vector2(7, 4), String(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK_SOFT)


## Flak-Sektoren als Kreisbögen um jede Stellung: frei (Rotstift), gesperrt (grau), Flak schweigt (gestrichelt grau).
static func _draw_flak(ci: CanvasItem, tf: Dictionary, sec: Dictionary) -> void:
	var mode := int(sec.get("flak_mode", 0))
	var secs := int(sec.get("flak_sectors", 15))
	for it in sec.get("items", []):
		if String(it.def) != "flak_position" or int(it.state) == Structure.State.DESTROYED:
			continue
		var c := to_screen(tf, Vector2(float(it.x), float(it.z)))
		var rad := clampf(FlakGun.RANGE * float(tf.s), 18.0, 34.0)
		for i in 4:
			var on := mode == 0 or (mode == 2 and (secs & (1 << i)) != 0)
			var col := Color(RED, 0.75) if on else Color(INK, 0.25)
			var a0 := -PI * 0.5 + i * PI * 0.5 - PI * 0.25 + 0.08
			var pts := PackedVector2Array()
			for kk in 9:
				var a := a0 + kk * (PI * 0.5 - 0.16) / 8.0
				pts.append(c + dir_screen(tf, Vector2(cos(a), sin(a))) * rad)
			if mode == 1:
				for kk in range(0, pts.size() - 1, 2):
					ci.draw_line(pts[kk], pts[kk + 1], col, 1.5, true)
			else:
				ci.draw_polyline(pts, col, 2.0 if on else 1.2, true)


static func _draw_slot(ci: CanvasItem, tf: Dictionary, sl: Dictionary, carry: Dictionary, font: Font) -> void:
	var p := to_screen(tf, Vector2(float(sl.x), float(sl.z)))
	var h := maxf(float(sl.r) * float(tf.s), 11.0)
	var r := Rect2(p - Vector2(h, h), Vector2(h, h) * 2.0)
	var target := not carry.is_empty() and (sl.on_drop as Dictionary).has(String(carry.get("key", "")))
	if target:
		ci.draw_rect(r.grow(3.0), Color(AMBER, 0.35))
	if bool(sl.free):
		var col := AMBER if target else PENCIL
		for e in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end], [r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]:
			ci.draw_dashed_line(e[0], e[1], col, 1.6 if target else 1.2, 3.0)
		ci.draw_line(p - Vector2(4, 0), p + Vector2(4, 0), col, 1.5)
		ci.draw_line(p - Vector2(0, 4), p + Vector2(0, 4), col, 1.5)
	elif not (sl.order as Dictionary).is_empty():
		ci.draw_rect(r, Color(PENCIL, 0.10))
		ci.draw_rect(r, PENCIL, false, 1.2)
		_progress(ci, Rect2(Vector2(r.position.x, r.end.y + 2), Vector2(r.size.x, 4)), float(sl.order.frac))
	ci.draw_string(font, Vector2(p.x - 40, r.end.y + 14), String(sl.name), HORIZONTAL_ALIGNMENT_CENTER, 80, 10, AMBER if target else PENCIL)


static func _draw_item(ci: CanvasItem, tf: Dictionary, it: Dictionary, font: Font, used: Array) -> void:
	var p := to_screen(tf, Vector2(float(it.x), float(it.z)))
	var sz := _size(tf, it)
	var r := Rect2(p - sz * 0.5, sz)
	var st := int(it.state)
	symbol(ci, r, String(it.def), ROOF, INK)
	if st != Structure.State.INTACT:
		_hatch(ci, r.grow(1.0), RED, 3.0 if st == Structure.State.DESTROYED else 4.5)
		ci.draw_rect(r.grow(1.0), RED, false, 1.5)
		if st == Structure.State.DESTROYED:
			ci.draw_line(r.position, r.end, RED, 1.8)
			ci.draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), RED, 1.8)
	if not (it.order as Dictionary).is_empty():
		_progress(ci, Rect2(Vector2(r.position.x, r.end.y + 2), Vector2(maxf(r.size.x, 18.0), 4)), float(it.order.frac))
	# M4.13 Büro 3D: Beschriftung an der ersten freien Stelle (rechts, links, oben, unten) – im Vorfeld-Gedränge
	# bleibt sie lieber weg (die Detailkarte nennt jede Anlage), statt Namen übereinander zu legen
	var lab := String(it.name) + (" (beschädigt)" if st == Structure.State.DAMAGED else (" (zerstört)" if st == Structure.State.DESTROYED else ""))
	var col := RED if st != Structure.State.INTACT else INK
	var fs := 11
	var tw := minf(font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 150.0)
	for cand in [Vector2(r.end.x + 4, p.y - 7), Vector2(r.position.x - tw - 4, p.y - 7), Vector2(p.x - tw * 0.5, r.position.y - 16), Vector2(p.x - tw * 0.5, r.end.y + 3)]:
		var lr := Rect2(cand, Vector2(tw, 14))
		var free := true
		for u in used:
			if (u as Rect2).grow(1.0).intersects(lr) and not (u as Rect2).is_equal_approx(r):
				free = false
				break
		if free:
			used.append(lr)
			ci.draw_rect(lr.grow(1.0), Color(PAPER, 0.75))
			ci.draw_string(font, Vector2(lr.position.x, lr.end.y - 3), BueroDraw.fit(font, lab, fs, 150.0), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			return


## Symbol je Anlagenart (Draufsicht, Tusche) im Rechteck r.
static func symbol(ci: CanvasItem, r: Rect2, def: String, fill: Color, ink: Color) -> void:
	var c := r.get_center()
	match def:
		"fuel_store", "reserve_store":
			var n := 3 if r.size.x > 16 else 2
			var rr := minf(r.size.x / (n * 2.2), r.size.y * 0.42)
			for k in n:
				var q := Vector2(r.position.x + r.size.x * (k + 0.5) / n, c.y)
				ci.draw_circle(q, rr, fill)
				ci.draw_arc(q, rr, 0.0, TAU, 16, ink, 1.0, true)
		"ammo_bunker", "flak_store":
			ci.draw_rect(r, fill.darkened(0.08))
			ci.draw_rect(r, ink, false, 1.0)
			ci.draw_rect(r.grow(-r.size.x * 0.25), ink, false, 1.0)
		"revetment":
			ci.draw_polyline(PackedVector2Array([r.position, Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y)]), ink, 2.0, true)
		"flak_position", "decoy":
			var rr2 := minf(r.size.x, r.size.y) * 0.5
			ci.draw_circle(c, rr2, fill)
			ci.draw_arc(c, rr2, 0.0, TAU, 16, ink, 1.6, true)
			ci.draw_circle(c, 1.8, ink)
		"timber_yard", "lumber_camp":
			ci.draw_rect(r, fill.lightened(0.1))
			ci.draw_rect(r, ink, false, 1.0)
			for k in 3:
				var yy := r.position.y + r.size.y * (k + 1) / 4.0
				ci.draw_line(Vector2(r.position.x + 2, yy), Vector2(r.end.x - 2, yy), ink, 1.0)
		"oil_field":
			ci.draw_rect(r, Color(fill, 0.5))
			for k in 3:
				var q := r.position + r.size * Vector2(0.25 + 0.25 * k, 0.35 + 0.3 * (k % 2))
				ci.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -4), q + Vector2(3.5, 3), q + Vector2(-3.5, 3)]), ink)
		"ammo_factory", "aircraft_factory", "sawmill":
			ci.draw_rect(r, fill)
			ci.draw_rect(r, ink, false, 1.2)
			var teeth := clampi(int(r.size.x / 6.0), 2, 8)
			for k in teeth:
				var x0 := r.position.x + r.size.x * k / teeth
				ci.draw_line(Vector2(x0, r.end.y), Vector2(x0 + r.size.x / teeth, r.position.y), ink, 0.8)
		"refinery":
			ci.draw_rect(r, fill)
			ci.draw_rect(r, ink, false, 1.2)
			ci.draw_arc(r.position + r.size * Vector2(0.3, 0.5), minf(r.size.x, r.size.y) * 0.22, 0.0, TAU, 14, ink, 1.0, true)
			ci.draw_arc(r.position + r.size * Vector2(0.7, 0.5), minf(r.size.x, r.size.y) * 0.22, 0.0, TAU, 14, ink, 1.0, true)
		"hangar":
			ci.draw_rect(r, fill)
			ci.draw_rect(r, ink, false, 1.4)
			var vertical := r.size.y > r.size.x
			for k in 3:
				if vertical:
					var yy := r.position.y + r.size.y * (k + 1) / 4.0
					ci.draw_line(Vector2(r.position.x, yy), Vector2(r.end.x, yy), Color(ink, 0.5), 0.8)
				else:
					var xx := r.position.x + r.size.x * (k + 1) / 4.0
					ci.draw_line(Vector2(xx, r.position.y), Vector2(xx, r.end.y), Color(ink, 0.5), 0.8)
		_:
			ci.draw_rect(r, fill)
			ci.draw_rect(r, ink, false, 1.2)
			ci.draw_line(r.position, r.end, Color(ink, 0.3), 0.8)


static func _draw_post(ci: CanvasItem, r: Rect2, tf: Dictionary, p: Dictionary, font: Font, used: Array) -> void:
	var d := dir_screen(tf, p.dir as Vector2).normalized()
	var c := r.get_center()
	# Schnitt des Strahls mit dem Kartenrand
	var tx := (r.size.x * 0.5 - 14.0) / maxf(absf(d.x), 0.001)
	var ty := (r.size.y * 0.5 - 14.0) / maxf(absf(d.y), 0.001)
	var q := c + d * minf(tx, ty)
	var o := d.orthogonal()
	ci.draw_colored_polygon(PackedVector2Array([q + d * 7.0, q - d * 4.0 + o * 5.0, q - d * 4.0 - o * 5.0]), GREEN)
	var t := "%s · %d km" % [String(p.name).replace("Posten ", "P"), int(p.km)]
	var tp := q - d * 16.0 + Vector2(-35, 4)
	var lp := Vector2(clampf(tp.x, r.position.x + 2, r.end.x - 72), clampf(tp.y, r.position.y + 12, r.end.y - 4))
	for u in used:
		if (u as Vector2).distance_to(lp) < 60.0:
			return                                  # Pfeil genügt, Beschriftung stünde auf einer anderen
	used.append(lp)
	ci.draw_string(font, lp, t, HORIZONTAL_ALIGNMENT_CENTER, 70, 10, GREEN)


static func _north_and_scale(ci: CanvasItem, r: Rect2, tf: Dictionary, font: Font) -> void:
	var n := dir_screen(tf, Vector2(0, -1))
	var c := Vector2(r.end.x - 24, r.position.y + 24)
	ci.draw_arc(c, 13.0, 0.0, TAU, 20, Color(INK, 0.5), 1.0, true)
	ci.draw_colored_polygon(PackedVector2Array([c + n * 11.0, c + n.orthogonal() * 4.0, c - n.orthogonal() * 4.0]), INK)
	ci.draw_string(font, c + n * 20.0 + Vector2(-4, 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
	var m := 500.0 if float(tf.s) < 0.25 else (200.0 if float(tf.s) < 0.8 else 100.0)
	var bar := m * float(tf.s)
	var y := r.end.y - 10.0
	ci.draw_line(Vector2(r.position.x + 10, y), Vector2(r.position.x + 10 + bar, y), INK, 2.0)
	for x in [r.position.x + 10, r.position.x + 10 + bar]:
		ci.draw_line(Vector2(x, y - 4), Vector2(x, y + 2), INK, 1.0)
	ci.draw_string(font, Vector2(r.position.x + 14 + bar, y + 4), "%d m" % int(m), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
	if float(sec_zoom(tf)) > 1.01:
		ci.draw_string(font, Vector2(r.position.x + 10, r.position.y + 14), "Zoom ×%s" % ResearchCatalog.num(sec_zoom(tf), 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK_SOFT)


static func sec_zoom(_tf: Dictionary) -> float:
	return float(_tf.get("zoom", 1.0))


## Anlagen, deren Beschriftung sich mit einer näheren überdecken würde (Maßstab abhängig).
static func _crowded_set(tf: Dictionary, sec: Dictionary) -> Dictionary:
	var out := {}
	var items: Array = sec.get("items", [])
	for i in items.size():
		var a := to_screen(tf, Vector2(float(items[i].x), float(items[i].z)))
		for j in items.size():
			if i != j:
				var b := to_screen(tf, Vector2(float(items[j].x), float(items[j].z)))
				if absf(a.x - b.x) < 70.0 and absf(a.y - b.y) < 16.0 and (j < i):
					out[int(items[i].id)] = true
	return out


static func _progress(ci: CanvasItem, r: Rect2, frac: float) -> void:
	ci.draw_rect(r, Color(1, 1, 1, 0.8))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), PENCIL)
	ci.draw_rect(r, INK, false, 0.8)


static func _poly_fill(ci: CanvasItem, tf: Dictionary, pts: Array, fill: Color, edge: Color, w: float) -> void:
	var sp := PackedVector2Array()
	for p in pts:
		sp.append(to_screen(tf, p))
	ci.draw_colored_polygon(sp, fill)
	sp.append(sp[0])
	ci.draw_polyline(sp, edge, w, true)


static func _hatch(ci: CanvasItem, r: Rect2, col: Color, gap: float) -> void:
	var d := -r.size.y
	while d < r.size.x:
		var a := Vector2(r.position.x + maxf(d, 0.0), r.position.y + maxf(-d, 0.0))
		var bx := minf(d + r.size.y, r.size.x)
		ci.draw_line(a, Vector2(r.position.x + bx, r.position.y + (bx - d)), Color(col, 0.8), 1.0, true)
		d += gap


# --- Blatt (auf der Akte: Umschalter, Karte, Baukarten, Legende) -----------------------------------------------

static func draw_sheet(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var yy := y + 8.0
	# Umschalter Flugplatz / Werke
	var maps: Array = sec.get("maps", [])
	var mx := x
	for m in maps:
		var tw := f.font_head.get_string_size(String(m.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 22.0
		var r := Rect2(Vector2(mx, yy), Vector2(tw, 22))
		f.draw_rect(r, OperationsFile.PAPER if bool(m.sel) else OperationsFile.MANILA)
		f.draw_rect(r, OperationsFile.INK if bool(m.sel) else OperationsFile.MANILA_DARK, false, 1.5 if bool(m.sel) else 1.0)
		f.txt(f.font_head, r.position + Vector2(11, 16), String(m.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, OperationsFile.INK)
		var det := {kind = &"lines", title = "Lageplan %s" % m.name, sub = "Enter / A: diese Karte zeigen", lines = []}
		if bool(m.sel):
			var hurt := (sec.items as Array).filter(func(it): return int(it.state) != Structure.State.INTACT).size()
			var fr := (sec.slots as Array).filter(func(sl): return bool(sl.free)).size()
			det.sub = "aufgeschlagen"
			det.lines = ["%d Anlagen, davon %d beschädigt oder zerstört" % [(sec.items as Array).size(), hurt],
				"%d freie Bauplätze (gestrichelt)" % fr, "Bauliste: %d Aufträge" % int(sec.orders),
				"Zoom: + / − bzw. LT / RT, Mausrad · Verschieben: ⇧+Pfeile, rechter Stick, Ziehen"]
			if hurt > 0:
				det.lines[0] = "!" + String(det.lines[0])
		f.spot("karte:%s" % m.key, r, {ui = {map = String(m.key), zoom = 1.0, pan_x = 0.0, pan_y = 0.0}, label = "Karte %s" % m.name,
			hint = "Lageplan %s zeigen" % m.name, detail = det})
		mx += tw + 6.0
	# Zoom-Knöpfe rechts
	var z := float(sec.get("zoom", 1.0))
	var zi := ZOOMS.find(z)
	var zx := x + w
	for pair in [["zoom:ein", "+", ZOOMS[mini(maxi(zi, 0) + 1, ZOOMS.size() - 1)]], ["zoom:aus", "−", ZOOMS[maxi(maxi(zi, 0) - 1, 0)]]]:
		zx -= 26.0
		var br := Rect2(Vector2(zx, yy), Vector2(22, 22))
		f.draw_rect(br, OperationsFile.PAPER)
		f.draw_rect(br, OperationsFile.MANILA_DARK, false, 1.0)
		f.txt(f.font_head, br.position + Vector2(0, 17), String(pair[1]), HORIZONTAL_ALIGNMENT_CENTER, 22, 15, OperationsFile.INK)
		var zu := {zoom = float(pair[2])}
		if float(pair[2]) <= 1.0:
			zu.merge({pan_x = 0.0, pan_y = 0.0})
		f.spot(String(pair[0]), br, {ui = zu,
			label = "Karte vergrößern" if String(pair[0]) == "zoom:ein" else "Karte verkleinern", hint = "%s – auch +/− bzw. LT/RT, Mausrad" % ("Vergrößern" if String(pair[0]) == "zoom:ein" else "Verkleinern")})
	yy += 30.0
	var chips: Array = sec.get("chips", [])
	var ph := clampf(y_max - yy - (72.0 if not chips.is_empty() else 0.0) - 36.0, 180.0, 600.0 if f.flat else 400.0)
	var mr := Rect2(Vector2(x, yy), Vector2(w, ph))
	f.map_rect = mr
	f.map_sec = sec
	register(f, sec, mr)
	yy = mr.end.y + 8.0
	# Legende
	var lx := x
	var items := [["Lager", &"fuel_store"], ["Flak", &"flak_position"], ["Bauplatz", &"slot"], ["Schaden", &"damage"], ["im Bau", &"build"], ["Feuer frei", &"sector"], ["Posten", &"post"]]
	for e in items:
		var sr := Rect2(Vector2(lx, yy + 1), Vector2(14, 10))
		match e[1]:
			&"slot":
				f.draw_dashed_line(sr.position, Vector2(sr.end.x, sr.position.y), PENCIL, 1.2, 2.0)
				f.draw_dashed_line(Vector2(sr.position.x, sr.end.y), sr.end, PENCIL, 1.2, 2.0)
				f.draw_dashed_line(sr.position, Vector2(sr.position.x, sr.end.y), PENCIL, 1.2, 2.0)
				f.draw_dashed_line(Vector2(sr.end.x, sr.position.y), sr.end, PENCIL, 1.2, 2.0)
			&"damage":
				symbol(f, sr, "", ROOF, INK)
				_hatch(f, sr, RED, 3.0)
			&"build":
				_progress(f, Rect2(sr.position + Vector2(0, 3), Vector2(14, 4)), 0.6)
			&"sector":
				f.draw_arc(sr.get_center() + Vector2(0, 6), 8.0, -PI * 0.75, -PI * 0.25, 6, Color(RED, 0.75), 2.0, true)
			&"post":
				f.draw_colored_polygon(PackedVector2Array([sr.position + Vector2(14, 5), sr.position + Vector2(3, 0), sr.position + Vector2(3, 10)]), GREEN)
			_:
				symbol(f, sr, String(e[1]), ROOF, INK)
		f.txt(f.font_type, Vector2(lx + 18, yy + 10), String(e[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.INK_SOFT)
		lx += 18.0 + f.font_type.get_string_size(String(e[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8.0
	yy += 30.0
	# Baukarten
	if not chips.is_empty():
		var cw := (w - 8.0 * (chips.size() - 1)) / chips.size()
		for i in chips.size():
			var ch: Dictionary = chips[i]
			var cr := Rect2(Vector2(x + i * (cw + 8.0), yy), Vector2(cw, 46))
			var held := not f.carry.is_empty() and String(f.carry.get("key", "")) == String(ch.carry)
			f.draw_rect(Rect2(cr.position + Vector2(2, 2), cr.size), Color(0, 0, 0, 0.10))
			f.draw_rect(cr, Color(0.99, 0.98, 0.94) if not held else Color(0.98, 0.92, 0.78))
			f.draw_rect(cr, AMBER if held else PENCIL, false, 2.0 if held else 1.0)
			symbol(f, Rect2(cr.position + Vector2(8, 10), Vector2(26, 26)), String(ch.def_id), ROOF, INK)
			f.txt(f.font_head, cr.position + Vector2(42, 19), String(ch.name), HORIZONTAL_ALIGNMENT_LEFT, cw - 48, 13, OperationsFile.INK)
			f.txt(f.font_type, cr.position + Vector2(42, 37), "%d min · %s t Holz" % [roundi(float(ch.minutes)), ResearchCatalog.num(float(ch.timber), 1)],
				HORIZONTAL_ALIGNMENT_LEFT, cw - 48, 10, OperationsFile.INK_SOFT)
			var free := (sec.slots as Array).filter(func(s): return bool(s.free)).size()
			f.spot("baukarte:%s" % ch.def_id, cr, {carry = ch.carry, label = "Baukarte %s" % ch.name,
				hint = "Baukarte %s – Enter / A nimmt sie in die Hand, dann leuchten die %d freien Bauplätze" % [ch.name, free],
				detail = {kind = &"lines", title = "Baukarte %s" % ch.name, sub = "%d min Bauzeit · %s t Bauholz" % [roundi(float(ch.minutes)), ResearchCatalog.num(float(ch.timber), 1)],
					lines = ["Enter / A: in die Hand nehmen", "dann einen leuchtenden Bauplatz auf der Karte wählen", "Esc / B legt die Karte zurück", "freie Bauplätze auf dieser Karte: %d" % free]}})
		yy += 54.0
	if int(sec.get("orders", 0)) > 0:
		f.txt(f.font_type, Vector2(x, yy + 10), "Bauliste: %d Aufträge%s – Blatt „Bauliste“" % [int(sec.orders), (", %d gesperrt" % int(sec.blocked)) if int(sec.blocked) > 0 else ""],
			HORIZONTAL_ALIGNMENT_LEFT, w, 11, OperationsFile.RED if int(sec.blocked) > 0 else OperationsFile.INK_SOFT)
		yy += 16.0
	return yy
