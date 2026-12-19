class_name KneeMap
extends Control
## M4.3 (Feedback K4, PO-Antwort): kleine Kniekarte im Flug – eine Papierkarte auf dem Knie.
## Zeigt, was der Pilot vor dem Start eingezeichnet hätte: eigener Flugplatz, Gelände (Schummerung),
## Straßen, Flüsse, bekannte Ziele aus dem Wissen der eigenen Nation (IntelService, mit Alter, verblassend),
## eigene Anlagen und die Schwerpunkte des Einsatzleiters. KEINE eigene Position – man muss sich am
## Gelände orientieren. Nur im Arcade-Flug darf die Lobby-Option MatchRules.knee_map_position die
## eigene Position zusätzlich zeigen (Einstellung „Kniekarte: eigene Position“, Standard aus).
## Papier-Optik, halbtransparent; Taste O (frei belegbar) bzw. Pad B halten + Y (GroundHud).
## Daten (view_rect, entries, …) sind von der Zeichnung getrennt und headless prüfbar.

const W := 440.0
const H := 336.0
const PAD := 10.0
const HEAD_H := 26.0
const MIN_EXTENT_M := 6000.0
const PAPER := Color(0.87, 0.81, 0.64, 0.86)
const PAPER_EDGE := Color(0.42, 0.31, 0.18, 0.95)
const INK := Color(0.24, 0.17, 0.10)
const RED_INK := Color(0.66, 0.14, 0.10)
const BLUE_INK := Color(0.16, 0.30, 0.55)
const FADE_S := 1800.0
const FADE_MIN := 0.35

var nation_id: int = Nations.BLUE
var view: NationView = null
var terrain: TerrainData = null
## Nur für die optionale Positionsanzeige (Arcade + Lobby-Option).
var aircraft: Node3D = null
var now_s := 0.0

var _land: Control
var _roads: Array = []       # [[Vector2 a, Vector2 b, Art], …] (Sim x/z)
var _roads_for: TerrainData = null


func _init() -> void:
	name = "KneeMap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(W, H)
	size = Vector2(W, H)
	visible = false
	_land = Control.new()
	_land.name = "Land"
	_land.position = Vector2(PAD, HEAD_H)
	_land.size = Vector2(W - 2.0 * PAD, H - HEAD_H - PAD)
	_land.clip_contents = true
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_land.draw.connect(_draw_land)
	add_child(_land)


# --- Daten ----------------------------------------------------------------------------------------

## Eigener Flugplatz aus dem Gelände: {name, center: Vector3, length, width, nation} (leer ohne Gelände).
static func airfield_of(td: TerrainData, nation: int) -> Dictionary:
	if td == null:
		return {}
	for a in td.airfields:
		if int(a.get("nation", -1)) == nation:
			return a
	return td.airfields[0] if not td.airfields.is_empty() else {}


## Kartenzeichen, die die Kniekarte zeigen darf: [{kind: &"airfield"|&"enemy"|&"own", pos: Vector3,
## name, age_s, type}]. Feinde nur aus dem Wissen der eigenen Nation (Intel), nie aus der Welt.
func entries() -> Array:
	var out: Array = []
	var af := airfield_of(terrain, nation_id)
	if not af.is_empty():
		out.append({kind = &"airfield", pos = af.center, name = String(af.get("name", "Eigener Platz")), age_s = 0.0, type = &"airfield"})
	if view == null:
		return out
	var ne := view.own()
	if ne != null:
		for s in ne.structures:
			out.append({kind = &"own", pos = s.position, name = s.def.display_name if s.def != null else "", age_s = 0.0,
				type = s.def.id if s.def != null else &""})
	for r in view.enemy_known():
		out.append({kind = &"enemy", pos = r.position, name = Knowledge.target_name(r), age_s = r.age_s(now_s), type = r.type})
	return out


## Schwerpunkt-Markierungen des Einsatzleiters: [{pos: Vector3, slot: int}].
func focus_marks() -> Array:
	var out: Array = []
	if RoleDesk.current == null or view == null:
		return out
	var d: RoleDesk.NationDesk = RoleDesk.current.desk(view.nation_id)
	for i in d.focus.size():
		var f: Dictionary = d.focus[i]
		if not f.is_empty() and f.has("pos"):
			out.append({pos = f.pos, slot = i})
	return out


## Die eigene Position erscheint nur im Arcade-Flug UND wenn die Lobby es erlaubt.
func shows_own_position() -> bool:
	return MatchRules.knee_map_position and aircraft != null and HudContacts.arcade(aircraft)


## Ausschnitt (Sim x/z), der Platz, bekannte Ziele und Schwerpunkte einschließt – mindestens 6 km breit,
## im Seitenverhältnis des Kartenfensters, höchstens das ganze Gelände.
func view_rect() -> Rect2:
	var pts: Array[Vector2] = []
	for e in entries():
		if e.kind != &"own":
			pts.append(Vector2(e.pos.x, e.pos.z))
	for f in focus_marks():
		pts.append(Vector2(f.pos.x, f.pos.z))
	if pts.is_empty():
		pts.append(Vector2.ZERO)
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var c := (lo + hi) * 0.5
	var asp := (W - 2.0 * PAD) / (H - HEAD_H - PAD)
	var w := maxf((hi.x - lo.x) * 1.25, MIN_EXTENT_M)
	var h := maxf((hi.y - lo.y) * 1.25, MIN_EXTENT_M / asp)
	if w / h < asp:
		w = h * asp
	else:
		h = w / asp
	var world := terrain.size_m if terrain != null else 40000.0
	if w > world:
		w = world
		h = w / asp
	var r := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	# im Gelände halten
	r.position.x = clampf(r.position.x, -world * 0.5, world * 0.5 - r.size.x)
	r.position.y = clampf(r.position.y, -world * 0.5, world * 0.5 - r.size.y)
	return r


static func fade_for(age_s: float) -> float:
	return lerpf(1.0, FADE_MIN, clampf(age_s / FADE_S, 0.0, 1.0))


## Rasterweite für Gitter und Maßstab (m): 1, 2, 5 km …
static func grid_step(extent_m: float) -> float:
	var raw := extent_m / 6.0
	for s in [500.0, 1000.0, 2000.0, 5000.0, 10000.0]:
		if raw <= s:
			return s
	return 10000.0


func _build_roads() -> void:
	if terrain == _roads_for:
		return
	_roads_for = terrain
	_roads.clear()
	if terrain == null or terrain.roads.is_empty():
		return
	var nodes: PackedVector3Array = terrain.roads.get("nodes", PackedVector3Array())
	for e in terrain.roads.get("edges", []):
		var a: Vector3 = nodes[int(e.a)]
		var b: Vector3 = nodes[int(e.b)]
		_roads.append([Vector2(a.x, a.z), Vector2(b.x, b.z), int(e.get("kind", 0))])


# --- Bild -----------------------------------------------------------------------------------------

func _process(_dt: float) -> void:
	if visible:
		now_s = SimClock.now_s()
		queue_redraw()
		_land.queue_redraw()


func _draw() -> void:
	# Papier: halbtransparent, Rand und leichte Alterung
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	draw_rect(Rect2(Vector2.ZERO, size), PAPER_EDGE, false, 2.0)
	draw_rect(Rect2(Vector2(PAD - 1, HEAD_H - 1), _land.size + Vector2(2, 2)), Color(PAPER_EDGE, 0.8), false, 1.0)
	var f := get_theme_default_font()
	draw_string(f, Vector2(PAD, 18), "KNIEKARTE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	var sub := "Stand: eigenes Wissen"
	if shows_own_position():
		sub += " · eigene Position (Arcade)"
	draw_string(f, Vector2(PAD, 18), sub, HORIZONTAL_ALIGNMENT_RIGHT, W - 2.0 * PAD, 11, Color(INK, 0.8))


func _w2m(p: Vector2, r: Rect2) -> Vector2:
	return (p - r.position) / r.size * _land.size


func _draw_land() -> void:
	var r := view_rect()
	var f := get_theme_default_font()
	var sz := _land.size
	# Gelände: Schummerung aus der Strategiekarte, sepia getönt
	var relief := MapRelief.texture()
	_land.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.88, 0.82, 0.65, 0.9))
	if relief != null:
		var wr := MapRelief.world_rect()
		var tex_size := relief.get_size()
		var u0 := (r.position - wr.position) / wr.size * tex_size
		var us := r.size / wr.size * tex_size
		_land.draw_texture_rect_region(relief, Rect2(Vector2.ZERO, sz), Rect2(u0, us), Color(1.0, 0.93, 0.75, 0.5))
	# Gitter
	var step := grid_step(r.size.x)
	var gx := ceilf(r.position.x / step) * step
	while gx < r.end.x:
		var x := _w2m(Vector2(gx, 0), r).x
		_land.draw_line(Vector2(x, 0), Vector2(x, sz.y), Color(INK, 0.16), 1.0)
		gx += step
	var gz := ceilf(r.position.y / step) * step
	while gz < r.end.y:
		var y := _w2m(Vector2(0, gz), r).y
		_land.draw_line(Vector2(0, y), Vector2(sz.x, y), Color(INK, 0.16), 1.0)
		gz += step
	# Flüsse
	if terrain != null:
		for c in terrain.waters:
			var pts: PackedVector2Array = c.pts
			var wd := 3.0 if int(c.get("kind", 0)) == RiverNet.KIND_RIVER else 1.4
			var line := PackedVector2Array()
			for p in pts:
				if r.grow(600.0).has_point(p):
					line.append(_w2m(p, r))
				elif line.size() > 1:
					_land.draw_polyline(line, Color(0.22, 0.40, 0.62, 0.9), wd, true)
					line = PackedVector2Array()
				else:
					line = PackedVector2Array()
			if line.size() > 1:
				_land.draw_polyline(line, Color(0.22, 0.40, 0.62, 0.9), wd, true)
	# Straßen
	_build_roads()
	var rg := r.grow(300.0)
	for e in _roads:
		if rg.has_point(e[0]) or rg.has_point(e[1]):
			var col := Color(0.40, 0.25, 0.12, 0.9) if int(e[2]) != RoadNet.EdgeKind.TRACK else Color(0.40, 0.25, 0.12, 0.55)
			_land.draw_line(_w2m(e[0], r), _w2m(e[1], r), col, 1.8 if int(e[2]) != RoadNet.EdgeKind.TRACK else 1.0, true)
	# Zeichen (Beschriftungen überlappungsfrei: bei Gedränge nur die erste)
	var placed: Array[Rect2] = []
	for e in entries():
		var p := _w2m(Vector2(e.pos.x, e.pos.z), r)
		if not Rect2(Vector2.ZERO, sz).grow(8.0).has_point(p):
			continue
		match e.kind:
			&"own":
				_land.draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), Color(BLUE_INK, 0.85))
			&"airfield":
				_land.draw_line(p + Vector2(0, -9), p + Vector2(0, 9), BLUE_INK, 3.0)
				_land.draw_line(p + Vector2(-6, 0), p + Vector2(6, 0), BLUE_INK, 2.0)
				_land.draw_arc(p, 12.0, 0.0, TAU, 20, BLUE_INK, 1.5, true)
				_land.draw_string(f, p + Vector2(15, 4), String(e.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, BLUE_INK)
			&"enemy":
				var a := fade_for(float(e.age_s))
				var d := PackedVector2Array([p + Vector2(0, -7), p + Vector2(7, 0), p + Vector2(0, 7), p + Vector2(-7, 0)])
				_land.draw_colored_polygon(d, Color(RED_INK, 0.85 * a))
				_land.draw_polyline(PackedVector2Array([d[0], d[1], d[2], d[3], d[0]]), Color(INK, a), 1.0, true)
				var label: String = e.name
				if float(e.age_s) > 60.0:
					label += " (vor %d min)" % int(float(e.age_s) / 60.0)
				var lw := minf(f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x, 170.0)
				var lr := Rect2(p + Vector2(10, -8), Vector2(lw, 13))
				var free := true
				for q in placed:
					if q.intersects(lr):
						free = false
				if free:
					placed.append(lr)
					_land.draw_string(f, p + Vector2(10, 4), label, HORIZONTAL_ALIGNMENT_LEFT, 170.0, 11, Color(RED_INK, a))
	# Schwerpunkte
	for fm in focus_marks():
		var p := _w2m(Vector2(fm.pos.x, fm.pos.z), r)
		_land.draw_arc(p, 14.0, 0.0, TAU, 28, Color(0.75, 0.45, 0.05), 2.5, true)
		_land.draw_string(f, p + Vector2(-5, -18), "S%d" % (int(fm.slot) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.32, 0.02))
	# Eigene Position: nur wenn erlaubt (Arcade + Lobby-Option)
	if shows_own_position():
		var ap := aircraft.global_position
		var p := _w2m(Vector2(ap.x, ap.z), r)
		var fwd := -aircraft.global_transform.basis.z
		var dir := Vector2(fwd.x, fwd.z).normalized()
		var n := Vector2(-dir.y, dir.x)
		_land.draw_colored_polygon(PackedVector2Array([p + dir * 9.0, p - dir * 6.0 + n * 5.0, p - dir * 6.0 - n * 5.0]), Color(0.1, 0.2, 0.7, 0.95))
	# Nordpfeil und Maßstab
	_land.draw_line(Vector2(sz.x - 20, 34), Vector2(sz.x - 20, 10), INK, 2.0)
	_land.draw_colored_polygon(PackedVector2Array([Vector2(sz.x - 20, 6), Vector2(sz.x - 26, 18), Vector2(sz.x - 14, 18)]), INK)
	_land.draw_string(f, Vector2(sz.x - 26, 48), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
	var km_px := step / r.size.x * sz.x
	var by := sz.y - 10.0
	_land.draw_line(Vector2(10, by), Vector2(10 + km_px, by), INK, 3.0)
	_land.draw_string(f, Vector2(14 + km_px, by + 4), "%s km" % String.num(step / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
