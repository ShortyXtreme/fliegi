extends RefCounted
## Grafik-Reste: einfache, glaubwürdige Wirtschaftsgebäude statt Quader – Satteldächer mit Überstand,
## Fensterreihen, Tore, Sockel; große Hallen mit mehreren Dachschiffen, Ölfeld mit Fördertürmen,
## Raffinerie mit Tanks, Holzplätze mit Stammstapeln. Nur Darstellung (Kollision/Treffer bleiben der
## Grundflächen-Quader). Je Gebäude höchstens eine Instanz je Material (Wände, Dach, Fenster/Tore, ggf.
## Schornstein), wenige hundert Dreiecke. Ursprung = Mitte der Grundfläche auf Geländehöhe.
## Keine class_name: per preload eingebunden (StructureVisual).

## Größte Breite eines Dachschiffs (m); breitere Hallen bekommen mehrere nebeneinander.
const BAY_M := 16.0
const OVERHANG := 0.45
## Fenster/Tore nur bis zu dieser Entfernung zeichnen (m).
const TRIM_RANGE := 1800.0

static var _plain := {}


## Teile eines Gebäudes: {walls, roof, glass, wood: SurfaceTool} mit Körpern [Mitte x, z, Breite x, Tiefe z,
## Firsthöhe, Art]. Liefert {walls: ArrayMesh, roof: ArrayMesh, trim: ArrayMesh (Fläche 0 Glas, 1 Holz)}.
static func build(id: StringName, fp: Vector3, seed_: int) -> Dictionary:
	var s := {walls = _st(), roof = _st(), glass = _st(), wood = _st(), bases = []}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	match id:
		&"oil_field":
			for p in [Vector2(-0.3, -0.25), Vector2(0.25, -0.05), Vector2(-0.1, 0.3)]:
				_derrick(s.wood, Vector3(fp.x * p.x, 0, fp.z * p.y), fp.y * rng.randf_range(0.85, 1.0))
			_house(s, Vector2(fp.x * 0.3, fp.z * 0.3), Vector2(fp.x * 0.3, fp.z * 0.2), fp.y * 0.5, true)
		&"refinery":
			_house(s, Vector2(-fp.x * 0.22, fp.z * 0.12), Vector2(fp.x * 0.5, fp.z * 0.5), fp.y * 0.5, true)
			for p in [Vector2(0.28, -0.26), Vector2(0.28, 0.14), Vector2(-0.06, -0.3)]:
				_tank(s.roof, Vector3(fp.x * p.x, 0, fp.z * p.y), fp.z * 0.14, fp.y * rng.randf_range(0.35, 0.5))
			_tank(s.roof, Vector3(-fp.x * 0.3, 0, -fp.z * 0.28), 1.6, fp.y * 0.95)    # Destillationskolonne
		&"lumber_camp", &"timber_yard":
			_house(s, Vector2(-fp.x * 0.24, 0), Vector2(fp.x * 0.42, fp.z * 0.55), fp.y * 0.85, false)
			for i in 3:
				_logs(s.wood, Vector3(fp.x * 0.24, 0, fp.z * (-0.3 + 0.3 * i)), fp.x * 0.34, rng)
		_:
			var n := maxi(int(ceil(minf(fp.x, fp.z) / BAY_M)), 1)
			var along_x := fp.x >= fp.z
			var width := (fp.z if along_x else fp.x) / n
			for i in n:
				var off := -(fp.z if along_x else fp.x) * 0.5 + width * (i + 0.5)
				var c := Vector2(0, off) if along_x else Vector2(off, 0)
				var size := Vector2(fp.x, width) if along_x else Vector2(width, fp.z)
				# Fenster nur an den Außenwänden der äußeren Schiffe (Vorderseite +v, Rückseite -v)
				_house(s, c, size, fp.y * (1.0 if n == 1 else 0.92), i == n - 1, i == 0)
	var out := {}
	for k in [&"walls", &"roof"]:
		out[k] = (s[k] as SurfaceTool).commit()
	# Grafik „AO“: Grundflächen [Mitte, halbe Maße] der Häuser für den Sockelschatten
	if out.walls != null:
		(out.walls as ArrayMesh).set_meta("bases", s.bases)
	var trim := (s.glass as SurfaceTool).commit()
	if trim == null:
		trim = ArrayMesh.new()
	var glass_surfaces := trim.get_surface_count()
	(s.wood as SurfaceTool).commit(trim)
	for i in trim.get_surface_count():
		trim.surface_set_material(i, _plain_mat(&"glass" if i < glass_surfaces else &"wood"))
	out.trim = trim
	return out


static func _plain_mat(k: StringName) -> StandardMaterial3D:
	if not _plain.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.09, 0.12, 0.14) if k == &"glass" else Color(0.23, 0.16, 0.09)
		m.roughness = 0.08 if k == &"glass" else 0.85   # Fensterglas glatt
		if k == &"glass":
			m.metallic_specular = 0.65
			ClearcoatDetail.apply(m, 1.0, 0.2)   # Grafik „Clear Coat“: Glanzschicht, Schmutzschleier
			ClearcoatDetail.dirt(m)
		if k == &"wood":
			NormalDetail.apply(m, "bretter")   # Grafik „Normal Mapping“
		_plain[k] = m
	return _plain[k]


static func _st() -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	return s


## Dreieck bzw. Viereck, Ecken gegen den Uhrzeigersinn von außen gesehen (Godot: Vorderseite im Uhrzeigersinn).
static func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	s.set_normal((b - a).cross(c - a).normalized())
	for p: Vector3 in [a, c, b]:
		s.add_vertex(p)


static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(s, a, b, c)
	_tri(s, a, c, d)


static func _box(s: SurfaceTool, c: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var p := []
	for i in 8:
		p.append(c + Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	for f in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 4, 6, 2], [1, 3, 7, 5], [2, 6, 7, 3], [0, 1, 5, 4]]:
		_quad(s, p[f[0]], p[f[1]], p[f[2]], p[f[3]])


## Haus mit Satteldach: Mitte c (x, z), Grundfläche size, Firsthöhe h. First entlang der längeren Seite.
## front/back: Fenster an der jeweiligen Längsseite (bei Dachschiffen nur außen).
static func _house(s: Dictionary, c: Vector2, size: Vector2, h: float, front := true, back := true) -> void:
	var along_x := size.x >= size.y
	# lokal: u längs des Firsts, v quer
	var basis := Basis.IDENTITY if along_x else Basis(Vector3.UP, PI * 0.5)
	var o := Vector3(c.x, 0, c.y)
	var p := func(u: float, y: float, v: float) -> Vector3: return o + basis * Vector3(u, y, v)
	var hl := maxf(size.x, size.y) * 0.5
	var hw := minf(size.x, size.y) * 0.5
	var rise := minf(hw * 0.62, h * 0.4)
	var eave := h - rise
	# Grafik „AO“: Traufhöhe für den Schatten unter dem Dachüberstand (UV2, surface.gdshader)
	(s.walls as SurfaceTool).set_uv2(Vector2(1.0, eave))
	s.bases.append([o, Vector2(size.x, size.y) * 0.5])
	# Wände und Giebeldreiecke
	_quad(s.walls, p.call(-hl, 0.0, hw), p.call(hl, 0.0, hw), p.call(hl, eave, hw), p.call(-hl, eave, hw))
	_quad(s.walls, p.call(hl, 0.0, -hw), p.call(-hl, 0.0, -hw), p.call(-hl, eave, -hw), p.call(hl, eave, -hw))
	for e: float in [-1.0, 1.0]:
		_quad(s.walls, p.call(e * hl, 0.0, e * hw), p.call(e * hl, 0.0, -e * hw), p.call(e * hl, eave, -e * hw),
			p.call(e * hl, eave, e * hw))
		_tri(s.walls, p.call(e * hl, eave, e * hw), p.call(e * hl, eave, -e * hw), p.call(e * hl, h, 0.0))
	# Sockel
	for v: float in [-1.0, 1.0]:
		_box(s.wood, p.call(0.0, 0.25, v * (hw + 0.03)),
			Vector3(hl * 2.0 + 0.12, 0.5, 0.1) if along_x else Vector3(0.1, 0.5, hl * 2.0 + 0.12))
	# Dachflächen mit Überstand (Ober- und Unterseite) und Firstbalken
	var ol := hl + OVERHANG
	var ow := hw + OVERHANG
	var y_low := eave - rise * OVERHANG / maxf(hw, 0.1)
	for v: float in [-1.0, 1.0]:
		var a: Vector3 = p.call(-ol * v, y_low + 0.12, ow * v)
		var b: Vector3 = p.call(ol * v, y_low + 0.12, ow * v)
		var cc: Vector3 = p.call(ol * v, h + 0.12, 0.0)
		var d: Vector3 = p.call(-ol * v, h + 0.12, 0.0)
		_quad(s.roof, a, b, cc, d)
		var t := Vector3(0, -0.14, 0)
		_quad(s.roof, d + t, cc + t, b + t, a + t)
		_quad(s.roof, a + t, b + t, b, a)    # Traufkante
	_box(s.wood, p.call(0.0, h + 0.14, 0.0), Vector3(ol * 2.0, 0.14, 0.3) if along_x else Vector3(0.3, 0.14, ol * 2.0))
	# Fensterreihen an den Längsseiten (je Geschoss), Tor in der Mitte der Vorderseite
	var floors := clampi(int(eave / 3.4), 1, 3)
	var cols := clampi(int(hl * 2.0 / 3.6), 1, 16)
	var step := hl * 2.0 / cols
	var ww := minf(1.3, step * 0.5)
	var wh := minf(1.4, eave / floors * 0.45)
	var gate_w := minf(4.0, hl * 0.7)
	var gate_h := minf(3.8, eave * 0.8)
	for v: float in [-1.0, 1.0]:
		if (v > 0.0 and not front) or (v < 0.0 and not back):
			continue
		var zf := v * (hw + 0.05)
		for f in floors:
			var y := eave / floors * (f + 0.55)
			for i in cols:
				var u := -hl + step * (i + 0.5)
				if v > 0.0 and f == 0 and absf(u) < gate_w * 0.5 + ww:
					continue
				_window(s, p, u, y, zf, v, ww, wh)
	if front:
		var z := hw + 0.06
		_quad(s.wood, p.call(-gate_w * 0.5, 0.0, z), p.call(gate_w * 0.5, 0.0, z), p.call(gate_w * 0.5, gate_h, z),
			p.call(-gate_w * 0.5, gate_h, z))
		_box(s.roof, p.call(0.0, gate_h + 0.25, hw + 0.45),
			Vector3(gate_w + 0.8, 0.12, 0.9) if along_x else Vector3(0.9, 0.12, gate_w + 0.8))   # Vordach
	# je ein Giebelfenster
	for e: float in [-1.0, 1.0]:
		var x := e * (hl + 0.05)
		var y := eave + rise * 0.3
		var r := minf(0.55, rise * 0.3)
		_quad(s.glass, p.call(x, y - r, e * r), p.call(x, y - r, -e * r), p.call(x, y + r, -e * r), p.call(x, y + r, e * r))


static func _window(s: Dictionary, p: Callable, u: float, y: float, z: float, v: float, w: float, h: float) -> void:
	_quad(s.glass, p.call(u - v * w * 0.5, y - h * 0.5, z), p.call(u + v * w * 0.5, y - h * 0.5, z),
		p.call(u + v * w * 0.5, y + h * 0.5, z), p.call(u - v * w * 0.5, y + h * 0.5, z))
	var zs := z + v * 0.02
	_quad(s.wood, p.call(u - v * w * 0.6, y - h * 0.62, zs), p.call(u + v * w * 0.6, y - h * 0.62, zs),
		p.call(u + v * w * 0.6, y - h * 0.5, zs), p.call(u - v * w * 0.6, y - h * 0.5, zs))     # Sohlbank


## Stehender Tank mit flachem Kegeldach (10 Seiten).
static func _tank(s: SurfaceTool, c: Vector3, r: float, h: float) -> void:
	var n := 10
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := c + Vector3(cos(a0) * r, 0, -sin(a0) * r)
		var p1 := c + Vector3(cos(a1) * r, 0, -sin(a1) * r)
		var up := Vector3(0, h, 0)
		_quad(s, p0, p1, p1 + up, p0 + up)
		_tri(s, p0 + up, p1 + up, c + Vector3(0, h + r * 0.18, 0))


## Förderturm: vier schräge Beine mit Querriegeln und Plattform.
static func _derrick(s: SurfaceTool, c: Vector3, h: float) -> void:
	var b := h * 0.22
	var t := h * 0.06
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in 4:
		var k: Vector2 = corners[i]
		var n: Vector2 = corners[(i + 1) % 4]
		_beam(s, c + Vector3(k.x * b, 0, k.y * b), c + Vector3(k.x * t, h, k.y * t), 0.28)
		for f in [0.3, 0.6, 0.85]:
			var w := lerpf(b, t, f)
			_beam(s, c + Vector3(k.x * w, h * f, k.y * w), c + Vector3(n.x * w, h * f, n.y * w), 0.14)
	_box(s, c + Vector3(0, h + 0.1, 0), Vector3(t * 3.0, 0.2, t * 3.0))


static func _beam(s: SurfaceTool, a: Vector3, b: Vector3, w: float) -> void:
	var d := (b - a).normalized()
	var r := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized() * w * 0.5
	var u := r.cross(d).normalized() * w * 0.5
	var k := [-r - u, r - u, r + u, -r + u]
	for i in 4:
		var j := (i + 1) % 4
		_quad(s, a + k[i], a + k[j], b + k[j], b + k[i])


## Stapel aus Rundholz (längs x).
static func _logs(s: SurfaceTool, c: Vector3, length: float, rng: RandomNumberGenerator) -> void:
	var r := 0.38
	for row in 3:
		for i in 5 - row:
			var z := (i - (4 - row) * 0.5) * r * 2.05
			var x := rng.randf_range(-0.3, 0.3)
			var y := r + row * r * 1.75
			_beam(s, c + Vector3(x - length * 0.5, y, z), c + Vector3(x + length * 0.5, y, z), r * 1.8)
