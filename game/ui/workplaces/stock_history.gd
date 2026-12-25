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
	while times.size() > KEEP:
		times.remove_at(0)
	return true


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
