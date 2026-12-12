class_name Briefing
extends RefCounted
## M4 (Strang R, Paket R2/R5): Lagebesprechung (Recherche Baustein 9) – immer drei Vorschläge aus
## dem Wissen der Nation (NationView, faire KI): Angriff auf das lohnendste bekannte Ziel, Aufklärung
## bzw. Kopfgeld auf eine Kolonne, Nachschub/Schutz. Jeder Vorschlag: {cmd (RoleCommand des
## Einsatzleiters), title, effect_pct (geschätzte Kriegskraft-Wirkung in %), risk, aircraft, reason}.

const RISK := ["gering", "mittel", "hoch"]
## Anteil Industrie an der Kriegskraft (WarPower.WEIGHTS.industry) – Wirkung „beschädigt“ = 50 %.
const INDUSTRY_SHARE := 40.0


## Lohnendstes bekanntes Feindziel: Gewicht ÷ (1 + bekannte Flak in 2,5 km), nicht zerstört.
static func best_target(view: NationView) -> Dictionary:
	var best := {}
	var flak := view.enemy_known().filter(func(r: IntelRecord) -> bool: return r.type == &"flak_position")
	for r in view.enemy_known():
		if r.type == &"" or r.type == &"truck" or r.state == Structure.State.DESTROYED:
			continue
		var d := Economy.load_def(r.type)
		if d == null or d.war_power_weight <= 0.0:
			continue
		var n_flak := 0
		for f in flak:
			if f.entity_id != r.entity_id and f.state != Structure.State.DESTROYED \
					and f.position.distance_to(r.position) <= 2500.0:
				n_flak += 1
		var score := d.war_power_weight / (1.0 + n_flak)
		if best.is_empty() or score > float(best.score) + 1e-6:
			best = {record = r, score = score, weight = d.war_power_weight, flak = n_flak}
	return best


static func _own_weight(view: NationView) -> float:
	var ne := view.own()
	var w := 0.0
	if ne != null:
		for s in ne.structures:
			if s.def != null:
				w += maxf(s.def.war_power_weight, 0.0)
	return maxf(w, 1.0)


static func options(view: NationView, command_points: int, now_s: float) -> Array:
	var out: Array = []
	var bt := best_target(view)
	if not bt.is_empty():
		var r: IntelRecord = bt.record
		var eff := INDUSTRY_SHARE * float(bt.weight) / _own_weight(view) * 0.5
		var cmd := RoleCommand.make(RoleCommand.ORDER_MAJOR_RAID, {target_id = r.entity_id}) if command_points >= 3 \
			else RoleCommand.make(RoleCommand.SET_FOCUS, {target_id = r.entity_id, slot = 0})
		out.append({cmd = cmd, title = "Angriff %s" % Knowledge.target_name(r), effect_pct = eff,
			risk = RISK[mini(int(bt.flak), 2)], aircraft = 4 if command_points >= 3 else 2,
			reason = "hohes Gewicht, %s Flak bekannt" % ("keine" if int(bt.flak) == 0 else str(bt.flak))})
	var sp := Knowledge.next_search_point(view, _home(view), now_s)
	if sp != Vector3.INF:
		out.append({cmd = RoleCommand.make(RoleCommand.SET_FOCUS, {pos = sp, slot = 1}), title = "Aufklärung Feindgebiet",
			effect_pct = 0.0, risk = RISK[1], aircraft = 1, reason = "Feindgebiet noch nicht aufgeklärt"})
	var trucks := view.enemy_known(DamageEvent.TargetKind.TRUCK)
	if not trucks.is_empty():
		var t: IntelRecord = trucks.back()
		out.append({cmd = RoleCommand.make(RoleCommand.POST_BOUNTY, {target_id = t.entity_id, bonus = 25}),
			title = "Kopfgeld auf Feindkolonne", effect_pct = 2.0, risk = RISK[0], aircraft = 2,
			reason = "Kolonne vor %d min gesehen" % int(t.age_s(now_s) / 60.0)})
	var need := _neediest_store(view)
	if need != 0 and command_points >= 2:
		out.append({cmd = RoleCommand.make(RoleCommand.ORDER_SPECIAL_CONVOY, {to_store = need}),
			title = "Sonderkonvoi zum Platz", effect_pct = 3.0, risk = RISK[0], aircraft = 0,
			reason = "Platz-Lager knapp"})
	var ne := view.own()
	if ne != null:
		var key := ne.first_of(&"refinery")
		if key != null:
			out.append({cmd = RoleCommand.make(RoleCommand.SET_FOCUS, {pos = key.position, slot = 1}),
				title = "Schutz Raffinerie", effect_pct = 0.0, risk = RISK[0], aircraft = 2,
				reason = "Schlüsselziel sichern"})
	while out.size() < 3:
		out.append({cmd = RoleCommand.make(RoleCommand.CLEAR_FOCUS, {slot = 1}), title = "Abwarten",
			effect_pct = 0.0, risk = RISK[0], aircraft = 0, reason = "keine bessere Lage bekannt"})
	return out.slice(0, 3)


static func _home(view: NationView) -> Vector3:
	var ne := view.own()
	if ne != null:
		var h := ne.first_of(&"hangar")
		if h != null:
			return h.position
	return Vector3.ZERO


## Platz-Lager mit dem kleinsten Füllstand unter 40 % (0 = keins).
static func _neediest_store(view: NationView) -> int:
	var ne := view.own()
	if ne == null:
		return 0
	var best := 0
	var bf := 0.4
	for id in [&"fuel_store", &"ammo_bunker", &"flak_store"]:
		var s := ne.first_of(id)
		if s == null or s.state == Structure.State.DESTROYED:
			continue
		var st: Object = ne.store(s.id)
		var f := 1.0
		for g in Goods.CARGO:
			var cap := NationEconomy.capacity_of(st, g)
			if cap > 0.0 and cap < INF and g != Goods.ERSATZ and g != Goods.BOMB250:
				f = minf(f, Goods.available(st, g) / cap)
		if f < bf:
			bf = f
			best = s.id
	return best
