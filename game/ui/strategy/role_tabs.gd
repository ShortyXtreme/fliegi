class_name RoleTabs
extends RefCounted
## M4 (Strang R, Pakete R4/R5): Inhalte der Reiter am Planungstisch. actions() liefert die Befehle
## eines Reiters als Daten ({label, cmd, group}) – headless prüfbar; fill() baut daraus Knöpfe.
## Jeder Knopf geht über StrategyMap.request() -> RoleService.submit() (nie direkt an die Systeme).
## Zahlen (Lager) nur im Reiter der zuständigen Rolle am Tisch (StrategyMap.stock_lines()).
##  * Einsatzleiter: Lagebesprechung (3 Vorschläge), Schwerpunkt 1/2 auf Auswahl, Großangriff,
##    Kopfgeld 25/50 %, Notreparatur, Sonderkonvoi, Forschung.
##  * Nachschub: Kolonnen zu den Platz-Lagern, Begleitschutz, Wald-Halt/Weiter, Engpässe mit
##    Sonderschicht, Munitionsfabrik umstellen, Mindestbestand Flugbenzin ±.
##  * Platzleitung: Bauliste (hoch/streichen), Reparatur gründlich/Behelf, Neubau an freien Bauplätzen,
##    Plot-Tisch mit Alarmstart und Vektor.
##  * Werkstatt: Ausrüstung je Maschine (Jäger / Jabo leicht / Jabo schwer), Forschung.
## Für alle: Rückgängig (30 s) der eigenen letzten Befehle.

const STORES: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]
const NEW_BUILDS: Array[StringName] = [&"flak_position", &"reserve_store", &"decoy"]


static func _a(label: String, kind: StringName, args := {}, group := "") -> Dictionary:
	return {label = label, cmd = RoleCommand.make(kind, args), group = group}


## Befehle des aktiven Reiters (nur am Tisch und nur, wenn der Spieler die Rolle hält).
static func actions(map: StrategyMap) -> Array:
	var out: Array = []
	if map.view == null or not MapAccess.can_plan(map.access) or not map.is_occupant():
		return out
	var n := map.view.nation_id
	var ne := map.view.own()
	match map.tab:
		RoleService.Role.COMMAND:
			out += _command(map, n, ne)
		RoleService.Role.SUPPLY:
			out += _supply(map, n, ne)
		RoleService.Role.FIELD:
			out += _field(map, n, ne)
		RoleService.Role.WORKSHOP:
			out += _workshop(map, n, ne)
	var sug := suggestion(map)
	if not sug.is_empty() and RoleCommand.is_allowed(map.tab, StringName(sug.cmd.get("kind", &""))):
		out.push_front(_a("KI-Vorschlag: %s – %s" % [CommandText.verb(sug.cmd.kind), sug.reason], sug.cmd.kind,
			sug.cmd, "Vorschlag"))
	if RoleDesk.current != null:
		for u in RoleDesk.current.undoable_for(n, map.peer):
			out.append(_a("Rückgängig: %s (%d s)" % [CommandText.verb(u.kind), ceili(float(u.left_s))],
				RoleCommand.UNDO, {command_seq = u.seq}, "Rückgängig"))
	return out


static func _command(map: StrategyMap, n: int, ne: NationEconomy) -> Array:
	var out: Array = []
	var d: RoleDesk.NationDesk = RoleDesk.current.desk(n) if RoleDesk.current != null else null
	if d != null:
		for i in d.briefing.size():
			var o: Dictionary = d.briefing[i]
			out.append(_a("%s – Wirkung %.0f %%, Risiko %s, %d Maschinen" % [o.title, float(o.effect_pct), o.risk, int(o.aircraft)],
				RoleCommand.ACCEPT_BRIEFING, {option = i}, "Lagebesprechung"))
	var sel := map.selected_id
	if sel != 0 and map.view.can_target(sel):
		for slot in 2:
			out.append(_a("Schwerpunkt %d auf Auswahl" % (slot + 1), RoleCommand.SET_FOCUS, {target_id = sel, slot = slot}, "Ziel"))
		out.append(_a("Großangriff (3 Befehlspunkte)", RoleCommand.ORDER_MAJOR_RAID, {target_id = sel}, "Ziel"))
		for b in [25, 50]:
			out.append(_a("Kopfgeld +%d %%" % b, RoleCommand.POST_BOUNTY, {target_id = sel, bonus = b}, "Ziel"))
	elif map.selected_pos != Vector3.INF and sel == 0:
		out.append(_a("Schwerpunkt 2 auf Ort (Aufklärung/Schutz)", RoleCommand.SET_FOCUS, {pos = map.selected_pos, slot = 1}, "Ziel"))
	if d != null:
		for slot in 2:
			if not (d.focus[slot] as Dictionary).is_empty():
				out.append(_a("Schwerpunkt %d aufheben" % (slot + 1), RoleCommand.CLEAR_FOCUS, {slot = slot}, "Ziel"))
	if ne != null:
		if sel != 0 and ne.structure(sel) != null and ne.structure(sel).state != Structure.State.INTACT:
			out.append(_a("Notreparatur (2 Befehlspunkte)", RoleCommand.ORDER_EMERGENCY_REPAIR, {structure_id = sel}, "Befehle"))
		for id in [&"fuel_store", &"ammo_bunker"]:
			var s := ne.first_of(id)
			if s != null:
				out.append(_a("Sonderkonvoi → %s (2 Befehlspunkte)" % s.def.display_name, RoleCommand.ORDER_SPECIAL_CONVOY,
					{to_store = s.id}, "Befehle"))
		out += _research(ne)
	return out


static func _research(ne: NationEconomy) -> Array:
	var out: Array = []
	for id in ne.research.choosable():
		var nd := ne.research.node(id)
		out.append(_a("Forschung: %s (%d FP)" % [nd.display_name if nd != null and nd.display_name != "" else String(id),
			roundi(ne.research.current_cost(id))], RoleCommand.CHOOSE_RESEARCH, {node_id = id}, "Forschung"))
	return out


static func _supply(map: StrategyMap, n: int, ne: NationEconomy) -> Array:
	var out: Array = []
	var cs := ConvoyService.current
	if ne == null:
		return out
	var depot := ne.first_of(&"depot")
	if cs != null and depot != null:
		for id in STORES:
			var s := ne.first_of(id)
			if s == null:
				continue
			var cargo := cs.special_cargo(n, s.id)
			for g in cargo.keys():
				cargo[g] = minf(float(cargo[g]), Goods.available(ne.store(depot.id), g))
				if float(cargo[g]) <= 0.0:
					cargo.erase(g)
			if not cargo.is_empty():
				out.append(_a("Kolonne Depot → %s" % s.def.display_name, RoleCommand.DISPATCH_CONVOY,
					{from_store = depot.id, to_store = s.id, cargo = cargo, escort = false}, "Fahrplan"))
		for c in cs.convoys(n):
			if c.kind != Convoy.Kind.TRUCKS:
				continue
			if c.is_moving():
				out.append(_a("Kolonne %d: Wald-Halt" % c.number, RoleCommand.CONVOY_HALT, {convoy_id = c.id, forest = true}, "Kolonnen"))
				if c.escort_request == 0:
					out.append(_a("Kolonne %d: Begleitschutz anfordern" % c.number, RoleCommand.REQUEST_ESCORT, {convoy_id = c.id}, "Kolonnen"))
			elif c.state == Convoy.State.HALT:
				out.append(_a("Kolonne %d: weiterfahren" % c.number, RoleCommand.CONVOY_RESUME, {convoy_id = c.id}, "Kolonnen"))
	for s in ne.structures:
		var b := ne.bottleneck(s.id)
		if s.def != null and (not s.def.outputs.is_empty() or not s.def.modes.is_empty()) and s.state != Structure.State.DESTROYED:
			out.append(_a("%s: %s – Sonderschicht" % [s.def.display_name, Bottleneck.text(b)], RoleCommand.EXTRA_SHIFT,
				{structure_id = s.id}, "Engpässe"))
	var f := ne.first_of(&"ammo_factory")
	if f != null:
		for m in f.def.modes:
			if StringName(m.id) != f.mode:
				out.append(_a("Munitionsfabrik: %s" % Bottleneck.mode_text(StringName(m.id)), RoleCommand.SET_FACTORY_MODE,
					{structure_id = f.id, mode = StringName(m.id)}, "Engpässe"))
	var fs := ne.first_of(&"fuel_store")
	if fs != null:
		var cur := ne.min_stock_of(fs.id, Goods.AVGAS)
		for dv in [1000.0, -1000.0]:
			if cur + dv >= 0.0:
				out.append(_a("Mindestbestand Flugbenzin %s" % ("höher" if dv > 0 else "niedriger"), RoleCommand.SET_MIN_STOCK,
					{store_id = fs.id, good = Goods.AVGAS, amount = cur + dv}, "Lager"))
	return out


static func _field(map: StrategyMap, n: int, ne: NationEconomy) -> Array:
	var out: Array = []
	var bs := BuildService.current
	if ne == null:
		return out
	if bs != null:
		var q: Array = bs.queue_of(n)
		for i in q.size():
			var o: BuildOrder = q[i]
			if i > 0:
				var ids := q.map(func(x): return x.id)
				var t = ids[i]
				ids[i] = ids[i - 1]
				ids[i - 1] = t
				out.append(_a("Bauliste: Auftrag %d nach oben" % o.id, RoleCommand.REORDER_BUILD, {ids = ids}, "Bauliste"))
			out.append(_a("Bauliste: Auftrag %d streichen" % o.id, RoleCommand.CANCEL_BUILD, {order_id = o.id}, "Bauliste"))
	for s in ne.structures:
		if s.state == Structure.State.INTACT or s.def == null:
			continue
		var queued := false
		if bs != null:
			for o in bs.queue_of(n):
				queued = queued or o.target_id == s.id
		if queued:
			continue
		var k := BuildOrder.Kind.REBUILD if s.state == Structure.State.DESTROYED else BuildOrder.Kind.REPAIR
		out.append(_a("%s gründlich instandsetzen" % s.def.display_name, RoleCommand.QUEUE_BUILD, {order = {kind = k, target_id = s.id}}, "Reparatur"))
		out.append(_a("%s behelfsmäßig" % s.def.display_name, RoleCommand.QUEUE_BUILD,
			{order = {kind = BuildOrder.Kind.MAKESHIFT, target_id = s.id}}, "Reparatur"))
	if Economy.current != null:
		for site in Economy.current.sites_of(&"build_slot", n):
			if Economy.current.structure_at(StringName(site.id)) != null:
				continue
			for def_id in NEW_BUILDS:
				out.append(_a("Bauplatz %s: %s" % [site.id, Economy.load_def(def_id).display_name if Economy.load_def(def_id) != null else def_id],
					RoleCommand.QUEUE_BUILD, {order = {kind = BuildOrder.Kind.NEW_BUILD, site_id = site.id, def_id = def_id}}, "Neubau"))
	var plots := map.view.plots()
	if not plots.is_empty():
		out.append(_a("Alarmstart 2 Maschinen", RoleCommand.ALARM_START, {count = 2}, "Plot-Tisch"))
		var own_air := _own_flying(n)
		for p in plots:
			for aid in own_air:
				out.append(_a("Jäger %d auf Verband %s vektorieren" % [aid, p.count_text()], RoleCommand.VECTOR,
					{aircraft_id = aid, plot_id = p.id}, "Plot-Tisch"))
	return out


## Eigene Maschinen im Einsatz (AircraftPool.in_use), aufsteigend.
static func _own_flying(n: int) -> Array:
	var out: Array = []
	if Economy.current == null:
		return out
	out.assign(Economy.current.nation(n).aircraft.in_use.keys())
	out.sort()
	return out


static func _workshop(_map: StrategyMap, n: int, ne: NationEconomy) -> Array:
	var out: Array = []
	for aid in _own_flying(n):
		for l in StoresState.Loadout.values():
			out.append(_a("Maschine %d: %s" % [aid, StoresState.LOADOUT_NAMES[l]], RoleCommand.SET_LOADOUT,
				{aircraft_id = aid, loadout = l}, "Ausrüstung"))
	if ne != null:
		out += _research(ne)
	return out


## Letzter Vorschlag der Rollen-KI dieses Reiters ({cmd, reason} oder {}): Die KI denkt weiter mit,
## auch wenn ein Mensch die Rolle hält (Vorschlagsleiste, plan_m4 Paket 14).
static func suggestion(map: StrategyMap) -> Dictionary:
	if map.nation_ai == null or not map.nation_ai.brains.has(map.tab):
		return {}
	var b: RoleBrain = map.nation_ai.brains[map.tab]
	if b.suggestion.is_empty():
		return {}
	var c: Dictionary = (b.suggestion.cmd as Dictionary).duplicate()
	for k in c.keys():
		if String(k).begins_with("_"):
			c.erase(k)
	return {cmd = c, reason = String(b.suggestion.reason)}


## Vorschlag der Rollen-KI dieses Reiters jetzt neu berechnen (ohne zu handeln, BrainPreview).
static func refresh_suggestion(map: StrategyMap) -> Dictionary:
	if map.nation_ai == null or not map.nation_ai.brains.has(map.tab):
		return {}
	BrainPreview.refresh(map.nation_ai.brains[map.tab], SimClock.now_s())
	return suggestion(map)


## M4.3 (K20): Wo kommen die Bomben her? (Tester „wo bomben“)
static func workshop_hint() -> String:
	return "Bomben: „Ausrüstung“ unten (Jabo leicht 2×50 kg / schwer 1×250 kg) oder Funk Kanal 5."


## Reiter füllen: Kurzinfo, Lagerzahlen (nur mit Recht), KI-Vorschlag, Knöpfe nach Gruppen.
static func fill(map: StrategyMap, box: VBoxContainer) -> void:
	if map.view == null:
		return
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD
	var lines := PackedStringArray()
	if not MapAccess.can_plan(map.access):
		lines.append("Nur Ansicht – planen geht am Planungstisch.")
	elif not map.is_occupant():
		lines.append("Die KI führt diese Rolle. „Übernehmen“, um selbst zu planen.")
	lines.append_array(map.stock_lines())
	if map.tab == RoleService.Role.WORKSHOP:
		lines.append(workshop_hint())
	info.text = "\n".join(lines)
	box.add_child(info)
	var group := ""
	if MapAccess.can_plan(map.access) and map.is_occupant() and map.nation_ai != null and map.nation_ai.brains.has(map.tab):
		var rb := Button.new()     # M4.2: KI denkt auf Knopfdruck mit, auch wenn der Mensch die Rolle hält
		rb.text = "KI-Vorschlag erneuern"
		rb.pressed.connect(func():
			refresh_suggestion(map)
			map.refresh())
		box.add_child(rb)
	for a in actions(map):
		if a.group != group:
			group = a.group
			var h := Label.new()
			h.text = group
			h.add_theme_color_override("font_color", Color(1.0, 0.8, 0.4))
			box.add_child(h)
		var b := Button.new()
		b.text = a.label
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART     # M4.3: lange Befehle umbrechen statt aus dem Panel zu ragen
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			map.request(map.tab, a.cmd)
			map.refresh())
		box.add_child(b)
