extends TestSuite
## M3.16 (Durchsicht S10): Platzrand-Hecke aus Büschen (vegetation.glb busch_1, Baum-Shader) statt
## glatter Quader – unregelmäßig in Höhe, Breite und Lage, dicht (Blätterhülle) mit wenigen Lücken.


func test_hedge_from_bushes() -> Array:
	var node := Node3D.new()
	world.add_child(node)
	AirfieldDressing._boundary(node)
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
	var xfs := AirfieldDressing.hedge_transforms(aabb)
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
