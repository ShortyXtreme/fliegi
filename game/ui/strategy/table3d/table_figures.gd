class_name TableFigures
extends Node3D
## Planungstisch 3D: Figuren auf der Papierkarte. figures_for() liefert reine Daten (headless prüfbar) – ausschließlich
## aus NationView: eigene Anlagen, eigene Kolonnen, eigener Platz, Schwerpunkte (RoleDesk) und NUR entdeckte
## Feindobjekte (Intel) bzw. Feindverbände (Plots). Keine unentdeckten Feindobjekte.
## Darstellung: je Figurenart ein MultiMeshInstance3D (Farbe je Instanz) → wenige Draw-Calls; Beschriftungen als wenige
## Label3D (Zahl-Täfelchen der Feindverbände, „veraltet“-Zettel, Auswahl). Freund = quadratischer Sockel, Blau;
## Feind = runder Sockel, Rot; altes Wissen verblasst zur Holzfarbe. Bewegung: Figur hebt an, gleitet, setzt ab –
## als schöbe sie ein Plotter; neue Figuren werden nacheinander von oben gesetzt.

## Ab diesem Alter steckt ein „veraltet“-Zettel neben der Feindfigur.
const STALE_S := 600.0
const FADE_S := 1800.0
const FADE_MIN := 0.3
## M4.9 (Teil B Punkt 6): so lange steckt an einem frisch gesteckten Feindziel die rote Stecknadel …
const FRESH_S := 120.0
## … und so lange steht der Melder (KI) daneben, der es eben gesteckt hat.
const MELDER_S := 20.0
const PIN_COLOR := Color(0.85, 0.08, 0.06)
const MELDER_COLOR := Color(0.36, 0.42, 0.33)
## Sockelmaß (m) – auf der 1,17-m-Karte ≈ 750 m Gelände.
const BASE := 0.026
const MIN_GAP := 0.03
const LIFT := 0.016
const OWN_COLOR := Color(0.20, 0.34, 0.62)
const ENEMY_COLOR := Color(0.68, 0.15, 0.11)
const WOOD_FADED := Color(0.56, 0.48, 0.37)
const FLAG_COLORS := [Color(0.92, 0.72, 0.12), Color(0.95, 0.50, 0.10)]
const KINDS: Array[StringName] = [&"base_sq", &"base_rd", &"factory", &"store", &"hangar", &"flak", &"bridge",
	&"building", &"convoy", &"squadron", &"raid", &"arrow", &"flag_pin", &"flag", &"airfield", &"string", &"slip",
	&"pin", &"melder"]
const FACTORY_TYPES: Array[StringName] = [&"ammo_factory", &"aircraft_factory", &"refinery", &"sawmill",
	&"lumber_camp", &"oil_field", &"institute"]
const STORE_TYPES: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard", &"depot",
	&"reserve_store", &"decoy"]
const HANGAR_TYPES: Array[StringName] = [&"hangar", &"revetment"]
const BRIDGE_TYPES: Array[StringName] = [&"creek_bridge", &"river_bridge", &"makeshift_bridge"]
const FLAK_TYPES: Array[StringName] = [&"flak_position"]

## Tisch, auf dem die Figuren stehen (Weltpunkt → Tischpunkt).
var desk: Node = null
var slide_s := 0.55
var figures: Array = []
var _state := {}         # key -> {cur, from, to, t, dur, delay, yaw}
var _mm := {}            # kind -> MultiMeshInstance3D
var _labels := {}        # key -> Label3D
var _label_pool: Array[Label3D] = []
var _ring: MeshInstance3D
var selected_key := ""
var _mat: StandardMaterial3D
var _spawn_index := 0


# --- Daten ------------------------------------------------------------------------------------------

static func kind_for_type(type: StringName, target_kind := DamageEvent.TargetKind.STRUCTURE) -> StringName:
	if target_kind == DamageEvent.TargetKind.TRUCK or target_kind == DamageEvent.TargetKind.VEHICLE or type == &"truck":
		return &"convoy"
	if target_kind == DamageEvent.TargetKind.AIRCRAFT or target_kind == DamageEvent.TargetKind.PARKED_AIRCRAFT:
		return &"squadron"
	if target_kind == DamageEvent.TargetKind.FLAK or FLAK_TYPES.has(type):
		return &"flak"
	if target_kind == DamageEvent.TargetKind.BRIDGE or BRIDGE_TYPES.has(type):
		return &"bridge"
	if FACTORY_TYPES.has(type):
		return &"factory"
	if STORE_TYPES.has(type):
		return &"store"
	if HANGAR_TYPES.has(type):
		return &"hangar"
	return &"building"


static func fade_for(age_s: float) -> float:
	return lerpf(1.0, FADE_MIN, clampf(age_s / FADE_S, 0.0, 1.0))


## Figuren, die der Tisch zeigen darf: [{key, kind, own, pos (Welt), id, name, age_s, fade, stale, state, info,
## count_text, heading_deg, slot, plot_id}]. Feinde NUR aus dem Intel der eigenen Nation.
static func figures_for(view: NationView, now_s: float, access: int = MapAccess.Access.PLAN) -> Array:
	var out: Array = []
	if view == null or not MapAccess.can_view_map(access):
		return out
	var af := KneeMap.airfield_of(MapRelief.terrain(), view.nation_id)
	if not af.is_empty() and int(af.get("nation", view.nation_id)) == view.nation_id:
		out.append({key = "a", kind = &"airfield", own = true, pos = af.center, id = 0, name = String(af.get("name", "Eigener Platz")),
			age_s = 0.0, fade = 1.0, stale = false, state = 0, info = "Eigener Flugplatz"})
	var ne := view.own()
	if ne != null:
		for s in ne.structures:
			var type: StringName = s.def.id if s.def != null else &""
			var b: StringName = ne.bottleneck(s.id)
			out.append({key = "s%d" % s.id, kind = kind_for_type(type), own = true, pos = s.position, id = s.id,
				name = s.def.display_name if s.def != null else "Anlage", age_s = 0.0, fade = 1.0, stale = false,
				state = int(s.state), info = "Eigene Anlage – %s" % Bottleneck.text(b)})
	var enemies: Array = view.enemy_known()
	if ReconPins.current != null:
		enemies = ReconPins.current.filter_records(view.nation_id, enemies)   # nur was die Aufklärung gesteckt hat
	var pins := ReconPins.current
	var melder_at := -1.0
	var melder_pos := Vector3.INF
	var melder_id := 0
	for r in enemies:
		var fresh := false
		if pins != null and pins.active and r.source != IntelService.Source.START:
			var at := pins.pinned_at(view.nation_id, r.entity_id)
			fresh = at >= 0.0 and now_s - at < FRESH_S
			if at >= 0.0 and now_s - at < MELDER_S and at >= melder_at and pins.pinned_by_melder(view.nation_id, r.entity_id):
				melder_at = at
				melder_pos = r.position
				melder_id = r.entity_id
		var age: float = r.age_s(now_s)
		var info := "Feindziel – gesehen vor %d min" % int(age / 60.0) if age >= 60.0 else "Feindziel – eben gemeldet"
		if r.state >= 0:
			info += " · Zustand %s" % ["unversehrt", "beschädigt", "zerstört"][clampi(r.state, 0, 2)]
		out.append({key = "e%d" % r.entity_id, kind = kind_for_type(r.type, r.kind), own = false, pos = r.position,
			id = r.entity_id, name = Knowledge.target_name(r), age_s = age, fade = fade_for(age), stale = age >= STALE_S,
			state = r.state, info = info, fresh = fresh})
	if melder_id != 0:
		out.append({key = "m%d" % melder_id, kind = &"melder", own = true, pos = melder_pos, id = 0, name = "Melder",
			age_s = 0.0, fade = 1.0, stale = false, state = 0, info = "Melder – steckt eine neue Meldung"})
	var cs := ConvoyService.current
	if cs != null:
		for c in cs.convoys(view.nation_id):
			if c.state == Convoy.State.IDLE or c.state == Convoy.State.LOST or c.trucks.is_empty():
				continue
			var eta := cs.eta(c.id) / 60.0
			out.append({key = "c%d" % c.id, kind = &"convoy", own = true, pos = c.trucks[0].position, id = 0, convoy_id = c.id,
				name = "Kolonne %d" % c.number, age_s = 0.0, fade = 1.0, stale = false, state = 0,
				info = "Eigene Kolonne – Ankunft in %d min%s" % [ceili(eta), " · hält" if c.state == Convoy.State.HALT else ""]})
	for p in view.plots():
		var age := p.age_s(now_s)
		out.append({key = "p%d" % p.id, kind = &"raid", own = false, pos = p.position, id = 0, plot_id = p.id,
			name = "Feindverband %s" % p.count_text(), count_text = p.count_text(), heading_deg = p.heading_deg,
			age_s = age, fade = fade_for(age * 8.0), stale = age >= 120.0, state = -1,
			info = "Feind in der Luft · Höhe %s%s · Kurs %03d° · Meldung vor %d s" % [Plot.ALT_BAND_NAMES[p.alt_band],
				" · kreist" if p.circling else "", posmod(roundi(p.heading_deg), 360), int(age)]})
	if RoleDesk.current != null:
		var d: RoleDesk.NationDesk = RoleDesk.current.desk(view.nation_id)
		for i in d.focus.size():
			var f: Dictionary = d.focus[i]
			if not f.is_empty() and f.has("pos"):
				out.append({key = "f%d" % i, kind = &"flag", own = true, pos = f.pos, id = int(f.get("target_id", 0)), slot = i,
					name = "Schwerpunkt %d" % (i + 1), age_s = 0.0, fade = 1.0, stale = false, state = 0,
					info = "Schwerpunkt %d des Einsatzleiters" % (i + 1)})
	return out


## Feind-Schlüssel der Figuren (Tests: keine unentdeckten Feindobjekte).
static func enemy_ids(figs: Array) -> Array:
	var out := []
	for f in figs:
		if not f.own and String(f.key).begins_with("e"):
			out.append(int(f.id))
	out.sort()
	return out


# --- Darstellung ----------------------------------------------------------------------------------------

func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 0.62
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED     # Dächer/Pfeile aus Einzeldreiecken
	for k in KINDS:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + String(k)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = TableMeshes.figure(k)
		mmi.multimesh = mm
		mmi.material_override = _mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_mm[k] = mmi
	_ring = MeshInstance3D.new()
	_ring.name = "SelectRing"
	var tm := TorusMesh.new()
	tm.inner_radius = BASE * 0.72
	tm.outer_radius = BASE * 0.86
	tm.rings = 24
	tm.ring_segments = 8
	_ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.85, 0.25)
	rm.emission_enabled = true
	rm.emission = Color(1.0, 0.75, 0.2)
	rm.emission_energy_multiplier = 0.8
	_ring.material_override = rm
	_ring.visible = false
	add_child(_ring)


func set_style(st: Dictionary) -> void:
	slide_s = float(st.get("slide_s", 0.55))
	if _mat != null:
		_mat.roughness = float(st.get("figure_roughness", 0.62))
		_mat.metallic = float(st.get("figure_metallic", 0.0))


## Neue Daten übernehmen (Ziele der Animation setzen).
## M4.7 (Feedback M4.6 L22 „warum springen die Figuren für die Raffinerie“): Gebäude/Anlagen stehen fest – sie
## weichen nur einander aus (unabhängig von Kolonnen und Verbänden); nur Kolonnen und Feindverbände weichen aus.
## Angehoben („Plotter schiebt“) wird eine Figur nur bei echtem Ortswechsel, nicht beim Ausweichen.
func set_figures(figs: Array) -> void:
	figures = figs
	var seen := {}
	var raw: Array = []
	for f in figs:
		raw.append(desk.map_to_local(f.pos) if desk != null else Vector3(f.pos.x, 0, f.pos.z) * 0.0001)
	var placed := declutter(raw, figs)
	for i in figs.size():
		var f: Dictionary = figs[i]
		var key: String = f.key
		seen[key] = true
		var to: Vector3 = placed[i]
		if not _state.has(key) and f.kind == &"melder":
			# tritt vom Tischrand an die neue Nadel heran (läuft, hebt nicht ab)
			var edge := to + Vector3(0, 0, MELDER_WALK)
			_state[key] = {cur = edge, from = edge, to = to, t = 0.0, dur = slide_s * 3.0, delay = 0.0, raw = raw[i], lift = false}
		elif not _state.has(key):
			# neu: von oben gesetzt, nacheinander
			_state[key] = {cur = to + Vector3(0, 0.08, 0), from = to + Vector3(0, 0.08, 0), to = to, t = 0.0, dur = slide_s,
				delay = minf(_spawn_index * 0.035, 1.2), raw = raw[i], lift = true}
			_spawn_index += 1
		else:
			var s: Dictionary = _state[key]
			if (s.to as Vector3).distance_to(to) > 0.002:
				var moved: bool = (s.get("raw", raw[i]) as Vector3).distance_to(raw[i]) > MOVE_LIFT
				s.from = s.cur
				s.to = to
				s.t = 0.0
				s.dur = slide_s if moved else slide_s * 0.6
				s.delay = 0.0
				s.lift = moved
			s.raw = raw[i]
	for k in _state.keys():
		if not seen.has(k):
			_state.erase(k)
	_spawn_index = 0


## Ab dieser Ortsänderung (Tisch-m) gilt eine Bewegung als echter Ortswechsel (Figur hebt an).
const MOVE_LIFT := 0.004
## Laufweg des Melders vom Tischrand her (Tisch-m).
const MELDER_WALK := 0.22


## Figur bewegt sich in der Welt (weicht aus): Kolonnen und Feindverbände. Alles andere steht fest.
static func is_mobile(f: Dictionary) -> bool:
	return f.kind == &"convoy" or f.kind == &"raid" or f.kind == &"melder"


## Überlappende Figuren auseinanderrücken (wie ein Plotter sie nebeneinanderstellt). pts = Tischpunkte (roh).
## 1. Feste Figuren (Anlagen, Feindziele) rücken nur untereinander – ihr Platz hängt nicht von Kolonnen/Verbänden
##    ab und bleibt gleich, solange sich die festen Figuren nicht ändern. Platz und Fähnchen rücken nie.
## 2. Kolonnen und Verbände weichen den festen Figuren und einander aus.
static func declutter(pts_in: Array, figs: Array) -> Array:
	var pts: Array = pts_in.duplicate()
	var fixed := func(i: int) -> bool: return figs[i].kind == &"flag" or figs[i].kind == &"airfield"
	var statics: Array[int] = []
	var mobiles: Array[int] = []
	for i in figs.size():
		if is_mobile(figs[i]):
			mobiles.append(i)
		else:
			statics.append(i)
	for it in 12:
		for i in statics:
			if fixed.call(i):
				continue
			for j in statics:
				if i == j or figs[j].kind == &"airfield":
					continue
				pts[i] = _push(pts[i], pts[j], i)
	for it in 12:
		for i in mobiles:
			for j in figs.size():
				if i == j or figs[j].kind == &"airfield":
					continue
				if is_mobile(figs[j]) and j > i:
					continue                   # Verband/Kolonne gegeneinander: nur der spätere weicht (stabil)
				pts[i] = _push(pts[i], pts[j], i, 1.0 if not is_mobile(figs[j]) else 0.55)
	return pts


static func _push(a: Vector3, b: Vector3, i: int, k := 0.55) -> Vector3:
	var d: Vector3 = a - b
	d.y = 0.0
	var l := d.length()
	if l >= MIN_GAP:
		return a
	var dir := d / l if l > 0.0001 else Vector3(cos(i * 2.4), 0, sin(i * 2.4))
	return a + dir * (MIN_GAP - l) * k


func local_position(key: String) -> Vector3:
	if _state.has(key):
		return _state[key].to
	return Vector3.INF


func select(key: String) -> void:
	selected_key = key


func _process(dt: float) -> void:
	if desk == null:
		return
	var moving := false
	for k in _state:
		var s: Dictionary = _state[k]
		if s.delay > 0.0:
			s.delay -= dt
			moving = true
			continue
		if s.t < 1.0:
			s.t = minf(1.0, s.t + dt / maxf(s.dur, 0.01))
			var tt: float = s.t
			var e: float = tt * tt * (3.0 - 2.0 * tt)
			var p: Vector3 = (s.from as Vector3).lerp(s.to, e)
			var dropping: bool = (s.from as Vector3).y > (s.to as Vector3).y + 0.01
			if not dropping and bool(s.get("lift", true)):
				p.y += sin(PI * s.t) * LIFT
			s.cur = p
			moving = true
	# offen: jedes Bild (Fähnchen wehen, Auswahlring pulsiert); zu: nur solange sich etwas bewegt
	var open: bool = desk.get("is_open") == true
	if moving or open:
		_rebuild()


func _rebuild() -> void:
	var buckets := {}
	for k in KINDS:
		buckets[k] = []
	var used_labels := {}
	var t := float(Time.get_ticks_msec()) / 1000.0
	for f in figures:
		var key: String = f.key
		if not _state.has(key):
			continue
		var s: Dictionary = _state[key]
		var p: Vector3 = s.cur
		var hidden: bool = s.delay > 0.0
		if hidden:
			continue
		var col := _color(f)
		var kind: StringName = f.kind
		var basis := Basis()
		var st := int(f.get("state", 0))
		if kind != &"flag" and kind != &"raid" and kind != &"airfield" and kind != &"melder":
			if st == Structure.State.DESTROYED:
				basis = Basis(Vector3(0, 0, 1), deg_to_rad(80.0))      # umgeworfen
			elif st == Structure.State.DAMAGED:
				basis = Basis(Vector3(0, 0, 1), deg_to_rad(14.0))      # schief
		if kind == &"flag":
			buckets[&"flag_pin"].append([Transform3D(Basis(), p), Color(0.75, 0.75, 0.72)])
			buckets[&"flag"].append([Transform3D(Basis(Vector3.UP, sin(t * 1.3 + p.x * 40.0) * 0.12), p), FLAG_COLORS[int(f.get("slot", 0)) % 2]])
			_label(used_labels, key + "_t", "S%d" % (int(f.get("slot", 0)) + 1), p + Vector3(0.012, 0.06, 0), 34, Color(0.25, 0.15, 0.02))
			_add_string(buckets, p)
			continue
		if kind == &"melder":
			buckets[&"melder"].append([Transform3D(Basis(), p), MELDER_COLOR])
			continue
		if bool(f.get("fresh", false)):
			buckets[&"pin"].append([Transform3D(Basis(Vector3(0, 0, 1), -0.25), p + Vector3(-0.017, 0.0, 0.010)), PIN_COLOR])
		var base_kind := &"base_sq" if f.own else &"base_rd"
		if kind != &"airfield":
			buckets[base_kind].append([Transform3D(Basis(), p), _base_color(f)])
		if kind == &"raid":
			var yaw := -deg_to_rad(float(f.get("heading_deg", 0.0)))
			buckets[&"raid"].append([Transform3D(Basis(), p), col])
			var dir := Vector3(sin(deg_to_rad(float(f.heading_deg))), 0, -cos(deg_to_rad(float(f.heading_deg))))
			buckets[&"arrow"].append([Transform3D(Basis(Vector3.UP, yaw), p + dir * 0.03), col])
			_label(used_labels, key, plate_text(String(f.get("count_text", "?"))), p + Vector3(0, 0.0236, 0.0029), 34, Color(0.96, 0.94, 0.86), false, -0.61)
		else:
			buckets[kind].append([Transform3D(basis, p), col])
		if bool(f.get("stale", false)):
			buckets[&"slip"].append([Transform3D(Basis(Vector3.UP, 0.18), p + Vector3(0.02, 0.0008, 0.014)), Color(0.96, 0.94, 0.88)])
			_label(used_labels, key + "_alt", "veraltet", p + Vector3(0.02, 0.0016, 0.014), 30, Color(0.6, 0.1, 0.08), true, 0.0, 0.18)
	for k in KINDS:
		var mm: MultiMesh = (_mm[k] as MultiMeshInstance3D).multimesh
		var arr: Array = buckets[k]
		if mm.instance_count != arr.size():
			mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i][0])
			mm.set_instance_color(i, arr[i][1])
	for k in _labels.keys():
		if not used_labels.has(k):
			var l: Label3D = _labels[k]
			l.visible = false
			_label_pool.append(l)
			_labels.erase(k)
	if selected_key != "" and _state.has(selected_key):
		_ring.visible = true
		_ring.position = (_state[selected_key].cur as Vector3) + Vector3(0, 0.002, 0)
		var sc := 1.0 + 0.08 * sin(t * 5.0)
		_ring.scale = Vector3(sc, 1.0, sc)
	else:
		_ring.visible = false


var _string_from := Vector3.INF


## Schnur vom eigenen Platz zum Schwerpunkt-Fähnchen (wie auf der Lagekarte gespannt).
func _add_string(buckets: Dictionary, flag_pos: Vector3) -> void:
	if not _state.has("a"):
		return
	var a: Vector3 = (_state["a"].cur as Vector3) + Vector3(0, 0.012, 0)
	var b := flag_pos + Vector3(0, 0.04, 0)
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var z := d / l
	var x := Vector3.UP.cross(z).normalized()
	if x.length() < 0.5:
		x = Vector3.RIGHT
	var y := z.cross(x)
	var basis := Basis(x, y, z * l)
	buckets[&"string"].append([Transform3D(basis, a), Color(0.70, 0.10, 0.08)])


## Zahl-Täfelchen: nur die Zahl („6–9“), das Wort „Maschinen“ steht im Kärtchen.
static func plate_text(count_text: String) -> String:
	return count_text.replace(" Maschinen", "").replace(" Maschine", "")


func _label(used: Dictionary, key: String, text: String, pos: Vector3, size: int, col: Color, flat := false, tilt := 0.0, yaw := 0.0) -> void:
	used[key] = true
	var l: Label3D = _labels.get(key)
	if l == null:
		l = _label_pool.pop_back() if not _label_pool.is_empty() else null
		if l == null:
			l = Label3D.new()
			l.pixel_size = 0.00025
			l.shaded = false
			l.double_sided = true
			l.outline_size = 0
			l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
			l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			add_child(l)
		_labels[key] = l
	l.visible = true
	l.text = text
	l.font_size = size
	l.modulate = col
	l.position = pos
	l.rotation = Vector3(-PI * 0.5 if flat else (tilt if tilt != 0.0 else -PI * 0.3), yaw, 0.0)


func _color(f: Dictionary) -> Color:
	var c: Color = OWN_COLOR if f.own else ENEMY_COLOR
	if f.kind == &"airfield":
		c = OWN_COLOR.darkened(0.2)
	return c.lerp(WOOD_FADED, clampf((1.0 - float(f.fade)) / (1.0 - FADE_MIN), 0.0, 1.0) * 0.85)


func _base_color(f: Dictionary) -> Color:
	var c: Color = OWN_COLOR.darkened(0.35) if f.own else ENEMY_COLOR.darkened(0.3)
	return c.lerp(WOOD_FADED.darkened(0.2), clampf((1.0 - float(f.fade)) / (1.0 - FADE_MIN), 0.0, 1.0) * 0.85)


## Anzahl gezeichneter Figuren je Art (Tests/Leistung).
func instance_counts() -> Dictionary:
	var out := {}
	for k in _mm:
		out[k] = ((_mm[k] as MultiMeshInstance3D).multimesh).instance_count
	return out
