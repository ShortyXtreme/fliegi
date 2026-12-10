extends SceneTree
## Grafik-Schritt 1: Lichtbilanz rechnerisch (headless). Der Compatibility-Renderer unter xvfb liefert
## für den eigenen Himmels-Shader kein Umgebungslicht (Radiance bleibt schwarz, tools/licht_messung.gd
## misst dort Schattenseite ≈ 0) – im Spiel (Forward+/Vulkan) kommt es aus dem HDRI (Cubemap-Durchgang
## von sky_hdri.gdshader). Darum hier dieselbe Rechnung wie Godot (Lambert ohne 1/π, Umgebungslicht =
## kosinusgewichtetes Himmelsmittel × ambient_light_energy) direkt aus dem HDRI:
##   Fläche mit Normale n: E(n) = sun_energy · max(n·L, 0) + ambient_energy · Ē_sky(n)
## Ausgabe je Fassung (alt = bis M3.18, neu = GraphicsQuality): Oberseite, Sonnenseite (senkrecht),
## Schattenseite (senkrecht, von der Sonne weg), Verhältnis Schatten/Sonne.
## godot --headless --path . --script res://tools/licht_bilanz.gd

const HDRI := "res://assets/textures/polyhaven/himmel_klar_2k.hdr"


func _initialize() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(HDRI))
	if img == null or img.is_empty():
		print("HDRI fehlt")
		quit(1)
		return
	img.convert(Image.FORMAT_RGBF)
	img.resize(256, 128, Image.INTERPOLATE_BILINEAR)
	var L: Vector3 = GroundTextures.META.HIMMEL_KLAR.sun
	# Kontrolle der Abbildung: hellster Punkt des HDRI muss in Sonnenrichtung liegen
	var best := Vector2i.ZERO
	var bl := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var cc := img.get_pixel(x, y)
			if cc.r + cc.g + cc.b > bl:
				bl = cc.r + cc.g + cc.b
				best = Vector2i(x, y)
	print("hellster Punkt %s → Richtung %s, Sonne %s" % [best, _dir(img, best.x, best.y), L])
	var lh := Vector3(L.x, 0, L.z).normalized()
	var normals := {"oben": Vector3.UP, "sonnenseite": lh, "schattenseite": -lh}
	var sky := {}
	for k in normals:
		sky[k] = _irradiance(img, normals[k])
	for mode in ["alt", "neu"]:
		GraphicsQuality.legacy = mode == "alt"
		var se := GraphicsQuality.sun_energy(0.0)
		var ae := GraphicsQuality.ambient_energy(0.0)
		var e := {}
		for k in normals:
			e[k] = se * maxf((normals[k] as Vector3).dot(L), 0.0) + ae * float(sky[k])
		print("== %s: Sonne %.2f, Umgebung %.2f" % [mode, se, ae])
		print("  E oben %.3f  Sonnenseite %.3f  Schattenseite %.3f" % [e.oben, e.sonnenseite, e.schattenseite])
		print("  Schattenseite/Sonnenseite %.2f  Schattenseite/Oberseite %.2f" % [
			e.schattenseite / e.sonnenseite, e.schattenseite / e.oben])
		print("  Schlagschatten am Boden / Sonne am Boden %.2f  (Ziel G1: 0,25–0,35)" % [ae * float(sky.oben) / e.oben])
	print("Himmel Ē(n): oben %.3f, Sonnenseite %.3f, Schattenseite %.3f" % [sky.oben, sky.sonnenseite, sky.schattenseite])
	GraphicsQuality.legacy = false
	quit(0)


## Kosinusgewichtetes Mittel der Himmelsleuchtdichte (Luminanz) für Normale n (Godot-Konvention:
## gleichförmiger Himmel L → Ē = L). Unter dem Horizont wie im Cubemap-Durchgang gedämpft.
func _irradiance(img: Image, n: Vector3) -> float:
	var w := img.get_width()
	var h := img.get_height()
	var acc := 0.0
	var wsum := 0.0
	for y in h:
		var theta := (y + 0.5) / h * PI
		var sin_t := sin(theta)
		for x in w:
			var d := _dir(img, x, y)
			var c := n.dot(d)
			if c <= 0.0:
				continue
			var col := img.get_pixel(x, y)
			var lum := col.r * 0.2126 + col.g * 0.7152 + col.b * 0.0722
			if d.y < 0.0:
				lum *= 0.6   # Boden/Horizontbereich im Cubemap-Durchgang abgedunkelt
			var dw := sin_t   # Raumwinkel je Pixel
			acc += lum * c * dw
			wsum += c * dw
	return acc / maxf(wsum, 1e-6)


## Richtung des Pixels (x, y) im Panorama (Abbildung wie SKY_COORDS im Himmels-Shader).
func _dir(img: Image, x: int, y: int) -> Vector3:
	var theta := (y + 0.5) / img.get_height() * PI
	var phi := ((x + 0.5) / img.get_width() - 0.5) * TAU
	# Abbildung so gewählt, dass der hellste Punkt (Sonne im Foto) auf HIMMEL_KLAR.sun fällt
	return Vector3(-sin(phi) * sin(theta), cos(theta), cos(phi) * sin(theta))
