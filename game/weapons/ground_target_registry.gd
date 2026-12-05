class_name GroundTargetRegistry
extends Node
## M4 (Paket 0b, docs/m4_vertrag.md §3.4, eingefroren): alle Bodenziele als Boxlisten ohne
## Physikkörper (Lehre TreeObstacles): Gebäude, Brücken, Flak, Lkw, abgestellte Flugzeuge.
## ProjectileSystem prüft jedes Geschoss zusätzlich gegen dieses Register (Hook in step()),
## OrdnanceSystem fragt query_radius() für die Sprengwirkung, IntelService für die Entdeckung.
## Genau eine Instanz unter Game (GroundTargetRegistry.current). Ohne Instanz oder ohne Ziele
## ändert sich am Geschossflug nichts (M3-Verhalten bitgenau).
##
## Ziele gehören ihrem Besitzer (Economy, ConvoyService, FlakGun …); der Besitzer bewegt sie mit
## move() und bekommt Schaden über receiver.call(ev: DamageEvent). Rüstklasse und Eigenbeschuss
## rechnet apply_damage(), bevor der Besitzer das Ereignis sieht. Nur der Server wendet an.

enum Armor { SOFT, HARD }

## Bordwaffen gegen hart ×0,1, gegen weich ×1,0 (plan_m4 §6). Bomben/Splitter: immer ×1.
const MG_VS_HARD := 0.1

static var current: GroundTargetRegistry = null


class GroundTarget:
	var id := 0
	var kind: int = DamageEvent.TargetKind.STRUCTURE
	var nation: int = Nations.NONE
	var armor: int = Armor.HARD
	## Mittelpunkt (Welt) und Drehung um Y (rad). Boxen sind lokal dazu: [{center, half}].
	var position := Vector3.ZERO
	var yaw := 0.0
	var boxes: Array = []
	var radius := 1.0
	## Erkennbarkeit von oben (StructureDef.visibility, Wald-Halt ×0,3).
	var visibility := 1.0
	## Splitterschutz (plan_m4 §9 Unterstände): Faktor auf BLAST/FRAGMENT, z. B. 0,2 für einen
	## Wagen im Erdwall. Setzt der Besitzer (Bodenfahrzeug am Stellplatz), 1 = ungeschützt.
	var blast_mul := 1.0
	var enabled := true
	## func(ev: DamageEvent) -> void (Besitzer, nur Server).
	var receiver := Callable()
	## Frei für den Besitzer (z. B. Structure, Convoy-Index).
	var owner: Object = null

	func update_radius() -> void:
		radius = 0.5
		for b in boxes:
			radius = maxf(radius, (b.center as Vector3).length() + (b.half as Vector3).length())


## id -> GroundTarget
var _by_id := {}
## Ids in fester Reihenfolge (aufsteigend) für deterministische Abfragen.
var _ids := PackedInt64Array()
var segment_tests := 0


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Ziel anmelden. id = EntityIds-Id des Besitzers (0 = neue vergeben). Rückgabe: id.
func register(t: GroundTarget) -> int:
	if t.id == 0:
		t.id = EntityIds.next()
	t.update_radius()
	if not _by_id.has(t.id):
		var i := _ids.bsearch(t.id)
		_ids.insert(i, t.id)
	_by_id[t.id] = t
	return t.id


## Bequemer Aufruf: eine Box (half = halbe Kantenlängen), lokale Mitte über dem Grund.
func register_box(id: int, kind: int, nation: int, armor: int, pos: Vector3, yaw: float,
		half: Vector3, receiver: Callable = Callable(), owner: Object = null) -> GroundTarget:
	var t := GroundTarget.new()
	t.id = id
	t.kind = kind
	t.nation = nation
	t.armor = armor
	t.position = pos
	t.yaw = yaw
	t.boxes = [{center = Vector3(0, half.y, 0), half = half}]
	t.receiver = receiver
	t.owner = owner
	register(t)
	return t


func unregister(id: int) -> void:
	if _by_id.erase(id):
		var i := _ids.bsearch(id)
		if i < _ids.size() and _ids[i] == id:
			_ids.remove_at(i)


func get_target(id: int) -> GroundTarget:
	return _by_id.get(id)


func count() -> int:
	return _ids.size()


func ids() -> PackedInt64Array:
	return _ids


## Ziel bewegen (Lkw je SimClock-Schritt bzw. Darstellung).
func move(id: int, pos: Vector3, yaw: float) -> void:
	var t: GroundTarget = _by_id.get(id)
	if t != null:
		t.position = pos
		t.yaw = yaw


func set_enabled(id: int, on: bool) -> void:
	var t: GroundTarget = _by_id.get(id)
	if t != null:
		t.enabled = on


## Ids im Umkreis (Mittelpunkt-Abstand ≤ r + Zielradius), aufsteigend. nation ≥ 0 filtert.
func query_radius(p: Vector3, r: float, nation: int = Nations.NONE) -> PackedInt64Array:
	var out := PackedInt64Array()
	for id in _ids:
		var t: GroundTarget = _by_id[id]
		if not t.enabled or (nation >= 0 and t.nation != nation):
			continue
		var lim := r + t.radius
		if t.position.distance_squared_to(p) <= lim * lim:
			out.append(id)
	return out


## Segment p0 → p1 (Welt) gegen alle Boxen. Rückgabe {} oder {id, t (0..1), point (Welt), box}.
## Gleicher Gedanke wie HitboxSet.intersect_segment, nur mit Drehung um Y.
func intersect_segment(p0: Vector3, p1: Vector3) -> Dictionary:
	var best := {}
	var best_t := 2.0
	var seg := p1 - p0
	var len2 := maxf(seg.length_squared(), 1e-9)
	for id in _ids:
		var t: GroundTarget = _by_id[id]
		if not t.enabled:
			continue
		var f := clampf((t.position - p0).dot(seg) / len2, 0.0, 1.0)
		if (p0 + seg * f).distance_squared_to(t.position) > t.radius * t.radius:
			continue
		var inv := Basis(Vector3.UP, -t.yaw)
		var a := inv * (p0 - t.position)
		var b := inv * (p1 - t.position)
		for bi in t.boxes.size():
			segment_tests += 1
			var bx: Dictionary = t.boxes[bi]
			var hit_t := _slab(a - bx.center, b - bx.center, bx.half)
			if hit_t >= 0.0 and hit_t < best_t:
				best_t = hit_t
				best = {id = id, t = hit_t, point = p0.lerp(p1, hit_t), box = bi}
	return best


## Strahl-Box-Test (Slab), Box im Ursprung mit halben Kanten h. Rückgabe t in [0,1] oder -1.
static func _slab(a: Vector3, b: Vector3, h: Vector3) -> float:
	var d := b - a
	var tmin := 0.0
	var tmax := 1.0
	for k in 3:
		if absf(d[k]) < 1e-9:
			if absf(a[k]) > h[k]:
				return -1.0
			continue
		var t1 := (-h[k] - a[k]) / d[k]
		var t2 := (h[k] - a[k]) / d[k]
		if t1 > t2:
			var tmp := t1
			t1 = t2
			t2 = tmp
		tmin = maxf(tmin, t1)
		tmax = minf(tmax, t2)
		if tmin > tmax:
			return -1.0
	return tmin


## Faktor Rüstklasse × Waffenart (Bordwaffen gegen hart ×0,1; Sprengwirkung ×1).
static func armor_mul(armor: int, kind: int) -> float:
	if armor == Armor.HARD and kind == DamageEvent.Kind.BULLET:
		return MG_VS_HARD
	return 1.0


## Schaden an ein Ziel geben (nur Server): Rüstklasse, Eigenbeschuss, dann Besitzer,
## dann EconomyEvents.damage_applied. Rückgabe: false, wenn nichts angewendet wurde.
func apply_damage(ev: DamageEvent) -> bool:
	if not Authority.is_server() or ev == null:
		return false
	var t: GroundTarget = _by_id.get(ev.target_id)
	if t == null or not t.enabled:
		return false
	ev.target_kind = t.kind
	if ev.attacker_nation >= 0 and t.nation >= 0 and not Nations.is_hostile(ev.attacker_nation, t.nation):
		ev.flags |= DamageEvent.FLAG_FRIENDLY
		if not MatchRules.friendly_fire_damage:
			ev.amount = 0.0
	ev.amount *= armor_mul(t.armor, ev.kind)
	if ev.kind == DamageEvent.Kind.BLAST or ev.kind == DamageEvent.Kind.FRAGMENT:
		ev.amount *= t.blast_mul
	if ev.amount <= 0.0:
		return false
	if t.receiver.is_valid():
		t.receiver.call(ev)
	else:
		ev.applied = ev.amount
	EconomyEvents.bus().damage_applied.emit(ev)
	return true


func clear() -> void:
	_by_id.clear()
	_ids.clear()
