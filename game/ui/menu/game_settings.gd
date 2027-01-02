class_name GameSettings
extends RefCounted
## Einstellungen (M3.2, Haupt-/Pausenmenü) in user://flugkern.cfg – dieselbe Datei, die
## CombatScenario ([m2] ki_stufe) und MatchRules ([m3] bodenbetrieb) beim Spielstart lesen.
## Neu: [m3_2] flug = "arcade" | "realistisch", radar = "immer" | "kampf", maus = 0,5 … 2,0.
## M3.8: [m3_8] wind = "aus" | "schwach" | "normal" | "stark".
## M3.13: [m3_13] texturen = "niedrig" | "mittel" | "hoch".
## Grafik-Schritt 1: [grafik] kantenglaettung = smaa|fsr2_77|fsr2|taa|msaa2, ssao = aus|niedrig|hoch,
## Grafik-Schritt 2: schatten = niedrig|mittel|hoch (fehlt der Schlüssel: mittel),
## glow = aus|an, wolken = einfach|volumetrisch. „grafik“ (Voreinstellung) wird nicht gespeichert, sondern
## aus kantenglaettung/ssao/glow/texturen/vegetation abgeleitet; Setzen schreibt diese Werte.
## KI-Sprache: [ki] ki_sprache = "aus" | "an" (Standard aus).
## M3.3: [audio] vol_master/vol_motor/vol_waffen/vol_umgebung/vol_ui = 0,0 … 1,0, alarmton = "sirene" | "glocke".
## apply_runtime() setzt die sofort wirksamen Werte (Flugmodus, Radar, Maus) im laufenden Spiel.

const PATH := "user://flugkern.cfg"

## [Schlüssel, Abschnitt, Beschriftung, Werte, Anzeigenamen, Standard]
const OPTIONS := [
	# M3.4: Anzeige (beim Start und sofort angewendet)
	["fenster", "anzeige", "Anzeigemodus", ["vollbild", "rahmenlos", "fenster"],
		["Vollbild", "Rahmenloses Fenster", "Fenster"], "fenster"],
	["aufloesung", "anzeige", "Fenstergröße", RES, RES, "1600x900"],
	["vsync", "anzeige", "V-Sync", ["an", "aus"], ["An", "Aus"], "an"],
	["flug", "m3_2", "Realismus Flug", ["arcade", "realistisch"], ["Arcade", "Realistisch"], "arcade"],
	["bodenbetrieb", "m3", "Realismus Bodenbetrieb", ["einfach", "standard", "authentisch"],
		["Einfach", "Standard", "Authentisch"], "standard"],
	["ki_stufe", "m2", "KI-Stufe", ["rekrut", "erfahren", "veteran"], ["Rekrut", "Erfahren", "Veteran"], "erfahren"],
	["radar", "m3_2", "Radar (Kreiskarte, nur Arcade)", ["immer", "kampf"], ["Immer", "Nur im Kampf"], "immer"],
	# M4.3 (K4): Kniekarte im Flug; im Arcade-Flug darf sie zusätzlich die eigene Position zeigen
	["kniekarte_pos", "m4_3", "Kniekarte: eigene Position (nur Arcade)", ["aus", "an"], ["Aus", "An"], "aus"],
	# Planungstisch 3D: echter Kartentisch mit Figuren (Standard) oder die einfache 2D-Strategiekarte (Rückfall)
	["planungstisch", "tisch", "Planungstisch", ["3d", "einfach"], ["3D-Kartentisch", "Einfach (2D-Karte)"], "3d"],
	# M4.13 Büro 3D: Pulte als Schreibtisch mit Mappen (Standard) oder die Bildschirm-Oberfläche (Rückfall)
	["buero", "tisch", "Büro-Pulte", ["3d", "einfach"], ["3D-Schreibtisch", "Einfach (Bildschirm)"], "3d"],
	# Schadensmodell (PO-Antwort 3): blutiger Treffer-Rand bei Pilotentreffer, abschaltbar
	["drastisch", "schaden", "Drastische Darstellung", ["an", "aus"], ["An", "Aus"], "an"],
	["maus", "m3_2", "Maus-Empfindlichkeit", [0.5, 0.75, 1.0, 1.25, 1.5, 2.0],
		["50 %", "75 %", "100 %", "125 %", "150 %", "200 %"], 1.0],
	# M3.3: Lautstärken je Audio-Bus (0 … 100 %, Regler ohne Umlauf)
	["vol_master", "audio", "Lautstärke Gesamt", VOL, VOL_LABELS, 0.8],
	["vol_motor", "audio", "Lautstärke Motor", VOL, VOL_LABELS, 0.8],
	["vol_waffen", "audio", "Lautstärke Waffen", VOL, VOL_LABELS, 0.8],
	["vol_umgebung", "audio", "Lautstärke Umgebung", VOL, VOL_LABELS, 0.7],
	["vol_ui", "audio", "Lautstärke Menü/UI", VOL, VOL_LABELS, 0.7],
	# M3.4: Strömungsabriss – Kamera-Rütteln (Standard aus), Controller-Vibration (Standard leicht)
	["kamera_ruetteln", "m3_4", "Kamera-Rütteln", ["aus", "leicht"], ["Aus", "Leicht"], "aus"],
	["vibration", "m3_4", "Controller-Vibration", ["aus", "leicht", "stark"], ["Aus", "Leicht", "Stark"], "leicht"],
	# M3.15: 3D-Hilfsmarkierungen (Ring, Pfeil, Beschriftung) an Tankstutzen, MG-Klappen, Schlauch
	# und Kisten außerhalb des Tutorials (Standard aus; das Tutorial zeigt sie immer). Ersetzt
	# [m3_5] hilfen (Standard war an).
	["hilfsmarken", "m3_15", "Hilfsmarkierungen", ["an", "aus"], ["An", "Aus"], "aus"],
	# M3.15: Bodenpersonal an der eigenen Maschine nur auf Funk-Anforderung (Standard) oder Automatik
	["abfertigung", "m3_15", "Bodenpersonal (eigene Maschine)", ["funk", "automatik"],
		["Nur auf Funk", "Automatik"], "funk"],
	["funk_piep", "m3_5", "Funk-Klang", ["an", "aus"], ["An", "Aus"], "an"],
	["alarmton", "audio", "Alarmton", ["sirene", "glocke"], ["Sirene", "Glocke"], "sirene"],
	# Grafik-Schritt 1 (GraphicsQuality): Voreinstellung (abgeleitet aus den Einzelwerten darunter),
	# Kantenglättung/Renderskalierung, SSAO, Glow; Texturqualität und Vegetation gehören dazu.
	["grafik", "grafik", "Grafik-Voreinstellung", GraphicsQuality.PRESET_VALUES, GraphicsQuality.PRESET_LABELS, "mittel"],
	["kantenglaettung", "grafik", "Kantenglättung", GraphicsQuality.AA, GraphicsQuality.AA_LABELS, "fsr2_77"],
	["ssao", "grafik", "Umgebungsverdeckung", GraphicsQuality.AO, GraphicsQuality.AO_LABELS, "niedrig"],
	["glow", "grafik", "Leuchten (Glow)", GraphicsQuality.ONOFF, GraphicsQuality.ONOFF_LABELS, "an"],
	# Grafik „Normal Mapping“: Nieten, Fugen, Wellen, Profil als Relief (Texturqualität Niedrig: immer aus)
	["relief", "grafik", "Oberflächen-Relief", GraphicsQuality.ONOFF, GraphicsQuality.ONOFF_LABELS, "an"],
	# Grafik-Schritt 2 (G3): Schattenkaskaden, Atlas, Weichzeichner (Hügelschatten sind in allen Stufen vorberechnet)
	["schatten", "grafik", "Schatten", GraphicsQuality.SHADOWS, GraphicsQuality.SHADOW_LABELS, "mittel"],
	# M3.13: Texturqualität (Boden, Rinde, Holz): Niedrig = prozedural, Mittel = 1K, Hoch = Gelände 2K
	["texturen", "m3_13", "Texturqualität", GroundTextures.LEVELS, GroundTextures.LABELS, "mittel"],
	# M3.7: Bäume, Büsche, Gras (Dichte und Sichtweite), Standard Mittel
	["vegetation", "m3_7", "Vegetation", Vegetation.LEVELS, Vegetation.LABELS, "mittel"],
	# Wolken-Prototyp: Einfach = Himmels-Shader (bis M3.18), Volumetrisch (Test) = Sunshine Clouds 2
	# (nur Forward+/Vulkan; sonst bleibt der einfache Himmel). Nicht Teil der Voreinstellung.
	["wolken", "grafik", "Wolken", GraphicsQuality.CLOUDS, GraphicsQuality.CLOUD_LABELS, "einfach"],
	# M3.8: Wind (gilt ab der nächsten Partie; Tutorial höchstens schwach, Selbsttest aus)
	["wind", "m3_8", "Wind", Weather.LEVELS, Weather.LABELS, "normal"],
	# M3.11: Bildschirmeffekt der g-Toleranz (Grauschleier, Blackout, Redout)
	["g_effekte", "m3_11", "g-Effekte (Grauschleier/Blackout)", ["an", "aus"], ["An", "Aus"], "an"],
	# KI-Sprache (docs/ki_sprache_nobodywho.md): Kameraden-Zeilen vom lokalen Sprachmodell umformulieren lassen,
	# nur mit optionalem Download „ki_sprache/“; sonst und bei Aus die Textbausteine. Standard Aus.
	["ki_sprache", "ki", "KI-Sprache (Kameraden, Test)", ["aus", "an"], ["Aus", "An"], "aus"],
]
const VOL := [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]
const VOL_LABELS := ["0 %", "10 %", "20 %", "30 %", "40 %", "50 %", "60 %", "70 %", "80 %", "90 %", "100 %"]
const RES := ["1280x720", "1600x900", "1920x1080", "2560x1440", "2560x1080", "3440x1440"]

## Faktor auf PlayerController.MOUSE_SENS.
static var mouse_mul := 1.0


static func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(PATH)
	return c


static func option(key: String) -> Array:
	for o in OPTIONS:
		if o[0] == key:
			return o
	return []


static func get_value(key: String):
	if key == "grafik":
		var vals := {}
		for k in GraphicsQuality.PRESET_KEYS:
			vals[k] = get_value(k)
		return GraphicsQuality.preset_of(vals)
	var o := option(key)
	var v = _cfg().get_value(o[1], o[0], o[5])
	return v if (o[3] as Array).has(v) else o[5]


static func set_value(key: String, v) -> void:
	if key == "grafik":
		# Voreinstellung: deren Einzelwerte schreiben („benutzer“ ändert nichts)
		if GraphicsQuality.PRESETS.has(v):
			var c0 := _cfg()
			var p: Dictionary = GraphicsQuality.PRESETS[v]
			for k in GraphicsQuality.PRESET_KEYS:
				var ok := option(k)
				c0.set_value(ok[1], ok[0], p[k])
			c0.save(PATH)
		return
	var o := option(key)
	var c := _cfg()
	c.set_value(o[1], o[0], v)
	c.save(PATH)


## Index des aktuellen Werts (für Menü-Optionen).
static func index_of(key: String) -> int:
	return maxi((option(key)[3] as Array).find(get_value(key)), 0)


static func label_of(key: String) -> String:
	return String(option(key)[4][index_of(key)])


## Wert um d Schritte weiterschalten (zyklisch) und speichern.
static func cycle(key: String, d: int) -> void:
	if key == "grafik":   # nur Niedrig/Mittel/Hoch; „Benutzerdefiniert“ entsteht durch Einzeländerung
		var order: Array = GraphicsQuality.PRESETS_ORDER
		var i: int = order.find(get_value("grafik"))
		if i < 0:
			i = 1 - signi(d)   # aus „Benutzerdefiniert“: ▶ → Mittel, ◀ → Mittel
		set_value("grafik", order[posmod(i + d, order.size())])
		return
	var vals: Array = option(key)[3]
	if is_slider(key) or key == "aufloesung":   # Regler: am Rand stehen bleiben
		set_value(key, vals[clampi(index_of(key) + d, 0, vals.size() - 1)])
		return
	set_value(key, vals[posmod(index_of(key) + d, vals.size())])


## Regler (Balken mit Prozentwert) statt Auswahl.
static func is_slider(key: String) -> bool:
	return key.begins_with("vol_")


## Reglerstellung 0..1.
static func slider_frac(key: String) -> float:
	return float(index_of(key)) / float(maxi((option(key)[3] as Array).size() - 1, 1))


## M3.4: Anzeigemodus, Fenstergröße und V-Sync anwenden (headless: nichts).
static func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_value("vsync") == "an"
		else DisplayServer.VSYNC_DISABLED)
	var scr := DisplayServer.window_get_current_screen()
	match String(get_value("fenster")):
		"vollbild":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"rahmenlos":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_size(DisplayServer.screen_get_size(scr))
			DisplayServer.window_set_position(DisplayServer.screen_get_position(scr))
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var p := String(get_value("aufloesung")).split("x")
			var sz := Vector2i(int(p[0]), int(p[1]))
			var ss := DisplayServer.screen_get_size(scr)
			sz = Vector2i(mini(sz.x, ss.x), mini(sz.y, ss.y))
			DisplayServer.window_set_size(sz)
			DisplayServer.window_set_position(DisplayServer.screen_get_position(scr) + (ss - sz) / 2)


## Sofort wirksame Werte ins laufende Spiel (Game) übernehmen; null = nur statische Werte.
static func apply_runtime(game: Node = null) -> void:
	mouse_mul = float(get_value("maus"))
	CameraRig.shake_mul = 0.2 if get_value("kamera_ruetteln") == "leicht" else 0.0
	Hud.rumble_mul = {"aus": 0.0, "leicht": 0.35, "stark": 0.8}.get(String(get_value("vibration")), 0.35)
	GameAudio.apply_volumes()
	InteractionGuide.enabled = get_value("hilfsmarken") == "an"
	GroundCrewDispatch.set_player_auto(get_value("abfertigung") == "automatik")   # M3.16 S7: sofort
	InteractionHint.arcade = get_value("flug") != "realistisch"
	RadioPanel.beep_on = get_value("funk_piep") != "aus"
	MatchRules.knee_map_position = get_value("kniekarte_pos") == "an"
	WoundOverlay.drastic = get_value("drastisch") != "aus"
	GEffectOverlay.enabled = get_value("g_effekte") != "aus"
	CrewVoice.enabled = get_value("ki_sprache") == "an"
	Vegetation.set_level(maxi(Vegetation.LEVELS.find(String(get_value("vegetation"))), 0))
	var tex := String(get_value("texturen"))
	if GraphicsQuality.PRESETS.has(GraphicsQuality.override_level):   # Screenshots: Stufe erzwungen
		tex = String(GraphicsQuality.PRESETS[GraphicsQuality.override_level].texturen)
	var relief := String(get_value("relief"))
	if GraphicsQuality.PRESETS.has(GraphicsQuality.override_level):
		relief = String(GraphicsQuality.PRESETS[GraphicsQuality.override_level].relief)
	GroundTextures.relief = relief == "an"
	GroundTextures.set_level_name(tex)
	NormalDetail.refresh()
	GraphicsQuality.configure(String(get_value("kantenglaettung")), String(get_value("ssao")),
		String(get_value("glow")), String(get_value("wolken")), String(get_value("schatten")))
	CombatHud.radar_mode = CombatHud.RadarMode.ALWAYS if get_value("radar") == "immer" \
		else CombatHud.RadarMode.COMBAT_ONLY
	if game != null:
		var pl = game.get("player")
		if pl != null:
			pl.assist_mode = FlightAssist.Mode.REALISTIC if get_value("flug") == "realistisch" \
				else FlightAssist.Mode.ARCADE
