class_name BueroKpis
extends RefCounted
## M4.13 „Büro übersichtlicher“ (docs/recherche_buero_ui.md Regel 1/2): Lage-Kurzfassung oben am Pult – 3 bis 5
## Kennzahlen je Arbeitsplatz mit Trendpfeil. Reine Anzeige aus dem, was der Platz ohnehin sehen darf (Blatt der
## Betriebsakte bzw. NationView.own() für die eigenen Lager) – keine Feindlage am Nachschub, keine Fabriken an der
## Werkstatt. Kennzahl: {key, label, value (Text), num (für den Trend), up_good, warn (0 gut, 1 Achtung, 2 kritisch), hint}.
## Der Trend vergleicht mit dem Wert vor TREND_S Partiesekunden (Trend, je Arbeitsplatz gehalten).

const TREND_S := 120.0


## Verlauf der Kennzahlen (nur Anzeige, SimClock-Zeit): je Schlüssel Wertepaare [t, num].
class Trend:
	extends RefCounted
	var hist := {}

	func sample(items: Array, now_s: float) -> void:
		for k in items:
			if not k.has("num"):
				continue
			var a: Array = hist.get(k.key, [])
			if a.is_empty() or now_s - float(a[a.size() - 1][0]) >= 10.0:
				a.append([now_s, float(k.num)])
			while a.size() > 2 and now_s - float(a[1][0]) > TREND_S:
				a.pop_front()
			hist[k.key] = a

	## −1 fällt, 0 gleich, 1 steigt (gegen den ältesten Wert im Fenster, Schwelle 2 % bzw. 1 Stück).
	func of(key: String, num: float) -> int:
		var a: Array = hist.get(key, [])
		if a.is_empty():
			return 0
		var old := float(a[0][1])
		var eps := maxf(absf(old) * 0.02, 0.5 if absf(old) >= 1.0 else 0.005)
		if num > old + eps:
			return 1
		if num < old - eps:
			return -1
		return 0


static func _k(key: String, label: String, value: String, num: float, up_good := true, warn := 0, hint := "") -> Dictionary:
	return {key = key, label = label, value = value, num = num, up_good = up_good, warn = warn, hint = hint}


## Kennzahlen eines Platzes. sheet = OperationsFile.data(...) (Blätter des Platzes), opts wie akte_opts (history).
static func for_place(place: StringName, sheet: Dictionary, view: NationView, opts := {}) -> Array:
	var out: Array = []
	if view == null:
		return out
	var ne := view.own()
	match place:
		Workplaces.SUPPLY:
			var hist: StockHistory = opts.get("history", null)
			out.append(_stock(ne, hist, &"fuel_store", Goods.AVGAS, "Flugbenzin Platz"))
			out.append(_stock(ne, hist, &"ammo_bunker", Goods.AMMO_792, "Munition 7,92"))
			out.append(_stock(ne, hist, &"ammo_bunker", Goods.BOMB50, "Bomben 50 kg", true))
			var moving := 0
			var free := 0
			if ConvoyService.current != null:
				for c in ConvoyService.current.convoys(view.nation_id):
					if c.kind != Convoy.Kind.TRUCKS or c.state == Convoy.State.LOST or c.alive_trucks().is_empty():
						continue
					if c.state == Convoy.State.IDLE:
						free += 1
					else:
						moving += 1
			out.append(_k("kolonnen", "Kolonnen", "%d unterwegs · %d frei" % [moving, free], float(moving), true, 0,
				"Lkw-Kolonnen der Nation: unterwegs (laden, fahren, halten, entladen, zurück) und frei im Depot."))
			out.append(_stock(ne, hist, &"depot", Goods.AVGAS, "Depot Flugbenzin"))
		Workplaces.WORKSHOP:
			var ready := ne.aircraft.ready if ne != null and ne.aircraft != null else 0
			var use := ne.aircraft.in_use.size() if ne != null and ne.aircraft != null else 0
			out.append(_k("bereit", "Maschinen bereit", "%d  (%d im Einsatz)" % [ready, use], float(ready), true, 2 if ready == 0 else 0,
				"Einsatzbereite Maschinen im Kontingent (AircraftPool) und Maschinen im Einsatz."))
			var hurt := 0
			for sec in sheet.get("sections", []):
				if sec.get("kind", &"") == &"aircraft":
					for c in sec.cards:
						if float(c.health) < 0.85 or bool(c.unrepairable):
							hurt += 1
			out.append(_k("reparatur", "Reparatur nötig", str(hurt), float(hurt), false, 1 if hurt > 0 else 0,
				"Maschinen mit Zellenfestigkeit unter 85 % oder nicht reparierbaren Schäden (Wartungskarten)."))
			out.append(_research(ne))
			var open := 0
			if ArmsWishes.current != null:
				for w in ArmsWishes.current.list(view.nation_id):
					if int(w.state) == ArmsWishes.State.OPEN:
						open += 1
			out.append(_k("wuensche", "Wünsche offen", str(open), float(open), false, 1 if open > 0 else 0,
				"Bewaffnungswünsche der Piloten, über die die Werkstatt noch entscheiden muss (Blatt „Wünsche“)."))
		Workplaces.RECON:
			var recs := AkteRecon.records(view, SimClock.now_s())
			var unsure := recs.filter(func(r): return bool(r.unsure) and not bool(r.pinned)).size()
			var unpinned := recs.filter(func(r): return not bool(r.pinned)).size()
			out.append(_k("ziele", "Bekannte Ziele", str(recs.size()), float(recs.size()), true, 0, "Feindziele im eigenen Wissen (Zielkartei)."))
			out.append(_k("unsicher", "Unsichere Meldungen", str(unsure), float(unsure), false, 1 if unsure > 0 else 0,
				"Meldungen mit geringer Güte (z. B. Horchfunk): prüfen, stecken oder verwerfen."))
			out.append(_k("ungesteckt", "Nicht gesteckt", str(unpinned), float(unpinned), false, 1 if unpinned > 0 else 0,
				"Ziele, die noch nicht auf dem Lagetisch stecken – der Stab sieht sie erst gesteckt."))
			var pl := view.plots().filter(func(p): return p.owner_nation != view.nation_id).size()
			out.append(_k("luft", "Feindverbände", str(pl), float(pl), false, 2 if pl > 0 else 0, "Gemeldete Feindverbände in der Luft (Posten, Piloten)."))
		Workplaces.FIELD:
			var hurt := 0
			var orders := 0
			var blocked := 0
			var guns := "–"
			var mode := 0
			for sec in sheet.get("sections", []):
				match sec.get("kind", &""):
					&"plan":
						hurt = (sec.items as Array).filter(func(it): return int(it.state) != Structure.State.INTACT).size()
					&"buildlist":
						orders = (sec.orders as Array).size()
						blocked = (sec.orders as Array).filter(func(o): return String(o.blocked) != "").size()
					&"flak":
						guns = "%d/%d" % [int(sec.ready), int(sec.guns)]
						mode = int(sec.mode)
			out.append(_k("schaeden", "Schäden am Platz", str(hurt), float(hurt), false, 2 if hurt > 1 else (1 if hurt > 0 else 0),
				"Beschädigte oder zerstörte Anlagen im Umkreis des Platzes (Bauplan)."))
			out.append(_k("bauliste", "Bauliste", "%d%s" % [orders, (" · %d gesperrt" % blocked) if blocked > 0 else ""], float(orders), false,
				1 if blocked > 0 else 0, "Aufträge der Bautrupps; gesperrt = kein Bauholz, kein Trupp oder kein Weg."))
			out.append(_k("flak", "Flak", "%s · %s" % [guns, ["frei", "halten", "Sektoren"][clampi(mode, 0, 2)]], 0.0, true, 1 if mode == 1 else 0,
				"Flak-Stellungen einsatzbereit/gesamt und Feuerfreigabe (Fernsprecher)."))
			var pl2 := view.plots().filter(func(p): return p.owner_nation != view.nation_id).size()
			out.append(_k("luft", "Feindverbände", str(pl2), float(pl2), false, 2 if pl2 > 0 else 0, "Postenmeldungen: Feindverbände in der Luft."))
		Workplaces.PILOTS:
			var orders2 := 0
			var reqs := 0
			var bounties := 0
			for sec in sheet.get("sections", []):
				match sec.get("kind", &""):
					&"chalkboard":
						orders2 = (sec.orders as Array).size()
						bounties = (sec.bounties as Array).size()
					&"requests":
						reqs = (sec.requests as Array).size()
			out.append(_k("auftraege", "Aufträge", str(orders2), float(orders2), true, 0, "Aufträge des Staffelplaners auf der Einsatztafel."))
			out.append(_k("anfragen", "Anfragen an Sie", str(reqs), float(reqs), false, 1 if reqs > 0 else 0, "Offene Anfragen an die Piloten: annehmen oder ablehnen."))
			out.append(_k("kopfgeld", "Kopfgelder", str(bounties), float(bounties), true, 0, "Vom Einsatzleiter ausgesetzte Kopfgelder auf Ziele."))
			var ready2 := ne.aircraft.ready if ne != null and ne.aircraft != null else 0
			out.append(_k("bereit", "Maschinen bereit", str(ready2), float(ready2), true, 2 if ready2 == 0 else 0, "Einsatzbereite Maschinen am Platz."))
	return out


## Füllstand einer Ware in einem Lager: „63 %“ oder Stückzahl, mit Reichweite aus dem Verlauf („≈ 12 min“).
static func _stock(ne: NationEconomy, hist: StockHistory, store_def: StringName, good: StringName, label: String, count := false) -> Dictionary:
	var key := "%s:%s" % [store_def, good]
	var s := ne.first_of(store_def) if ne != null else null
	var st: Object = ne.store(s.id) if s != null else null
	if st == null:
		return _k(key, label, "–", 0.0)
	var cap := NationEconomy.capacity_of(st, good)
	var v := Goods.available(st, good)
	var f := clampf(v / cap, 0.0, 1.0) if cap > 0.0 and cap < INF else 0.0
	var mn := ne.min_stock_of(s.id, good)
	var reach := hist.reach_min(store_def, good) if hist != null else INF
	var warn := 0
	if (mn > 0.0 and v < mn) or f < 0.25 or reach < 30.0:
		warn = 1
	if f < 0.1 or reach < 15.0:
		warn = 2
	var txt := ("%s %s" % [OperationsFile._num(v), String(Goods.UNITS.get(good, ""))]) if count else "%d %%" % roundi(f * 100.0)
	if v <= 0.0:
		txt = "leer"
		warn = 2
	elif reach < 90.0:
		txt += " · ≈ %d min" % maxi(1, roundi(reach))
	var hint := "%s im %s: %s von %s %s%s%s." % [Goods.display_name(good), s.def.display_name, OperationsFile._num(v),
		OperationsFile._num(cap), String(Goods.UNITS.get(good, "")), (" · Mindestmarke %s" % OperationsFile._num(mn)) if mn > 0.0 else "",
		(" · reicht beim jetzigen Verbrauch etwa %d min" % roundi(reach)) if reach < INF else ""]
	return _k(key, label, txt, v if count else f, true, warn, hint)


## Laufende Forschung (nur Name und Fortschritt; Werkstatt schlägt vor, der Lagetisch entscheidet).
static func _research(ne: NationEconomy) -> Dictionary:
	if ne == null or ne.research == null:
		return _k("forschung", "Forschung", "–", 0.0)
	var r := ne.research
	if r.current == &"":
		return _k("forschung", "Forschung", "nichts gewählt", 0.0, true, 1, "Das Institut sammelt Punkte – am Zeichenbrett vorschlagen, am Lagetisch entscheiden.")
	var nd := r.node(r.current)
	var c := r.current_cost(r.current)
	var f := clampf(r.progress / c, 0.0, 1.0) if c > 0.0 else 0.0
	var nm: String = nd.display_name if nd != null else String(r.current)
	return _k("forschung", "Forschung", "%d %% · %s" % [roundi(f * 100.0), nm], f, true, 0,
		"In Arbeit: %s, %d von %d FP." % [nm, roundi(r.progress), roundi(c)])
