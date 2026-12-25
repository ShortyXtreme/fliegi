class_name CombatHud
extends Control
## Kampf-HUD und neues Gesamt-Layout (Agent D, Paket 9).
## Hud fügt ihn genau einmal hinzu: add_child(CombatHud.create(self)).
## Liest hud.aircraft / hud.player / hud.camera_rig jeden Frame (Referenzen können
## beim Neustart wechseln), dazu aircraft.weapons, aircraft.damage, CombatEvents, Spotting.
##
## Layout (1080p-Einheiten, skaliert mit HudStyle.ui_scale):
##   oben Mitte: Kompassband · oben links: Radar-Light (Arcade) · oben rechts: Kill-Feed
##   links unten: FlightPanel (Fluganzeigen + Warnungen) · rechts unten: Waffen/Schaden
##   Mitte: Feindmarker, Randpfeile, Vorhaltepunkt, Trefferanzeige, Notausstieg-Hinweis

const MARGIN := 24.0
## M3.2: Waffen/Schaden im Ruhezustand ausblenden; Einblenden bei Kampf, Änderung (für s) oder Mangel.
const COMBAT_RANGE := 2500.0
const WEAPON_ATTN_TIME := 8.0

## true: blendet das alte Text-HUD aus hud.gd aus (_info, _warn, _warn2). Standard aus,
## bis Paket 14 umstellt (Hook, siehe docs/m2_hooks_DE.md).
static var replace_legacy_text := false
## M3.2: Radar-Light (Kreis-Karte) – Einstellung. Standard „immer“ (PO-Entscheidung), alternativ
## nur im Kampf. Gilt nur, wo HudContacts.radar_allowed() es erlaubt (Arcade).
enum RadarMode { ALWAYS, COMBAT_ONLY }
static var radar_mode := RadarMode.ALWAYS

var hud: Hud
var flight_panel: FlightPanel
var weapon_panel: WeaponPanel
var overlay: TargetOverlay
var compass: CompassBand
var radar: RadarLight
var kill_feed: KillFeed
## M3.2: Meldungszone oben Mitte (Flugwarnungen).
var alerts: AlertStack
## M3.5: Schalterpanel (Motor/Elektrik) neben dem Flug-Panel, letzte Motor-Meldung.
var switch_panel: SwitchPanel
## M3.11: Grauschleier/Blackout/Redout über allem
var g_effect: GEffectOverlay
var wound: WoundOverlay
var engine_msg := ""
var _engine_msg_t := 0.0
## M4.7 (L21): Tafel oben Mitte nach Verlust der eigenen Maschine („Bruchlandung – zu schnell … · neue
## Maschine in 12 s“), zählt bis zum Neustart herunter.
var loss_note := ""
var _loss_t := -1.0
var _ec: EngineControl
## M3.2: Kampflage (erkannter Feind in COMBAT_RANGE oder eigenes Feuer) – blendet Waffen/Schaden ein.
var in_combat := false
## M3.2: Waffen/Schaden-Panel ausblenden (z. B. Statuspanel im Stand übernimmt die Ecke).
var suppress_weapon_panel := false
var _weapon_attn := 0.0
var _weapon_sig := ""
var ui_scale := 1.0
## Letzte Kontaktliste (für Tests/Sichtprüfung).
var contacts: Array = []
## M3.15: Spieler hängt am Fallschirm (Flugdaten ausgeblendet).
var parachute_view := false

var _bus: CombatEvents
var _own: Aircraft


static func create(h: Hud) -> CombatHud:
	var c := CombatHud.new()
	c.name = "CombatHud"
	c.hud = h
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _ready() -> void:
	overlay = TargetOverlay.new()
	add_child(overlay)
	flight_panel = FlightPanel.new()
	add_child(flight_panel)
	weapon_panel = WeaponPanel.new()
	add_child(weapon_panel)
	compass = CompassBand.new()
	add_child(compass)
	radar = RadarLight.new()
	add_child(radar)
	kill_feed = KillFeed.new()
	add_child(kill_feed)
	alerts = AlertStack.new()
	add_child(alerts)
	switch_panel = SwitchPanel.new()
	add_child(switch_panel)
	wound = WoundOverlay.new()   # Schadensmodell P2: Verwundung, Blut (drastisch), Sternbruch, Ölfilm
	add_child(wound)
	g_effect = GEffectOverlay.new()
	add_child(g_effect)
	theme = HudStyle.theme()


## M4.7 (L21): Verlust melden; seconds = Zeit bis zur neuen Maschine.
func show_loss(text: String, seconds: float) -> void:
	loss_note = text
	_loss_t = maxf(seconds, 0.0)


func loss_text() -> String:
	if loss_note == "":
		return ""
	return "%s · neue Maschine in %d s" % [loss_note, ceili(maxf(_loss_t, 0.0))] if _loss_t > 0.5 else loss_note


func aircraft() -> Aircraft:
	if hud == null or hud.aircraft == null or not is_instance_valid(hud.aircraft):
		return null
	return hud.aircraft


func _process(dt: float) -> void:
	_connect_signals()
	var a := aircraft()
	visible = a != null
	if a == null:
		return
	_layout()
	if replace_legacy_text:
		_hide_legacy()
	# M3.15 (Tester-Feedback 16-14-38): am Fallschirm keine Flugdaten des verlassenen Flugzeugs
	# (Fahrt, Höhe, Gas, Kompass, Schalter, Waffen, Marker) – nur Meldungen bleiben
	parachute_view = CameraRig.parachute_of(a) != null
	for c in [flight_panel, weapon_panel, switch_panel, compass, radar, overlay, alerts]:
		(c as CanvasItem).visible = not parachute_view
	if _loss_t >= 0.0:
		_loss_t -= dt
		if _loss_t < 0.0:
			loss_note = ""
	if parachute_view:
		kill_feed.tick(dt)
		return
	# M4.9 (Durchsicht K12, Feedback M4.6 L16): am zerstörten Flugzeug keine weiterlaufenden Flugdaten
	# (G −98 nach dem Aufschlag) – nur Meldungen, Bruchlandungs-Tafel und Wirkungen bleiben
	# Solange noch ausgestiegen werden kann (brennend/trudelnd in der Luft), bleibt alles sichtbar.
	var wrecked := a.damage != null and a.damage.is_destroyed and not a.damage.can_eject()
	for c in [flight_panel, weapon_panel, switch_panel, compass, radar, overlay]:
		(c as CanvasItem).visible = not wrecked
	if wrecked:
		alerts.set_warnings([[loss_text(), 2, false]] if loss_note != "" else [], dt)
		kill_feed.tick(dt)
		g_effect.update_from(a.pilot_g)
		wound.update_from(a.damage, dt)
		return
	flight_panel.set_data(FlightPanel.gather(a, hud.player, hud.camera_rig, hud.debug_visible))
	# M3.5: Warnungen als Lampen am Flug-Panel – keine großen Texte mehr in der Bildmitte
	alerts.set_warnings([[loss_text(), 2, false]] if loss_note != "" else [], dt)
	_update_switches(a, dt)
	var wd := WeaponPanel.gather(a, hud.player != null and hud.player.assist_mode == FlightAssist.Mode.REALISTIC)
	weapon_panel.set_data(wd, dt)
	contacts = HudContacts.collect(a)
	_update_weapon_visibility(a, wd, dt)
	var xf := a.get_global_transform_interpolated()
	# Kompass + Peilungen erkannter Feinde
	compass.heading = HudContacts.heading_of(-xf.basis.z)
	var bearings := PackedFloat32Array()
	for c in contacts:
		if c.hostile and c.spotted:
			bearings.append(HudContacts.heading_of((c.pos as Vector3) - xf.origin))
	compass.enemy_bearings = bearings
	compass.queue_redraw()
	# Radar-Light (Arcade)
	radar.visible = HudContacts.radar_allowed(a) and (radar_mode == RadarMode.ALWAYS or in_combat)
	if radar.visible:
		radar.blips = RadarLight.project(xf, contacts, HudContacts.RADAR_RANGE)
		radar.queue_redraw()
	# Mitte: Marker, Vorhalt, Treffer, Notausstieg
	overlay.s = ui_scale
	overlay.cam = get_viewport().get_camera_3d()
	overlay.own = a
	overlay.contacts = contacts
	overlay.lead_target = HudContacts.lead_target(a, contacts) if HudContacts.lead_allowed(a) else {}
	overlay.lead = HudContacts.lead_point(a, overlay.lead_target) if not overlay.lead_target.is_empty() else {}
	overlay.eject_progress = hud.player.eject_hold_progress if hud.player else 0.0
	overlay.eject_possible = a.damage != null and a.damage.can_eject()
	# Taste gedrückt, Ausstieg aber gesperrt: Hinweis kurz (2 s) statt Fortschrittsbalken
	if overlay.eject_progress > 0.0 and not overlay.eject_possible:
		overlay.on_eject_denied()
	overlay.tick(dt)
	kill_feed.tick(dt)
	g_effect.update_from(a.pilot_g)
	wound.update_from(a.damage, dt)


func _update_switches(a: Aircraft, dt: float) -> void:
	var ec := EngineControl.find(a)
	if ec != _ec:
		if _ec != null and is_instance_valid(_ec) and _ec.message.is_connected(_on_engine_msg):
			_ec.message.disconnect(_on_engine_msg)
		_ec = ec
		if ec != null:
			ec.message.connect(_on_engine_msg)
	_engine_msg_t = maxf(_engine_msg_t - dt, 0.0)
	if _engine_msg_t <= 0.0:
		engine_msg = ""
	var realistic: bool = hud.player != null and hud.player.assist_mode == FlightAssist.Mode.REALISTIC
	switch_panel.set_data(SwitchPanel.gather(ec, realistic, a.telemetry().on_ground), engine_msg, dt)


func _on_engine_msg(text: String, _warn: bool) -> void:
	engine_msg = text
	_engine_msg_t = 4.0


## Waffen/Schaden: im Ruhezustand aus, bei Kampf/Änderung/Mangel sanft ein (M3.2).
func _update_weapon_visibility(a: Aircraft, wd: Dictionary, dt: float) -> void:
	var xf := a.global_position
	in_combat = false
	for c in contacts:
		if c.hostile and c.spotted and xf.distance_to(c.pos) < COMBAT_RANGE:
			in_combat = true
			break
	var sig := ""
	var short := false
	for g in wd.get("groups", []):
		sig += "%d|" % int(g.ammo)
		short = short or g.jammed or float(g.ammo) < 0.2 * float(g.max)
	for z in wd.get("zones", PackedFloat32Array()):
		sig += "%.2f|" % z
	if sig != _weapon_sig:
		if _weapon_sig != "":
			_weapon_attn = WEAPON_ATTN_TIME
		_weapon_sig = sig
	_weapon_attn = maxf(_weapon_attn - dt, 0.0)
	var want := (in_combat or _weapon_attn > 0.0 or short) and not suppress_weapon_panel
	weapon_panel.modulate.a = move_toward(weapon_panel.modulate.a, 1.0 if want else 0.0, dt * 3.0)
	weapon_panel.visible = weapon_panel.modulate.a > 0.01


## Verbindet Bus- und Flugzeug-Signale neu, wenn sich Bus (reset) oder Flugzeug (Neustart) ändern.
func _connect_signals() -> void:
	var b := CombatEvents.bus()
	if b != _bus:
		_bus = b
		b.hit_confirmed.connect(_on_hit_confirmed)
		b.aircraft_destroyed.connect(_on_destroyed)
		b.pilot_ejected.connect(_on_ejected)
	var a := aircraft()
	if a != _own:
		if _own != null and is_instance_valid(_own) and _own.eject_requested.is_connected(_on_eject_requested):
			_own.eject_requested.disconnect(_on_eject_requested)
		_own = a
		if a != null:
			a.eject_requested.connect(_on_eject_requested)


func _on_hit_confirmed(shooter: Node, _target: Node, _zone: int, _damage: float) -> void:
	if shooter != null and shooter == aircraft():
		overlay.on_hit()


func _on_destroyed(victim: Node, killer: Node, cause: int) -> void:
	var a := aircraft()
	if killer != null and killer == a and victim != a:
		overlay.on_kill()
	kill_feed.add_kill(victim, killer, cause, a)


func _on_ejected(ac: Node, _pilot: RefCounted) -> void:
	kill_feed.add_text(ac, "ausgestiegen", aircraft())


func _on_eject_requested(_a: Aircraft, allowed: bool) -> void:
	if not allowed:
		overlay.on_eject_denied()


func _layout() -> void:
	var vs := get_viewport_rect().size
	ui_scale = HudStyle.ui_scale(vs)
	var s := ui_scale
	flight_panel.scale = Vector2(s, s)
	flight_panel.position = Vector2(MARGIN * s, vs.y - (MARGIN + flight_panel.panel_height()) * s)
	switch_panel.scale = Vector2(s, s)
	# über dem Flug-Panel (Zone Zustand links unten), frei von der Tasten-Leiste
	switch_panel.position = Vector2(MARGIN * s, vs.y - (MARGIN + flight_panel.panel_height() + 10.0 + switch_panel.panel_height()) * s)
	weapon_panel.scale = Vector2(s, s)
	weapon_panel.position = Vector2(vs.x - (MARGIN + WeaponPanel.W) * s, vs.y - (MARGIN + WeaponPanel.H) * s)
	compass.scale = Vector2(s, s)
	compass.position = Vector2(vs.x * 0.5 - CompassBand.W * 0.5 * s, 14.0 * s)
	radar.scale = Vector2(s, s)
	radar.position = Vector2(MARGIN * s, MARGIN * s)
	alerts.scale = Vector2(s, s)
	alerts.position = Vector2(vs.x * 0.5, 96.0 * s)
	kill_feed.scale = Vector2(s, s)
	kill_feed.position = Vector2(vs.x - (MARGIN + KillFeed.W) * s, MARGIN * s)


func _hide_legacy() -> void:
	for n in ["_info", "_warn", "_warn2"]:
		var l = hud.get(n)
		if l is CanvasItem:
			(l as CanvasItem).visible = false
