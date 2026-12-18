class_name BalanceProbe
extends RefCounted
## M4.2: Auswertung der Balance-Prüfwerte plan_m4 §6 (a)–(d) aus einem RoleSim-Lauf (Verlauf je Minute
## in EconomySim.history, Abfahrten in RoleSim.departures). Benutzt von tools/balance_check.gd und
## tests/suites/economy/test_balance_m4_2.gd.

const BAND_LO := 0.25
const BAND_HI := 0.9
## Zeitpunkte der Szenarien (s): Raffinerie zerstört, Kolonne zum Tanklager verloren; zwei Kolonnen zum Bunker.
const REFINERY_T := 900
const FUEL_LOSS_T := 1020
const AMMO_LOSS_T := [1200, 1260]


## Störungen eines Szenarios (ruhig | raffinerie | kolonnen) für Nation n.
static func events(scen: String, n: int) -> Array:
	match scen:
		"raffinerie":
			return [{t_s = REFINERY_T, nation = n, kind = &"destroy", what = &"refinery"},
				{t_s = FUEL_LOSS_T, nation = n, kind = &"lose_convoy", what = &"fuel_store"}]
		"kolonnen":
			return [{t_s = AMMO_LOSS_T[0], nation = n, kind = &"lose_convoy", what = &"ammo_bunker"},
				{t_s = AMMO_LOSS_T[1], nation = n, kind = &"lose_convoy", what = &"ammo_bunker"}]
	return []


static func fill(sim: RoleSim, n: int, key: String) -> PackedFloat32Array:
	var h: PackedFloat32Array = (sim.history.get(n, {}) as Dictionary).get(key, PackedFloat32Array())
	var cap := float(sim.caps.get(key, 1.0))
	var out := PackedFloat32Array()
	for v in h:
		out.append(v / cap)
	return out


static func eval_a(sim: RoleSim, seed: int, n: int) -> Array:
	var bad := []
	var hi := 0.0
	var hi_key := ""
	for key in (sim.history.get(n, {}) as Dictionary):
		var f := fill(sim, n, key)
		if f.size() <= 15:
			continue
		var part := f.slice(15)
		var lo: float = Array(part).min()
		var mx: float = Array(part).max()
		if mx > hi:
			hi = mx
			hi_key = key
		if lo < BAND_LO or mx > BAND_HI:
			bad.append("%s %d–%d" % [key, roundi(lo * 100.0), roundi(mx * 100.0)])
	var b50: PackedFloat32Array = sim.history[n].get("ammo_bunker.bomb50", PackedFloat32Array())
	var sf := {}
	for k in sim.shortfall:
		if String(k).begins_with("%d|" % n):
			sf[k] = snappedf(float(sim.shortfall[k]), 1.0)
	return [seed, ", ".join(bad) if not bad.is_empty() else "–", "%s %d %%" % [hi_key, roundi(hi * 100.0)],
		int(Array(b50).min()) if not b50.is_empty() else -1, str(sf) if not sf.is_empty() else "–"]


static func eval_b(sim: RoleSim, seed: int, n: int) -> Array:
	var t_destroy := 15.0
	var av: PackedFloat32Array = sim.history[n].get("depot.aviation", PackedFloat32Array())
	var low := "nie"
	for m in range(int(t_destroy), av.size()):
		if av[m] < 2000.0:
			low = "%d min" % (m - int(t_destroy))
			break
	var ers := "nie"
	for d in sim.departures:
		if int(d[0]) == n and float(d[1]) >= t_destroy and float((d[3] as Dictionary).get(Goods.ERSATZ, 0.0)) > 0.0 \
				and StringName(d[2]) == &"fuel_store":
			ers = "%.0f min" % (float(d[1]) - t_destroy)
			break
	var used: Dictionary = sim.ersatz_used.get(n, {})
	var first := "nie"
	var total := 0.0
	var ms := used.keys()
	ms.sort()
	for m in ms:
		total += float(used[m])
		if first == "nie" and float(m) >= t_destroy:
			first = "%d min" % (int(m) - int(t_destroy))
	return [seed, low, ers, first, total]


static func eval_c(sim: RoleSim, seed: int, n: int) -> Array:
	var losses := sim.lost_convoys.filter(func(l): return int(l[0]) == n).map(func(l): return snappedf(float(l[1]), 0.1))
	var b50: PackedFloat32Array = sim.history[n].get("ammo_bunker.bomb50", PackedFloat32Array())
	var a792 := fill(sim, n, "ammo_bunker.7.92mm")
	var start := int(ceilf(float(losses.back()))) if not losses.is_empty() else 75
	var part := 0
	var bmin := 999
	var amin := 1.0
	for m in range(start, mini(start + 60, b50.size())):
		bmin = mini(bmin, int(b50[m]))
		amin = minf(amin, a792[m])
		if b50[m] < 4.0 or a792[m] < BAND_LO:
			part += 1
	return [seed, str(losses), part, bmin, roundi(amin * 100.0)]


static func print_history(sim: RoleSim, n: int) -> void:
	var h: Dictionary = sim.history.get(n, {})
	var keys := h.keys()
	keys.sort()
	for key in keys:
		var f := fill(sim, n, key)
		var line := "%-24s" % key
		for m in range(0, f.size(), 5):
			line += " %3d" % roundi(f[m] * 100.0)
		print(line)
	for d in sim.departures:
		if int(d[0]) == n:
			print("  Abfahrt %.1f min -> %s %s" % [d[1], d[2], d[3]])
	for l in sim.lost_convoys:
		if int(l[0]) == n:
			print("  Verlust %.1f min" % l[1])
