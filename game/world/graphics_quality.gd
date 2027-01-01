class_name GraphicsQuality
extends RefCounted
## Grafik-Schritt 1 (docs/recherche_grafik.md, Pakete G0 + G1 + G4, dazu SSAO aus G2):
## Licht und Farbe (AgX, Sonne/Umgebungslicht/Belichtung, Farbstil), dezentes Glow, dezentes SSAO,
## Kantenglättung TAA/FSR2 statt MSAA und Grafik-Voreinstellungen Niedrig/Mittel/Hoch.
##
## Stil (PO): Mitte aus IL-2 und War Thunder – Palette gedeckt wie IL-2 (Sättigung leicht unter 1),
## Licht und Kontrast wie War Thunder (Sonne kräftig, Schattenseite ≈ 30 % der Sonnenseite,
## AgX-Kontrast leicht erhöht). Flugzeuge bleiben vor Boden und Himmel lesbar: kein Bloom auf
## Flächen (Glow erst ab HDR-Schwelle > 1, nur Sonne, Feuer, Mündungsfeuer), SSAO nur mit kleinem
## Radius und nur auf das Umgebungslicht (keine dunklen Höfe um Flugzeuge vor dem Himmel).
##
## Einstellungen (GameSettings, Abschnitt [grafik]): grafik (Voreinstellung, abgeleitet),
## kantenglaettung, ssao, glow, relief, wolken. Die Voreinstellung setzt außerdem Texturqualität und
## Vegetation (bestehende Schlüssel). Wolken „Volumetrisch (Test)“ ist nicht Teil der Voreinstellung.
##
## Wirkung je Renderer: Forward+ (Spiel, Vulkan) alles. Compatibility/OpenGL (Screenshot-Werkzeuge
## unter xvfb) kennt weder SSAO noch TAA/FSR2/SMAA – dort bleibt MSAA 2× (wie bis M3.18).
## Headless: nur Werte, keine Viewport-Änderung.

const PRESETS_ORDER := ["niedrig", "mittel", "hoch"]
const PRESET_VALUES := ["niedrig", "mittel", "hoch", "benutzer"]
const PRESET_LABELS := ["Niedrig", "Mittel", "Hoch", "Benutzerdefiniert"]
const AA := ["smaa", "fsr2_77", "fsr2", "taa", "msaa2"]
const AA_LABELS := ["SMAA, Skalierung 77 %", "FSR2 Qualität (77 %)", "FSR2 nativ (100 %)", "TAA", "MSAA 2× (alt)"]
const AO := ["aus", "niedrig", "hoch"]
## Anzeige Aus/Mittel/Hoch (PO 01.01.); der gespeicherte Wert „niedrig“ bleibt (alte Einstellungsdateien).
const AO_LABELS := ["Aus", "Mittel", "Hoch"]
const ONOFF := ["aus", "an"]
const ONOFF_LABELS := ["Aus", "An"]
const SHADOWS := ["niedrig", "mittel", "hoch"]
const SHADOW_LABELS := ["Niedrig", "Mittel", "Hoch"]
const CLOUDS := ["einfach", "volumetrisch"]
const CLOUD_LABELS := ["Einfach", "Volumetrisch (Test)"]

## Voreinstellungen: Kantenglättung, SSAO, Glow und die bestehenden Schlüssel Texturen/Vegetation.
## Grafik-Schritt 2: dazu Schatten (Kaskaden, Atlas, Weichzeichner; G3).
const PRESETS := {
	"niedrig": {"kantenglaettung": "smaa", "ssao": "aus", "glow": "aus", "relief": "aus", "schatten": "niedrig", "texturen": "niedrig",
		"vegetation": "niedrig"},
	"mittel": {"kantenglaettung": "fsr2_77", "ssao": "niedrig", "glow": "an", "relief": "an", "schatten": "mittel", "texturen": "mittel",
		"vegetation": "mittel"},
	"hoch": {"kantenglaettung": "fsr2", "ssao": "hoch", "glow": "an", "relief": "an", "schatten": "hoch", "texturen": "hoch",
		"vegetation": "hoch"},
}
## Schlüssel, die zur Voreinstellung gehören (Änderung eines davon → „Benutzerdefiniert“).
const PRESET_KEYS := ["kantenglaettung", "ssao", "glow", "relief", "schatten", "texturen", "vegetation"]

## --- Licht und Farbe (G1, alle Stufen gleich) ---
## Sonne klar/bedeckt. M3.18: 0,75/0,24 mit Filmic (Weiß 6) und Umgebung 0,55 – flach und milchig.
## Jetzt Sonne kräftiger gegen gesenktes Himmelslicht (Verhältnis 2,0 statt 1,4), Belichtung gleicht
## AgX aus. Lichtbilanz aus dem HDRI (tools/licht_bilanz.gd): Schlagschatten am Boden 32 % → 25 % der
## Sonnenseite (Ziel 25–35 %), senkrechte Schattenseite 13 % → 10 % (SSAO nur aufs Umgebungslicht).
const SUN_ENERGY := [1.05, 0.34]
const AMBIENT_ENERGY := [0.52, 0.62]
const EXPOSURE := 1.12
const AGX_WHITE := 10.0
const AGX_CONTRAST := 1.32
## gedeckte Palette (IL-2): Sättigung leicht reduziert, Kontrast kommt aus AgX
const SATURATION := 0.92
## Werte bis M3.18 (Vergleichsbilder, Messwerkzeug)
const LEGACY_SUN := [0.75, 0.24]
const LEGACY_AMBIENT := 0.55

## Glow (dezent): nur Bildteile über der HDR-Schwelle (Sonne, Feuer, Mündungsfeuer, Leuchtspur)
const GLOW_INTENSITY := 0.3
const GLOW_THRESHOLD := 1.1
## SSAO (dezent): kleiner Radius (Räder, Kisten, Hallenecken), draußen nur aufs Umgebungslicht,
## blendet zwischen 60 und 350 m aus (aus der Luft keine Wirkung, keine Höfe um Flugzeuge).
## Grafik „Ambient Occlusion“ (docs/grafik_ao.md): je Stufe eigene Werte. Mittel in halber Auflösung.
const SSAO := {
	"niedrig": {"radius": 0.9, "intensity": 1.6, "power": 1.5, "detail": 0.5},
	"hoch": {"radius": 1.3, "intensity": 1.8, "power": 1.5, "detail": 0.7},
}
## In Halle und Anbau (AoInterior) wirkt SSAO zum Teil auch auf das direkte Licht der Lampen.
const SSAO_LIGHT_INSIDE := 0.25
## SSIL nur auf „Hoch“ und nur innen (Rücklicht von Boden und Wänden).
const SSIL_RADIUS := 2.5
const SSIL_INTENSITY := 0.8

## Renderskalierung der Stufen
const SCALE_77 := 0.77
const FSR_SHARPNESS := 0.25

## --- Vegetation (Grafik G8), je Stufe der Einstellung „Vegetation“ (Aus/Niedrig/Mittel/Hoch) ---
## sight Baum-Sichtweite (m), grass_r/grass_grid Gras-Radius und -Raster (m), lod_r Blattkarten → Bildkarten (m),
## near_r volles Modell (m), shadow_mid werfen auch die Mittelmodelle Schatten.
const VEG := [
	{"sight": 0.0, "grass_r": 0.0, "grass_grid": 0.0, "lod_r": 330.0, "near_r": 95.0, "shadow_mid": false},
	{"sight": 1300.0, "grass_r": 26.0, "grass_grid": 0.72, "lod_r": 210.0, "near_r": 55.0, "shadow_mid": false},
	{"sight": 2200.0, "grass_r": 42.0, "grass_grid": 0.54, "lod_r": 320.0, "near_r": 90.0, "shadow_mid": false},
	{"sight": 3200.0, "grass_r": 62.0, "grass_grid": 0.46, "lod_r": 440.0, "near_r": 130.0, "shadow_mid": true},
]

## --- Wasser (Grafik G10): Schritte der Bildschirm-Spiegelung, gekoppelt an die Einstellung „Umgebungsverdeckung“
## (beides Bildschirmraum-Effekte: Niedrig aus, Mittel 14, Hoch 32 Schritte; nur Himmel bei 0).
const WATER_SSR_STEPS := {"aus": 0, "niedrig": 14, "hoch": 32}
static var _waters: Array = []

## Aktuelle Werte (GameSettings.apply_runtime → configure)
static var aa := "fsr2_77"
static var ao := "niedrig"
static var glow := "an"
static var clouds := "einfach"
static var shadows := "mittel"
## Screenshots/Tests: Voreinstellung erzwingen ("" = Einstellungen)
static var override_level := ""
## Vergleichsbilder: Licht und Farbe wie bis M3.18 (Filmic, schwache Sonne, kein Glow/SSAO, MSAA 2×)
static var legacy := false
## 0 = Kamera draußen, 1 = in Halle/Anbau (AoInterior blendet weich).
static var interior := 0.0
static var _envs: Array = []
static var _suns: Array = []
## Signal-Ersatz: Rückrufe bei Änderung der Wolken-Einstellung (TerrainWorld schaltet den Himmel)
static var _cloud_listeners: Array[Callable] = []


## Werte übernehmen (aus GameSettings) und auf Viewport, Umgebungen und Sonnen anwenden.
static func configure(p_aa: String, p_ao: String, p_glow: String, p_clouds: String, p_shadows := "mittel") -> void:
	var old_clouds := clouds
	aa = p_aa if AA.has(p_aa) else "fsr2_77"
	ao = p_ao if AO.has(p_ao) else "niedrig"
	glow = p_glow if ONOFF.has(p_glow) else "an"
	clouds = p_clouds if CLOUDS.has(p_clouds) else "einfach"
	shadows = p_shadows if SHADOWS.has(p_shadows) else "mittel"
	if override_level != "" and PRESETS.has(override_level):
		var p: Dictionary = PRESETS[override_level]
		aa = p.kantenglaettung
		ao = p.ssao
		glow = p.glow
		shadows = p.schatten
	GroundTextures.set_cavity(ao != "aus")
	NormalDetail.refresh()
	ContactShadow.set_state(ao != "aus", ao != "aus" and is_rd_renderer())
	apply_all()
	if clouds != old_clouds:
		for cb in _cloud_listeners.duplicate():
			if cb.is_valid():
				cb.call()


static func add_cloud_listener(cb: Callable) -> void:
	_cloud_listeners = _cloud_listeners.filter(func(c): return c.is_valid())
	_cloud_listeners.append(cb)


static func remove_cloud_listener(cb: Callable) -> void:
	_cloud_listeners.erase(cb)


## Voreinstellung zu den Einzelwerten ("benutzer", wenn keine passt).
static func preset_of(values: Dictionary) -> String:
	for lv in PRESETS_ORDER:
		var p: Dictionary = PRESETS[lv]
		var same := true
		for k in PRESET_KEYS:
			if String(values.get(k, "")) != String(p[k]):
				same = false
				break
		if same:
			return lv
	return "benutzer"


static func register(env: Environment, sun: DirectionalLight3D = null) -> void:
	_envs = _envs.filter(func(w): return w.get_ref() != null)
	_envs.append(weakref(env))
	if sun != null:
		_suns = _suns.filter(func(w): return w.get_ref() != null)
		_suns.append(weakref(sun))
	apply_environment(env, 0.0)


static func register_water(mat: ShaderMaterial) -> void:
	_waters = _waters.filter(func(w): return w.get_ref() != null)
	_waters.append(weakref(mat))
	mat.set_shader_parameter("ssr_steps", WATER_SSR_STEPS.get(ao, 14))


static func apply_all() -> void:
	for w in _waters:
		var wm: ShaderMaterial = w.get_ref()
		if wm != null:
			wm.set_shader_parameter("ssr_steps", WATER_SSR_STEPS.get(ao, 14))
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		apply_viewport((ml as SceneTree).root)
	apply_shadow_quality()
	for w in _envs:
		var e: Environment = w.get_ref()
		if e != null:
			apply_environment(e)


static func is_rd_renderer() -> bool:
	var m := RenderingServer.get_current_rendering_method()
	return m == "forward_plus" or m == "mobile"


## Kantenglättung und Renderskalierung (G4). Gilt nur für 3D, das HUD bleibt scharf.
static func apply_viewport(vp: Viewport) -> void:
	if vp == null or DisplayServer.get_name() == "headless":
		return
	MeshDetail.apply_viewport(vp)   # Grafik „High-Poly + LOD“: Mesh-LOD-Schwelle je Texturstufe
	var s := viewport_settings(aa, is_rd_renderer() and not legacy)
	vp.msaa_3d = s.msaa
	vp.screen_space_aa = s.ssaa
	vp.use_taa = s.taa
	vp.scaling_3d_mode = s.mode
	vp.scaling_3d_scale = s.scale
	vp.fsr_sharpness = FSR_SHARPNESS


## Viewport-Werte je Stufe (rd = Forward+/Mobile; sonst Rückfall MSAA 2× wie bis M3.18).
static func viewport_settings(p_aa: String, rd: bool) -> Dictionary:
	var s := {"msaa": Viewport.MSAA_DISABLED, "ssaa": Viewport.SCREEN_SPACE_AA_DISABLED, "taa": false,
		"mode": Viewport.SCALING_3D_MODE_BILINEAR, "scale": 1.0}
	if not rd:
		s.msaa = Viewport.MSAA_2X
		return s
	match p_aa:
		"smaa":
			# Niedrig: SMAA, 77 % mit FSR 1 (räumlich, billig) hochskaliert
			s.ssaa = Viewport.SCREEN_SPACE_AA_SMAA
			s.mode = Viewport.SCALING_3D_MODE_FSR
			s.scale = SCALE_77
		"fsr2_77":
			s.mode = Viewport.SCALING_3D_MODE_FSR2
			s.scale = SCALE_77
		"fsr2":
			s.mode = Viewport.SCALING_3D_MODE_FSR2
			s.scale = 1.0
		"taa":
			s.taa = true
		_:
			s.msaa = Viewport.MSAA_2X
	return s


static func sun_energy(oc: float) -> float:
	var e: Array = LEGACY_SUN if legacy else SUN_ENERGY
	return lerpf(e[0], e[1], oc)


static func ambient_energy(oc: float) -> float:
	return LEGACY_AMBIENT if legacy else lerpf(AMBIENT_ENERGY[0], AMBIENT_ENERGY[1], oc)


## Licht, Farbe, Glow, SSAO auf eine Umgebung. oc ≥ 0: Umgebungslicht für diese Bedeckung setzen
## (sonst bleibt es, TerrainWorld._update_sky führt es mit der Bedeckung nach).
static func apply_environment(env: Environment, oc: float = -1.0) -> void:
	if env == null:
		return
	if oc >= 0.0:
		env.ambient_light_energy = ambient_energy(oc)
	if legacy:
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_white = 6.0
		env.tonemap_exposure = 1.0
		env.adjustment_enabled = false
		env.glow_enabled = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		return
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = EXPOSURE
	env.tonemap_agx_white = AGX_WHITE
	env.tonemap_agx_contrast = AGX_CONTRAST
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.0
	env.adjustment_saturation = SATURATION
	env.glow_enabled = glow == "an"
	env.glow_intensity = GLOW_INTENSITY
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = GLOW_THRESHOLD
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled = ao != "aus"
	var v: Dictionary = SSAO.get(ao, SSAO.niedrig)
	env.ssao_radius = v.radius
	env.ssao_intensity = v.intensity
	env.ssao_power = v.power
	env.ssao_detail = v.detail
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.98
	apply_interior(env)
	if ao != "aus" and is_rd_renderer():
		# Niedrig: halbe Auflösung, Qualität niedrig · Hoch: volle Auflösung, Qualität mittel
		var hi := ao == "hoch"
		RenderingServer.environment_set_ssao_quality(
			RenderingServer.ENV_SSAO_QUALITY_MEDIUM if hi else RenderingServer.ENV_SSAO_QUALITY_LOW,
			not hi, 0.5, 2, 60.0, 350.0)


## Innen/außen: Godot rechnet ao = min(Material-AO, SSAO) (keine doppelte Abdunklung). light_affect wirkt
## nur über ssao_ao_channel_affect – draußen beides 0, damit die Sonne unberührt bleibt.
static func apply_interior(env: Environment) -> void:
	var w := interior if ao != "aus" else 0.0
	env.ssao_light_affect = SSAO_LIGHT_INSIDE * w
	env.ssao_ao_channel_affect = 1.0 if w > 0.0 else 0.0
	var ssil := ao == "hoch" and w > 0.0
	env.ssil_enabled = ssil
	if ssil:
		env.ssil_radius = SSIL_RADIUS
		env.ssil_intensity = SSIL_INTENSITY * w
		if is_rd_renderer():
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)


static func set_interior(w: float) -> void:
	if is_equal_approx(w, interior):
		return
	interior = w
	if legacy:
		return
	for r in _envs:
		var e: Environment = r.get_ref()
		if e != null:
			apply_interior(e)


## --- Schatten (Grafik-Schritt 2, G3) ---
## Kaskaden je Lage (wie DCS/IL-2: eine Einstellung passt nicht für Boden und Flug). max_distance (m) aus der
## Höhe über Grund: zu Fuß/Rollen kurz und scharf, Tiefflug weit (Bäume, Hallen, eigener Schatten am Boden),
## Höhenflug kurz (nur das eigene Flugzeug und Nachbarn – Bäume/Häuser sind aus 2 km unter einem Texel).
## Hügelschatten kommen nicht aus der Schattenkarte, sondern aus TerrainBake (vorberechnet, feste Sonne).
## [Boden, Tiefflug, Höhe] je Stufe
const SHADOW_DIST := {"niedrig": [200.0, 700.0, 200.0], "mittel": [300.0, 1100.0, 300.0], "hoch": [350.0, 1400.0, 400.0]}
## Atlas (Pixel), Kaskaden (2/4), Weichzeichner (RenderingServer.SHADOW_QUALITY_*)
const SHADOW_ATLAS := {"niedrig": 2048, "mittel": 2048, "hoch": 4096}
const SHADOW_SPLITS := {"niedrig": 2, "mittel": 4, "hoch": 4}
const SHADOW_SOFT := {"niedrig": RenderingServer.SHADOW_QUALITY_HARD, "mittel": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
	"hoch": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM}
## Höhe über Grund (m): bis AGL_GROUND Bodenwerte, ab AGL_LOW Tiefflug, ab AGL_HIGH Höhenflug (weich dazwischen)
const AGL_GROUND := 12.0
const AGL_LOW := 120.0
const AGL_HIGH_A := 450.0
const AGL_HIGH_B := 1100.0


## Schattenreichweite (m) für die Höhe über Grund bei Stufe lv (stetig, kein Sprung beim Umschalten).
static func shadow_distance(agl: float, lv: String = "") -> float:
	var d: Array = SHADOW_DIST.get(lv if lv != "" else shadows, SHADOW_DIST.mittel)
	var low := lerpf(d[0], d[1], smoothstep(AGL_GROUND, AGL_LOW, agl))
	return lerpf(low, d[2], smoothstep(AGL_HIGH_A, AGL_HIGH_B, agl))


## Kaskaden-Aufteilung (Anteile der Reichweite): am Boden dicht bei der Kamera, im Flug gleichmäßiger.
static func shadow_splits(agl: float) -> Vector3:
	var ground := Vector3(0.06, 0.18, 0.45)
	var air := Vector3(0.1, 0.25, 0.55)
	return ground.lerp(air, smoothstep(AGL_GROUND, AGL_LOW, agl))


## Sonne einstellen (Kaskaden, Reichweite, Überblendung) für die Höhe über Grund.
static func apply_sun_shadows(l: DirectionalLight3D, agl: float) -> void:
	if l == null:
		return
	var four: bool = SHADOW_SPLITS.get(shadows, 4) == 4
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if four \
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var sp := shadow_splits(agl)
	l.directional_shadow_split_1 = sp.x if four else 0.25
	l.directional_shadow_split_2 = sp.y
	l.directional_shadow_split_3 = sp.z
	l.directional_shadow_max_distance = shadow_distance(agl)


## Atlasgröße und Weichzeichner der Stufe (global, nur mit echtem Renderer).
static func apply_shadow_quality() -> void:
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.directional_shadow_atlas_set_size(int(SHADOW_ATLAS.get(shadows, 2048)), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_SOFT.get(shadows, RenderingServer.SHADOW_QUALITY_SOFT_LOW))


## Geschätzte GPU-Mehrkosten je Stufe gegenüber M3.18 (ms, 1080p), Herleitung docs/grafik_schritt1.md.
const COST_ESTIMATE := {
	"niedrig": "GTX 1660 ≈ −3,5 … −2,5 ms (SMAA + 77 % statt MSAA 2×, kein Glow/SSAO)",
	"mittel": "GTX 1660 ≈ −2,5 … −0,5 ms (FSR2 77 % spart mehr als SSAO niedrig + Glow kosten)",
	"hoch": "RTX 3070 ≈ +0,8 … +1,8 ms (FSR2 nativ, SSAO voll, Glow)",
}


## Kurzbeschreibung für den F8-Bericht.
static func describe() -> String:
	var s := viewport_settings(aa, is_rd_renderer())
	return "AA %s (Skalierung %d %%), SSAO %s, Glow %s, Schatten %s, Wolken %s, Renderer %s" % [aa,
		roundi(float(s.scale) * 100.0), ao, glow, shadows, clouds, RenderingServer.get_current_rendering_method()]
