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


## Position und Richtung bei progress_m. TODO Paket 2a.
func point_at(_net: RoadNet, _progress_m: float) -> Transform3D:
	push_error("Route.point_at: TODO M4 Paket 2a")
	return Transform3D()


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
