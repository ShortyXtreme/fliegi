class_name NormalDetail
extends RefCounted
## Grafik „Normal Mapping“: Normal-Maps für die StandardMaterial3D-Requisiten (Halle, Schlepper, Vorfeld,
## Holz an Gebäuden). Einmalig zur Laufzeit aus einer nahtlosen Höhe erzeugt (keine Bilddatei, mit Mipmaps),
## triplanar im Objektraum (keine UVs/Nähte). Godot/OpenGL-Konvention: Grün zeigt im Bild nach oben.
## Abschaltbar mit der Einstellung „Oberflächen-Relief“ (GroundTextures.relief_on).

const SIZE := 256
## Art -> [Kachel (m), Höhe (Texel) je Einheit, Stärke]
const KINDS := {
	"blech": [1.2, 2.0, 0.6],
	"beton": [2.0, 3.0, 0.9],
	"putz": [1.0, 3.0, 1.0],
	"pappe": [2.0, 3.0, 0.9],
	"riffel": [0.4, 3.0, 1.0],
	"bretter": [1.1, 3.0, 0.8],
}
## Anfang des Materialschlüssels (HallProps.mat) -> Art
const KEYS := {
	"schlepper": "blech", "werkzeug": "blech", "fass": "blech", "felge": "blech", "motor": "blech",
	"vorfeld": "beton", "sockel": "beton", "kalkputz": "putz", "teerpappe": "pappe", "riffelblech": "riffel",
}

static var _tex := {}
## Art -> ImageTexture (Grafik „AO“: Hohlräume)
static var _ao := {}
## Art -> [ImageTexture, Mittelwert]
static var _rough := {}
## [WeakRef Material]
static var _mats: Array = []


static func kind_for(key: String) -> String:
	if key.begins_with("riffelblech"):
		return "riffel"
	for k: String in KEYS:
		if key.begins_with(k):
			return KEYS[k]
	return ""


## Material anmelden; ohne Bildschirm (headless) bleibt es unverändert.
static func apply(m: StandardMaterial3D, kind: String) -> void:
	if kind == "" or not WeatherMaterials.enabled():
		return
	m.normal_texture = texture(kind)
	m.normal_scale = float(KINDS[kind][2])
	m.uv1_triplanar = true
	var s := 1.0 / float(KINDS[kind][0])
	m.uv1_scale = Vector3(s, s, s)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.set_meta("nd_kind", kind)
	m.set_meta("nd_rough", m.roughness)
	m.ao_texture = ao_texture(kind)
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.35
	_switch(m)
	_mats.append(weakref(m))
	if kind == "blech":   # Grafik „Clear Coat“: schwacher, breiter Klarlack auf lackiertem Blech
		ClearcoatDetail.apply(m, 0.25, 0.8)


static func refresh() -> void:
	_mats = _mats.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
	for w: WeakRef in _mats:
		_switch(w.get_ref() as StandardMaterial3D)
	ClearcoatDetail.refresh()


## Relief und ortsabhängige Rauheit an/aus. Aus: konstante Rauheit wie beim Anlegen.
static func _switch(m: StandardMaterial3D) -> void:
	var on := GroundTextures.relief_on()
	m.normal_enabled = on
	m.ao_enabled = on and GroundTextures.cavity
	var base: float = m.get_meta("nd_rough")
	if on:
		var r: Array = roughness(m.get_meta("nd_kind"))
		m.roughness_texture = r[0]
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness = minf(base / float(r[1]), 1.0)   # Mittel bleibt beim alten Wert
	else:
		m.roughness_texture = null
		m.roughness = base


## Grafik „Roughness“: Faktor-Karte 0..1 (1 = am rauesten) passend zur Höhe derselben Art, mit Mipmaps
## (in der Ferne also der Mittelwert, kein Glitzern). Rückgabe [Textur, Mittelwert].
static func roughness(kind: String) -> Array:
	if not _rough.has(kind):
		var map := rough_values(kind)
		var data := PackedByteArray()
		data.resize(map.size())
		var sum := 0.0
		for i in map.size():
			data[i] = roundi(map[i] * 255.0)
			sum += data[i] / 255.0
		var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_L8, data)
		img.generate_mipmaps()
		_rough[kind] = [ImageTexture.create_from_image(img), sum / map.size()]
	return _rough[kind]


static func rough_values(kind: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SIZE * SIZE)
	var coarse := _noise(21, 4.0)
	var fine := _noise(22, 40.0)
	for y in SIZE:
		for x in SIZE:
			var u := float(x) / SIZE
			var v := float(y) / SIZE
			var c := coarse[y * SIZE + x]
			var f := fine[y * SIZE + x]
			var z := 1.0
			match kind:
				"blech":   # Staubfilm matt, blank gewischte Flecken und Nietköpfe glänzender
					z = 0.94 + f * 0.08 - smoothstep(0.15, 0.6, c) * 0.28
					var riv := Vector2((fposmod(u * 12.0, 1.0) - 0.5) * SIZE / 12.0, absf(v - 0.5) * SIZE - 7.0).length()
					if riv < 3.0:
						z = 0.55
				"beton":   # rau, einzelne abgeschliffene bzw. fettige Stellen
					z = 0.95 + f * 0.08 - smoothstep(0.25, 0.55, c) * 0.35
				"putz":
					z = 0.94 + f * 0.08
				"pappe":   # Teer: weich gewordene Stellen glänzen
					z = 0.93 + f * 0.1 - smoothstep(0.2, 0.5, c) * 0.4
				"riffel":   # Rippen blank getreten, Täler verdreckt
					var cx := int(u * 8.0)
					var cy := int(v * 8.0)
					var p := Vector2(fposmod(u * 8.0, 1.0) - 0.5, fposmod(v * 8.0, 1.0) - 0.5) \
							.rotated(PI * 0.25 if (cx + cy) % 2 == 0 else -PI * 0.25)
					z = 0.95 - clampf(1.0 - (p * Vector2(2.6, 8.0)).length_squared(), 0.0, 1.0) * 0.55
				"bretter":   # Maserung
					z = 0.92 + fine[(y * SIZE + x / 8) % (SIZE * SIZE)] * 0.12
			out[y * SIZE + x] = clampf(z, 0.0, 1.0)
	return out


## Grafik „Ambient Occlusion“: Hohlräume (Fugen, Poren, Nietfüße) aus derselben Höhe – dunkel, wo der Texel
## tiefer liegt als seine Umgebung. 1 = offen.
static func ao_texture(kind: String) -> ImageTexture:
	if not _ao.has(kind):
		var img := ao_image(height(kind), SIZE)
		img.generate_mipmaps()
		_ao[kind] = ImageTexture.create_from_image(img)
	return _ao[kind]


static func ao_image(h: PackedFloat32Array, size: int) -> Image:
	var data := PackedByteArray()
	data.resize(size * size)
	for y in size:
		for x in size:
			var sum := 0.0
			for r: int in [3, 7]:
				sum += h[y * size + (x + r) % size] + h[y * size + (x - r + size) % size] \
						+ h[((y + r) % size) * size + x] + h[((y - r + size) % size) * size + x]
			var deep := sum / 8.0 - h[y * size + x]
			data[y * size + x] = roundi((1.0 - clampf(deep * 0.45, 0.0, 0.55)) * 255.0)
	return Image.create_from_data(size, size, false, Image.FORMAT_L8, data)


static func texture(kind: String) -> ImageTexture:
	if not _tex.has(kind):
		var img := normal_image(height(kind), SIZE, float(KINDS[kind][1]))
		img.generate_mipmaps(true)
		_tex[kind] = ImageTexture.create_from_image(img)
	return _tex[kind]


## Höhenfeld (nahtlos), Zeile 0 = oben.
static func height(kind: String) -> PackedFloat32Array:
	var h := PackedFloat32Array()
	h.resize(SIZE * SIZE)
	var coarse := _noise(11, 5.0)
	var fine := _noise(12, 40.0)
	for y in SIZE:
		for x in SIZE:
			var u := float(x) / SIZE
			var v := float(y) / SIZE
			var c := coarse[y * SIZE + x]
			var f := fine[y * SIZE + x]
			var z := 0.0
			match kind:
				"blech":   # Beulen, Stoß mit Nietreihe
					z = c * 0.35
					var seam := absf(v - 0.5) * SIZE
					z -= 1.0 - clampf(seam / 2.5, 0.0, 1.0)
					var riv := Vector2((fposmod(u * 12.0, 1.0) - 0.5) * SIZE / 12.0, absf(v - 0.5) * SIZE - 7.0).length()
					z += sqrt(maxf(1.0 - riv * riv / 9.0, 0.0)) * 1.2
				"beton":   # Poren, Unebenheit
					z = c * 1.2 + f * 0.35 - smoothstep(0.25, 0.4, -f) * 0.8
				"putz":
					z = c * 0.9 + f * 0.7
				"pappe":   # überlappende Bahnen, Körnung
					z = fposmod(v * 3.0, 1.0) * 1.2 + f * 0.3 + c * 0.5
				"riffel":   # Tränenblech: versetzte, schräge Rippen
					var cx := int(u * 8.0)
					var cy := int(v * 8.0)
					var p := Vector2(fposmod(u * 8.0, 1.0) - 0.5, fposmod(v * 8.0, 1.0) - 0.5) \
							.rotated(PI * 0.25 if (cx + cy) % 2 == 0 else -PI * 0.25)
					z = sqrt(maxf(1.0 - (p * Vector2(2.6, 8.0)).length_squared(), 0.0)) * 2.2 + f * 0.1
				"bretter":   # Fugen alle 1/8 Kachel, Maserung
					var d := absf(fposmod(v * 8.0 + 0.5, 1.0) - 0.5) * SIZE / 8.0
					z = fine[(y * SIZE + x / 8) % (SIZE * SIZE)] * 0.5 - (1.0 - clampf(d / 2.0, 0.0, 1.0)) * 1.5
			h[y * SIZE + x] = z
	return h


static func _noise(seed_v: int, cells: float) -> PackedFloat32Array:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = cells / SIZE
	n.fractal_octaves = 3
	var img := n.get_seamless_image(SIZE, SIZE)
	img.convert(Image.FORMAT_L8)
	var data := img.get_data()
	var out := PackedFloat32Array()
	out.resize(data.size())
	for i in data.size():
		out[i] = data[i] / 127.5 - 1.0
	return out


## Normal-Map aus der Höhe (Rand umlaufend). Rot = Neigung nach rechts, Grün nach oben im Bild (OpenGL).
static func normal_image(h: PackedFloat32Array, size: int, strength: float) -> Image:
	var data := PackedByteArray()
	data.resize(size * size * 3)
	for y in size:
		for x in size:
			var dx := (h[y * size + (x + 1) % size] - h[y * size + (x - 1 + size) % size]) * 0.5 * strength
			var dy := (h[((y + 1) % size) * size + x] - h[((y - 1 + size) % size) * size + x]) * 0.5 * strength
			var n := Vector3(-dx, dy, 1.0).normalized()
			var i := (y * size + x) * 3
			data[i] = roundi((n.x * 0.5 + 0.5) * 255.0)
			data[i + 1] = roundi((n.y * 0.5 + 0.5) * 255.0)
			data[i + 2] = roundi((n.z * 0.5 + 0.5) * 255.0)
	return Image.create_from_data(size, size, false, Image.FORMAT_RGB8, data)
