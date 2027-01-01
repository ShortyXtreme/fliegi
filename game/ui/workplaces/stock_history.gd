class_name StockHistory
extends RefCounted
## M4.8 (Teil B Punkt 1/10a, Schreibstube): Verlaufskurve der wichtigsten Lagerwaren für die Betriebsakte („auf
## Millimeterpapier“). Reine Anzeige: tastet alle STEP_S Partiesekunden (SimClock) die Füllstände ab, die der
## Nachschub ohnehin sieht (NationView.own(), nur eigene Lager), und hält die letzten KEEP Werte. Keine Spiellogik.

const STEP_S := 30.0
const KEEP := 61                 ## 30 min
## [Lager-Art, Ware, Beschriftung]
const SERIES := [
	[&"fuel_store", &"aviation", "Flugbenzin (Tanklager)"],
	[&"ammo_bunker", &"7.92mm", "Munition 7,92 (Bunker)"],
	[&"ammo_bunker", &"bomb50", "Bomben 50 kg (Bunker)"],
	[&"depot", &"aviation", "Flugbenzin (Depot)"],
]

var last_s := -INF
var times := PackedFloat32Array()
## Serien-Index -> PackedFloat32Array (Anteil der Fassung 0..1, −1 = Lager fehlt)
var values: Array = []
## M4.13: Mengen aller Frachtwaren der Platz-Lager und des Depots ("lager:ware" -> PackedFloat32Array, parallel zu times)
## für die Reichweite „… in 12 min leer“ (nur Anzeige).
const REACH_STORES: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard", &"depot"]
const REACH_WINDOW := 20            ## Werte (10 min) für den Verbrauch
var amounts := {}


func _init() -> void:
	for i in SERIES.size():
		values.append(PackedFloat32Array())


## Abtasten, wenn STEP_S vergangen sind (oder force). Rückgabe: true, wenn ein Wert dazukam.
func sample(view: NationView, now_s: float, force := false) -> bool:
	if not force and now_s - last_s < STEP_S:
		return false
	var ne := view.own() if view != null else null
	if ne == null:
		return false
	last_s = now_s
	times.append(now_s)
	for i in SERIES.size():
		var s := ne.first_of(SERIES[i][0])
		var st: Object = ne.store(s.id) if s != null else null
		var cap := NationEconomy.capacity_of(st, SERIES[i][1]) if st != null else 0.0
		var f := -1.0
		if cap > 0.0 and cap < INF:
			f = clampf(Goods.available(st, SERIES[i][1]) / cap, 0.0, 1.0)
		var arr: PackedFloat32Array = values[i]       # gepackte Felder sind Werte – zurückschreiben
		arr.append(f)
		if arr.size() > KEEP:
			arr.remove_at(0)
		values[i] = arr
	for sid in REACH_STORES:
		var s := ne.first_of(sid)
		var st: Object = ne.store(s.id) if s != null else null
		if st == null:
			continue
		for g in Goods.CARGO:
			var cap := NationEconomy.capacity_of(st, g)
			if cap <= 0.0 or cap == INF:
				continue
			var key := "%s:%s" % [sid, g]
			var arr: PackedFloat32Array = amounts.get(key, PackedFloat32Array())
			arr.append(Goods.available(st, g))
			if arr.size() > KEEP:
				arr.remove_at(0)
			amounts[key] = arr
	while times.size() > KEEP:
		times.remove_at(0)
	return true


## Reichweite in Minuten beim gemessenen Verbrauch der letzten REACH_WINDOW Werte (nur Abnahmen zählen, Anlieferungen
## nicht). INF = kein Verbrauch gemessen.
func reach_min(store_def: StringName, good: StringName) -> float:
	var arr: PackedFloat32Array = amounts.get("%s:%s" % [store_def, good], PackedFloat32Array())
	var n := arr.size()
	if n < 3 or times.size() < 3:
		return INF
	var k := mini(REACH_WINDOW, n - 1)
	var used := 0.0
	for i in range(n - k, n):
		used += maxf(arr[i - 1] - arr[i], 0.0)
	var dt := float(times[times.size() - 1] - times[times.size() - 1 - mini(k, times.size() - 1)])
	if used <= 0.0 or dt <= 0.0:
		return INF
	return arr[n - 1] / (used / dt) / 60.0


## Serien für die Akte: [{label, values, min_frac}] (nur vorhandene Lager), dazu die Zeitspanne.
func series(view: NationView) -> Array:
	var out: Array = []
	var ne := view.own() if view != null else null
	for i in SERIES.size():
		var v: PackedFloat32Array = values[i]
		if v.is_empty() or v[v.size() - 1] < 0.0:
			continue
		var mf := -1.0
		if ne != null:
			var s := ne.first_of(SERIES[i][0])
			var st: Object = ne.store(s.id) if s != null else null
			var cap := NationEconomy.capacity_of(st, SERIES[i][1]) if st != null else 0.0
			var m := ne.min_stock_of(s.id, SERIES[i][1]) if s != null else 0.0
			if cap > 0.0 and cap < INF and m > 0.0:
				mf = clampf(m / cap, 0.0, 1.0)
		out.append({label = String(SERIES[i][2]), values = v.duplicate(), min_frac = mf, color = i})
	return out


func span_s() -> float:
	return times[times.size() - 1] - times[0] if times.size() > 1 else 0.0
