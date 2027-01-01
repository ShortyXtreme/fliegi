class_name ResearchSketch
extends RefCounted
## M4.13: kleine Tuschezeichnungen für Forschungskarten und Ordner (prozedural, keine fremden Bilder) – Sternmotor,
## MG, Kanone, Munitionsgurt, Lkw, Flak, Baukran, Fliegerschule (Buch mit Schwinge), Sanität (Kreuz, Trage), Stufen.
## Für die Kartengröße gezeichnet (CoH-Regel: Symbole in Symbolgröße, nicht geschrumpfte Bilder).

static func draw(ci: CanvasItem, r: Rect2, kind: StringName, col: Color, lw := 1.4) -> void:
	var c := r.get_center()
	var s := minf(r.size.x / 64.0, r.size.y / 48.0)
	var o := c - Vector2(32, 24) * s
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	match kind:
		&"engine":
			# Sternmotor von vorn: Kurbelgehäuse, 7 Zylinder, Nabe; daneben ein Tropfen Flugbenzin
			var m: Vector2 = P.call(26, 24)
			for k in 7:
				var a := -PI * 0.5 + k * TAU / 7.0
				var d := Vector2(cos(a), sin(a))
				var q := Vector2(-d.y, d.x)
				var b := m + d * 9.0 * s
				var e := m + d * 20.0 * s
				_poly(ci, [b + q * 3.2 * s, e + q * 3.2 * s, e - q * 3.2 * s, b - q * 3.2 * s], col, lw)
				for t in 3:
					var f := b.lerp(e, 0.35 + t * 0.22)
					ci.draw_line(f + q * 4.2 * s, f - q * 4.2 * s, col, lw * 0.7, true)
			ci.draw_arc(m, 10.0 * s, 0.0, TAU, 24, col, lw, true)
			ci.draw_arc(m, 3.5 * s, 0.0, TAU, 12, col, lw, true)
			var dp: Vector2 = P.call(56, 30)
			_poly(ci, [dp + Vector2(0, -10) * s, dp + Vector2(5, 0) * s, dp + Vector2(0, 5) * s, dp + Vector2(-5, 0) * s], col, lw)
		&"gun":
			# MG von der Seite: Lauf mit Kühlmantel (Löcher), Gehäuse, Griff, Gurtkasten
			_poly(ci, [P.call(4, 20), P.call(40, 20), P.call(40, 26), P.call(4, 26)], col, lw)
			for k in 5:
				ci.draw_circle(P.call(9 + k * 6.5, 23), 1.2 * s, col)
			_poly(ci, [P.call(40, 16), P.call(58, 16), P.call(58, 28), P.call(40, 28)], col, lw)
			_poly(ci, [P.call(50, 28), P.call(55, 28), P.call(57, 40), P.call(52, 40)], col, lw)
			_poly(ci, [P.call(42, 28), P.call(48, 28), P.call(48, 36), P.call(42, 36)], col, lw)
			ci.draw_line(P.call(1, 23), P.call(4, 23), col, lw * 1.6, true)
		&"cannon":
			# 2-cm-Kanone: kurzer dicker Lauf mit Mündungsbremse, Trommelmagazin
			_poly(ci, [P.call(8, 19), P.call(38, 19), P.call(38, 27), P.call(8, 27)], col, lw)
			_poly(ci, [P.call(2, 17), P.call(8, 17), P.call(8, 29), P.call(2, 29)], col, lw)
			ci.draw_line(P.call(5, 17), P.call(5, 29), col, lw * 0.7, true)
			_poly(ci, [P.call(38, 15), P.call(58, 15), P.call(58, 31), P.call(38, 31)], col, lw)
			ci.draw_arc(P.call(48, 10), 8.0 * s, 0.0, TAU, 20, col, lw, true)
			ci.draw_arc(P.call(48, 10), 3.0 * s, 0.0, TAU, 10, col, lw, true)
			_poly(ci, [P.call(50, 31), P.call(55, 31), P.call(57, 42), P.call(52, 42)], col, lw)
		&"belt":
			# Munitionsgurt: Patronen schräg in Gliedern
			for k in 6:
				var x0 := 6.0 + k * 9.0
				var y0 := 34.0 - k * 3.0
				_poly(ci, [P.call(x0, y0), P.call(x0 + 5, y0), P.call(x0 + 5, y0 - 16), P.call(x0, y0 - 16)], col, lw)
				_poly(ci, [P.call(x0, y0 - 16), P.call(x0 + 2.5, y0 - 22), P.call(x0 + 5, y0 - 16)], col, lw)
				ci.draw_line(P.call(x0 - 2, y0 - 6), P.call(x0 + 7, y0 - 6), col, lw * 0.7, true)
			ci.draw_line(P.call(2, 30), P.call(60, 12), col, lw * 0.6, true)
		&"truck":
			# Lkw von der Seite: Fahrerhaus, Pritsche mit Plane, drei Räder
			_poly(ci, [P.call(4, 14), P.call(40, 14), P.call(40, 34), P.call(4, 34)], col, lw)
			for k in 3:
				ci.draw_line(P.call(10 + k * 10, 14), P.call(10 + k * 10, 34), col, lw * 0.6, true)
			_poly(ci, [P.call(42, 20), P.call(52, 20), P.call(60, 27), P.call(60, 34), P.call(42, 34)], col, lw)
			_poly(ci, [P.call(45, 22), P.call(51, 22), P.call(55, 27), P.call(45, 27)], col, lw * 0.8)
			for x in [12.0, 24.0, 52.0]:
				ci.draw_arc(P.call(x, 37), 4.5 * s, 0.0, TAU, 16, col, lw, true)
				ci.draw_circle(P.call(x, 37), 1.2 * s, col)
			ci.draw_line(P.call(2, 42), P.call(62, 42), col, lw * 0.6, true)
		&"flak":
			# Flak: Kreuzlafette, schräger Lauf, Zielkreis
			ci.draw_line(P.call(8, 40), P.call(48, 40), col, lw, true)
			ci.draw_line(P.call(14, 44), P.call(42, 36), col, lw * 0.8, true)
			_poly(ci, [P.call(22, 40), P.call(34, 40), P.call(32, 30), P.call(24, 30)], col, lw)
			_poly(ci, [P.call(27, 30), P.call(30, 30), P.call(50, 6), P.call(47, 4)], col, lw)
			ci.draw_arc(P.call(54, 14), 7.0 * s, 0.0, TAU, 20, col, lw * 0.8, true)
			ci.draw_line(P.call(54, 5), P.call(54, 23), col, lw * 0.6, true)
			ci.draw_line(P.call(45, 14), P.call(63, 14), col, lw * 0.6, true)
		&"crane":
			# Baukran mit Haken und Kiste, Mauerstück
			ci.draw_line(P.call(14, 44), P.call(14, 6), col, lw, true)
			ci.draw_line(P.call(10, 44), P.call(18, 44), col, lw, true)
			ci.draw_line(P.call(14, 8), P.call(56, 8), col, lw, true)
			ci.draw_line(P.call(14, 18), P.call(26, 8), col, lw * 0.7, true)
			ci.draw_line(P.call(48, 8), P.call(48, 22), col, lw * 0.7, true)
			_poly(ci, [P.call(43, 22), P.call(53, 22), P.call(53, 30), P.call(43, 30)], col, lw)
			for row in 2:
				for k in 3:
					_poly(ci, [P.call(30 + k * 10 + row * 5, 44 - row * 6), P.call(39 + k * 10 + row * 5, 44 - row * 6),
						P.call(39 + k * 10 + row * 5, 39 - row * 6), P.call(30 + k * 10 + row * 5, 39 - row * 6)], col, lw * 0.7)
		&"school":
			# Fliegerschule: aufgeschlagenes Buch, darüber eine Schwinge
			_poly(ci, [P.call(8, 26), P.call(32, 30), P.call(56, 26), P.call(56, 44), P.call(32, 46), P.call(8, 44)], col, lw)
			ci.draw_line(P.call(32, 30), P.call(32, 46), col, lw, true)
			for k in 3:
				ci.draw_line(P.call(12, 32 + k * 4), P.call(28, 35 + k * 4), col, lw * 0.5, true)
				ci.draw_line(P.call(36, 35 + k * 4), P.call(52, 32 + k * 4), col, lw * 0.5, true)
			ci.draw_circle(P.call(32, 12), 3.0 * s, col)
			for sgn in [-1.0, 1.0]:
				for k in 3:
					ci.draw_line(P.call(32 + sgn * 4, 12 + k * 1.5), P.call(32 + sgn * (26 - k * 5), 6 + k * 4), col, lw * 0.8, true)
		&"medical":
			# Sanität: rotes Kreuz im Kreis, Trage darunter
			var red := Color(0.70, 0.13, 0.09) if col.v < 0.6 else Color(1.0, 0.62, 0.58)
			var m2: Vector2 = P.call(32, 17)
			ci.draw_arc(m2, 14.0 * s, 0.0, TAU, 28, col, lw, true)
			ci.draw_rect(Rect2(m2 - Vector2(3.5, 10) * s, Vector2(7, 20) * s), red)
			ci.draw_rect(Rect2(m2 - Vector2(10, 3.5) * s, Vector2(20, 7) * s), red)
			ci.draw_line(P.call(6, 40), P.call(58, 40), col, lw, true)
			ci.draw_line(P.call(6, 44), P.call(58, 44), col, lw, true)
			for x in [10.0, 54.0]:
				ci.draw_line(P.call(x, 40), P.call(x, 46), col, lw, true)
		&"stairs":
			# Meilenstein: Stufen mit Pfeil nach oben
			for k in 4:
				_poly(ci, [P.call(6 + k * 12, 44), P.call(18 + k * 12, 44), P.call(18 + k * 12, 44 - (k + 1) * 8), P.call(6 + k * 12, 44 - (k + 1) * 8)], col, lw)
			ci.draw_line(P.call(12, 26), P.call(34, 6), col, lw, true)
			_poly(ci, [P.call(34, 6), P.call(27, 7), P.call(33, 13)], col, lw)
		_:
			# Zahnrad (Rückfall)
			var rad := 16.0 * s
			var pts := PackedVector2Array()
			for k in 21:
				var a := k * PI / 10.0
				pts.append(c + Vector2(cos(a), sin(a)) * (rad if k % 2 == 0 else rad * 0.78))
			ci.draw_polyline(pts, col, lw, true)
			ci.draw_arc(c, rad * 0.3, 0.0, TAU, 16, col, lw, true)


static func _poly(ci: CanvasItem, pts: Array, col: Color, lw: float) -> void:
	var p := PackedVector2Array(pts)
	p.append(pts[0])
	ci.draw_polyline(p, col, lw, true)
