class_name RoadsVisual
extends MeshInstance3D
## M4 Paket A6: Straßen und Feldwege sichtbar (TerrainData.roads, Strang W5). Ein ArrayMesh aus
## Bändern, alle SAMPLE_M Meter auf die Geländehöhe gelegt und LIFT Meter angehoben. Brückenkanten
## zeichnet die Brücke selbst (StructureVisual), Furten liegen im Wasser und bleiben frei.
## M4.7 (Feedback M4.6 „Straße zu eckig“): je Straßenzug ein Spline durch den geglätteten Verlauf
## (RoadShape, derselbe wie die Kolonnen-Wege) mit Querprofil: weich auslaufender Rand, zwei
## Fahrspuren, etwas hellere (Feldweg: begrünte) Mitte.
## Reine Darstellung; headless wird nur das Mesh gebaut.
## Hook für die Integration: RoadsVisual.create(terrain_data) unter die Welt hängen.

const SAMPLE_M := 5.0
const LIFT := 0.18
## Weicher Rand außerhalb der Fahrbahnbreite (m).
const VERGE_M := 1.3
const ROAD_COLOR := Color(0.42, 0.38, 0.29)
const TRACK_COLOR := Color(0.34, 0.28, 0.19)
const GRASS_COLOR := Color(0.27, 0.30, 0.13)

## Längsabschnitte aller Züge (Tests).
var quads := 0


static func create(roads: Dictionary) -> RoadsVisual:
	var v := RoadsVisual.new()
	v.name = "Roads"
	v.build(roads)
	return v


## Querprofil einer Art: [[Abstand zur Mitte (m), Farbe], …] von links nach rechts.
static func profile(kind: int, half: float) -> Array:
	var road := kind == RoadNet.EdgeKind.ROAD
	var base := ROAD_COLOR if road else TRACK_COLOR
	var rut := base.darkened(0.16)
	var crown := base.lightened(0.07) if road else base.lerp(GRASS_COLOR, 0.65)
	var edge := base.lerp(GRASS_COLOR, 0.35)
	var clear := Color(edge.r, edge.g, edge.b, 0.0)
	var half_list := [[half + VERGE_M, clear], [half * 0.9, Color(edge.r, edge.g, edge.b, 0.95)],
		[half * 0.52, rut], [half * 0.16, crown]]
	var out := []
	for p in half_list:
		out.append([-float(p[0]), p[1]])
	for i in range(half_list.size() - 1, -1, -1):
		out.append(half_list[i])
	return out


func build(roads: Dictionary) -> void:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	quads = 0
	for ch in RoadShape.chains(roads):
		var line := RoadShape.spline(ch.pts, SAMPLE_M)
		if line.size() < 2:
			continue
		var prof := profile(int(ch.kind), float(ch.width) * 0.5)
		var w := prof.size()
		var base := verts.size()
		var run := 0.0
		for i in line.size():
			var a := line[maxi(i - 1, 0)]
			var b := line[mini(i + 1, line.size() - 1)]
			var t := Vector2(b.x - a.x, b.z - a.z).normalized()
			var side := Vector3(-t.y, 0, t.x)
			run += SAMPLE_M
			# leichte Farbunruhe längs (Schotter, ausgefahrene Stellen)
			var k := 1.0 + 0.05 * sin(run * 0.071) + 0.035 * sin(run * 0.29)
			for j in w:
				var q: Vector3 = line[i] + side * float(prof[j][0])
				q.y = WorldGround.height_at(q.x, q.z) + LIFT
				verts.append(q)
				var c: Color = prof[j][1]
				cols.append(Color(c.r * k, c.g * k, c.b * k, c.a))
			if i > 0:
				quads += 1
				for j in w - 1:
					var p0 := base + (i - 1) * w + j
					var p1 := base + i * w + j
					idx.append_array([p0, p1 + 1, p0 + 1, p0, p1, p1 + 1])
	if quads == 0:
		mesh = null
		return
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh = am
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.metallic_specular = 0.1
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
