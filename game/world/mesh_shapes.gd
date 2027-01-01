class_name MeshShapes
extends RefCounted
## Grafik „High-Poly + LOD“: runde Netze für die im Code gebauten Dinge (Schlepper, Hallen-Requisiten).
## Alle Formen wie CylinderMesh: Achse = lokale Y, Mitte im Ursprung; glatte Normalen, UV, Tangenten.
## Einmal je Maß erzeugt (Cache), nur Darstellung – Kollisionen bauen die Aufrufer wie bisher aus Boxen.

static var _cache := {}


## Umlaufsinn je Dreieck nach der Normale richten (Godot: Vorderseite im Uhrzeigersinn), dann Tangenten.
static func _put(key: String, st: SurfaceTool) -> ArrayMesh:
	var arr := st.commit_to_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx = PackedInt32Array(range(v.size()))
	for t in range(0, idx.size() - 2, 3):
		var a := v[idx[t]]
		var cr := (v[idx[t + 1]] - a).cross(v[idx[t + 2]] - a)
		if cr.dot(nrm[idx[t]] + nrm[idx[t + 1]] + nrm[idx[t + 2]]) > 0.0:
			var tmp := idx[t + 1]
			idx[t + 1] = idx[t + 2]
			idx[t + 2] = tmp
	arr[Mesh.ARRAY_INDEX] = idx
	var st2 := SurfaceTool.new()
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st2.create_from(am, 0)
	st2.generate_tangents()
	var m := with_lods(st2.commit_to_arrays())
	_cache[key] = m
	return m


## Mesh-LODs wie beim Import (meshoptimizer) für im Code gebaute Netze; ohne Bildschirm nur LOD0.
static func with_lods(arr: Array) -> ArrayMesh:
	if DisplayServer.get_name() == "headless":
		var plain := ArrayMesh.new()
		plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return plain
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


## Anzahl Dreiecke eines Netzes (alle Flächen).
static func tri_count(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		n += (ix.size() if not ix.is_empty() else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n


## Drehkörper: prof = [Vector2(h, r), ...] entlang +Y. cap0/cap1: Deckel unten/oben.
static func lathe(prof: PackedVector2Array, seg := 32, cap0 := false, cap1 := false, st: SurfaceTool = null) -> SurfaceTool:
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := prof.size()
	# Profilnormalen (Meridianebene): senkrecht zur Tangente, nach außen
	var nr := PackedFloat32Array()
	var nh := PackedFloat32Array()
	var vlen := PackedFloat32Array()
	var acc := 0.0
	for i in n:
		var a := prof[maxi(i - 1, 0)]
		var b := prof[mini(i + 1, n - 1)]
		var t := (b - a).normalized()
		nr.append(t.x)
		nh.append(-t.y)
		if i > 0:
			acc += prof[i].distance_to(prof[i - 1])
		vlen.append(acc)
	for i in n:
		for k in seg + 1:
			var ang := TAU * float(k) / float(seg)
			var c := cos(ang)
			var s := sin(ang)
			st.set_normal(Vector3(c * nr[i], nh[i], s * nr[i]).normalized())
			st.set_uv(Vector2(float(k) / float(seg), vlen[i]))
			st.add_vertex(Vector3(c * prof[i].y, prof[i].x, s * prof[i].y))
	var base := int(st.get_meta(&"nv", 0))
	for i in n - 1:
		for k in seg:
			var a := base + i * (seg + 1) + k
			var b := a + seg + 1
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(b + 1)
			st.add_index(b)
	var off := int(st.get_meta(&"nv", 0)) + n * (seg + 1)
	for cap in [[cap0, 0, -1.0], [cap1, n - 1, 1.0]]:
		if not cap[0]:
			continue
		var p := prof[int(cap[1])]
		var up := float(cap[2])
		st.set_normal(Vector3(0, up, 0))
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(0, p.x, 0))
		for k in seg:
			var ang := TAU * float(k) / float(seg)
			st.set_normal(Vector3(0, up, 0))
			st.set_uv(Vector2(0.5 + 0.5 * cos(ang), 0.5 + 0.5 * sin(ang)))
			st.add_vertex(Vector3(cos(ang) * p.y, p.x, sin(ang) * p.y))
		for k in seg:
			var i0 := off + 1 + k
			var i1 := off + 1 + (k + 1) % seg
			st.add_index(off)
			if up > 0.0:
				st.add_index(i1)
				st.add_index(i0)
			else:
				st.add_index(i0)
				st.add_index(i1)
		off += seg + 1
	st.set_meta(&"nv", off)
	return st


## Quader ohne Index-Verschiebung (flache Seiten) in ein SurfaceTool (für Stollen, Speichen …).
static func _box_into(st: SurfaceTool, c: Vector3, half: Vector3, b: Basis) -> void:
	for ax in 3:
		for s in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = 1.0
			var f := n * half[ax]
			var du := u * half[(ax + 1) % 3]
			var dv := v * half[(ax + 2) % 3]
			var q := [f - du - dv, f + du - dv, f + du + dv, f - du + dv]
			var nv := int(st.get_meta(&"nv", 0))
			for k in 4:
				st.set_normal(b * n)
				st.set_uv(Vector2(0.5, 0.5))
				st.add_vertex(c + b * (q[k] as Vector3))
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_index(nv + k)
			st.set_meta(&"nv", nv + 4)


## Reifen (Achse Y): gewölbte Flanken, flache Lauffläche, Stollen in zwei versetzten Reihen.
static func tyre(r: float, w: float, seg := 40, lugs := true) -> ArrayMesh:
	var key := "tyre_%.3f_%.3f_%d_%s" % [r, w, seg, lugs]
	if _cache.has(key):
		return _cache[key]
	var ri := r * 0.56
	var rc := (r + ri) * 0.5
	var b := (r - ri) * 0.5
	var prof := PackedVector2Array()
	prof.append(Vector2(-w * 0.44, ri))
	for i in 11:
		var th := lerpf(-PI * 0.5, PI * 0.5, float(i) / 10.0)
		var cth := pow(maxf(cos(th), 0.0), 0.45)
		prof.append(Vector2(w * 0.5 * sin(th), rc + b * cth))
	prof.append(Vector2(w * 0.44, ri))
	var st := lathe(prof, seg)
	if lugs:
		var nb := maxi(14, int(TAU * r / 0.1))
		var h := maxf(0.006, r * 0.03)
		for row in 2:
			for k in nb:
				var a := TAU * (float(k) + 0.5 * row) / float(nb)
				var rd := Vector3(cos(a), 0, sin(a))
				var tg := Vector3(-sin(a), 0, cos(a))
				var ang := 0.35 * (1.0 if row == 0 else -1.0)
				var u := (Vector3.UP * cos(ang) + tg * sin(ang)).normalized()
				var v := u.cross(rd)
				var side := (-1.0 if row == 0 else 1.0) * w * 0.22
				_box_into(st, Vector3(0, side, 0) + rd * (r + h * 0.3), Vector3(w * 0.2, h * 0.5, TAU * r / nb * 0.24),
						Basis(u, rd, v))
	return _put(key, st)


## Felge (Achse Y): Schüssel mit Nabe, Radbolzen.
static func rim(r: float, w: float, bolts := 6, seg := 32) -> ArrayMesh:
	var key := "rim_%.3f_%.3f_%d" % [r, w, bolts]
	if _cache.has(key):
		return _cache[key]
	var hw := w * 0.5
	var prof := PackedVector2Array([Vector2(-hw, r * 0.02), Vector2(-hw, r * 0.3), Vector2(-hw * 0.9, r * 0.36),
		Vector2(-hw * 0.6, r * 0.7), Vector2(-hw * 0.9, r * 0.93), Vector2(-hw, r), Vector2(hw, r), Vector2(hw * 0.9, r * 0.93),
		Vector2(hw * 0.6, r * 0.7), Vector2(hw * 0.9, r * 0.36), Vector2(hw, r * 0.3), Vector2(hw, r * 0.02)])
	var st := lathe(prof, seg)
	for s in [-1.0, 1.0]:
		for k in bolts:
			var a := TAU * float(k) / float(bolts)
			_box_into(st, Vector3(cos(a) * r * 0.2, s * (hw + r * 0.02), sin(a) * r * 0.2), Vector3(r * 0.035, r * 0.03, r * 0.035), Basis())
	return _put(key, st)


## Fass (Achse Y, Höhe h): Sicken, Falzränder oben/unten, leicht vertiefter Deckel.
static func barrel(r: float, h: float, seg := 32) -> ArrayMesh:
	var key := "barrel_%.3f_%.3f" % [r, h]
	if _cache.has(key):
		return _cache[key]
	var hh := h * 0.5
	var p := PackedVector2Array([Vector2(-hh + 0.012, r * 0.93), Vector2(-hh, r * 0.98), Vector2(-hh + 0.01, r * 1.02),
		Vector2(-hh + 0.03, r)])
	for yc in [-h / 6.0, h / 6.0]:
		for k in 5:
			var t := float(k) / 4.0
			p.append(Vector2(yc - 0.03 + 0.06 * t, r * (1.0 + 0.045 * sin(PI * t))))
	p.append_array(PackedVector2Array([Vector2(hh - 0.03, r), Vector2(hh - 0.01, r * 1.02), Vector2(hh, r * 0.98),
		Vector2(hh - 0.012, r * 0.93)]))
	var st := lathe(p, seg, true, true)
	return _put(key, st)


## Scheibe mit gerundetem Rand (Kabeltrommel-Flansch, Lenkradnabe …), Achse Y.
static func disc(r: float, t: float, seg := 40) -> ArrayMesh:
	var key := "disc_%.3f_%.3f" % [r, t]
	if _cache.has(key):
		return _cache[key]
	var e := minf(t * 0.5, r * 0.2)
	var prof := PackedVector2Array([Vector2(-t * 0.5, r - e), Vector2(-t * 0.5 + e * 0.3, r - e * 0.3), Vector2(-t * 0.5 + e, r),
		Vector2(t * 0.5 - e, r), Vector2(t * 0.5 - e * 0.3, r - e * 0.3), Vector2(t * 0.5, r - e)])
	return _put(key, lathe(prof, seg, true, true))


## Kabelwicklung (Achse Y): gerippter Zylinder.
static func coil(r: float, h: float, turns := 8, seg := 24) -> ArrayMesh:
	var key := "coil_%.3f_%.3f_%d" % [r, h, turns]
	if _cache.has(key):
		return _cache[key]
	var prof := PackedVector2Array()
	var d := h / float(turns)
	for k in turns * 3 + 1:
		var y := -h * 0.5 + d * float(k) / 3.0
		prof.append(Vector2(y, r - d * 0.22 * (1.0 - absf(sin(PI * float(k) / 3.0)))))
	return _put(key, lathe(prof, seg))


## Ring (Achse Y, großer Radius R, Rohrradius rr): Lenkrad.
static func torus(big_r: float, rr: float, seg := 40, rseg := 10) -> ArrayMesh:
	var key := "torus_%.3f_%.3f" % [big_r, rr]
	if _cache.has(key):
		return _cache[key]
	var prof := PackedVector2Array()
	for k in rseg + 1:
		var a := -PI * 0.5 + TAU * float(k) / float(rseg)
		prof.append(Vector2(rr * sin(a), big_r + rr * cos(a)))
	return _put(key, lathe(prof, seg))


## Quader mit gerundeten Kanten (Kantenradius rad, seg Teilungen je Rundung).
static func rounded_box(size: Vector3, rad: float, seg := 3) -> ArrayMesh:
	var key := "rbox_%.3f_%.3f_%.3f_%.3f_%d" % [size.x, size.y, size.z, rad, seg]
	if _cache.has(key):
		return _cache[key]
	var hs := size * 0.5
	rad = minf(rad, minf(hs.x, minf(hs.y, hs.z)) * 0.999)
	var inner := hs - Vector3(rad, rad, rad)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coords := func(k: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		for i in range(seg, -1, -1):
			out.append(-inner[k] - rad * sin(PI * 0.5 * float(i) / float(seg)))
		for i in seg + 1:
			out.append(inner[k] + rad * sin(PI * 0.5 * float(i) / float(seg)))
		return out
	var base := 0
	for ax in 3:
		var ua := (ax + 1) % 3
		var va := (ax + 2) % 3
		var cu: PackedFloat32Array = coords.call(ua)
		var cv: PackedFloat32Array = coords.call(va)
		for s in [-1.0, 1.0]:
			for iv in cv.size():
				for iu in cu.size():
					var q := Vector3.ZERO
					q[ax] = s * hs[ax]
					q[ua] = cu[iu]
					q[va] = cv[iv]
					var core := q.clamp(-inner, inner)
					var dn := (q - core).normalized()
					st.set_normal(dn)
					st.set_uv(Vector2(float(iu) / float(cu.size() - 1), float(iv) / float(cv.size() - 1)))
					st.add_vertex(core + dn * rad)
			var nu := cu.size()
			for iv in cv.size() - 1:
				for iu in nu - 1:
					var a := base + iv * nu + iu
					var idx := [a, a + 1, a + nu + 1, a, a + nu + 1, a + nu] if s > 0.0 else [a, a + nu + 1, a + 1, a, a + nu, a + nu + 1]
					for i in idx:
						st.add_index(i)
			base += nu * cv.size()
	return _put(key, st)


## Kotflügel: Zylinderschale um die Achse X (wie ein Rad), Winkel a0..a1 (0 = vorn -Z, PI/2 = oben), mit Dicke.
static func fender(radius: float, width: float, a0: float, a1: float, thick := 0.03, seg := 20) -> ArrayMesh:
	var key := "fender_%.3f_%.3f_%.3f_%.3f" % [radius, width, a0, a1]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var e := thick * 0.5
	# Querschnitt (x, r): leicht gewölbt, Kanten umgebördelt
	var sec := [Vector2(-hw, radius - e), Vector2(-hw, radius + e), Vector2(-hw * 0.8, radius + thick * 1.3),
		Vector2(0, radius + thick * 1.6), Vector2(hw * 0.8, radius + thick * 1.3), Vector2(hw, radius + e), Vector2(hw, radius - e),
		Vector2(0, radius - e + thick * 1.2)]
	var ns := sec.size()
	for i in seg + 1:
		var a := lerpf(a0, a1, float(i) / float(seg))
		var rd := Vector3(0, sin(a), -cos(a))
		for k in ns:
			var p: Vector2 = sec[k]
			var pn: Vector2 = sec[(k + 1) % ns] - sec[(k - 1 + ns) % ns]
			var n2 := Vector2(pn.y, -pn.x).normalized()
			st.set_normal((Vector3(n2.x, 0, 0) + rd * n2.y).normalized())
			st.set_uv(Vector2(float(k) / ns, float(i) / seg))
			st.add_vertex(Vector3(p.x, 0, 0) + rd * p.y)
	for i in seg:
		for k in ns:
			var a := i * ns + k
			var b := i * ns + (k + 1) % ns
			var c := a + ns
			var d := b + ns
			for idx in [a, c, b, b, c, d]:
				st.add_index(idx)
	return _put(key, st)


## Lampenschale (Achse Y, Öffnung bei +Y): Scheinwerfer, Hängelampen.
static func lamp(r: float, depth: float, seg := 28) -> ArrayMesh:
	var key := "lamp_%.3f_%.3f" % [r, depth]
	if _cache.has(key):
		return _cache[key]
	var prof := PackedVector2Array([Vector2(-depth * 0.55, r * 0.2), Vector2(-depth * 0.4, r * 0.68), Vector2(-depth * 0.05, r * 0.93),
		Vector2(depth * 0.38, r), Vector2(depth * 0.45, r * 0.93)])
	return _put(key, lathe(prof, seg, true))
