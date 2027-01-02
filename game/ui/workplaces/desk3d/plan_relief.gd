class_name PlanRelief
extends RefCounted
## M4.13 Büro 3D (PO 02.01.: „Karte so schön wie die in der Mitte“): Gelände für den Lageplan der Flugleitung in der
## Sprache der Lagetisch-Karte (PaperMap) – Schummerung aus den echten Geländehöhen, aber lokal und fein (≈ 12 m je
## Pixel statt 78 m), Wald weich auslaufend (Maske bilinear + weiche Kante statt Treppen), Wasser blaugrau; dazu die
## Straßen und Gewässer des Ausschnitts als Linien in Platz-Koordinaten. Einmal je Lageplan-Ursprung gerechnet und
## gecacht (reine Anzeige aus TerrainData, keine Feindinformation).

const HALF := 2400.0          ## halbe Kantenlänge des gerechneten Ausschnitts (m) – reicht auch bei Verschieben
const RES := 384
const LIGHT := Vector3(-0.55, 0.62, -0.55)

static var _cache := {}


static func terrain() -> TerrainData:
	var td := MapRelief.terrain()
	if td != null:
		return td
	if ResourceLoader.has_cached(TerrainWorld.DATA_PATH):
		return load(TerrainWorld.DATA_PATH)
	return null


static func _key(origin: Vector3) -> String:
	return "%d_%d" % [roundi(origin.x / 50.0), roundi(origin.z / 50.0)]


## {tex: Texture2D|null, rect: Rect2 (lokal, m), roads: [[PackedVector2Array lokal, Feldweg]], waters: [[PackedVector2Array, Fluss]]}
static func for_origin(origin: Vector3) -> Dictionary:
	var k := _key(origin)
	if _cache.has(k):
		return _cache[k]
	var out := {tex = null, rect = Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0), roads = [], waters = []}
	var td := terrain()
	if td == null:
		return out
	var o2 := Vector2(origin.x, origin.z)
	var area := Rect2(o2 - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)
	if DisplayServer.get_name() != "headless":
		out.tex = _relief(td, area)
	for ch in td.waters:
		var pts := PackedVector2Array()
		for p in RiverNet.map_line(ch, 20.0):
			if area.grow(200.0).has_point(p):
				pts.append(p - o2)
			elif pts.size() > 1:
				out.waters.append([pts, int(ch.get("kind", 0)) == RiverNet.KIND_RIVER])
				pts = PackedVector2Array()
			else:
				pts = PackedVector2Array()
		if pts.size() > 1:
			out.waters.append([pts, int(ch.get("kind", 0)) == RiverNet.KIND_RIVER])
	for l in RoadShape.map_lines(td.road_data(), 20.0):
		var pts2 := PackedVector2Array()
		for p: Vector2 in l.pts:
			if area.grow(200.0).has_point(p):
				pts2.append(p - o2)
			elif pts2.size() > 1:
				out.roads.append([pts2, int(l.kind) == RoadNet.EdgeKind.TRACK])
				pts2 = PackedVector2Array()
			else:
				pts2 = PackedVector2Array()
		if pts2.size() > 1:
			out.roads.append([pts2, int(l.kind) == RoadNet.EdgeKind.TRACK])
	_cache[k] = out
	return out


static func _relief(td: TerrainData, area: Rect2) -> Texture2D:
	var h := td.decode_heights()
	var n := td.samples
	var half := td.size_m * 0.5
	var cellw := td.size_m / float(n - 1)
	var mask := td.decode_mask()
	var mw := mask.get_width()
	var mh := mask.get_height()
	var px := area.size.x / RES
	var hs := PackedFloat32Array()
	hs.resize(RES * RES)
	for z in RES:
		for x in RES:
			var gx := clampf((area.position.x + (x + 0.5) * px + half) / cellw, 0.0, n - 1.001)
			var gz := clampf((area.position.y + (z + 0.5) * px + half) / cellw, 0.0, n - 1.001)
			var ix := int(gx)
			var iz := int(gz)
			var fx := gx - ix
			var fz := gz - iz
			hs[z * RES + x] = lerpf(lerpf(h[iz * n + ix], h[iz * n + ix + 1], fx), lerpf(h[(iz + 1) * n + ix], h[(iz + 1) * n + ix + 1], fx), fz)
	var img := Image.create(RES, RES, false, Image.FORMAT_RGB8)
	var light := LIGHT.normalized()
	var paper := Color(0.92, 0.89, 0.81)
	var forest := Color(0.66, 0.71, 0.56)
	var water := Color(0.68, 0.77, 0.82)
	for z in RES:
		for x in RES:
			var hx := hs[z * RES + mini(x + 1, RES - 1)] - hs[z * RES + maxi(x - 1, 0)]
			var hz := hs[mini(z + 1, RES - 1) * RES + x] - hs[maxi(z - 1, 0) * RES + x]
			var nrm := Vector3(-hx * 3.0, 2.0 * px, -hz * 3.0).normalized()
			var shade := clampf(nrm.dot(light), 0.0, 1.0)
			# Maske bilinear (weiche Waldkante statt Treppe)
			var mu := (area.position.x + (x + 0.5) * px + half) / td.size_m * mw - 0.5
			var mv := (area.position.y + (z + 0.5) * px + half) / td.size_m * mh - 0.5
			var iu := clampi(int(floor(mu)), 0, mw - 2)
			var iv := clampi(int(floor(mv)), 0, mh - 2)
			var fu := clampf(mu - iu, 0.0, 1.0)
			var fv := clampf(mv - iv, 0.0, 1.0)
			var m := mask.get_pixel(iu, iv).lerp(mask.get_pixel(iu + 1, iv), fu).lerp(
				mask.get_pixel(iu, iv + 1).lerp(mask.get_pixel(iu + 1, iv + 1), fu), fv)
			var base := paper.lerp(forest, smoothstep(0.3, 0.7, m.r))
			base = base.lerp(water, smoothstep(0.35, 0.65, m.b))
			img.set_pixel(x, z, base * (0.74 + 0.36 * shade))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
