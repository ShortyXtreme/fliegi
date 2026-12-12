class_name RoadsVisual
extends MeshInstance3D
## M4 Paket A6: Straßen und Feldwege sichtbar (TerrainData.roads, Strang W5). Ein ArrayMesh aus
## Bändern längs der Kanten (Breite aus der Kante), alle SAMPLE_M Meter auf die Geländehöhe gelegt
## und LIFT Meter angehoben. Brückenkanten zeichnet die Brücke selbst (StructureVisual), Furten
## liegen im Wasser und bleiben frei. Reine Darstellung; headless wird nur das Mesh gebaut.
## Hook für die Integration: RoadsVisual.create(terrain_data) unter die Welt hängen.

const SAMPLE_M := 8.0
const LIFT := 0.18
const ROAD_COLOR := Color(0.55, 0.5, 0.42)
const TRACK_COLOR := Color(0.42, 0.37, 0.28)

var quads := 0


static func create(roads: Dictionary) -> RoadsVisual:
	var v := RoadsVisual.new()
	v.name = "Roads"
	v.build(roads)
	return v


func build(roads: Dictionary) -> void:
	var nodes: PackedVector3Array = roads.get("nodes", PackedVector3Array())
	var edges: Array = roads.get("edges", [])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	quads = 0
	for e in edges:
		var kind := int(e.get("kind", RoadNet.EdgeKind.ROAD))
		if kind == RoadNet.EdgeKind.BRIDGE or kind == RoadNet.EdgeKind.FORD:
			continue
		var a: Vector3 = nodes[int(e.a)]
		var b: Vector3 = nodes[int(e.b)]
		var w := float(e.get("width", 4.0)) * 0.5
		var col := ROAD_COLOR if kind == RoadNet.EdgeKind.ROAD else TRACK_COLOR
		var flat := Vector3(b.x - a.x, 0, b.z - a.z)
		var len := flat.length()
		if len < 0.5:
			continue
		var side := Vector3(-flat.z, 0, flat.x) / len * w
		var n := maxi(int(ceil(len / SAMPLE_M)), 1)
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			var l := p - side
			var r := p + side
			l.y = WorldGround.height_at(l.x, l.z) + LIFT
			r.y = WorldGround.height_at(r.x, r.z) + LIFT
			if i > 0:
				st.set_color(col)
				st.add_vertex(prev_l)
				st.add_vertex(r)
				st.add_vertex(prev_r)
				st.add_vertex(prev_l)
				st.add_vertex(l)
				st.add_vertex(r)
				quads += 1
			prev_l = l
			prev_r = r
	if quads == 0:
		mesh = null
		return
	st.generate_normals()
	mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
