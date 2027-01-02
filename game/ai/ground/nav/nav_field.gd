class_name NavField
extends RefCounted
## M4.13 Boden-KI (PO 01.01.): Abstandsfeld der festen Hindernisse am Boden für die Fahrzeug-Wegsuche (VehiclePlanner)
## und den Schlepper. Kacheln zu TILE × TILE Zellen (CELL m), erst bei Bedarf berechnet und zwischengespeichert; je
## Zelle der waagerechte Abstand (m) ihrer Mitte zum nächsten festen Hindernis (negativ = innen), höchstens CAP.
## Quelle sind die Gebäude der Wegsuche (GroundNav.register_static/register_model: Tanklager, Bunker, Wälle, Hecken,
## Bauten, Anbau). Hallen (Kennung &"hall") zählen nicht als Block, sondern mit ihren Wänden (Rückwand, Seiten,
## Torpfeiler – HangarGeometry), damit der Schlepper durchs Tor hineinfährt. Bewegliche Einträge (dyn = true, z. B. der
## Schlepper selbst) gehören nicht ins Feld. Verschieben sich die Gebäude (Floating Origin, Umbau), wird das Feld
## verworfen (Prüfsumme der Lagen, höchstens einmal je Physik-Bild). Ohne Physik-Abfragen, deterministisch.

const CELL := 0.5
const TILE := 64
const CAP := 5.0
## Werte höchstens so viel zu groß (Zellmitte statt Punkt, 1-Lipschitz): halbe Zelldiagonale.
const SLACK := CELL * 0.7072

static var _tiles := {}            # Vector2i -> PackedFloat32Array
static var _sig := 0.0
static var _sig_n := -1
static var _sig_frame := -1
static var _boxes: Array = []      # [PackedFloat32Array] im GroundNav-Format, Szene
## Messwerte: berechnete Kacheln, µs dafür.
static var stat_tiles := 0
static var stat_tile_us := 0


static func clear() -> void:
	_tiles.clear()
	_boxes.clear()
	_sig_n = -1
	_sig_frame = -1


## Abstand (m) des Punkts (x, z) zum nächsten festen Hindernis, höchstens CAP (Zellmitte, siehe SLACK).
static func dist(x: float, z: float) -> float:
	_validate()
	var cx := int(floor(x / CELL))
	var cz := int(floor(z / CELL))
	var tx := cx >> 6 if cx >= 0 else -((-cx - 1) >> 6) - 1
	var tz := cz >> 6 if cz >= 0 else -((-cz - 1) >> 6) - 1
	var key := Vector2i(tx, tz)
	var t: PackedFloat32Array
	if _tiles.has(key):
		t = _tiles[key]
	else:
		t = _build(tx, tz)
		_tiles[key] = t
	return t[(cz - tz * TILE) * TILE + (cx - tx * TILE)]


## Kachel (tx, tz) – für Abfragen in Serie (VehiclePlanner speichert sie zwischen).
static func tile(tx: int, tz: int) -> PackedFloat32Array:
	_validate()
	var key := Vector2i(tx, tz)
	if _tiles.has(key):
		return _tiles[key]
	var t := _build(tx, tz)
	_tiles[key] = t
	return t


## Feste Hindernisse (Boxen im GroundNav-Format) – für Tests und die Wegsuche der Figuren.
static func boxes() -> Array:
	_validate()
	return _boxes


## Kachel schon berechnet? (Leistung: Vorwärmen, Tests)
static func has_tile_at(x: float, z: float) -> bool:
	var cx := int(floor(x / CELL))
	var cz := int(floor(z / CELL))
	return _tiles.has(Vector2i(floori(cx / float(TILE)), floori(cz / float(TILE))))


static func _validate() -> void:
	var f := Engine.get_physics_frames()
	if f == _sig_frame and _sig_n >= 0:
		return
	_sig_frame = f
	var s := 0.0
	var n := 0
	for e in GroundNav._statics:
		if not is_instance_valid(e.node) or e.get("dyn", false):
			continue
		var o: Node3D = e.node
		if not o.is_inside_tree():
			continue
		var xf := o.global_transform
		s += xf.origin.x * 1.37 + xf.origin.z * 0.71 + xf.basis.x.x * 3.1 + xf.basis.x.z * 1.9 + e.h.x * 0.13 + e.h.y * 0.29
		n += 1
	if n != _sig_n or absf(s - _sig) > 1e-3:
		_sig = s
		_sig_n = n
		_tiles.clear()
		_collect()


static func _collect() -> void:
	_boxes.clear()
	for e in GroundNav._statics:
		if not is_instance_valid(e.node) or e.get("dyn", false):
			continue
		var o: Node3D = e.node
		if not o.is_inside_tree():
			continue
		if e.get("kind", &"") == &"hall":
			_boxes.append_array(hall_walls(o.global_transform))
		else:
			_boxes.append(GroundNav._box(o.global_transform * e.xf, Vector3.ZERO, e.h))


## Wände einer Halle (globale Lage des Hallenmodells) als Boxen: Seiten, Rückwand, Torpfeiler links/rechts.
static func hall_walls(xf: Transform3D) -> Array:
	var ix := HangarGeometry.INNER_X
	var ox := HangarGeometry.OUTER_X
	var iz := HangarGeometry.INNER_Z
	var oz := HangarGeometry.OUTER_Z
	var dx := HangarGeometry.DOOR_X
	var out := []
	for sx in [-1.0, 1.0]:
		out.append(GroundNav._box(xf, Vector3(sx * (ix + ox) * 0.5, 0, 0), Vector2((ox - ix) * 0.5, oz)))
		out.append(GroundNav._box(xf, Vector3(sx * (dx + ox) * 0.5, 0, -(iz + oz) * 0.5), Vector2((ox - dx) * 0.5, (oz - iz) * 0.5)))
	out.append(GroundNav._box(xf, Vector3(0, 0, (iz + oz) * 0.5), Vector2(ox, (oz - iz) * 0.5)))
	return out


static func _build(tx: int, tz: int) -> PackedFloat32Array:
	var t0 := Time.get_ticks_usec()
	var t := PackedFloat32Array()
	t.resize(TILE * TILE)
	t.fill(CAP)
	var x0 := tx * TILE * CELL + CELL * 0.5
	var z0 := tz * TILE * CELL + CELL * 0.5
	var span := TILE * CELL
	for o: PackedFloat32Array in _boxes:
		var ext: float = absf(o[2]) * o[4] + absf(o[3]) * o[5] if o[6] <= 0.0 else o[6]
		var ext_z: float = absf(o[3]) * o[4] + absf(o[2]) * o[5] if o[6] <= 0.0 else o[6]
		var bx0 := o[0] - ext - CAP
		var bx1 := o[0] + ext + CAP
		var bz0 := o[1] - ext_z - CAP
		var bz1 := o[1] + ext_z + CAP
		if bx1 < x0 - CELL or bx0 > x0 + span or bz1 < z0 - CELL or bz0 > z0 + span:
			continue
		var ix0 := maxi(0, int(floor((bx0 - x0) / CELL)))
		var ix1 := mini(TILE - 1, int(ceil((bx1 - x0) / CELL)))
		var iz0 := maxi(0, int(floor((bz0 - z0) / CELL)))
		var iz1 := mini(TILE - 1, int(ceil((bz1 - z0) / CELL)))
		var o0: float = o[0]
		var o1: float = o[1]
		var o2: float = o[2]
		var o3: float = o[3]
		var o4: float = o[4]
		var o5: float = o[5]
		var o6: float = o[6]
		for iz in range(iz0, iz1 + 1):
			var dz: float = z0 + iz * CELL - o1
			var row := iz * TILE
			for ix in range(ix0, ix1 + 1):
				var dx: float = x0 + ix * CELL - o0
				var dd: float
				if o6 > 0.0:
					dd = sqrt(dx * dx + dz * dz) - o6
				else:
					var lx := absf(dx * o2 + dz * o3) - o4
					var lz := absf(-dx * o3 + dz * o2) - o5
					if lx < 0.0 and lz < 0.0:
						dd = maxf(lx, lz)
					else:
						var mx := maxf(lx, 0.0)
						var mz := maxf(lz, 0.0)
						dd = sqrt(mx * mx + mz * mz)
				if dd < t[row + ix]:
					t[row + ix] = dd
	stat_tiles += 1
	stat_tile_us += Time.get_ticks_usec() - t0
	return t
