extends TestSuite
## Paket W5 (docs/m4_vertrag.md §6): Kartendaten – Standorte und Straßengraph in
## world/terrain/data/terrain_main.res (erzeugt von tools/build_terrain.gd mit MapPlanner).

const SUITE := "fast"
const DATA := "res://world/terrain/data/terrain_main.res"
const CHAIN: Array[StringName] = [&"lumber_camp", &"sawmill", &"oil_field", &"refinery", &"depot",
	&"ammo_factory", &"aircraft_factory", &"institute"]


func _td() -> TerrainData:
	return load(DATA) as TerrainData


func _site(td: TerrainData, id: StringName) -> Dictionary:
	for s in td.sites:
		if s.id == id:
			return s
	return {}


func test_sites_complete() -> Array:
	var td := _td()
	var ok := true
	var info := []
	for pre in ["blue_", "red_"]:
		var n := Nations.BLUE if pre == "blue_" else Nations.RED
		var cnt := {}
		for s in td.sites:
			if int(s.nation) == n:
				cnt[s.type] = int(cnt.get(s.type, 0)) + 1
		for t in CHAIN:
			ok = ok and int(cnt.get(t, 0)) == 1
		ok = ok and int(cnt.get(&"build_slot", 0)) == 6 and int(cnt.get(&"post_slot", 0)) == 5 \
			and int(cnt.get(&"flak_position", 0)) == 4 and int(cnt.get(&"revetment", 0)) == 2 \
			and int(cnt.get(&"creek_bridge", 0)) == 1 and int(cnt.get(&"ford", 0)) == 1
		# Posten liegen auf der eigenen Flussseite
		info.append("%s%s" % [pre, cnt])
	var ids := {}
	for s in td.sites:
		ok = ok and not ids.has(s.id) and (s.known_at_start as Array).is_empty()
		ids[s.id] = true
	return [ok, "; ".join(info)]


func test_roads_connected() -> Array:
	var td := _td()
	var net := RoadNet.from_terrain(td)
	var bad := []
	for n in [Nations.BLUE, Nations.RED]:
		var pre := "blue_" if n == Nations.BLUE else "red_"
		var dep := int(_site(td, StringName(pre + "depot")).road_node)
		for s in td.sites:
			if int(s.nation) != n or s.type == &"post_slot":
				continue
			var rn := int(s.road_node)
			var p: Vector3 = s.pos
			if rn < 0 or Vector2(net.nodes[rn].x - p.x, net.nodes[rn].z - p.z).length() > 300.0:
				bad.append("%s weit weg" % s.id)
				continue
			if rn != dep and net.route(dep, rn).is_empty():
				bad.append("%s unerreichbar" % s.id)
	var km := 0.0
	for e in net.edges:
		km += float(e.length) / 1000.0
	return [bad.is_empty() and km > 40.0 and km < 120.0, "%d Knoten, %.1f km Straße, Probleme %s" % [net.nodes.size(), km, bad]]


func test_road_slope_max() -> Array:
	var net := RoadNet.from_terrain(_td())
	var worst := 0.0
	var over := 0
	for e in net.edges:
		if int(e.kind) == RoadNet.EdgeKind.BRIDGE or int(e.kind) == RoadNet.EdgeKind.FORD:
			continue   # Brücken/Furt: eigene Fahrbahn bzw. Bachbett
		var a: Vector3 = net.nodes[int(e.a)]
		var b: Vector3 = net.nodes[int(e.b)]
		var sl := absf(a.y - b.y) / maxf(float(e.length), 0.1)
		worst = maxf(worst, sl)
		if sl > 0.125:
			over += 1
	return [over == 0, "größte Steigung %.1f %%, Kanten über 12,5 %%: %d" % [worst * 100.0, over]]


func test_bridge_on_main_route() -> Array:
	var td := _td()
	var net := RoadNet.from_terrain(td)
	var ok := true
	var info := []
	for pre in ["blue_", "red_"]:
		var dep := int(_site(td, StringName(pre + "depot")).road_node)
		var fuel := int(_site(td, StringName(pre + "fuel_store")).road_node)
		var r := net.route(dep, fuel)
		var has_bridge := false
		for ei in r.edges:
			has_bridge = has_bridge or net.edges[ei].get("bridge_site", &"") == StringName(pre + "creek_bridge")
		var t0 := net.eta(r)
		net.block_bridge(StringName(pre + "creek_bridge"))
		var r2 := net.route(dep, fuel)
		var t1 := net.eta(r2)
		var has_ford := false
		for ei in r2.edges:
			has_ford = has_ford or int(net.edges[ei].kind) == RoadNet.EdgeKind.FORD
		net.block_bridge(StringName(pre + "creek_bridge"), false)
		var ratio := t1 / t0
		ok = ok and has_bridge and has_ford and ratio >= 1.6 and ratio <= 2.0 and t0 > 600.0 and t0 < 1500.0
		info.append("%s %.1f km/%.1f min, ohne Brücke über Furt %.1f min (×%.2f)" % [pre, r.length_m / 1000.0, t0 / 60.0, t1 / 60.0, ratio])
	return [ok, "; ".join(info)]


func test_river_bridges_link_sides() -> Array:
	var td := _td()
	var net := RoadNet.from_terrain(td)
	var a := int(_site(td, &"blue_depot").road_node)
	var b := int(_site(td, &"red_depot").road_node)
	var open := not net.route(a, b).is_empty()
	net.block_bridge(&"river_bridge_north")
	net.block_bridge(&"river_bridge_south")
	var closed := net.route(a, b).is_empty()
	return [open and closed, "Blau ↔ Rot über Flussbrücken %s, ohne Flussbrücken getrennt %s" % [open, closed]]


func test_airfields_unchanged() -> Array:
	var td := _td()
	var want := {0: Vector3(-9000.0, 142.4768, 8500.0), 1: Vector3(9000.0, 123.7744, -8500.0)}
	var ok := td.airfields.size() == 2
	var dev := 0.0
	var hs := td.decode_heights()
	var sp := td.spacing()
	var half := td.size_m * 0.5
	for i in td.airfields.size():
		var c: Vector3 = td.airfields[i].center
		ok = ok and c.is_equal_approx(want[i])
		# Pistenfläche (±60 m × ±650 m) eben auf Platzhöhe
		for dz in range(-650, 651, 130):
			for dx in [-60, 0, 60]:
				var gi := int(roundf((c.x + dx + half) / sp))
				var gj := int(roundf((c.z + dz + half) / sp))
				dev = maxf(dev, absf(hs[gj * td.samples + gi] - c.y))
	ok = ok and dev < 0.05
	return [ok, "Plätze %s, Abweichung Piste %.3f m" % [td.airfields.map(func(a): return a.center), dev]]


func test_pack_size_map() -> Array:
	var sz := FileAccess.get_file_as_bytes(DATA).size()
	return [sz > 0 and sz <= 30 * 1048576, "terrain_main.res %.1f MB" % (sz / 1048576.0)]


## Wirtschaft und Kolonnen laufen auf den echten Kartendaten: Kolonne Depot → Tanklager kommt an.
func test_economy_on_map() -> Array:
	var td := _td()
	var reg := GroundTargetRegistry.new()
	world.add_child(reg)
	var eco := Economy.new()
	world.add_child(eco)
	eco.setup(td, null)
	var cs := ConvoyService.new()
	world.add_child(cs)
	cs.setup(eco, RoadNet.from_terrain(td))
	var ne := eco.nation(Nations.BLUE)
	var chain := 0
	for t in CHAIN:
		chain += ne.structures_of(t).size()
	var dep := eco.structure_at(&"blue_depot")
	var fs := eco.structure_at(&"blue_fuel_store")
	var f0 := Goods.available(ne.store(fs.id), Goods.AVGAS)
	var id := cs.dispatch(Nations.BLUE, dep.id, fs.id, {Goods.AVGAS: 1200.0})
	var eta := cs.eta(id)
	var c := cs.get_convoy(id)
	var t := 0
	while c.state != Convoy.State.RETURNING and t < 3000:
		t += 1
		eco.tick(t)
		cs.tick(t)
	var got := Goods.available(ne.store(fs.id), Goods.AVGAS) - f0
	var ok: bool = chain == 8 and id != 0 and absf(got - 1200.0) < 0.01 and absf(float(t) - eta - 120.0) < 5.0
	return [ok, "%d Kettengebäude, %d Gebäude gesamt, Kolonne ETA %.0f s, geliefert %.0f l nach %d s" % [
		chain, ne.structures.size(), eta, got, t]]
