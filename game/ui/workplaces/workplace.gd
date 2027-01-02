class_name Workplace
extends Node3D
## Gefechtsstand: Rahmen für einen Arbeitsplatz einer Rolle (Schreibstube Nachschub, Auswertung Aufklärung, Flugleitung,
## Werkstattbüro, Einsatztafel der Piloten). Gemeinsam für alle Plätze:
##  * Pult/Tafel/Requisiten (HallProps, je Ort eigene), eine Kollisionsbox, ein Interactable „E halten: <Arbeitsplatz>“.
##  * Öffnen: Kamera schwenkt vom Spielerblick auf das Pult (SWING_S), Mappe/Tafel-Oberfläche im Zeitstil
##    (WorkplacePanel, PeriodTheme), Esc/B oder Weggehen schließt. Signale opened/closed wie PlanningTable (die Partie
##    schaltet darüber Eingabe-Kontext und HUD).
##  * Sichtbarkeitsregel: content() zeigt nur die Kategorien des Ortes (Workplaces.CATEGORIES) – Nachschub sieht Lager,
##    keine Feindlage; Werkstatt sieht Maschinen, keine Fabriken; das Gesamtbild nur am Lagetisch.
##  * Befehle: Tagesarbeit der Rolle (RoleTabs.daily über WorkplaceContext) über RoleService.submit als Peer des
##    Bedieners; große Entscheidungen werden hier abgelehnt (nur am Lagetisch, Council). Laufzettel schreiben und den
##    Eingangskorb bearbeiten (Laufzettel). Ursprung = Boden unter der Pultmitte, Bediener steht auf +Z.

const ACTION_ID := &"workplace"
const HOLD_S := 0.5
const CLOSE_RANGE := 4.0
const SWING_S := 0.7
## Pseudo-Befehle der Oberfläche (nicht RoleService).
const SLIP_SEND := &"slip_send"           ## {slip, payload}
const SLIP_ANSWER := &"slip_answer"       ## {request_id, choice}
const PILOT_ANSWER := &"pilot_answer"     ## {request_id, choice}
const SLIP_QUERY := &"slip_query_ask"     ## {request_id} M4.8: Rückfrage an den Absender
## M4.7 (Feedback M4.6 L23, PO 23.12.): Rolle direkt am Pult holen bzw. abgeben – dasselbe wie am Steckbrett
## (PegBoard.hang/unhang → RoleService), das Schild wandert sichtbar ans bzw. vom Brett.
const TAKE_ROLE := &"take_role"
const RELEASE_ROLE := &"release_role"
const TAKE_LABEL := "Namensschild hierher holen (Rolle übernehmen)"
const RELEASE_LABEL := "Namensschild zurück ans Steckbrett (Rolle an die KI)"

signal opened(peer: int, character: Node)
signal closed(peer: int)

var place_id: StringName = Workplaces.SUPPLY
var nation_id: int = Nations.BLUE
## false = nur Kulisse (Nation ohne Spieler): kein Interactable, keine Oberfläche.
var interactive := true
var show_ui := true
var point: Interactable
var user_peer := 0
var nation_ai: NationAI = null
var camera: Camera3D
var basket: Node3D
var _layer: CanvasLayer
var panel: Control
var _character: Node3D
var _char_was_visible := true
var _prev_cam: Camera3D
var _swing_t := -1.0
var _from := Transform3D()
var _basket_t := 0.0
## M4.8 (Teil B Punkt 1): Schreibstube – Verlaufskurve (Anzeige) und Kreidezahlen auf der Lagertafel / Fähnchen am
## Fahrtenbrett in der Halle.
var history: StockHistory = null
var chalk: Label3D = null
var route_pins: Array = []
var _hall_t := 0.0
## M4.8 (Teil B Punkt 3): Alarmstart-Glocke an der Flugleitung (läutet bei RoleDesk.alarm_ordered der eigenen Nation).
var bell: Node3D = null
var bell_rings := 0
## M4.8 (Teil B Punkt 7): Feldtelefon klingelt, wenn ein neuer Laufzettel im Korb liegt.
var phone: Node3D = null
var phone_rings := 0
var _last_inbox := 0
var _bell_t := -1.0
var _bell_voice: AudioStreamPlayer3D = null
const BELL_S := 4.0
## M4.13: Verlauf der Kennzahlen der Kopfleiste (Trendpfeile; nur Anzeige, bleibt beim Schließen erhalten).
var kpi_trend := BueroKpis.Trend.new()
## M4.13 Büro 3D (docs/buero_3d_konzept.md): Schreibtisch mit Mappen (Einstellung „Büro: 3D“, Standard). null = aus
## bzw. Rückfall „Einfach“ (Panel auf dem Bildschirm wie bisher). -1 = aus der Einstellung, 0 = einfach, 1 = 3D.
var desk_view: DeskView = null
var mode_3d := -1


func use_3d() -> bool:
	if mode_3d >= 0:
		return mode_3d == 1
	return DeskView.enabled()


## Ebene am Pult: 0 = zu, 1 = Tisch (Mappen liegen), 2 = Mappe aufgeschlagen (auch im Rückfall „Einfach“).
func desk_level() -> int:
	if user_peer == 0:
		return 0
	return desk_view.level if desk_view != null else 2


## Mappe aufschlagen (Blatt i, -1 = die gewählte) – wie E/Enter/A auf dem Tisch. Im Rückfall nur Blatt wählen.
func open_object(i := -1) -> void:
	if desk_view != null:
		desk_view.open_object(i)
	elif panel != null and i >= 0:
		(panel as WorkplacePanel).select_page(i)


func role() -> int:
	return Workplaces.role_of(place_id)


func _ready() -> void:
	name = "Arbeitsplatz_%s" % place_id
	_build_props()
	var body := StaticBody3D.new()
	body.name = "Kollision"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.8, 1.0, 1.0) if place_id != Workplaces.PILOTS else Vector3(3.2, 1.0, 0.5)
	cs.shape = bs
	cs.position = Vector3(0, 0.5, -0.05 if place_id != Workplaces.PILOTS else -0.3)
	body.add_child(cs)
	add_child(body)
	if not interactive:
		return
	point = Interactable.new()
	point.name = "Use"
	point.marker = "workplace_%s" % place_id
	point.target = self
	point.add_action(ACTION_ID, Workplaces.title(place_id), HOLD_S)
	point.performed.connect(_on_performed)
	point.position = Vector3(0, 1.0, 0.3)
	point.front = Vector3.BACK                 # M4.7 (L4): nur von der Bedienerseite des Pults
	add_child(point)
	camera = Camera3D.new()
	camera.name = "PultKamera"
	camera.fov = 55.0
	camera.near = 0.03
	add_child(camera)
	camera.transform = view_pose()


## Blick des Bedieners auf Pult und Tafel (lokal).
func view_pose() -> Transform3D:
	var eye := Vector3(0, 1.62, 1.25)
	var at := Vector3(0, 1.05, -0.35)
	if place_id == Workplaces.PILOTS:
		eye = Vector3(0, 1.6, 2.2)
		at = Vector3(0, 1.45, -0.6)
	return Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)


func _on_performed(action_id: StringName, character: Node) -> void:
	if action_id != ACTION_ID:
		return
	var peer: int = character.get("peer_id") if character != null and character.get("peer_id") is int else 1
	open_for(peer, character)


func is_open() -> bool:
	return user_peer != 0


func open_for(peer: int, character: Node = null) -> void:
	if not interactive or (user_peer != 0 and user_peer != peer):
		return
	if character != null and character.get("nation_id") is int and int(character.get("nation_id")) != nation_id:
		return
	user_peer = peer
	_character = character as Node3D
	if show_ui and panel == null and is_inside_tree():
		var wp := WorkplacePanel.new()
		wp.workplace = self
		wp.peer = peer
		wp.close_requested.connect(close)
		panel = wp
		_prev_cam = get_viewport().get_camera_3d() if get_viewport() != null else null
		if use_3d():
			# M4.13 Büro 3D: Panel auf das Papier der Mappe, Kamera fährt auf die Tischübersicht
			desk_view = DeskView.new()
			add_child(desk_view)
			desk_view.setup(self, wp)
			wp.focus_first()
			_from = global_transform.affine_inverse() * _prev_cam.global_transform if _prev_cam != null and _prev_cam != camera \
				else desk_view.overview_pose()
			desk_view.begin(_from)
			_swing_t = -1.0
		else:
			_layer = CanvasLayer.new()
			_layer.name = "WorkplaceUI"
			_layer.layer = 20
			add_child(_layer)
			_layer.add_child(wp)
			wp.focus_first()           # M4.7 (L7): erster Vordruck markiert (Pfeiltasten/Kreuz/A)
			if _prev_cam != null and _prev_cam != camera:
				_from = global_transform.affine_inverse() * _prev_cam.global_transform
				camera.transform = _from
				_swing_t = 0.0
			else:
				camera.transform = view_pose()
		camera.make_current()
		if _character != null:
			_char_was_visible = _character.visible
			_character.visible = false
	opened.emit(peer, character)
	if get_parent() != null and get_parent().has_method("update_figures"):
		get_parent().call("update_figures")      # M4.9: KI-Figur räumt den Stuhl


func close() -> void:
	var p := user_peer
	user_peer = 0
	if _layer != null:
		_layer.queue_free()
	_layer = null
	if desk_view != null:
		desk_view.teardown()
		desk_view.queue_free()
		desk_view = null
	panel = null
	_swing_t = -1.0
	if _prev_cam != null and is_instance_valid(_prev_cam) and _prev_cam.is_inside_tree():
		_prev_cam.make_current()
	_prev_cam = null
	if _character != null and is_instance_valid(_character):
		_character.visible = _char_was_visible
	_character = null
	if p != 0:
		closed.emit(p)
	if get_parent() != null and get_parent().has_method("update_figures"):
		get_parent().call("update_figures")


## M4.13 Büro 3D: Eingaben am offenen Pult gehen an den Schreibtisch (Ebenen, Strahl auf das Papier, SubViewport).
func _input(ev: InputEvent) -> void:
	if desk_view == null or user_peer == 0 or camera == null or not camera.current:
		return                           # nur das Pult, durch dessen Kamera man gerade schaut
	if desk_view.handle_input(ev) and get_viewport() != null:
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	_basket_t += dt
	if basket != null and _basket_t >= 0.5:
		_basket_t = 0.0
		var n := inbox_count()
		HallProps.set_inbox_count(basket, n)
		if n > _last_inbox:
			ring_phone()
		_last_inbox = n
	_hall_t += dt
	if _hall_t >= 1.0:
		_hall_t = 0.0
		update_hall_props()
	if bell != null:
		if RoleDesk.current != null and not RoleDesk.current.alarm_ordered.is_connected(_on_alarm):
			RoleDesk.current.alarm_ordered.connect(_on_alarm)
		if _bell_t >= 0.0:
			_bell_t += dt
			var k := bell.get_node_or_null("Schale") as Node3D
			if k != null:
				k.rotation.z = sin(_bell_t * 38.0) * 0.12 * clampf(1.0 - _bell_t / BELL_S, 0.0, 1.0)
			if _bell_t >= BELL_S:
				_bell_t = -1.0
				if _bell_voice != null and is_instance_valid(_bell_voice):
					_bell_voice.stop()
				_bell_voice = null
	if _swing_t >= 0.0 and camera != null:
		_swing_t += dt
		var k := clampf(_swing_t / SWING_S, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		camera.transform = _from.interpolate_with(view_pose(), k)
		if _swing_t >= SWING_S:
			_swing_t = -1.0
	if user_peer != 0 and _character != null and is_instance_valid(_character) \
			and _character.global_position.distance_to(global_position) > CLOSE_RANGE + 1.5:
		close()


# --- Inhalt (headless prüfbar) ---------------------------------------------------------------------------------

## Zusatzdaten für die Betriebsakte (OperationsFile.data): Inhaber (bedienbar) und je Ort eigene Quellen.
func akte_opts(peer: int) -> Dictionary:
	var o := {holder = is_holder(peer), peer = peer, nation = nation_id}
	# M4.13 v2: Eingangskorb und Laufzettel-Vordrucke als eigenes Blatt der Akte (statt langer Liste in der Mappe)
	var c := content(peer)
	o.mail = {inbox = c.inbox, slips = c.slips}
	if history != null:
		history.sample(NationView.new(nation_id), SimClock.now_s())
		o.history = history
	return o


## Wer schaut hier zu (lokaler Spieler)? Für Requisiten, die nur der Inhaber lesen kann (Kreidezahlen).
func local_reader() -> int:
	return user_peer if user_peer != 0 else Authority.local_peer_id()


## Requisiten in der Halle nachführen (1 Hz): Kreidezahlen der Lagertafel (nur für den Nachschub lesbar, sonst
## verwischt), Fähnchen am Fahrtenbrett an der Stelle ihrer Kolonne.
func update_hall_props() -> void:
	if history != null:
		history.sample(NationView.new(nation_id), SimClock.now_s())
	if chalk != null:
		var t := chalk_text(nation_id, is_holder(local_reader()))
		if chalk.text != t:
			chalk.text = t
		chalk.modulate.a = 0.92 if is_holder(local_reader()) else 0.45
	if not route_pins.is_empty():
		var cs := ConvoyService.current
		var flags: Array = []
		if cs != null:
			for c in cs.convoys(nation_id):
				if c.kind == Convoy.Kind.TRUCKS and c.state != Convoy.State.IDLE and c.state != Convoy.State.LOST:
					flags.append(AkteSupply.progress(cs, c))
		for i in route_pins.size():
			var pin: Node3D = route_pins[i]
			var f: float = flags[i] if i < flags.size() else 0.0
			if i < flags.size():
				pin.position = Vector3(lerpf(-0.36, 0.36, f), 0.16 - i * 0.12, 0.0)
			else:
				pin.position = Vector3(-0.36 + i * 0.06, -0.34, 0.0)      # im Kasten (frei)


func _on_alarm(nation: int, _count: int) -> void:
	if nation == nation_id:
		ring_bell()


## Alarmstart-Glocke läuten: echte Aufnahme „alarm_bell“ (Schleife, nach BELL_S aus), Schale schwingt.
func ring_bell() -> void:
	bell_rings += 1
	_bell_t = 0.0
	var sd := SoundDirector.instance
	if sd != null and is_instance_valid(sd) and bell != null and bell.is_inside_tree():
		_bell_voice = sd.play_3d("alarm_bell", bell.global_position, "Umgebung", 2.0, 1.0, 30.0)


## Feldtelefon klingeln (synthetisiert, SynthBells „phone_ring“) – am Pult mit Telefon, sonst am Korb.
func ring_phone() -> void:
	phone_rings += 1
	SynthBells.register()
	var sd := SoundDirector.instance
	var at: Node3D = phone if phone != null else basket
	if sd != null and is_instance_valid(sd) and at != null and at.is_inside_tree():
		sd.play_3d("phone_ring", at.global_position, "Umgebung", 0.0, 1.0, 12.0)


## Kreidezahlen der Lagertafel: Platz-Lager mit Zahlen; readable = false → verwischt (Ziffern unleserlich).
static func chalk_text(nation: int, readable: bool) -> String:
	var ne: NationEconomy = Economy.current.nation(nation) if Economy.current != null else null
	if ne == null:
		return ""
	var rows := PackedStringArray()
	for pair in [[&"fuel_store", Goods.AVGAS, "Benzin"], [&"ammo_bunker", Goods.AMMO_792, "MG-Mun."],
			[&"ammo_bunker", Goods.BOMB50, "Bomben 50"], [&"depot", Goods.AVGAS, "Depot Benz."]]:
		var s := ne.first_of(pair[0])
		if s == null:
			continue
		var v := roundi(Goods.available(ne.store(s.id), pair[1]))
		var num := OperationsFile._num(float(v))
		if not readable:
			num = num.replace("0", "~").replace("1", "~").replace("2", "~").replace("3", "~").replace("4", "~") \
				.replace("5", "~").replace("6", "~").replace("7", "~").replace("8", "~").replace("9", "~")
		rows.append("%s  %s" % [pair[2], num])
	return "\n".join(rows)

func context(peer: int) -> WorkplaceContext:
	var c := WorkplaceContext.new(NationView.new(nation_id), role(), peer)
	c.nation_ai = nation_ai
	return c


func is_holder(peer: int) -> bool:
	var rs := RoleService.current
	return rs != null and peer > 0 and rs.occupant(nation_id, role()) == peer


func inbox_count() -> int:
	return Laufzettel.current.inbox(nation_id, role()).size() if Laufzettel.current != null else 0


func status_text(peer: int) -> String:
	if place_id == Workplaces.PILOTS:
		return "Einsatztafel der Piloten – jeder Flugzeugführer kann hier Aufträge annehmen."
	var rs := RoleService.current
	var o := rs.occupant(nation_id, role()) if rs != null else 0
	if o == peer and peer > 0:
		return "Ihr Arbeitsplatz – Sie führen %s." % PegBoard.role_title(role())
	if o == 0:
		return "Die KI führt %s. „Namensschild hierher holen“, um hier selbst zu arbeiten (oder am Steckbrett aufhängen)." % PegBoard.role_title(role())
	return "%s führt %s." % [ServerRequests.name_of(o), PegBoard.role_title(role())]


## Alles, was die Oberfläche zeigt: {title, status, hint, lines, actions, inbox, slips}. Nur Daten des Ortes.
func content(peer: int) -> Dictionary:
	var view := NationView.new(nation_id)
	var now := SimClock.now_s()
	var out := {title = Workplaces.title(place_id), status = status_text(peer), hint = String(Workplaces.HINTS.get(place_id, "")),
		lines = Workplaces.lines(place_id, view, now), actions = [], inbox = [], slips = []}
	var holder := is_holder(peer) or place_id == Workplaces.PILOTS
	if place_id == Workplaces.PILOTS:
		out.actions = _pilot_actions()
	elif holder:
		out.actions = RoleTabs.actions(context(peer))
		# M4.13: was die Akte selbst bedienbar zeigt, steht nicht noch einmal in der Mappe – Wald-Halt/Weiterfahren
		# (Fahrplan), Sonderschicht/Betriebsart (Blatt „Betriebe“), Bauliste hoch/streichen (Blatt „Bauliste“),
		# gründliche Instandsetzung (Lageplan: Anlage anwählen)
		var in_akte := {Workplaces.SUPPLY: [RoleCommand.CONVOY_HALT, RoleCommand.CONVOY_RESUME, RoleCommand.EXTRA_SHIFT, RoleCommand.SET_FACTORY_MODE],
			Workplaces.FIELD: [RoleCommand.REORDER_BUILD, RoleCommand.CANCEL_BUILD]}
		var drop: Array = in_akte.get(place_id, [])
		if not drop.is_empty():
			out.actions = out.actions.filter(func(a): return not StringName(a.cmd.get("kind", &"")) in drop)
	out.actions.append_array(_role_actions(peer))
	if Laufzettel.current != null and place_id != Workplaces.PILOTS:
		for r in Laufzettel.current.inbox(nation_id, role()):
			var e := {id = r.id, label = "Laufzettel von %s: %s" % [RoleService.ROLE_NAMES[r.from_role], Laufzettel.title(r.kind)],
				left_s = maxf(0.0, r.deadline_s - now), choices = []}
			if r.kind == Laufzettel.QUERY:
				e.label = String(r.payload.get("label", "Rückfrage"))
			elif SquadronPlanner.blocked_reason(r) == &"no_aircraft":
				e.label += " – zurzeit keine Maschine frei"
			if is_holder(peer) and r.kind == Laufzettel.QUERY:
				e.choices = [{label = "Bleibt – Auftrag gilt", cmd = {kind = SLIP_ANSWER, request_id = r.id, choice = &"accept"}},
					{label = "Zurückziehen", cmd = {kind = SLIP_ANSWER, request_id = r.id, choice = &"decline"}}]
			elif is_holder(peer):
				e.choices = [{label = "Erledigen", cmd = {kind = SLIP_ANSWER, request_id = r.id, choice = &"accept"}},
					{label = "Ablehnen", cmd = {kind = SLIP_ANSWER, request_id = r.id, choice = &"decline"}},
					{label = "Rückfrage an %s" % RoleService.ROLE_NAMES[r.from_role], cmd = {kind = SLIP_QUERY, request_id = r.id}}]
			out.inbox.append(e)
	if holder:
		for k in Laufzettel.FROM.get(role(), []):
			if k == Laufzettel.ESCORT and Laufzettel.escort_candidate(nation_id) == null:
				continue
			var to: int = Laufzettel.TO_ROLE[k]
			out.slips.append({label = "Laufzettel an %s: %s" % [RoleService.ROLE_NAMES[to], Laufzettel.title(k)],
				cmd = {kind = SLIP_SEND, slip = k, payload = {}}, group = "Laufzettel schreiben"})
	return out


## Rolle am Pult holen/abgeben (nur frei = KI bzw. eigene Rolle; Mitspieler-Rollen nur am Steckbrett sichtbar).
func _role_actions(peer: int) -> Array:
	var rs := RoleService.current
	if place_id == Workplaces.PILOTS or rs == null or peer <= 0:
		return []
	var o := rs.occupant(nation_id, role())
	if o == 0:
		return [{label = TAKE_LABEL, cmd = {kind = TAKE_ROLE}, group = "Rolle"}]
	if o == peer:
		return [{label = RELEASE_LABEL, cmd = {kind = RELEASE_ROLE}, group = "Rolle"}]
	return []


func _pilot_actions() -> Array:
	var out: Array = []
	var bus := RequestBus.current
	if bus == null:
		return out
	for r in bus.open_for(nation_id, RoleService.Role.PILOT):
		var what := String(r.payload.get("label", String(r.kind)))
		out.append({label = "Annehmen: %s" % what, cmd = {kind = PILOT_ANSWER, request_id = r.id, choice = &"accept"}, group = "Aufträge"})
		out.append({label = "Ablehnen: %s" % what, cmd = {kind = PILOT_ANSWER, request_id = r.id, choice = &"decline"}, group = "Aufträge"})
	return out


## Befehl vom Pult. Rückgabe RoleService.Result.
func request(peer: int, cmd: Dictionary) -> int:
	var k: StringName = StringName(cmd.get("kind", &""))
	match k:
		SLIP_SEND:
			if Laufzettel.current == null:
				return RoleService.Result.INVALID
			if place_id != Workplaces.PILOTS and not is_holder(peer):
				return RoleService.Result.NOT_OCCUPANT
			var id := Laufzettel.current.send(peer, nation_id, role(), StringName(cmd.get("slip", &"")), cmd.get("payload", {}))
			return RoleService.Result.OK if id != 0 else RoleService.Result.INVALID
		SLIP_ANSWER:
			if Laufzettel.current == null:
				return RoleService.Result.INVALID
			var slip_id := int(cmd.get("request_id", 0))
			if Laufzettel.current.answer(peer, slip_id, StringName(cmd.get("choice", &""))):
				return RoleService.Result.OK
			var open: RequestBus.Request = RequestBus.current.get_request(slip_id) if RequestBus.current != null else null
			return RoleService.Result.NO_AIRCRAFT if is_holder(peer) \
				and SquadronPlanner.blocked_reason(open) == &"no_aircraft" else RoleService.Result.NOT_OCCUPANT
		SLIP_QUERY:
			if Laufzettel.current == null:
				return RoleService.Result.INVALID
			return RoleService.Result.OK if Laufzettel.current.query(peer, int(cmd.get("request_id", 0))) != 0 \
				else RoleService.Result.NOT_OCCUPANT
		TAKE_ROLE:
			if place_id == Workplaces.PILOTS:
				return RoleService.Result.BAD_ROLE
			return PegBoard.hang(RoleService.current, peer, nation_id, role())
		RELEASE_ROLE:
			if place_id == Workplaces.PILOTS:
				return RoleService.Result.BAD_ROLE
			return PegBoard.unhang(RoleService.current, peer, nation_id, role())
		PILOT_ANSWER:
			var bus := RequestBus.current
			var r := bus.get_request(int(cmd.get("request_id", 0))) if bus != null else null
			if r == null or r.to_role != RoleService.Role.PILOT or r.nation != nation_id:
				return RoleService.Result.INVALID
			return RoleService.Result.OK if bus.answer(r.id, StringName(cmd.get("choice", &"")), peer) else RoleService.Result.INVALID
	if k == AkteWorkshop.ARMS_DECIDE:
		# M4.9: Bewaffnungswunsch entscheiden (nur Werkstattbüro, nur Rolleninhaber – prüft ArmsWishes.decide)
		if place_id != Workplaces.WORKSHOP:
			return RoleService.Result.NOT_ALLOWED
		var c2 := cmd.duplicate()
		c2.erase("kind")
		return ServerRequests.arms_decide(peer, nation_id, int(cmd.get("aircraft_id", 0)), StringName(cmd.get("choice", &"")), c2)
	if k == Council.PROPOSE:
		# M4.8 (Teil B Punkt 4): Werkstattbüro schlägt am Zeichenbrett eine Forschungsrichtung vor – entschieden wird
		# am Lagetisch (Abstimmung, Glocke). Andere Themen und Plätze: nur am Lagetisch.
		if place_id != Workplaces.WORKSHOP or int(cmd.get("topic", -1)) != Council.Topic.RESEARCH or Council.current == null:
			return RoleService.Result.NOT_ALLOWED
		if not is_holder(peer):
			return RoleService.Result.NOT_OCCUPANT
		return Council.current.propose(peer, nation_id, Council.Topic.RESEARCH, cmd.get("cmd", {}))
	if Council.is_big(k, cmd):
		return RoleService.Result.NOT_ALLOWED     # große Entscheidungen nur am Lagetisch (Abstimmung)
	var rs := RoleService.current
	if rs == null:
		return RoleService.Result.INVALID
	return rs.submit(peer, nation_id, role(), cmd)


# --- Requisiten je Ort -------------------------------------------------------------------------------------------

func _build_props() -> void:
	var props := Node3D.new()
	props.name = "Requisiten"
	add_child(props)
	match place_id:
		Workplaces.SUPPLY:
			HallProps.desk(props)
			HallProps.chair(props, Vector3(0, 0, 0.75), 0.0)   # M4.9: Lehne hinten, Sitz zum Pult
			basket = HallProps.inbox(props, Vector3(-0.55, 0.78, -0.15))
			var b := HallProps.board(props, 1.4, 0.9, Color(0.14, 0.20, 0.17), "LAGER", Vector3(-0.45, 1.75, -0.55))
			# M4.8: echte Kreidezahlen statt Raster (nur der Nachschub kann sie lesen)
			chalk = HallProps.label(b, "", Vector3(-0.60, 0.24, 0.02), 0.0030, 26, Color(0.93, 0.93, 0.88))
			chalk.name = "Kreidezahlen"
			chalk.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			chalk.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			chalk.line_spacing = 2.0
			history = StockHistory.new()
			var f := HallProps.board(props, 0.9, 0.9, Color(0.62, 0.48, 0.30), "FAHRTENBRETT", Vector3(0.85, 1.75, -0.55))
			for k in 4:                           # Strecken (Schnüre) auf dem Brett
				HallProps.box(f, Vector3(0.74, 0.006, 0.004), HallProps.mat("schnur", Color(0.25, 0.18, 0.10), 1.0), Vector3(0, 0.16 - k * 0.12, 0.018))
			for i in 4:
				var pin := Node3D.new()
				pin.name = "Faehnchen_%d" % i
				f.add_child(pin)
				pin.position = Vector3(-0.36 + i * 0.06, -0.34, 0.0)
				var m := HallProps.cyl(pin, 0.015, 0.015, 0.03, HallProps.mat("stift_%d" % i, [Color(0.7, 0.1, 0.1), Color(0.1, 0.3, 0.7), Color(0.1, 0.5, 0.2), Color(0.8, 0.7, 0.1)][i]),
					Vector3(0, 0, 0.03), Vector3(PI * 0.5, 0, 0))
				m.set_meta("keep", true)          # bewegt sich – nicht mit den Requisiten zusammenfassen
				route_pins.append(pin)
			phone = HallProps.phone(props, Vector3(0.66, 0.78, 0.14), -0.3)
		Workplaces.RECON:
			HallProps.light_table(props)
			HallProps.chair(props, Vector3(0, 0, 0.75), 0.0)   # M4.9: Lehne hinten, Sitz zum Pult
			basket = HallProps.inbox(props, Vector3(0.62, 0.82, 0.18))
			HallProps.receiver(props, Vector3(0.62, 0.82, -0.24), -0.45)     # M4.13 Büro 3D: Pultmitte frei für die Mappen
			var b := HallProps.board(props, 1.5, 0.95, Color(0.20, 0.24, 0.22), "ZIELKARTEI", Vector3(0, 1.8, -0.55))
			HallProps.chalk_grid(b, 1.5, 0.95, 4, 3)
		Workplaces.FIELD:
			HallProps.desk(props)
			HallProps.chair(props, Vector3(0, 0, 0.75), 0.0)   # M4.9: Lehne hinten, Sitz zum Pult
			basket = HallProps.inbox(props, Vector3(-0.55, 0.78, -0.15))
			phone = HallProps.phone(props, Vector3(0.62, 0.78, -0.2), -0.3)
			HallProps.phone(props, Vector3(0.62, 0.78, 0.16), -0.2)
			var b := HallProps.board(props, 1.3, 0.9, Color(0.18, 0.30, 0.55), "BAUPLAN", Vector3(-0.4, 1.75, -0.55))
			HallProps.chalk_grid(b, 1.3, 0.9, 2, 3)
			HallProps.board(props, 0.8, 0.9, Color(0.14, 0.20, 0.17), "POSTEN", Vector3(0.75, 1.75, -0.55))
			bell = HallProps.alarm_bell(props, Vector3(-1.32, 1.95, -0.52))
		Workplaces.WORKSHOP:
			HallProps.desk(props)
			HallProps.chair(props, Vector3(0, 0, 0.75), 0.0)   # M4.9: Lehne hinten, Sitz zum Pult
			basket = HallProps.inbox(props, Vector3(-0.55, 0.78, -0.15))
			var b := HallProps.board(props, 1.5, 0.95, Color(0.14, 0.20, 0.17), "WARTUNG", Vector3(0, 1.8, -0.55))
			HallProps.chalk_grid(b, 1.5, 0.95, 5, 4)
			HallProps.drafting_board(props, Vector3(1.55, 0, 0.1), -0.4)
		Workplaces.PILOTS:
			var b := HallProps.board(props, 3.0, 1.3, Color(0.14, 0.20, 0.17), "EINSATZTAFEL", Vector3(0, 1.65, -0.45))
			HallProps.chalk_grid(b, 3.0, 1.3, 4, 5)
			HallProps.bench(props, Vector3(0, 0, 1.6), PI, 2.4)
			HallProps.box(props, Vector3(3.2, 0.9, 0.35), HallProps.wood("pult", Color(0.62, 0.44, 0.28), 1.6), Vector3(0, 0.45, -0.3))
			HallProps.wall_lamp(props, Vector3(0, 2.55, -0.5), 0.0, 1.5)
			HallProps.mug(props, Vector3(1.1, 0.9, -0.3))
	_dress_desk(props)


## M4.9 (PO 25.12.: geordnete Ecken, Kleinkram, Lampen stehen auf den Pulten): Tafeln mit Wandhaltern an der Wand des
## Anbaus, Schreibtischlampe, Tasse, Papiere, Schreibmaschine (Schreibstube, Flugleitung).
func _dress_desk(props: Node3D) -> void:
	for t: Node3D in props.find_children("Tafel", "Node3D", true, false):
		if t.has_meta("size"):
			var sz: Vector2 = t.get_meta("size")
			HallProps.board_cleats(t, sz.x, sz.y, 0.05)
	if place_id == Workplaces.PILOTS:
		return
	var top := 0.82 if place_id == Workplaces.RECON else 0.78
	# M4.13 Büro 3D: Mitte des Pults bleibt frei für die Mappen – Lampe hinten links, Kleinkram an die Ränder
	HallProps.desk_lamp(props, Vector3(-0.74, top, -0.33) if place_id == Workplaces.RECON else Vector3(-0.42, top, -0.3), 0.5)
	HallProps.mug(props, Vector3(0.66, top, 0.24) if place_id != Workplaces.RECON else Vector3(0.66, top, 0.3))
	match place_id:
		Workplaces.SUPPLY:
			HallProps.typewriter(props, Vector3(0.52, top, -0.2), -0.12)
			HallProps.papers(props, Vector3(-0.66, top, 0.22), 5)
		Workplaces.FIELD:
			HallProps.typewriter(props, Vector3(0.05, top, -0.36), 0.05)
		Workplaces.WORKSHOP:
			HallProps.papers(props, Vector3(0.62, top, -0.18), 6)
		Workplaces.RECON:
			HallProps.papers(props, Vector3(0.62, top, -0.1), 3)
