extends TestSuite
## M3.5: 3D-Interaktionshilfen (InteractionGuide): Positionen aus den svc_*-Markern (auch nach
## geänderter Markerlage), Automatik je Lage, Einstellung aus, Tutorial-Markierungen.


func test_marks_follow_markers() -> Array:
	var a := _spawn(true)
	var m := InteractionGuide.at_aircraft(a, ServiceMarkers.SVC_FUEL_CAP, "Tankstutzen")
	var p0: Vector3 = InteractionGuide.resolve(m)
	var want0 := a.global_transform * ServiceMarkers.aircraft_point(a, ServiceMarkers.SVC_FUEL_CAP)
	# Neue Markerlage (z. B. Tankstutzen seitlich am Rumpf): Markierung zieht mit
	var pts: Dictionary = a.damage.hitboxes.markers.points
	var old: Vector3 = pts.get(ServiceMarkers.SVC_FUEL_CAP, Vector3.ZERO)
	pts[ServiceMarkers.SVC_FUEL_CAP] = Vector3(-0.6, 0.2, -1.0)
	var p1: Vector3 = InteractionGuide.resolve(m)
	pts[ServiceMarkers.SVC_FUEL_CAP] = old
	var ok := p0.distance_to(want0) < 0.01 and p1.distance_to(a.global_transform * Vector3(-0.6, 0.2, -1.0)) < 0.01
	return [ok, "vorher %s, nach Markerwechsel %s" % [p0, p1]]


func test_auto_marks_and_setting() -> Array:
	InteractionGuide.enabled = true      # M3.15: Standard aus, hier die Automatik bei „an“
	var a := _spawn(true)
	var board := JobBoard.new()
	board.rules = GroundRules.for_realism(MatchRules.GroundRealism.STANDARD)
	world.add_child(board)
	a.damage.fuel.set_fraction(0.2)
	a.weapons.set_ammo_fraction(0.0)
	board.plan_service(a, FuelDepot.new(), AmmoBunker.new(), {})
	var truck := FuelTruck.create(2000.0)
	world.add_child(truck)
	truck.place(a.global_position + a.global_transform.basis.x * 8.0, 0.0)
	var cart := AmmoCart.new()
	world.add_child(cart)
	cart.place(a.global_position + a.global_transform.basis.x * 8.0 + Vector3(0, 0, 10), 0.0)
	var ch := CrewCharacter.new()
	world.add_child(ch)
	ch.global_position = a.global_position + a.global_transform.basis.x * 4.0
	var g := InteractionGuide.new()
	g.character = ch
	g.aircraft = a
	g.board = board
	g.truck = truck
	g.cart = cart
	world.add_child(g)
	await _step(3)
	var free_hand: Array = g.marks.map(func(x): return x.text)
	var item := CarryItem.new()
	item.kind = CarryItem.HOSE
	ch.carried = item
	await _step(2)
	var with_hose: Array = g.marks.map(func(x): return x.text)
	item.kind = CarryItem.CRATE
	await _step(2)
	var with_crate: Array = g.marks.map(func(x): return x.text)
	ch.carried = null
	InteractionGuide.enabled = false
	await _step(2)
	var off := g.marks.size()
	item.free()
	var ok: bool = free_hand.has("Schlauch hier nehmen") and free_hand.has("Kiste hier holen") \
		and with_hose == ["Tankstutzen"] and with_crate.has("MG-Klappe links") and with_crate.has("MG-Klappe rechts") \
		and off == 0 and g.get_child_count() > 0
	return [ok, "frei %s, Schlauch %s, Kiste %s, aus %d" % [free_hand, with_hose, with_crate, off]]


## Tutorial: Schritt Tanken zeigt Schlauch und Tankstutzen, Schritt Munition Kiste und MG-Klappe,
## Einsteigen den Einstieg; der Tankwagen steht neben der Maschine (Schlauch reicht).
func test_tutorial_marks() -> Array:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Tutorial.PROGRESS_PATH))
	Game.tutorial_mode = true
	var g: Game = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(g)
	Game.tutorial_mode = false
	await _step(30)
	var tu := g.tutorial
	var pa := g.player_aircraft
	Input.action_press(&"eject_hold")
	await _step(75)
	Input.action_release(&"eject_hold")
	await _step(30)
	var fuel: Array = g.guide.marks.map(func(x): return x.text)
	var cap := pa.global_transform * ServiceMarkers.aircraft_point(pa, ServiceMarkers.SVC_FUEL_CAP)
	var reach: bool = g.blue_ops.truck.hose.global_position.distance_to(cap) < FuelHose.HOSE_LENGTH
	tu.skip_step()
	await _step(3)
	var ammo: Array = g.guide.marks.map(func(x): return x.text)
	tu.skip_step()
	await _step(3)
	var entry: Array = g.guide.marks.map(func(x): return x.text)
	tu.quit()
	await _step(2)
	var after_override := g.guide.override.is_valid()
	# M3.15: nach dem Tutorial keine Hilfsmarkierungen mehr (Einstellung Standard aus)
	InteractionGuide.enabled = false
	await _step(3)
	var after_marks: int = g.guide.marks.size()
	g.queue_free()
	await _step(2)
	var ok: bool = fuel == ["Schlauch hier nehmen", "Tankstutzen"] and reach and ammo.has("Kiste hier holen") \
		and ammo.has("MG-Klappe links") and entry == ["Einstieg"] and not after_override and after_marks == 0
	return [ok, "Tanken %s (Schlauch reicht %s), Munition %s, Einsteigen %s, nach dem Tutorial %d Markierungen" % [
		fuel, reach, ammo, entry, after_marks]]


## M3.15: Hilfsmarkierungen außerhalb des Tutorials standardmäßig aus (Einstellung „Hilfsmarkierungen“).
func test_markers_off_by_default() -> Array:
	var def = GameSettings.option("hilfsmarken")[5] if not GameSettings.option("hilfsmarken").is_empty() else "?"
	var before := InteractionGuide.enabled
	GameSettings.apply_runtime()
	var applied := InteractionGuide.enabled
	InteractionGuide.enabled = before
	var stored := String(GameSettings.get_value("hilfsmarken"))
	return [def == "aus" and (stored != "aus" or not applied), "Standard %s, gespeichert %s, angewendet %s" % [def, stored, applied]]


## M3.16 (Durchsicht S9): Tutorial-Markierungen nicht mehr durch das Flugzeug hindurch – Ring und
## Pfeil mit Tiefentest, verdeckt nur als abgedunkelter Geist; die Beschriftung wird halbtransparent,
## wenn der Rumpf zwischen Kamera und Marker liegt.
func test_marks_depth_tested_and_dimmed() -> Array:
	var a := _spawn(true)
	var g := InteractionGuide.new()
	g.override = func(): return [InteractionGuide.at_aircraft(a, ServiceMarkers.SVC_FUEL_CAP, "Tankstutzen")]
	world.add_child(g)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	await _step(2)
	var p: Vector3 = InteractionGuide.resolve(g.override.call()[0])
	var c := a.global_transform * a.data.fuselage_box_center
	var dir := (p - c).normalized()
	cam.look_at_from_position(c - dir * 12.0, p)
	await _step(2)
	var hid: bool = g.marks.size() == 1 and g.marks[0].get("occluded", false)
	var lab: Label3D = g._pool[0].get_child(2)
	var ring: MeshInstance3D = g._pool[0].get_child(0)
	var a_hidden := lab.modulate.a
	cam.look_at_from_position(c + dir * 12.0, p)
	await _step(2)
	var seen: bool = g.marks.size() == 1 and not g.marks[0].get("occluded", true)
	var a_seen := lab.modulate.a
	var mat := ring.material_override as StandardMaterial3D
	var ghost := mat.next_pass as StandardMaterial3D
	var depth: bool = not mat.no_depth_test and ghost != null and ghost.no_depth_test \
		and ghost.albedo_color.a <= 0.3 and lab.no_depth_test
	g.queue_free()
	cam.queue_free()
	a.queue_free()
	var ok: bool = hid and seen and a_hidden < 0.5 and a_seen > 0.99 and depth
	return [ok, "verdeckt erkannt %s (Schrift %.2f), frei %s (Schrift %.2f), Ring mit Tiefentest + Geist %s" % [
		hid, a_hidden, seen, a_seen, depth]]
