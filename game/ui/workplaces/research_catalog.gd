class_name ResearchCatalog
extends RefCounted
## M4.13 „Büro übersichtlicher“ (PO 01.01.2027, docs/recherche_buero_ui.md Regeln 5–10): Forschung als Ordner und
## Karteikarten – reine Anzeige, liest nur Research/Economy/WeaponCatalog der eigenen Nation (keine Regel, kein Zufall).
##  * FOLDERS: Ordner nach Wirkungsbereich (War Thunder/HOI IV), jeder Knoten liegt in genau einem Ordner.
##  * card(): Karteikarte je Knoten – Skizze, Zustand (gesperrt/verfügbar/läuft/erforscht), Kosten, Dauer beim jetzigen
##    Institutstempo, Voraussetzungen, Fortschritt und die Liste „besser ▲ / schlechter ▼“ mit Zahlen gegenüber dem
##    jetzigen Stand (rows: {label, old, new, unit, high_good, dec}). Nachteile nur, wo die Simulation sie hat.
##  * compare(): zwei Karten nebeneinander (gleiche Zeilen zusammengelegt).
##  * tree(): Abhängigkeiten als einfache Linien (Knoten + Kanten) für die Stammbaum-Leiste.

const FOLDERS := [
	[&"zelle_motor", "Zelle & Motor", &"engine"],
	[&"bewaffnung", "Bewaffnung", &"gun"],
	[&"nachschub", "Nachschub & Werke", &"truck"],
	[&"bodendienst", "Bodendienst & Flak", &"flak"],
	[&"schule", "Schule & Sanität", &"school"],
	[&"meilenstein", "Meilensteine", &"stairs"],
]
## Knoten -> [Ordner, Skizze]. Unbekannte Knoten (spätere Forschung) landen im Bodendienst mit Zahnrad.
const NODES := {
	&"high_octane": [&"zelle_motor", &"engine"],
	&"weapon_127": [&"bewaffnung", &"gun"],
	&"weapon_20": [&"bewaffnung", &"cannon"],
	&"belt_production": [&"nachschub", &"belt"],
	&"convoy_command": [&"nachschub", &"truck"],
	&"flak_director": [&"bodendienst", &"flak"],
	&"rapid_build": [&"bodendienst", &"crane"],
	&"flight_school": [&"schule", &"school"],
	&"medical": [&"schule", &"medical"],
	&"tier2": [&"meilenstein", &"stairs"],
}
## Forschungswirkung Flügelwaffe -> Waffe im Katalog.
const WEAPON_OF := {&"12.7mm": &"hmg_127", &"20mm": &"mgff_20"}
const STATE_NAMES := {&"locked": "gesperrt", &"open": "verfügbar", &"running": "läuft", &"done": "erforscht"}
const MINUS := "−"


static func folder_of(id: StringName) -> StringName:
	return NODES.get(id, [&"bodendienst"])[0]


static func sketch_of(id: StringName) -> StringName:
	return NODES.get(id, [&"", &"gear"])[1]


static func folder_name(f: StringName) -> String:
	for e in FOLDERS:
		if e[0] == f:
			return e[1]
	return String(f)


## Forschungspunkte je Minute aus dem Institut (wie NationEconomy._produce: Ausstoß × Zustand × Sonderschicht × Tempo
## × Forschungs-Multiplikatoren). 0 = Institut steht (zerstört/fehlt).
static func rate_per_min(ne: NationEconomy) -> float:
	if ne == null:
		return 0.0
	var out := 0.0
	for s in ne.structures:
		if s.def == null:
			continue
		var o := float(s.def.output_of(s.mode).get(Goods.RESEARCH, 0.0))
		if o <= 0.0:
			continue
		out += o * ne.research.mul(s.def.id, &"output.research") * ne.research.mul(s.def.id, &"output") \
			* s.output_mul() * ne.shift_mul(s.id) * MatchRules.tempo_mul()
	return out


static func state_of(r: Research, id: StringName) -> StringName:
	if r.is_done(id):
		return &"done"
	if r.current == id:
		return &"running"
	return &"open" if r.can_choose(id) else &"locked"


## Karteikarte eines Knotens (Daten, headless prüfbar).
static func card(ne: NationEconomy, id: StringName) -> Dictionary:
	var r := ne.research
	var nd := r.node(id)
	var nm: String = nd.display_name if nd != null and nd.display_name != "" else String(id)
	var st := state_of(r, id)
	var cost := r.current_cost(id)
	var left := cost - (r.progress if st == &"running" else 0.0)
	var rate := rate_per_min(ne)
	var c := {id = String(id), name = nm, folder = folder_of(id), sketch = sketch_of(id), state = st,
		state_name = STATE_NAMES[st], cost = roundi(cost), base_cost = roundi(nd.cost if nd != null else cost),
		flow = r.other_has(id) and not r.is_done(id), progress = clampf(r.progress / cost, 0.0, 1.0) if st == &"running" and cost > 0.0 else (1.0 if st == &"done" else 0.0),
		minutes = ceili(left / rate) if rate > 0.0 and st != &"done" else -1, rate = rate,
		requires = [], requires_text = "", lock_reason = "", rows = [], better = [], worse = [], better_short = [], worse_short = [], note = "", tier = nd != null and nd.grants_tier > 0}
	if nd != null:
		var have := 0
		for q in nd.requires_any:
			var qn := r.node(q)
			c.requires.append({id = String(q), name = qn.display_name if qn != null else String(q), done = r.is_done(q)})
			if r.is_done(q):
				have += 1
		if nd.requires_count > 0:
			var names := PackedStringArray((c.requires as Array).map(func(x): return String(x.name)))
			c.requires_text = ("braucht %s" % names[0]) if nd.requires_any.size() == 1 \
				else "braucht %d von %d: %s (%d erfüllt)" % [nd.requires_count, nd.requires_any.size(), ", ".join(names), have]
			if st == &"locked":
				c.lock_reason = ("noch %d fehlt" if nd.requires_count - have == 1 else "noch %d fehlen") % (nd.requires_count - have) if nd.requires_any.size() > 1 else "erst %s erforschen" % names[0]
	c.rows = rows_of(ne, nd)
	for row in c.rows:
		var d := float(row.new) - float(row.old)
		if absf(d) < 1e-6:
			continue
		var good := (d > 0.0) == bool(row.high_good)
		(c.better if good else c.worse).append(row_text(row))
		(c.better_short if good else c.worse_short).append(short_text(row))
	if st == &"done":
		c.note = "Erforscht – die Werte gelten schon."
	elif rate > 0.0:
		c.note = "Bindet das Institut etwa %d min (%s FP/min)." % [int(c.minutes), num(rate, 1)]
	else:
		c.note = "Institut steht – keine Forschungspunkte."
	if bool(c.flow):
		c.note += " Der Gegner hat es schon: %s30 %% Kosten." % MINUS
	return c


## Alle Karten (Reihenfolge Research.NODE_IDS), nur geladene Knoten.
static func cards(ne: NationEconomy) -> Array:
	var out: Array = []
	if ne == null or ne.research == null:
		return out
	for n in ne.research.nodes:
		out.append(card(ne, n.id))
	return out


## Zeilen „Wert alt → neu“ eines Knotens gegenüber dem jetzigen Stand der Nation (aus echten Daten).
static func rows_of(ne: NationEconomy, nd: ResearchNodeDef) -> Array:
	var out: Array = []
	if nd == null:
		return out
	var r := ne.research
	var done := r.is_done(nd.id)
	if nd.grants_tier > 0:
		out.append(_row("Stufe der Nation", r.tier if not done else 1, nd.grants_tier, "", true, 0))
		out.append(_row("Kriegskraft (Punkte)", 0.0, float(WarPower.TIER2_BONUS), "", true, 0))
		out.append(_row("Gegner erfährt es per Funk", 0.0, 1.0, "", false, 0, true))
		return out
	for e in nd.effects:
		var t := StringName(e.get("target", &""))
		var f := StringName(e.get("field", &""))
		var mul := float(e.get("mul", 1.0))
		var add := float(e.get("add", 0.0))
		# jetziger Stand ohne diesen Knoten (ist er erforscht: Stand vor ihm)
		var m_now := r.mul(t, f) / (mul if done and mul != 0.0 else 1.0)
		var a_now := r.add_of(t, f) - (add if done else 0.0)
		match t:
			&"aircraft_weapons":
				out.append_array(_weapon_rows(ne, StringName(e.get("weapon", &""))))
			&"convoy":
				var base := float(Economy.current.rules.trucks_per_convoy) if Economy.current != null and Economy.current.rules != null else 2.0
				out.append(_row("Lkw je Kolonne", base + a_now, base + a_now + add, "", true, 0))
				out.append(_row("Paletten je Kolonne", (base + a_now) * Goods.TRUCK_PALLETS, (base + a_now + add) * Goods.TRUCK_PALLETS, "", true, 0))
			&"flak":
				out.append(_row("Streuung der Flak", 100.0 * m_now, 100.0 * m_now * mul, "%", false, 0))
			&"build_crew":
				out.append(_row("Tempo der Bautrupps", 100.0 * m_now, 100.0 * m_now * mul, "%", true, 0))
				out.append(_row("Bauzeit", 100.0 / m_now, 100.0 / (m_now * mul), "%", false, 0))
			&"career":
				match f:
					&"replace":
						out.append(_row("Ersatzpilot kommt nach", CareerRules.REPLACE_S * m_now / 60.0, CareerRules.REPLACE_S * m_now * mul / 60.0, "min", false, 1))
					&"hospital":
						out.append(_row("Lazarett (leicht verwundet)", float(CareerRules.HOSPITAL_S[0]) * m_now / 60.0, float(CareerRules.HOSPITAL_S[0]) * m_now * mul / 60.0, "min", false, 1))
						out.append(_row("Lazarett (schwer verwundet)", float(CareerRules.HOSPITAL_S[1]) * m_now / 60.0, float(CareerRules.HOSPITAL_S[1]) * m_now * mul / 60.0, "min", false, 1))
					&"rescue_speed":
						out.append(_row("Tempo der Bergung", 100.0 * m_now, 100.0 * m_now * mul, "%", true, 0))
					_:
						out.append(_row(String(f), 100.0 * m_now, 100.0 * m_now * mul, "%", mul >= 1.0, 0))
			_:
				out.append_array(_output_rows(ne, t, f, mul, m_now))
	return out


## Ausstoß eines Werks je Minute (jetzige Betriebsart) vorher/nachher.
static func _output_rows(ne: NationEconomy, t: StringName, f: StringName, mul: float, m_now: float) -> Array:
	var out: Array = []
	var d := Economy.load_def(t)
	if d == null:
		return [_row("%s %s" % [String(t), String(f)], 100.0 * m_now, 100.0 * m_now * mul, "%", mul >= 1.0, 0)]
	var s := ne.first_of(t)
	var outs := d.output_of(s.mode if s != null else &"")
	if outs.is_empty() and not d.modes.is_empty():
		outs = d.modes[0].get("outputs", {})
	var only := String(f).trim_prefix("output.") if String(f).begins_with("output.") else ""
	var keys := outs.keys()
	keys.sort()
	for g in keys:
		if only != "" and String(g) != only:
			continue
		# jetziger Ausstoß: Grundwert × alle übrigen Multiplikatoren × m_now (Stand ohne diesen Knoten)
		var other := ne.research.mul(t, &"output") if only != "" else ne.research.mul(t, StringName("output." + String(g)))
		var base := float(outs[g]) * other * m_now
		var unit := "%s/min" % String(Goods.UNITS.get(g, ""))
		out.append(_row("%s: %s" % [d.display_name, Goods.display_name(g)], base, base * mul, unit, true, 1 if base < 10.0 else 0))
	return out


## Flügelwaffe gegenüber der jetzigen besten freien Waffe (bzw. dem Standard-MG, wenn sie selbst die beste ist).
static func _weapon_rows(ne: NationEconomy, unlock: StringName) -> Array:
	var wid: StringName = WEAPON_OF.get(unlock, &"")
	var w := WeaponCatalog.weapon(wid) if wid != &"" else null
	if w == null:
		return []
	var cur := best_gun(ne)
	if cur == wid or WeaponUpgrades.PREFERENCE.find(cur) < WeaponUpgrades.PREFERENCE.find(wid):
		cur = WeaponCatalog.DEFAULT
	var o := WeaponCatalog.weapon(cur)
	if o == null:
		return []
	var ao := float(WeaponCatalog.AMMO_PER_GUN.get(cur, 100))
	var an := float(WeaponCatalog.AMMO_PER_GUN.get(wid, 100))
	return [
		_row("Waffe", 0.0, 0.0, "", true, 0, false, "%s → %s" % [o.display_name, w.display_name]),
		_row("Schaden je Treffer", o.damage, w.damage, "", true, 0),
		_row("Feuerkraft (Schaden/s)", o.damage * o.rpm / 60.0, w.damage * w.rpm / 60.0, "", true, 0),
		_row("Kadenz", o.rpm, w.rpm, "Schuss/min", true, 0),
		_row("Mündungsgeschwindigkeit", o.muzzle_velocity, w.muzzle_velocity, "m/s", true, 0),
		_row("Streuung", o.dispersion_mrad, w.dispersion_mrad, "mrad", false, 1),
		_row("Schuss je Waffe", ao, an, "", true, 0),
	]


## Stärkste Flügelwaffe nach dem Forschungsstand (wie WeaponUpgrades.best_wing_gun, aber direkt aus Research –
## ohne auf den nächsten Abgleich der Freischaltungen zu warten).
static func best_gun(ne: NationEconomy) -> StringName:
	var keys := {}
	for w in ne.research.unlocked_weapons():
		for k in WeaponUpgrades.RESEARCH_KEYS.get(w, []):
			keys[k] = true
	for id in WeaponUpgrades.PREFERENCE:
		var wd := WeaponCatalog.weapon(id)
		if wd != null and (wd.research_key == &"" or keys.has(wd.research_key)):
			return id
	return WeaponCatalog.DEFAULT


static func _row(label: String, old: float, new: float, unit: String, high_good: bool, dec: int, flag := false, text := "") -> Dictionary:
	return {label = label, old = old, new = new, unit = unit, high_good = high_good, dec = dec, flag = flag, text = text}


## „Kadenz 1.150 → 800 Schuss/min (−30 %)“; Ja/Nein-Zeilen (flag) nur mit Namen; reine Textzeilen (text).
static func row_text(row: Dictionary) -> String:
	if String(row.get("text", "")) != "":
		return "%s: %s" % [row.label, row.text]
	if bool(row.get("flag", false)):
		return String(row.label)
	var o := float(row.old)
	var n := float(row.new)
	var u := (" " + String(row.unit)) if String(row.unit) != "" and String(row.unit) != "%" else String(row.unit)
	var s := "%s %s → %s%s" % [row.label, num(o, int(row.dec)), num(n, int(row.dec)), u]
	if absf(o) > 1e-6 and String(row.unit) != "%":
		s += " (%s)" % pct((n - o) / o * 100.0)
	return s


## Kurzform für die Karteikarte: „Schaden je Treffer +200 %“ bzw. „Streuung der Flak 100 → 70 %“.
static func short_text(row: Dictionary) -> String:
	if bool(row.get("flag", false)) or String(row.get("text", "")) != "":
		return String(row.label)
	var o := float(row.old)
	var n := float(row.new)
	if absf(o) > 1e-6 and String(row.unit) != "%":
		return "%s %s" % [row.label, pct((n - o) / o * 100.0)]
	return "%s %s → %s%s" % [row.label, num(o, int(row.dec)), num(n, int(row.dec)), String(row.unit)]


static func pct(p: float) -> String:
	var r := roundi(p)
	return ("+%d %%" % r) if r >= 0 else ("%s%d %%" % [MINUS, -r])


## Zahl deutsch: Tausenderpunkt, Dezimalkomma, echtes Minus.
static func num(v: float, dec := 0) -> String:
	var neg := v < 0.0
	var a := absf(v)
	var ip := int(floor(a)) if dec > 0 else roundi(a)
	var s := OperationsFile._num(float(ip))
	if dec > 0:
		var frac := roundi((a - floor(a)) * pow(10.0, dec))
		if frac >= int(pow(10.0, dec)):
			s = OperationsFile._num(float(ip + 1))
			frac = 0
		s += "," + str(frac).pad_zeros(dec)
	return (MINUS if neg and (ip != 0 or dec > 0) else "") + s


## Zwei Karten nebeneinander: [{label, a, b, better: "a"/"b"/""}] über alle Zeilen (gleiches Label zusammen).
static func compare(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for src in [a, b]:
		for row in src.get("rows", []):
			var l := String(row.label)
			if seen.has(l):
				continue
			seen[l] = true
			var ra := _find(a, l)
			var rb := _find(b, l)
			var e := {label = l, a = _val(ra), b = _val(rb), better = ""}
			if not ra.is_empty() and not rb.is_empty() and String(ra.get("text", "")) == "" and not bool(ra.get("flag", false)):
				var hg := bool(ra.high_good)
				if absf(float(ra.new) - float(rb.new)) > 1e-6:
					e.better = "a" if (float(ra.new) > float(rb.new)) == hg else "b"
			out.append(e)
	out.append({label = "Kosten", a = "%d FP" % int(a.cost), b = "%d FP" % int(b.cost),
		better = "" if int(a.cost) == int(b.cost) else ("a" if int(a.cost) < int(b.cost) else "b")})
	out.append({label = "Dauer", a = _dur(a), b = _dur(b), better = "" if int(a.minutes) == int(b.minutes) or int(a.minutes) < 0 or int(b.minutes) < 0 \
		else ("a" if int(a.minutes) < int(b.minutes) else "b")})
	return out


static func _find(c: Dictionary, label: String) -> Dictionary:
	for row in c.get("rows", []):
		if String(row.label) == label:
			return row
	return {}


static func _val(row: Dictionary) -> String:
	if row.is_empty():
		return "–"
	if String(row.get("text", "")) != "":
		return String(row.text).get_slice("→ ", 1) if String(row.text).contains("→ ") else String(row.text)
	if bool(row.get("flag", false)):
		return "ja"
	var u := (" " + String(row.unit)) if String(row.unit) != "" and String(row.unit) != "%" else String(row.unit)
	return num(float(row.new), int(row.dec)) + u


static func _dur(c: Dictionary) -> String:
	if String(c.state) == "done":
		return "erforscht"
	return "%d min" % int(c.minutes) if int(c.minutes) >= 0 else "–"


## Stammbaum: Knoten und Kanten (Voraussetzung → Knoten) in fester Reihenfolge.
static func tree(ne: NationEconomy) -> Dictionary:
	var nodes: Array = []
	var edges: Array = []
	if ne == null or ne.research == null:
		return {nodes = nodes, edges = edges}
	for n in ne.research.nodes:
		nodes.append({id = String(n.id), name = n.display_name, state = state_of(ne.research, n.id), folder = folder_of(n.id)})
		for q in n.requires_any:
			edges.append([String(q), String(n.id)])
	return {nodes = nodes, edges = edges}
