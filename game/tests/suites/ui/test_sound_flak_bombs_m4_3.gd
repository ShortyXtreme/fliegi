extends TestSuite
## M4.3 (K9): Flak-Schuss, Detonation in der Luft, Bombeneinschlag und Gebäudetreffer haben Klänge
## (prozedural, im Manifest/GameAudio), laufen über das SoundDirector, Schalllaufzeit je Entfernung.


func _director() -> SoundDirector:
	var d := SoundDirector.new()
	world.add_child(d)
	return d


func test_new_sounds_exist() -> Array:
	GameAudio.setup()
	var names := ["flak_shot", "flak_burst", "bomb_impact", "building_hit"]
	var miss := names.filter(func(n): return GameAudio.stream(n) == null)
	var lens := names.map(func(n): return snappedf(GameAudio.stream(n).get_length(), 0.1) if GameAudio.stream(n) != null else 0.0)
	return [miss.is_empty(), "fehlend %s, Längen %s s" % [miss, lens]]


func test_flak_shot_and_airburst() -> Array:
	var d := _director()
	await _step(3)
	var s := Structure.create(Economy.load_def(&"flak_position"), Nations.RED, &"t_flak", Vector3(0, 0, -300))
	var gun := FlakGun.create(s)
	world.add_child(gun)
	gun.global_position = Vector3(0, 0, -300)
	await _step(2)
	gun._fire(Vector3(0, 0.3, 1.0).normalized())
	gun._fire(Vector3(0, 0.3, 1.0).normalized())      # zweiter Schuss sofort: gedrosselt, kein Klangbrei
	await _step(2)
	var shot: int = d.played.get("flak_shot", 0)
	# Detonation in der Luft: Lebensdauer der Granate läuft ab
	var burst0: int = d.played.get("flak_burst", 0)
	for i in 60 * 4:
		await get_tree().physics_frame
	var burst: int = d.played.get("flak_burst", 0) - burst0
	gun.queue_free()
	d.queue_free()
	return [shot == 1 and burst >= 1, "Schussklang %d (erwartet 1), Luftdetonation %d" % [shot, burst]]


func test_bomb_and_building_hit() -> Array:
	var d := _director()
	await _step(3)
	var os := OrdnanceSystem.new()
	world.add_child(os)
	await _step(2)
	var ok_os := OrdnanceSystem.current == os
	if ok_os:
		os.detonated.emit(1, Vector3(0, 0, -50), null, 0)
	await _step(1)
	var bomb: int = d.played.get("bomb_impact", 0)
	ProjectileSystem.current.ground_hit.emit(null, 5, null, Vector3(10, 0, -40))
	await _step(1)
	var hit: int = d.played.get("building_hit", 0)
	os.queue_free()
	d.queue_free()
	return [ok_os and bomb == 1 and hit == 1, "OrdnanceSystem %s, Bombe %d, Gebäudetreffer %d" % [ok_os, bomb, hit]]


func test_sound_delay_by_distance() -> Array:
	var d := _director()
	await _step(3)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.make_current()
	cam.global_position = Vector3.ZERO
	d.cam = cam
	d.play_3d_delayed("bomb_impact", Vector3(0, 0, -50), "Waffen")      # nah: sofort
	d.play_3d_delayed("bomb_impact", Vector3(0, 0, -1715), "Waffen")    # 1715 m = 5 s Laufzeit
	var now: int = d.played.get("bomb_impact", 0)
	var pending: int = d.played.get("bomb_impact_pending", 0)
	cam.queue_free()
	d.queue_free()
	return [now == 1 and pending == 1, "sofort %d, verzögert %d" % [now, pending]]
