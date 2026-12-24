class_name SmokeFx
extends RefCounted
## Grafik G9 (K11 „starre Rauchsäule“): Rauch aus verrauschten Ballen (2×2-Atlas, prozedural),
## zufällig gedreht, unten dicht und dunkel, oben breit, hell und dünn; Turbulenz (ab Stufe
## Mittel) und Wind-Drift (WindDrift) biegen die Säule. Nur Darstellung.

const CELL := 128
static var _atlas: ImageTexture
static var _mats := {}


## Ballen-Atlas: weicher Rand, ausgefranst durch Rauschen, oben heller (Volumen).
static func atlas() -> ImageTexture:
	if _atlas == null:
		var img := Image.create(CELL * 2, CELL * 2, false, Image.FORMAT_RGBA8)
		for v in 4:
			var n := FastNoiseLite.new()
			n.seed = 100 + v * 7
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.frequency = 0.035
			n.fractal_octaves = 4
			for y in CELL:
				for x in CELL:
					var p := Vector2(x, y) / float(CELL) * 2.0 - Vector2.ONE
					var k := n.get_noise_2d(x, y)
					var r := p.length() + k * 0.42
					var a := clampf((0.92 - r) / 0.5, 0.0, 1.0)
					a *= clampf(0.82 + n.get_noise_2d(y * 1.7, x * 1.7) * 0.7, 0.0, 1.0)
					var lit := clampf(0.82 - p.y * 0.22 + k * 0.35, 0.5, 1.0)
					img.set_pixel(x + (v % 2) * CELL, y + int(v / 2) * CELL, Color(lit, lit, lit, a))
		img.generate_mipmaps()
		_atlas = ImageTexture.create_from_image(img)
	return _atlas


## Material für Rauch-Partikel (Atlas, Billboard mit Drehung).
static func material() -> StandardMaterial3D:
	if not _mats.has("smoke"):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = 2
		m.particles_anim_v_frames = 2
		m.particles_anim_loop = false
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = atlas()
		_mats["smoke"] = m
	return _mats["smoke"]


## Bestehendes Partikelsystem auf Ballen umstellen (Drehung, zufälliger Ballen).
static func puffify(p: GPUParticles3D, size: float) -> void:
	var pm := p.process_material as ParticleProcessMaterial
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -14.0
	pm.angular_velocity_max = 14.0
	pm.anim_offset_min = 0.0
	pm.anim_offset_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = material()
	p.draw_pass_1 = q


## Aufsteigende Rauchsäule. col = Farbe an der Quelle, size = Ballen oben (m), rise = Steigen
## (m/s), drift = Anteil des Winds an der Beschleunigung.
static func column(col: Color, amount: int, life: float, size: float, rise: float,
		drift := 0.11, base_h := Vector3.ZERO) -> GPUParticles3D:
	var p := DamageFx._particles(amount, life, col, size, Vector2(rise * 0.75, rise * 1.25),
			Vector3(0.0, 0.18, 0.0), 1.35)
	puffify(p, size)
	p.randomness = 0.3
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var pm := p.process_material as ParticleProcessMaterial
	pm.scale_min = 0.75
	pm.lifetime_randomness = 0.25
	pm.spread = 9.0
	pm.damping_min = 0.0
	pm.damping_max = 0.05
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.14
	var g := Gradient.new()
	var grey := col.lerp(Color(0.42, 0.42, 0.43), 0.55)
	g.set_color(0, Color(col.r + 0.05, col.g + 0.025, col.b, 0.0))
	g.set_color(1, Color(grey.r, grey.g, grey.b, 0.0))
	g.add_point(0.04, Color(col.r + 0.03, col.g + 0.015, col.b, col.a))
	g.add_point(0.3, Color(col.r, col.g, col.b, col.a * 0.82))
	g.add_point(0.65, Color(col.lerp(grey, 0.45), col.a * 0.6))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.16))
	sc.add_point(Vector2(0.15, 0.36))
	sc.add_point(Vector2(1.0, 1.0))
	var st := CurveTexture.new()
	st.curve = sc
	pm.scale_curve = st
	if GroundTextures.effective_level() != GroundTextures.Level.NIEDRIG:
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.4
		pm.turbulence_noise_scale = 3.0
		pm.turbulence_influence_min = 0.004
		pm.turbulence_influence_max = 0.018
	else:
		p.amount = maxi(int(amount * 0.6), 8)
	WindDrift.attach(p, drift, base_h)
	return p
