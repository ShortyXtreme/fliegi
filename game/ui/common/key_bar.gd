class_name KeyBar
extends Control
## Tasten-Leiste (M3.2) am unteren Bildrand, Mitte: die 3–6 gerade sinnvollen Aktionen als
## Tastensymbole (Tastatur/Maus bzw. Xbox, je nach zuletzt benutztem Gerät, KeyGlyphs.pad).
## entries_for(state) wählt die Einträge je Kontext; set_entries() zeichnet sie.

const H := 40.0
const CAP_H := 26.0
const GAP := 26.0

## [[aktion: StringName oder Angabe-Text, Beschriftung], …]
var entries: Array = []
var use_pad := false


func _init() -> void:
	name = "KeyBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_entries(e: Array, p: bool) -> void:
	if e != entries or p != use_pad:
		entries = e
		use_pad = p
		queue_redraw()
	visible = not e.is_empty()


## Aktionen je Situation. state: ctx, wheel_open, near_aircraft, carrying, hint_key (Taste, die der
## Interaktionshinweis gerade zeigt), on_ground, speed_kmh, parking_brake, gear_down, agl,
## eject_possible, combat, mouse_free, exit_possible.
static func entries_for(st: Dictionary) -> Array:
	var out: Array = []
	var optional: Array = []
	var ctx: int = st.get("ctx", InputBindings.Context.FLIGHT)
	if st.get("radio_open", false):
		var close_action: StringName = &"radio_flight" if ctx == InputBindings.Context.FLIGHT else &"crew_wheel"
		return [["1–4 / Kreuz ↑↓", "Wählen"], ["Ziffer / A", "Senden"], ["← → / LB RB", "Seite/Kanal"],
			["Rücktaste / B", "zurück"], [close_action, "Funk zu"]]
	match ctx:
		InputBindings.Context.PLAN:
			# M4.3 (K2): Planungstisch/Kartenansicht (Maus / Controller), nichts von den Flug-Tasten
			if st.get("plan", true):
				out.append(["Linksklick / Kreuz ↑↓", "Befehl wählen"])
				if st.get("figures", false):     # Planungstisch 3D: Figuren auf der Karte
					out.append(["Linksklick / Kreuz ← →", "Figur wählen"])
				out.append(["Linksklick / A", "Ausführen"])
				out.append(["Klick / LB RB", "Reiter"])
				if st.get("take", true):        # Gefechtsstand: Rollen nur noch am Steckbrett
					out.append(["Klick / Y", "Übernehmen"])
				if st.get("folder", false):     # M4.7 (L6): Lagetisch-Mappe auf-/zuklappen
					out.append(["M / Y", "Mappe zu" if st.get("folder_open", false) else "Mappe auf"])
			else:
				out.append(["Linksklick / A", "Ziel wählen"])
				out.append(["Klick / LB RB", "Reiter"])
			out.append(["Mausrad / LT RT", "Zoom"])
			out.append(["RMT / linker Stick", "Karte schieben"])
			out.append(["Esc / B", "Schließen"])
			return out
		InputBindings.Context.CREW:
			if st.get("carrying", false):
				out.append([&"crew_drop", "Ablegen"])
			if st.get("near_aircraft", false):
				out.append([&"crew_enter", "Einsteigen"])
			else:
				out.append([&"crew_sprint", "Sprinten"])
			out.append([&"crew_wheel", "Funk"])
			out.append([&"crew_view_toggle", "Ansicht"])
		InputBindings.Context.DRIVE:
			out.append([&"drive_handbrake", "Handbremse"])
			out.append([&"eject_hold", "Aussteigen (halten)"])
			out.append([&"crew_wheel", "Funk"])
			out.append([&"camera_next", "Kamera"])
		_:
			if st.get("on_ground", false) and st.get("engine_off", false):
				# M3.5: Motor steht – Arcade eine Taste, Realistisch der nächste Schalter bzw. Anlasser
				if st.get("realistic", false):
					var nx: String = st.get("next_switch", "")
					var acts := {"Hauptschalter": &"master_toggle", "Kraftstoffpumpe": &"fuel_pump_toggle",
						"Zündung": &"magneto_toggle", "Gemisch": &"engine_toggle"}
					if nx != "" and not st.get("pad", false):
						out.append([acts.get(nx, &"master_toggle"), nx + " an"])
					elif nx != "":
						out.append([&"engine_toggle", nx + " an"])
					else:
						out.append([&"starter_hold" if not st.get("pad", false) else &"engine_toggle", "Anlasser halten"])
				else:
					out.append([&"engine_toggle", "Motor anlassen"])
			if st.get("on_ground", false):
				if st.get("parking_brake", false):
					out.append([&"throttle_up", "Gas geben"])
				if st.get("speed_kmh", 0.0) < 5.0:
					out.append([&"eject_hold", "Aussteigen (halten)"])
				else:
					out.append([&"brakes", "Bremsen"])
			else:
				if st.get("combat", false):
					out.append([&"fire_primary", "Feuer"])
				# M3.17 (Feedback 13-17-47): Zoom im Flug immer zeigen (auch Realistisch: Blick-Zoom)
				out.append([&"zoom_hold", "Zoom (halten)"])
				# M4.3: Kniekarte (K4, Pad B halten + Y) und Umsehen (K5, rechter Stick) nur, wenn Platz ist
				# (die Leiste zeigt höchstens 6 Einträge)
				optional.append([KeyGlyphs.token(&"knee_map", false) + " / B Y", "Kniekarte"])
				if st.get("pad", false):
					optional.append(["rechter Stick", "Umsehen"])
				if st.get("eject_possible", false):
					out.append([&"eject_hold", "Notausstieg (halten)"])
				elif st.get("gear_down", false) and st.get("agl", 0.0) > 40.0:
					out.append([&"gear_toggle", "Fahrwerk einfahren"])
				elif not st.get("gear_down", false) and st.get("agl", 999.0) < 150.0:
					out.append([&"gear_toggle", "Fahrwerk ausfahren"])
			out.append([&"radio_flight", "Funk"])      # M4.3 (K3): Funk im Flugzeug (Tab / L3)
			out.append([&"camera_next", "Kamera"])
			if st.get("mouse_free", false) and not st.get("pad", false):
				out.append(["Linksklick", "Maus fangen"])
	for o in optional:
		if out.size() < 5:     # + Hilfe = höchstens 6
			out.insert(out.size(), o)
	out.append([&"help_toggle", "Hilfe"])
	return out


func bar_width() -> float:
	var w := 0.0
	for e in entries:
		w += _spec_w(e) + 8.0 + HudStyle.text_width(String(e[1]), 19, true) + GAP
	return maxf(w - GAP + 32.0, 0.0)


func _spec(e: Array) -> String:
	if e[0] is StringName:
		var t := KeyGlyphs.token(e[0], use_pad)
		if t == "" and use_pad:
			t = KeyGlyphs.token(e[0], false)
		return t
	return String(e[0])


func _spec_pad(e: Array) -> bool:
	if e[0] is StringName:
		return use_pad and KeyGlyphs.token(e[0], true) != ""
	return use_pad and String(e[0]).contains(" / ")


func _spec_w(e: Array) -> float:
	var s := _spec(e)
	if e[0] is String and String(e[0]).contains(" / "):
		# Alternativen Maus / Pad: nur die zum Gerät passende Hälfte zeigen
		var parts := String(e[0]).split(" / ")
		s = parts[1] if use_pad else parts[0]
	return KeyGlyphs.spec_width(s, CAP_H, _spec_pad(e))


var _sb: StyleBoxFlat


func _draw() -> void:
	if entries.is_empty():
		return
	var w := bar_width()
	var x := -w * 0.5
	if _sb == null:   # M4.11 (L4): einmal anlegen
		_sb = StyleBoxFlat.new()
		_sb.bg_color = Color(HudStyle.BG, HudStyle.BG.a * 0.85)
		_sb.set_corner_radius_all(int(H * 0.5))
		_sb.border_color = Color(HudStyle.BG_EDGE, HudStyle.BG_EDGE.a * 0.8)
		_sb.set_border_width_all(1)
		_sb.anti_aliasing = true
	draw_style_box(_sb, Rect2(x, -H * 0.5, w, H))
	x += 16.0
	for e in entries:
		var s := _spec(e)
		if e[0] is String and String(e[0]).contains(" / "):
			var parts := String(e[0]).split(" / ")
			s = parts[1] if use_pad else parts[0]
		x += KeyGlyphs.draw_spec(self, Vector2(x, 0), s, CAP_H, _spec_pad(e))
		x += 8.0
		x += HudStyle.text(self, Vector2(x, 7), String(e[1]), 19, HudStyle.VALUE, true)
		x += GAP
