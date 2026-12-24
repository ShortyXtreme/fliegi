class_name AircraftStatusPanel
extends Control
## Statuspanel Flugzeug (links unten am Boden): Name, Treibstoff l/% mit Sorte, MG-Munition L/R,
## Zonenskizze (WeaponPanel aus ui/combat), laufende Jobs mit Bearbeiter. Daten: GroundHudData.aircraft_status().

const W := 380.0
const PAD := 14.0
const JOB_H := 22.0

var data := {}
## M3.5: Instrumente (Treibstoff/Munition) nur im Cockpit; zu Fuß sieht man sie nicht.
var instruments := true
var _sketch: ZoneSketch


class ZoneSketch extends WeaponPanel:
	## Nur die Schadensskizze des Kampf-HUD (Draufsicht 110 × 112).
	func _draw() -> void:
		if not data.is_empty():
			_draw_sketch(Vector2.ZERO)


func _init() -> void:
	name = "AircraftStatusPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sketch = ZoneSketch.new()
	_sketch.position = Vector2(W - PAD - 106, 34)
	_sketch.scale = Vector2(0.96, 0.96)
	add_child(_sketch)


## M4.3 (K20): Zeile „AUSRÜSTUNG  Jäger“ (Bomben wählt man am Tisch › Werkstatt oder per Funk Kanal 5).
const LOADOUT_H := 26.0


func panel_height() -> float:
	var jobs: Array = data.get("jobs", [])
	return 160.0 + (LOADOUT_H if String(data.get("loadout", "")) != "" else 0.0) \
		+ (38.0 + jobs.size() * JOB_H if not jobs.is_empty() else 0.0)


func set_data(d: Dictionary, dt := 0.0) -> void:
	data = d
	_sketch.set_data({"zones": d.get("zones", PackedFloat32Array())}, dt)
	queue_redraw()


func _bar(r: Rect2, f: float, col: Color) -> void:
	draw_rect(r, Color(HudStyle.VALUE, 0.08))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(f, 0, 1), r.size.y)), col)


func _draw() -> void:
	if data.is_empty():
		return
	var h := panel_height()
	HudStyle.draw_panel(self, Rect2(0, 0, W, h), 12)
	var nw := HudStyle.text(self, Vector2(PAD, 22), String(data.get("name", "")).to_upper(), 13, HudStyle.LABEL, true)
	var st := String(data.get("state", ""))
	if st != "":
		HudStyle.text(self, Vector2(PAD + nw + 10, 22), st, 11, HudStyle.CAUTION)   # M4.7 (L12)
	var hl: float = data.get("health", 1.0)
	if hl < 0.999:
		HudStyle.text(self, Vector2(W - PAD, 22), "Schaden %d %%" % int(round((1.0 - hl) * 100)), 12,
				WeaponPanel.zone_color(hl), true, 2)
	var x := PAD
	var bw := W - PAD * 2 - 122
	if not instruments:
		HudStyle.heading(self, Vector2(x, 48), "VON AUSSEN", 10)
		HudStyle.text(self, Vector2(x, 76), "Tankstand: Anzeige im Cockpit", 13, HudStyle.DIM)
		HudStyle.text(self, Vector2(x, 100), "Munition: Klappen prüfen", 13, HudStyle.DIM)
		_draw_loadout()
		_draw_jobs()
		return
	# Treibstoff
	var ff: float = data.get("fuel_frac", 0.0)
	var fcol := HudStyle.VALUE if ff >= 0.25 else (HudStyle.CAUTION if ff > 0.1 else HudStyle.WARNING)
	HudStyle.heading(self, Vector2(x, 48), "TREIBSTOFF", 10)
	var lw := HudStyle.text(self, Vector2(x, 76), GroundHudData.liters(data.get("fuel_l", 0.0)), 24, fcol, true)
	HudStyle.text(self, Vector2(x + lw + 8, 76), "%d %%" % int(round(ff * 100)), 15, HudStyle.LABEL, true)
	var gm: float = data.get("grade_mix", 0.0)
	HudStyle.text(self, Vector2(x + bw, 76), String(data.get("grade", "")), 13,
			HudStyle.CAUTION if gm > 0.02 else HudStyle.LABEL, false, 2)
	_bar(Rect2(x, 84, bw, 5), ff, Color(fcol, 0.8))
	# Munition L/R
	HudStyle.heading(self, Vector2(x, 112), "MG-MUNITION", 10)
	var guns: Array = data.get("guns", [])
	var gw := bw / maxf(guns.size(), 1)
	for i in guns.size():
		var g: Dictionary = guns[i]
		var gx := x + i * gw
		var frac := float(g.ammo) / maxf(float(g.cap), 1.0)
		var col := HudStyle.VALUE if frac >= 0.2 else (HudStyle.CAUTION if g.ammo > 0 else HudStyle.WARNING)
		HudStyle.text(self, Vector2(gx, 138), String(g.label), 13, HudStyle.LABEL, true)
		HudStyle.text(self, Vector2(gx + 18, 138), HudStyle.thousands(g.ammo) if g.ammo > 0 else "LEER", 20, col, true)
		_bar(Rect2(gx, 146, gw - 12, 4), frac, Color(col, 0.8))
	if guns.is_empty():
		HudStyle.text(self, Vector2(x, 138), "keine MG", 14, HudStyle.DIM)
	_draw_loadout()
	_draw_jobs()


func _draw_loadout() -> void:
	var lo := String(data.get("loadout", ""))
	if lo == "":
		return
	HudStyle.heading(self, Vector2(PAD, 176), "AUSRÜSTUNG", 10)
	HudStyle.text(self, Vector2(PAD + 96, 177), lo, 14, HudStyle.CAUTION if lo.contains("→") else HudStyle.VALUE, true)


func _draw_jobs() -> void:
	var jobs: Array = data.get("jobs", [])
	if jobs.is_empty():
		return
	var y := 168.0 + (LOADOUT_H if String(data.get("loadout", "")) != "" else 0.0)
	draw_line(Vector2(PAD, y), Vector2(W - PAD, y), Color(HudStyle.VALUE, 0.08), 1.0)
	HudStyle.heading(self, Vector2(PAD, y + 16), "ARBEITEN", 10)
	y += 18.0
	for j in jobs:
		y += JOB_H
		var blocked: String = j.get("blocked", "")
		var tcol := HudStyle.WARNING if blocked != "" else HudStyle.VALUE
		var tw := HudStyle.text(self, Vector2(PAD, y), String(j.text), 14, tcol, true)
		HudStyle.text(self, Vector2(PAD + tw + 6, y), "· " + (blocked if blocked != "" else String(j.step)), 13,
				HudStyle.WARNING if blocked != "" else HudStyle.LABEL)
		var wcol := HudStyle.ACCENT if j.get("mine", false) else (HudStyle.DIM if j.worker == "frei" or j.get("reserved", false) else HudStyle.FRIEND)
		HudStyle.text(self, Vector2(W - PAD, y), String(j.worker), 13, wcol, true, 2)   # M3.5: ohne Balken
