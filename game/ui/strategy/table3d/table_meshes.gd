class_name TableMeshes
extends RefCounted
## Planungstisch 3D: prozedurale Meshes (Figuren und Tisch-Requisiten) aus Quadern, Zylindern und Prismen mit
## Vertexfarben (Weiß = Instanzfarbe, dunkel = Täfelchen/Fenster). Einmal gebaut und zwischengespeichert.

const W := Color(1, 1, 1)
const DARK := Color(0.22, 0.2, 0.18)
const PLATE := Color(0.12, 0.11, 0.10)

static var _cache := {}


static func box(st: SurfaceTool, c: Vector3, s: Vector3, col := W, b := Basis()) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)]]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o: Vector3 = n * h
		var uu: Vector3 = u * h
		var vv: Vector3 = v * h
		var q := [o - uu - vv, o + uu - vv, o + uu + vv, o - uu + vv]
		_quad(st, c, b, q, n, col)


static func _quad(st: SurfaceTool, c: Vector3, b: Basis, q: Array, n: Vector3, col: Color) -> void:
	var nn := (b * n).normalized()
	# Godot: Dreiecke im Uhrzeigersinn von vorn gesehen
	for i in [0, 2, 1, 0, 3, 2]:
		st.set_color(col)
		st.set_normal(nn)
		st.set_uv(Vector2(1.0 if i == 1 or i == 2 else 0.0, 1.0 if i >= 2 else 0.0))
		st.add_vertex(c + b * (q[i] as Vector3))


static func tri(st: SurfaceTool, a: Vector3, bb: Vector3, cc: Vector3, col := W) -> void:
	var n := (cc - a).cross(bb - a).normalized()
	for p in [a, bb, cc]:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(p)


## Zylinder/Kegelstumpf entlang der lokalen y-Achse (Mitte c, Höhe h).
static func cyl(st: SurfaceTool, c: Vector3, r_top: float, r_bot: float, h: float, seg := 16, col := W, b := Basis(), caps := true) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		var t0 := c + b * (p0 * r_top + Vector3(0, h * 0.5, 0))
		var t1 := c + b * (p1 * r_top + Vector3(0, h * 0.5, 0))
		var b0 := c + b * (p0 * r_bot - Vector3(0, h * 0.5, 0))
		var b1 := c + b * (p1 * r_bot - Vector3(0, h * 0.5, 0))
		var nm := (b * ((p0 + p1) * 0.5)).normalized()
		for p in [t0, b1, t1, t0, b0, b1]:
			st.set_color(col)
			st.set_normal(nm)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(p)
		if caps:
			var top := c + b * Vector3(0, h * 0.5, 0)
			var bot := c - b * Vector3(0, h * 0.5, 0)
			for p in [top, t0, t1]:
				st.set_color(col)
				st.set_normal(b * Vector3.UP)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(p)
			for p in [bot, b1, b0]:
				st.set_color(col)
				st.set_normal(b * Vector3.DOWN)
				st.set_uv(Vector2.ZERO)
				st.add_vertex(p)


## Satteldach entlang x (Breite s.x, Tiefe s.z, Höhe s.y), Unterkante bei c.y.
static func roof(st: SurfaceTool, c: Vector3, s: Vector3, col := W) -> void:
	var hx := s.x * 0.5
	var hz := s.z * 0.5
	var a := c + Vector3(-hx, 0, -hz)
	var bq := c + Vector3(hx, 0, -hz)
	var cq := c + Vector3(hx, 0, hz)
	var d := c + Vector3(-hx, 0, hz)
	var r0 := c + Vector3(-hx, s.y, 0)
	var r1 := c + Vector3(hx, s.y, 0)
	tri(st, a, r0, r1, col)
	tri(st, a, r1, bq, col)
	tri(st, d, cq, r1, col)
	tri(st, d, r1, r0, col)
	tri(st, a, d, r0, col)
	tri(st, bq, r1, cq, col)


static func _commit(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Figur einer Art (Ursprung = Tischoberfläche unter der Figur, Maße in m).
static func figure(kind: StringName) -> Mesh:
	if _cache.has(kind):
		return _cache[kind]
	var st := _begin()
	var y0 := 0.006     # Sockeloberkante
	match kind:
		&"base_sq":
			box(st, Vector3(0, 0.003, 0), Vector3(0.026, 0.006, 0.026))
		&"base_rd":
			cyl(st, Vector3(0, 0.003, 0), 0.0135, 0.0145, 0.006, 20)
		&"factory":
			box(st, Vector3(0, y0 + 0.006, 0), Vector3(0.018, 0.012, 0.012))
			for i in 3:   # Sheddach
				var x := -0.006 + i * 0.006
				tri(st, Vector3(x - 0.003, y0 + 0.012, -0.006), Vector3(x + 0.003, y0 + 0.017, -0.006), Vector3(x + 0.003, y0 + 0.012, -0.006))
				tri(st, Vector3(x - 0.003, y0 + 0.012, 0.006), Vector3(x + 0.003, y0 + 0.012, 0.006), Vector3(x + 0.003, y0 + 0.017, 0.006))
				box(st, Vector3(x, y0 + 0.0145, 0), Vector3(0.0062, 0.0005, 0.012), W, Basis(Vector3(0, 0, 1), atan2(0.005, 0.006)))
				box(st, Vector3(x + 0.003, y0 + 0.0145, 0), Vector3(0.0004, 0.005, 0.012), DARK)
			cyl(st, Vector3(0.0065, y0 + 0.016, 0.004), 0.0014, 0.0018, 0.032, 8)
		&"store":
			cyl(st, Vector3(-0.004, y0 + 0.006, 0), 0.0065, 0.0065, 0.012, 16)
			cyl(st, Vector3(-0.004, y0 + 0.0125, 0), 0.002, 0.0065, 0.002, 16)
			box(st, Vector3(0.007, y0 + 0.004, 0.0), Vector3(0.008, 0.008, 0.012))
			roof(st, Vector3(0.007, y0 + 0.008, 0), Vector3(0.008, 0.003, 0.012))
		&"hangar":
			cyl(st, Vector3(0, y0, 0), 0.010, 0.010, 0.022, 14, W, Basis(Vector3(0, 0, 1), PI * 0.5) * Basis(Vector3(0, 1, 0), 0.0), true)
			box(st, Vector3(0, y0 + 0.004, 0.0105), Vector3(0.012, 0.008, 0.0004), DARK)
		&"flak":
			cyl(st, Vector3(0, y0 + 0.002, 0), 0.008, 0.009, 0.004, 14)
			box(st, Vector3(0, y0 + 0.007, 0), Vector3(0.006, 0.006, 0.006))
			box(st, Vector3(0, y0 + 0.014, -0.006), Vector3(0.0018, 0.0018, 0.022), DARK, Basis(Vector3(1, 0, 0), deg_to_rad(40.0)))
		&"bridge":
			box(st, Vector3(0, y0 + 0.006, 0), Vector3(0.024, 0.002, 0.008))
			for x in [-0.008, 0.0, 0.008]:
				box(st, Vector3(x, y0 + 0.0025, 0), Vector3(0.002, 0.005, 0.006))
			box(st, Vector3(0, y0 + 0.008, 0.0035), Vector3(0.024, 0.002, 0.0006))
			box(st, Vector3(0, y0 + 0.008, -0.0035), Vector3(0.024, 0.002, 0.0006))
		&"building":
			box(st, Vector3(0, y0 + 0.005, 0), Vector3(0.014, 0.010, 0.010))
			roof(st, Vector3(0, y0 + 0.010, 0), Vector3(0.015, 0.006, 0.011))
		&"convoy":
			for i in 3:
				var z := -0.009 + i * 0.009
				box(st, Vector3(0, y0 + 0.003, z), Vector3(0.007, 0.006, 0.0065))
				box(st, Vector3(0, y0 + 0.0055, z - 0.0018), Vector3(0.0068, 0.002, 0.0022), DARK)
		&"squadron":
			cyl(st, Vector3(0, y0 + 0.006, 0), 0.0012, 0.0012, 0.012, 6, DARK)
			box(st, Vector3(0, y0 + 0.013, 0), Vector3(0.004, 0.003, 0.024))
			box(st, Vector3(0, y0 + 0.013, -0.003), Vector3(0.026, 0.0015, 0.006))
			box(st, Vector3(0, y0 + 0.013, 0.010), Vector3(0.011, 0.0012, 0.003))
			box(st, Vector3(0, y0 + 0.016, 0.0105), Vector3(0.0008, 0.005, 0.003))
		&"raid":
			# Holzblock wie im RAF-Plotting-Raum, mit schräg stehendem Zahl-Täfelchen
			box(st, Vector3(0, y0 + 0.005, 0), Vector3(0.022, 0.010, 0.016))
			box(st, Vector3(0, y0 + 0.017, 0.002), Vector3(0.022, 0.012, 0.0015), PLATE, Basis(Vector3(1, 0, 0), deg_to_rad(-35.0)))
			box(st, Vector3(0, y0 + 0.011, 0.0), Vector3(0.0015, 0.004, 0.0015), DARK)
		&"arrow":
			# flacher Kurspfeil (Spitze nach −z, gedreht nach Kurs)
			box(st, Vector3(0, 0.0012, 0.006), Vector3(0.004, 0.0012, 0.022))
			tri(st, Vector3(-0.007, 0.0019, -0.005), Vector3(0, 0.0019, -0.015), Vector3(0.007, 0.0019, -0.005))
			tri(st, Vector3(-0.007, 0.0005, -0.005), Vector3(0.007, 0.0005, -0.005), Vector3(0, 0.0005, -0.015))
		&"flag_pin":
			cyl(st, Vector3(0, 0.025, 0), 0.0009, 0.0006, 0.05, 6)
			cyl(st, Vector3(0, 0.051, 0), 0.0025, 0.0025, 0.004, 10)
		&"flag":
			box(st, Vector3(0.010, 0.043, 0), Vector3(0.020, 0.013, 0.0006))
			tri(st, Vector3(0.020, 0.0495, 0.0003), Vector3(0.020, 0.0365, 0.0003), Vector3(0.026, 0.043, 0.0003))
			tri(st, Vector3(0.020, 0.0495, -0.0003), Vector3(0.026, 0.043, -0.0003), Vector3(0.020, 0.0365, -0.0003))
		&"airfield":
			# eigener Platz: Rollfeld-Kreuz, Halle, Fahnenmast
			box(st, Vector3(0, 0.0015, 0), Vector3(0.05, 0.003, 0.009))
			box(st, Vector3(0, 0.0015, 0), Vector3(0.009, 0.003, 0.036))
			box(st, Vector3(0.0, 0.0032, 0), Vector3(0.046, 0.0005, 0.0012), Color(0.9, 0.88, 0.8))
			cyl(st, Vector3(0.019, 0.007, 0.014), 0.007, 0.007, 0.012, 12, W, Basis(Vector3(0, 0, 1), PI * 0.5), true)
			cyl(st, Vector3(-0.02, 0.012, -0.012), 0.0008, 0.0008, 0.024, 6, Color(0.8, 0.8, 0.78))
		&"pin":
			# Stecknadel mit rotem Kopf (frisch gesteckt)
			cyl(st, Vector3(0, 0.014, 0), 0.0006, 0.0003, 0.028, 6, Color(0.8, 0.8, 0.82))
			cyl(st, Vector3(0, 0.030, 0), 0.0032, 0.0040, 0.0035, 10)
			cyl(st, Vector3(0, 0.0335, 0), 0.0010, 0.0032, 0.0035, 10)
		&"melder":
			# kleine Holzfigur eines Melders: Beine, Mantel, Kopf mit Mütze, Meldetasche
			box(st, Vector3(-0.0022, 0.006, 0), Vector3(0.0028, 0.012, 0.0032), DARK)
			box(st, Vector3(0.0022, 0.006, 0), Vector3(0.0028, 0.012, 0.0032), DARK)
			cyl(st, Vector3(0, 0.019, 0), 0.0036, 0.0055, 0.015, 10)
			cyl(st, Vector3(0, 0.0295, 0), 0.0030, 0.0030, 0.0055, 10, Color(1.0, 0.82, 0.66))
			cyl(st, Vector3(0, 0.0335, 0), 0.0032, 0.0034, 0.0025, 10, DARK)
			box(st, Vector3(0.0055, 0.016, 0), Vector3(0.0022, 0.005, 0.005), Color(0.55, 0.38, 0.22))
		&"string":
			box(st, Vector3(0, 0, 0.5), Vector3(0.0009, 0.0009, 1.0))
		&"slip":
			box(st, Vector3(0, 0.0003, 0), Vector3(0.024, 0.0006, 0.011))
		_:
			box(st, Vector3(0, 0.01, 0), Vector3(0.01, 0.01, 0.01))
	var m := _commit(st)
	_cache[kind] = m
	return m
