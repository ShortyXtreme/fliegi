class_name Route
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.2; gehört Strang W): Weg im RoadNet als Knoten- und
## Kantenfolge. progress_m läuft entlang der Kanten; point_at() liefert die Fahrbahnposition
## (Höhe aus den Knoten bzw. WorldGround, Paket 2a). Leer = keine Verbindung.

var nodes := PackedInt32Array()
var edges := PackedInt32Array()
var length_m := 0.0


func is_empty() -> bool:
	return edges.is_empty()


## Kumulierte Kantenlängen (cum[i] = Strecke bis zum Beginn von Kante i), aus dem Netz.
var _cum := PackedFloat64Array()


func _ensure_cum(net: RoadNet) -> void:
	if _cum.size() == edges.size() + 1 or net == null:
		return
	_cum.resize(edges.size() + 1)
	_cum[0] = 0.0
	for i in edges.size():
		_cum[i + 1] = _cum[i] + float(net.edges[edges[i]].length)
	length_m = _cum[edges.size()]


## Index der Kante bei progress_m (0 … edges.size()-1).
func edge_index_at(net: RoadNet, progress_m: float) -> int:
	_ensure_cum(net)
	if edges.is_empty():
		return -1
	var i := _cum.bsearch(progress_m, false) - 1
	return clampi(i, 0, edges.size() - 1)


## Strecke bis zum Beginn von Kante i.
func start_of_edge(net: RoadNet, i: int) -> float:
	_ensure_cum(net)
	return _cum[clampi(i, 0, _cum.size() - 1)] if not _cum.is_empty() else 0.0


## Position und Richtung bei progress_m (Fahrbahnhöhe aus den Knoten, +Z = Fahrtrichtung).
func point_at(net: RoadNet, progress_m: float) -> Transform3D:
	if net == null or nodes.is_empty():
		return Transform3D()
	if edges.is_empty():
		return Transform3D(Basis(), net.nodes[nodes[0]])
	var i := edge_index_at(net, progress_m)
	var a: Vector3 = net.nodes[nodes[i]]
	var b: Vector3 = net.nodes[nodes[i + 1]]
	var seg := float(net.edges[edges[i]].length)
	var f := clampf((progress_m - _cum[i]) / seg, 0.0, 1.0) if seg > 0.0 else 0.0
	var dir := b - a
	var basis := Basis()
	if Vector2(dir.x, dir.z).length_squared() > 1e-6:
		basis = Basis.looking_at(dir.normalized(), Vector3.UP, true)
	return Transform3D(basis, a.lerp(b, f))


## Gierwinkel bei progress_m (Drehung um Y, lokale +Z = Fahrtrichtung; für GroundTargetRegistry).
func yaw_at(net: RoadNet, progress_m: float) -> float:
	if net == null or edges.is_empty():
		return 0.0
	var i := edge_index_at(net, progress_m)
	var d: Vector3 = net.nodes[nodes[i + 1]] - net.nodes[nodes[i]]
	return atan2(d.x, d.z)


func to_array() -> PackedInt32Array:
	var a := PackedInt32Array([nodes.size()])
	a.append_array(nodes)
	a.append_array(edges)
	return a


static func from_array(a: PackedInt32Array, net: RoadNet = null) -> Route:
	var r := Route.new()
	if a.is_empty():
		return r
	var n := a[0]
	r.nodes = a.slice(1, 1 + n)
	r.edges = a.slice(1 + n)
	if net != null:
		for ei in r.edges:
			r.length_m += float(net.edges[ei].length)
	return r
