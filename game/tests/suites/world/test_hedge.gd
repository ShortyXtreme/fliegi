extends TestSuite
## M3.16 (Durchsicht S10): Platzrand-Hecke aus Büschen (vegetation.glb busch_1, Baum-Shader) statt
## glatter Quader – unregelmäßig in Höhe, Breite und Lage, dicht (Blätterhülle) mit wenigen Lücken.


func test_hedge_from_bushes() -> Array:
	var node := Node3D.new()
	world.add_child(node)
	AirfieldDressing._boundary(node, null)
	var mmi: MultiMeshInstance3D = node.get_node_or_null("Hecke")
	if mmi == null:
		node.queue_free()
		return [false, "keine Hecke"]
	var mm := mmi.multimesh
	var bush := not (mm.mesh is BoxMesh) and mm.mesh == AirfieldDressing.hedge_mesh()
	var shader := (mmi.material_override as ShaderMaterial).shader.resource_path.ends_with("tree.gdshader") \
		if mmi.material_override is ShaderMaterial else false
	var aabb := mm.mesh.get_aabb()
	var hs := []
	var west := []
	# headless speichert der Dummy-Renderer keine MultiMesh-Daten: Lagen aus derselben Rechnung
	var xfs := AirfieldDressing.hedge_transforms(AirfieldDressing.HEDGE_BUSH_AABB)
	for xf: Transform3D in xfs:
		hs.append(xf.basis.y.length() * aabb.size.y)
		if absf(xf.origin.x - AirfieldDressing.HEDGE_X.x) < 1.0:
			west.append(xf.origin.z)
	west.sort()
	var max_gap := 0.0
	var big_gaps := 0
	for i in range(1, west.size()):
		var g: float = west[i] - west[i - 1]
		max_gap = maxf(max_gap, g)
		if g > 3.0:
			big_gaps += 1
	var hmin: float = hs.min()
	var hmax: float = hs.max()
	node.queue_free()
	var ok: bool = bush and shader and mm.instance_count == xfs.size() and xfs.size() > 500 and hmax - hmin > 0.8 and hmin > 1.3 \
		and hmax < 3.0 and big_gaps <= 12 and big_gaps >= 1 and max_gap < 14.0
	return [ok, "Busch-Modell %s, Baum-Shader %s, %d Büsche, Höhe %.1f–%.1f m, Westseite größte Lücke %.1f m (%d Lücken > 3 m)" % [
		bush, shader, mm.instance_count, hmin, hmax, max_gap, big_gaps]]


## M3.16 Nachtrag (PO): Hecke fest wie Bäume. Je Abschnitt eine Box auf WORLD, Lücken bleiben
## offen, über der verlängerten Pistenachse (An-/Abflug) ist die Nord-/Südhecke frei. Ein Strahl in
## Figurenhöhe durch die Hecke trifft, durch Lücke und Korridor nicht; GroundNav kennt die Boxen.
func test_hedge_solid_with_gaps_and_corridor() -> Array:
	var l := AirfieldLayout.make_default(0, TerrainWorld.RUNWAY_LENGTH, TerrainWorld.RUNWAY_WIDTH, Nations.BLUE)
	var node := Node3D.new()
	world.add_child(node)
	var n_static := GroundNav._statics.size()
	var root := AirfieldDressing.hedge_solid(node, l)
	await _step(2)
	var bodies := root.get_children()
	var layer_ok := bodies.all(func(b): return b is StaticBody3D and (b as StaticBody3D).collision_layer == Layers.WORLD)
	var space := world.get_world_3d().direct_space_state
	var ray := func(a: Vector3, b: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(node.to_global(a), node.to_global(b), Layers.WORLD)
		var r := space.intersect_ray(q)
		return not r.is_empty() and (r.collider as Node).get_parent() == root
	var hx := AirfieldDressing.HEDGE_X.x
	var hz := AirfieldDressing.HEDGE_Z
	# Westhecke bei z = 100 (dicht), Nordhecke außerhalb des Korridors bei x = -120
	var west: bool = ray.call(Vector3(hx + 6, 1.0, 100), Vector3(hx - 6, 1.0, 100))
	var north: bool = ray.call(Vector3(-120, 1.0, hz - 6), Vector3(-120, 1.0, hz + 6))
	# Korridor über der Mittellinie (x = 0 und ± Pistenbreite/2 + 20 m) frei, Süd und Nord
	var corr := false
	for x in [0.0, -50.0, 50.0]:
		for zs in [1.0, -1.0]:
			corr = corr or ray.call(Vector3(x, 1.0, zs * (hz - 6)), Vector3(x, 1.0, zs * (hz + 6)))
	# über der Hecke (4 m) frei
	var over: bool = ray.call(Vector3(hx + 6, 4.0, 100), Vector3(hx - 6, 4.0, 100))
	# Lücken: jede Lücke der Westhecke > HEDGE_RUN_GAP ist offen
	var runs := AirfieldDressing.hedge_runs(AirfieldDressing.hedge_transforms(AirfieldDressing.HEDGE_BUSH_AABB, AirfieldDressing.corridor_half(l)))
	var west_runs := runs.filter(func(r): return absf(r.a.x - hx) < 1.0 and absf(r.b.x - hx) < 1.0)
	var gap_open := true
	var gaps := 0
	for i in range(1, west_runs.size()):
		var z0: float = maxf(west_runs[i - 1].a.y, west_runs[i - 1].b.y) + 1.2
		var z1: float = minf(west_runs[i].a.y, west_runs[i].b.y) - 1.2
		if z1 - z0 > 0.8:
			gaps += 1
			var zm := (z0 + z1) * 0.5
			gap_open = gap_open and not ray.call(Vector3(hx + 6, 1.0, zm), Vector3(hx - 6, 1.0, zm))
	var nav: bool = GroundNav._statics.size() - n_static == bodies.size()
	node.queue_free()
	var ok: bool = layer_ok and bodies.size() >= 6 and west and north and not corr and not over and gap_open and gaps >= 1 and nav
	return [ok, "%d Abschnitte (WORLD %s), West dicht %s, Nord dicht %s, Korridor frei %s, über 4 m frei %s, %d Lücken offen %s, GroundNav %s" % [
		bodies.size(), layer_ok, west, north, not corr, not over, gaps, gap_open, nav]]


## M3.16 Nachtrag: Wer tief durch die Hecke fliegt, prallt auf (Kontakt wie an einem Baum/Gebäude).
func test_low_flight_through_hedge_impacts() -> Array:
	var l := AirfieldLayout.make_default(0, TerrainWorld.RUNWAY_LENGTH, TerrainWorld.RUNWAY_WIDTH, Nations.BLUE)
	var node := Node3D.new()
	world.add_child(node)
	AirfieldDressing.hedge_solid(node, l)
	var a := Aircraft.create(load(FIGHTER), false)
	world.add_child(a)
	var hx := AirfieldDressing.HEDGE_X.x
	a.place(Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), Vector3(hx + 60.0, 1.6, 100.0)), 55.0, 0.8)
	var hit := [null]
	var seen := []
	a.body_entered.connect(func(b):
		seen.append(String(b.name) + "/" + String(b.get_parent().name if b.get_parent() else ""))
		if hit[0] == null and b is StaticBody3D and b.get_parent() != null and b.get_parent().name == "HeckeKollision":
			hit[0] = b)
	for i in 150:
		await get_tree().physics_frame
		if hit[0] != null:
			break
	var x := a.global_position.x
	for i in 90:          # Schaden wirkt nach dem Kontakt
		await get_tree().physics_frame
	var dmg: float = a.damage.health_fraction()
	var down: bool = a.damage.outcome != DamageModel.Outcome.FLYING or dmg < 0.9
	a.queue_free()
	node.queue_free()
	return [hit[0] != null and x > hx - 8.0 and down, "Aufprall an der Hecke %s bei x %.1f (Hecke %.0f), Zustand %.2f (abgestürzt/beschädigt %s), Kontakte %s" % [hit[0] != null, x, hx, dmg, down, str(seen)]]
