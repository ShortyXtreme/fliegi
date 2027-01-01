class_name CloudWeatherMap
extends RefCounted
## Wolken-Prototyp: deterministische Wetterkarte (Wolkendichte je Ort) für Sunshine Clouds 2 und – später –
## für KI-Sicht durch Wolken und Wolkenschatten im Gelände (dieselbe Abfrage auf der CPU).
## Inhalt: kachelbares fBm-Rauschen aus dem Partie-Seed (RES² Pixel über WIDTH m, ≈ 312 m je Pixel),
## Alpha = regionale Wolkendichte 0..1 (RGB weiß = kein Farbton). Die Karte wandert mit dem Wind in
## Wolkenhöhe; Versatz = drift(Weather.time) (Integral des Winds) – auf allen Rechnern gleich (Seed + Wetterzeit).
## Bedeckung insgesamt (Front) über coverage_param(Weather.overcast_at(t)).

const RES := 256
## Breite der Karte (m). Gelände 40 km + Außenring bis 60 km → 80 km, damit sich das Muster im
## sichtbaren Bereich nicht wiederholt (Textur kachelt).
const WIDTH := 80000.0
## Windrichtung/-stärke in Wolkenhöhe für die Wanderung (m/s), ohne Wind langsam aus Westen – wie der
## Himmels-Shader (TerrainWorld._cloud_wind).
const CALM_WIND := Vector2(3.0, 1.0)

var image: Image
var texture: ImageTexture
var seed_value := 0


func _init(p_seed: int = 0) -> void:
	seed_value = p_seed
	var n := FastNoiseLite.new()
	n.seed = 7919 + p_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 3.0 / RES   # ≈ 3 große Wetterzellen (≈ 27 km) über die Karte
	n.fractal_octaves = 4
	n.fractal_gain = 0.55
	var g := n.get_seamless_image(RES, RES, false, false, 0.1, true)   # nativ, < 10 ms
	g.convert(Image.FORMAT_L8)
	var d := g.get_data()
	var rgba := PackedByteArray()
	rgba.resize(RES * RES * 4)
	for i in RES * RES:
		# Kontrast: Zellen mit fast keinen Wolken und Zellen mit dichten Feldern
		var v := clampf((d[i] / 255.0 - 0.3) / 0.45, 0.0, 1.0)
		rgba[i * 4] = 255
		rgba[i * 4 + 1] = 255
		rgba[i * 4 + 2] = 255
		rgba[i * 4 + 3] = int(round(smoothstep(0.0, 1.0, v) * 255.0))
	image = Image.create_from_data(RES, RES, false, Image.FORMAT_RGBA8, rgba)
	texture = ImageTexture.create_from_image(image)


## M4.11 (M6): Stützstellen des Windversatzes (Integral der Zuggeschwindigkeit in Schritten von
## DRIFT_STEP s, Mittelpunktregel) – je Weather.setup() neu.
const DRIFT_STEP := 10.0
static var _sum := PackedVector2Array([Vector2.ZERO])
static var _sum_rev := -1


## Zuggeschwindigkeit der Wolken (m/s, x/z) zur Wetterzeit t.
static func velocity(t: float) -> Vector2:
	if not Weather.enabled():
		return CALM_WIND
	var v := Weather.dir_to(Weather.from_deg_at(t)) * Weather.mean_speed_at(t) * Weather.height_factor(1500.0)
	return Vector2(v.x, v.z)


## Windversatz der Karte (m) zur Wetterzeit t = ∫ velocity dt – rein aus Weather (deterministisch,
## unabhängig von Bildrate und Abfragereihenfolge). Früher velocity(t)·t: jedes Drehen oder Auffrischen
## verschob nach langer Spielzeit die ganze Wolkendecke um Kilometer (rasen, pendeln).
static func drift(t: float) -> Vector2:
	if not Weather.enabled() or t <= 0.0:
		return velocity(t) * t
	if _sum_rev != Weather.revision:
		_sum_rev = Weather.revision
		_sum = PackedVector2Array([Vector2.ZERO])
	var k := int(t / DRIFT_STEP)
	while _sum.size() <= k:
		_sum.append(_sum[_sum.size() - 1] + velocity((_sum.size() - 0.5) * DRIFT_STEP) * DRIFT_STEP)
	return _sum[k] + velocity((k + 0.5) * DRIFT_STEP) * (t - k * DRIFT_STEP)


## clouds_coverage des Plugins aus der Bedeckung (0 = Streu-Cumulus, 1 = geschlossene Decke).
static func coverage_param(overcast: float) -> float:
	return lerpf(0.80, 0.98, clampf(overcast, 0.0, 1.0))


## Wolkendichte 0..1 der Karte an der absoluten Weltlage (x, z, Terrain-Koordinaten) zur Zeit t –
## dieselbe Abbildung wie im Shader (Maske, Mitte = Kartenmitte + drift). Grundlage für KI-Sicht
## und Wolkenschatten (G6).
func density_at(x: float, z: float, t: float) -> float:
	var dr := drift(t)
	var u := fposmod((x - dr.x + WIDTH * 0.5) / WIDTH, 1.0)
	var v := fposmod((z - dr.y + WIDTH * 0.5) / WIDTH, 1.0)
	var fx := u * RES - 0.5
	var fy := v * RES - 0.5
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var ax := fx - x0
	var ay := fy - y0
	var a := _a(x0, y0) * (1.0 - ax) + _a(x0 + 1, y0) * ax
	var b := _a(x0, y0 + 1) * (1.0 - ax) + _a(x0 + 1, y0 + 1) * ax
	return a * (1.0 - ay) + b * ay


func _a(i: int, j: int) -> float:
	return image.get_pixel(posmod(i, RES), posmod(j, RES)).a
