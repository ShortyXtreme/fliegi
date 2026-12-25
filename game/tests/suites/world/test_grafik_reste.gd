extends TestSuite
## Grafik-Reste: Zufahrten der Flussbrücken, Kartenlinien, Bach-Nachschlag, Gebäudeformen.

const BuildingMesh := preload("res://world/structures/building_mesh.gd")


## Die Straßen enden an den Rampenfüßen der beiden Flussbrücken (vorher 15–25 m daneben), trocken.
func test_river_bridge_road_ends() -> Array:
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	var rd := td.road_data()
	var sm := RoadShape.smooth_nodes(rd)
	var net := RiverNet.from_data(td.waters, td.size_m)
	var ramps: Dictionary = rd.get("ramps", {})
	var worst := 0.0
	var dry := INF
	for ei in ramps:
		var e: Dictionary = rd.edges[ei]
		var ends: Array = ramps[ei].pos
		for side in 2:
			var p := sm[int(e.a) if side == 0 else int(e.b)]
			worst = maxf(worst, Vector2(p.x - ends[side].x, p.z - ends[side].z).length())
			dry = minf(dry, net.edge_dist(p.x, p.z))
	var same := RoadNet.from_terrain(td) != null
	var ok: bool = ramps.size() == 2 and worst < 0.1 and dry > 20.0 and same
	return [ok, "Brücken %d, größter Abstand Straßenende–Rampenfuß %.2f m, Uferabstand mind. %.0f m" % [
		ramps.size(), worst, dry]]


## Karten zeichnen denselben geglätteten Verlauf wie die Welt, inklusive Brücken.
func test_map_lines() -> Array:
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	var lines := RoadShape.map_lines(td.road_data())
	var bridges := 0
	for l in lines:
		if int(l.kind) == RoadNet.EdgeKind.BRIDGE:
			bridges += 1
	var ok: bool = lines.size() > 10 and bridges >= 4
	return [ok, "Züge %d, Brückenstücke %d" % [lines.size(), bridges]]


## Bach-Nachschlag: an jedem Höhenpunkt mit Eintrag liegt das Segment in Reichweite.
func test_creek_lookup() -> Array:
	var td: TerrainData = load(TerrainWorld.DATA_PATH)
	var net := RiverNet.from_data(td.waters, td.size_m)
	var t0 := Time.get_ticks_msec()
	var cl := net.creek_lookup(td.samples, td.size_m)
	var ms := Time.get_ticks_msec() - t0
	var idx: PackedByteArray = (cl.idx as Image).get_data()
	var seg := (cl.seg as Image).get_data().to_float32_array()
	var sp := td.spacing()
	var used := 0
	var bad := 0
	for k in range(0, idx.size(), 2):
		var id := idx[k] + 256 * idx[k + 1]
		if id == 0:
			continue
		used += 1
		if used % 50 != 0:
			continue
		var p := Vector2((k / 2) % td.samples, (k / 2) / td.samples) * sp - Vector2.ONE * td.size_m * 0.5
		var a := Vector2(seg[id * 8], seg[id * 8 + 1])
		var b := Vector2(seg[id * 8 + 2], seg[id * 8 + 3])
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) > 45.0:
			bad += 1
	var ok: bool = used > 100 and bad == 0 and cl.count < 65535
	return [ok, "Segmente %d, Höhenpunkte %d, falsch %d, %d ms" % [cl.count, used, bad, ms]]


## Gebäude: Satteldach statt Quader, in der Grundfläche (samt Dachüberstand), wenige Dreiecke.
func test_building_meshes() -> Array:
	var worst_tris := 0
	var out := []
	for id in [&"depot", &"ammo_factory", &"aircraft_factory", &"oil_field", &"refinery", &"lumber_camp",
			&"institute", &"sawmill", &"timber_yard", &"decoy"]:
		var d := Economy.load_def(id)
		var m := BuildingMesh.build(id, d.footprint, 7)
		var box := (m.walls as ArrayMesh).get_aabb().merge((m.roof as ArrayMesh).get_aabb())
		var tris := 0
		for mesh: ArrayMesh in m.values():
			for i in mesh.get_surface_count():
				tris += mesh.surface_get_array_len(i) / 3
		worst_tris = maxi(worst_tris, tris)
		var fp := d.footprint
		if box.position.x < -fp.x * 0.5 - 1.0 or box.end.x > fp.x * 0.5 + 1.0 or box.position.z < -fp.z * 0.5 - 1.0 \
				or box.end.z > fp.z * 0.5 + 1.0 or box.end.y > fp.y * 1.1 or box.position.y < -0.5:
			out.append("%s %s" % [id, box])
	var ok: bool = out.is_empty() and worst_tris < 3000
	return [ok, "außerhalb der Grundfläche %s, höchstens %d Dreiecke" % [out, worst_tris]]
