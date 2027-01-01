class_name ClearcoatDetail
extends RefCounted
## Grafik „Clear Coat“ (docs/grafik_clearcoat.md): Klarlack auf StandardMaterial3D (Kennzeichen, Blech,
## Fenster, Lampenglas). An „Oberflächen-Relief“ gekoppelt; aus = Material wie vorher.

## [WeakRef Material]
static var _mats: Array = []
static var _dirt: ImageTexture


## coat_rough ist Godots clearcoat_roughness (0..1 ≙ Alpha 0,001..0,1). rough >= 0: Grundschicht glatter.
static func apply(m: StandardMaterial3D, coat: float, coat_rough: float, rough := -1.0) -> void:
	if m.has_meta("cc"):
		return
	m.set_meta("cc", [coat, coat_rough, rough, m.roughness])
	_mats.append(weakref(m))
	_switch(m)


static func refresh() -> void:
	_mats = _mats.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
	for w: WeakRef in _mats:
		_switch(w.get_ref() as StandardMaterial3D)


static func _switch(m: StandardMaterial3D) -> void:
	var on := GroundTextures.relief_on()
	var v: Array = m.get_meta("cc")
	m.clearcoat_enabled = on
	m.clearcoat = v[0]
	m.clearcoat_roughness = v[1]
	if float(v[2]) >= 0.0:
		m.roughness = v[2] if on else v[3]
	if m.has_meta("cc_dirt"):
		m.roughness_texture = _dirt if on else null
		m.roughness = (float(v[3]) * 3.0) if on else float(v[3])


## Fensterscheiben: fleckiger Schmutz/Wischspuren als Rauheitskarte (triplanar, mit Mipmaps).
static func dirt(m: StandardMaterial3D) -> void:
	if not WeatherMaterials.enabled():
		return
	if _dirt == null:
		var n := FastNoiseLite.new()
		n.seed = 41
		n.frequency = 0.035
		n.fractal_octaves = 4
		var img := n.get_seamless_image(128, 128)
		img.convert(Image.FORMAT_L8)
		var data := img.get_data()
		for i in data.size():   # 0,33 (blank, ≙ Rauheit wie vorher) .. 1 (verschmiert)
			data[i] = roundi(lerpf(0.33, 1.0, smoothstep(0.5, 0.8, data[i] / 255.0)) * 255.0)
		img = Image.create_from_data(128, 128, false, Image.FORMAT_L8, data)
		img.generate_mipmaps()
		_dirt = ImageTexture.create_from_image(img)
	m.set_meta("cc_dirt", true)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.7, 0.7, 0.7)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_switch(m)
