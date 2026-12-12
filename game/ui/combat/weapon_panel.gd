class_name WeaponPanel
extends Control
## Rechts unten: Schadensskizze (Draufsicht, Zonen nach DamageModel.Zone eingefärbt)
## und Munitionszähler je Waffengruppe, mit Überhitzung/Ladehemmung, wenn aktiv.
## Schadensmodell P8 (§4.8, PO: Arcade mehr Rückmeldung): im Arcade-Modus Skizze mit den
## Bauteilen (Flügel Wurzel/außen/Spitze, Ruder, Leitwerkshälften; abgetrennte Teile nur als
## roter Umriss) und Systemlampen (Motor, Kühler, Öl, Tank, Brand, Seil, Fahrwerk, Waffe).
## Realistisch: Zonen-Skizze wie bisher, Lampen nur Motor/Kühler/Öl/Fahrwerk (Instrumente).

const W := 330.0
const H := 150.0
const PAD := 14.0
const FLASH_TIME := 0.9

var data := {}
var _prev := PackedFloat32Array()
var _flash := PackedFloat32Array()
var _part_prev := {}
var _part_flash := {}

## Bauteil-Skizze (Draufsicht 110 × 120, Nase oben): Teil-ID -> Polygon.
const PART_SHAPES := {
	&"fus_front": [[50, 0], [60, 0], [60, 24], [50, 24]],
	&"fus_mid": [[50, 24], [60, 24], [60, 58], [50, 58]],
	&"fus_rear": [[51, 58], [59, 58], [58, 104], [52, 104]],
	&"wing_root_L": [[24, 41], [50, 39], [50, 52], [24, 52]],
	&"flap_L": [[28, 52], [48, 52], [48, 57], [28, 57]],
	&"wing_outer_L": [[9, 45], [24, 41], [24, 52], [9, 52]],
	&"aileron_L": [[9, 52], [24, 52], [24, 56], [10, 56]],
	&"wingtip_L": [[2, 48], [9, 45], [9, 54], [4, 54]],
	&"wing_root_R": [[60, 39], [86, 41], [86, 52], [60, 52]],
	&"flap_R": [[62, 52], [82, 52], [82, 57], [62, 57]],
	&"wing_outer_R": [[86, 41], [101, 45], [101, 52], [86, 52]],
	&"aileron_R": [[86, 52], [101, 52], [100, 56], [86, 56]],
	&"wingtip_R": [[101, 45], [108, 48], [106, 54], [101, 54]],
	&"stab_L": [[34, 100], [52, 98], [52, 105], [34, 105]],
	&"elevator_L": [[34, 105], [52, 105], [52, 111], [36, 111]],
	&"stab_R": [[58, 98], [76, 100], [76, 105], [58, 105]],
	&"elevator_R": [[58, 105], [76, 105], [74, 111], [58, 111]],
	&"fin": [[53, 94], [57, 94], [57, 104], [53, 104]],
	&"rudder": [[53, 104], [57, 104], [56, 113], [54, 113]],
	&"canopy": [[52, 28], [58, 28], [58, 40], [52, 40]],
}
## Lampen: [Schlüssel, Text, nur Arcade]
const LAMPS := [["engine", "MOT", false], ["coolant", "KÜHL", false], ["oil", "ÖL", false],
	["gear", "FW", false], ["fuel", "TANK", true], ["fire", "BRAND", true], ["cable", "SEIL", true],
	["gun", "MG", true]]


func _init() -> void:
	name = "WeaponPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Reine Datensammlung: {groups: [{name, ammo, max, heat, heat_active, jammed}], zones: [hp 0..1],
## parts: {id: 0..1, -1 = abgetrennt} (nur Arcade), lamps: {schlüssel: 0 aus / 1 gelb / 2 rot}}.
static func gather(aircraft: Node, realistic := false) -> Dictionary:
	var d := {"groups": [], "zones": PackedFloat32Array(), "realistic": realistic}
	var w = aircraft.get("weapons")
	if w != null:
		for g in [WeaponSystem.Group.PRIMARY, WeaponSystem.Group.SECONDARY]:
			if not w.has_weapons(g):
				continue
			var wd: WeaponDef = w.weapon_of_group(g)
			var heat_active := wd != null and wd.heat_per_shot > 0.0
			d.groups.append({"name": wd.display_name if wd else "Waffe",
				"ammo": w.ammo(g), "max": w.ammo_max(g), "heat": w.heat_level(g) if heat_active else 0.0,
				"heat_active": heat_active, "jammed": w.is_jammed(g)})
	var dm = aircraft.get("damage")
	if dm != null:
		for z in DamageModel.Zone.COUNT:
			d.zones.append(dm.hp_fraction(z))
		d["health"] = dm.health_fraction()
		if dm is DamageModel:
			d["lamps"] = lamps_of(dm)
			if not realistic:
				var parts := {}
				for i in dm.layout.parts.size():
					parts[dm.layout.parts[i].id] = -1.0 if dm.part_off[i] != 0 else dm.part_integrity(i)
				d["parts"] = parts
	return d


## Systemlampen aus dem eigenen Zustand (der Pilot kennt seine Instrumente).
static func lamps_of(dm: DamageModel) -> Dictionary:
	var S := DamageLayout.Sys
	var Z := DamageModel.Zone
	var l := {}
	l.engine = 2 if dm.is_engine_failed() else (1 if dm.hp_fraction(Z.ENGINE) < 0.7 else 0)
	l.coolant = (2 if dm.coolant_fraction() < 0.35 else 1) if dm.coolant_leaking() else 0
	l.oil = 2 if dm.oil_leak > 0.0 and dm.oil <= 0.0 else (1 if dm.oil_leak > 0.0 else 0)
	l.gear = 1 if dm.gear_failed(true) or dm.gear_failed(false) else 0
	l.fuel = (2 if minf(dm.hp_fraction(Z.FUEL_L), dm.hp_fraction(Z.FUEL_R)) <= 0.0 else 1) \
			if dm.fuel.is_leaking() else 0
	l.fire = 2 if dm.is_burning() else 0
	var cable := 0
	for k in [S.CABLE_PITCH, S.CABLE_YAW, S.CABLE_ROLL_L, S.CABLE_ROLL_R]:
		if dm.sys_hp[k] <= 0.0:
			cable = 2
	if cable == 0:
		for st in dm.modifiers.stuck:
			if st != 0:
				cable = 1
	l.cable = cable
	l.gun = 1 if dm.sys_hp[S.GUN_L] <= 0.0 or dm.sys_hp[S.GUN_R] <= 0.0 else 0
	return l


func set_data(d: Dictionary, dt: float) -> void:
	var z: PackedFloat32Array = d.get("zones", PackedFloat32Array())
	if _flash.size() != z.size():
		_flash.resize(z.size())
		_flash.fill(0.0)
		_prev = z.duplicate()
	for i in z.size():
		_flash[i] = maxf(_flash[i] - dt, 0.0)
		if z[i] < _prev[i] - 0.001:
			_flash[i] = FLASH_TIME
	_prev = z.duplicate()
	var parts: Dictionary = d.get("parts", {})
	for id in parts:
		var f: float = parts[id]
		var was: float = _part_prev.get(id, f)
		var fl: float = maxf(float(_part_flash.get(id, 0.0)) - dt, 0.0)
		if f < was - 0.001:
			fl = FLASH_TIME
		_part_flash[id] = fl
		_part_prev[id] = f
	data = d
	queue_redraw()


func _zone_col(i: int) -> Color:
	var z: PackedFloat32Array = data.get("zones", PackedFloat32Array())
	var f := z[i] if i < z.size() else 1.0
	var c := zone_color(f)
	c.a = 0.85
	if i < _flash.size() and _flash[i] > 0.0:
		c = c.lerp(Color.WHITE, _flash[i] / FLASH_TIME)
	return c


## M2.1: stufenloser Farbverlauf grün → gelb (50 %) → rot. Vorher erst unter 66 % gelb –
## einzelne Treffer (10 HP bei 120–200 HP je Zone) waren in der Skizze nicht zu sehen.
static func zone_color(f: float) -> Color:
	if f <= 0.001:
		return HudStyle.health_color(0.0)
	if f >= 0.999:
		return HudStyle.OK
	# leicht beschädigt sofort sichtbar: Startsprung um 15 % Richtung Gelb
	if f >= 0.5:
		return HudStyle.OK.lerp(HudStyle.CAUTION, 0.15 + 0.85 * (1.0 - f) / 0.5)
	return HudStyle.CAUTION.lerp(HudStyle.WARNING, (0.5 - f) / 0.5)


static func _rect(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


func _draw_sketch(o: Vector2) -> void:
	# Draufsicht 110 × 120, Nase oben
	var Z := DamageModel.Zone
	var shapes := [
		[Z.ENGINE, _rect(49, 0, 12, 22)],
		[Z.COCKPIT, _rect(50, 24, 10, 16)],
		[Z.FUEL_L, _rect(30, 40, 19, 15)],
		[Z.FUEL_R, _rect(61, 40, 19, 15)],
		[Z.WING_L, PackedVector2Array([Vector2(2, 47), Vector2(28, 40), Vector2(28, 56), Vector2(4, 56)])],
		[Z.WING_R, PackedVector2Array([Vector2(82, 40), Vector2(108, 47), Vector2(106, 56), Vector2(82, 56)])],
		[Z.TAIL, PackedVector2Array([Vector2(52, 90), Vector2(58, 90), Vector2(58, 100), Vector2(76, 104),
			Vector2(76, 111), Vector2(34, 111), Vector2(34, 104), Vector2(52, 100)])],
	]
	# Rumpf (neutral)
	var body := _rect(51, 42, 8, 48)
	var off := PackedVector2Array()
	for p in body:
		off.append(o + p)
	draw_colored_polygon(off, Color(HudStyle.VALUE, 0.16))
	for sh in shapes:
		var pts := PackedVector2Array()
		for p in sh[1]:
			pts.append(o + p)
		draw_colored_polygon(pts, _zone_col(sh[0]))
		pts.append(pts[0])
		draw_polyline(pts, Color(0, 0, 0, 0.45), 1.0, true)


## P8: Bauteil-Skizze (Arcade). Abgetrennt = nur roter Umriss.
func _draw_parts(parts: Dictionary) -> void:
	for id in PART_SHAPES:
		if not parts.has(id):
			continue
		var pts := PackedVector2Array()
		for p in PART_SHAPES[id]:
			pts.append(Vector2(p[0], p[1]))
		var f: float = parts[id]
		var outline := pts.duplicate()
		outline.append(pts[0])
		if f < 0.0:
			draw_polyline(outline, Color(HudStyle.WARNING, 0.9), 1.0, true)
			continue
		var c := zone_color(f)
		c.a = 0.85 if id != &"canopy" else 0.55
		var fl: float = _part_flash.get(id, 0.0)
		if fl > 0.0:
			c = c.lerp(Color.WHITE, fl / FLASH_TIME)
		draw_colored_polygon(pts, c)
		draw_polyline(outline, Color(0, 0, 0, 0.45), 1.0, true)


## P8: Systemlampen (Kürzel, gelb/rot) in zwei Spalten neben dem Heckrumpf der Skizze.
func _draw_lamps(lamps: Dictionary, realistic: bool) -> void:
	var n := 0
	for lp in LAMPS:
		if realistic and lp[2]:
			continue
		var st: int = lamps.get(lp[0], 0)
		var col := Color(HudStyle.DIM, 0.35)
		if st == 1:
			col = HudStyle.CAUTION
		elif st >= 2:
			col = HudStyle.WARNING
		var x := 16.0 + (n % 2) * 86.0
		var y := 96.0 + (n / 2) * 13.0
		HudStyle.text(self, Vector2(x, y), lp[1], 10, col, st > 0)
		n += 1


func _draw() -> void:
	if data.is_empty():
		return
	HudStyle.draw_panel(self, Rect2(0, 0, W, H), 12)
	draw_set_transform(Vector2(PAD - 2, 26), 0.0, Vector2(1.1, 1.0))
	var parts: Dictionary = data.get("parts", {})
	if parts.is_empty():
		_draw_sketch(Vector2.ZERO)
	else:
		_draw_parts(parts)
	draw_set_transform(Vector2.ZERO)
	if data.has("lamps"):
		_draw_lamps(data.lamps, data.get("realistic", false))
	var lw := HudStyle.heading(self, Vector2(PAD, 18), "SCHADEN", 10)
	var hl: float = data.get("health", 1.0)
	if hl < 0.999:
		HudStyle.text(self, Vector2(PAD + lw + 8, 18), "%d %%" % int(round((1.0 - hl) * 100.0)), 11,
				zone_color(hl), true)
	var x0 := 140.0
	var y := 30.0
	var groups: Array = data.get("groups", [])
	if groups.is_empty():
		HudStyle.text(self, Vector2(x0, 40), "keine Waffen", 13, HudStyle.DIM)
	for g in groups:
		HudStyle.text(self, Vector2(x0, y - 4), String(g.name).to_upper(), 11, HudStyle.LABEL)
		var frac: float = float(g.ammo) / maxf(float(g.max), 1.0)
		var col := HudStyle.VALUE
		if g.ammo <= 0:
			col = HudStyle.WARNING
		elif frac < 0.2:
			col = HudStyle.CAUTION
		var aw := HudStyle.text(self, Vector2(x0, y + 30), HudStyle.thousands(g.ammo) if g.ammo > 0 else "LEER",
				32, col, true)
		HudStyle.text(self, Vector2(x0 + aw + 6, y + 30), "/ %s" % HudStyle.thousands(g.max), 13,
				HudStyle.DIM)
		var bar := Rect2(x0, y + 38, W - PAD - x0, 5)
		draw_rect(bar, Color(HudStyle.VALUE, 0.08))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(frac, 0, 1), bar.size.y)), Color(col, 0.8))
		y += 52.0
		if g.heat_active:
			var h: float = clampf(g.heat, 0.0, 1.0)
			var hcol := HudStyle.ACCENT if h < 0.6 else (HudStyle.CAUTION if h < 0.9 else HudStyle.WARNING)
			HudStyle.heading(self, Vector2(x0, y + 4), "HITZE", 10)
			var hb := Rect2(x0 + 44, y - 4, W - PAD - x0 - 44, 6)
			draw_rect(hb, Color(HudStyle.VALUE, 0.08))
			draw_rect(Rect2(hb.position, Vector2(hb.size.x * h, hb.size.y)), hcol)
			y += 16.0
		if g.jammed:
			HudStyle.text(self, Vector2(x0, y + 6), "LADEHEMMUNG", 14, HudStyle.WARNING, true)
			y += 20.0
