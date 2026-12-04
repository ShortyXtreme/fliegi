class_name ParkingGuide
extends Control
## Nach der Landung: Marke am zugewiesenen Abstellplatz und Richtungshinweis mit Entfernung.
## M3.17 (Tester-Feedback 13-20-34 „abstellplatz symbol“): Der Bodenring war eine 2D-Linie über dem
## ganzen Bild (aus Cockpithöhe ein flacher Strich quer durch das Motor-Panel), der Pfeil stand groß
## bei 24 % Bildhöhe „am Himmel“. Jetzt:
##  - Ring und kurzer Pfosten als 3D-Mesh am Boden (Tiefentest, von Gelände/Flugzeug verdeckt),
##  - kleines Etikett „Abstellplatz 90 m“ am Pfosten, solange das Ziel im Bild ist,
##  - sonst ein kleiner Pfeil im unteren Mittelband (SAFE_X, SAFE_Y) über der Tastenleiste: dort liegt
##    kein HUD-Panel (Flug-/Schalter-Panel unten links bis 19 % bei 1080p, bis 28 % in kleinen
##    Fenstern; Status-Panel unten rechts ab 79 % bzw. 68 %; Kompass und Meldungen oben).

const RING_R := 9.0          # m
const POST_H := 2.2          # m
const ARRIVED := 6.0         # m: angekommen
## Off-Screen-Hinweis: waagerechter Bereich (Anteil der Bildbreite) und Höhe (Anteil der Bildhöhe).
const SAFE_X := Vector2(0.38, 0.62)
const SAFE_Y := 0.80
## Etikett nur, wenn es in diesem Bildbereich liegt (sonst Off-Screen-Pfeil) – ebenfalls frei von Panels.
const LABEL_RECT := Rect2(0.32, 0.12, 0.36, 0.66)

var cam: Camera3D = null
var target := Vector3.ZERO
var from := Vector3.ZERO
var s := 1.0
var active := false
## 3D-Marke (Ring + Pfosten), wird mit active ein-/ausgeblendet.
var marker: Node3D = null
## Letzte Zeichnung (Tests): "label", "arrow", "arrived" oder "".
var last_mode := ""
var last_pos := Vector2.ZERO


func _init() -> void:
	name = "ParkingGuide"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Peilung des Ziels relativ zur Blickrichtung (rad, + = rechts).
static func relative_bearing(cam_xf: Transform3D, from_pos: Vector3, to_pos: Vector3) -> float:
	var fwd := -cam_xf.basis.z
	fwd.y = 0
	var d := to_pos - from_pos
	d.y = 0
	if fwd.length() < 1e-4 or d.length() < 1e-4:
		return 0.0
	return fwd.normalized().signed_angle_to(d.normalized(), Vector3.DOWN)


func distance() -> float:
	return Vector2(target.x - from.x, target.z - from.z).length()


## Off-Screen-Position im sicheren Band: Peilung −90°…+90° → SAFE_X, dahinter am Rand.
static func safe_arrow_pos(vs: Vector2, bearing: float) -> Vector2:
	var u := clampf(bearing / PI * 2.0, -1.0, 1.0) * 0.5 + 0.5
	return Vector2(vs.x * lerpf(SAFE_X.x, SAFE_X.y, u), vs.y * SAFE_Y)


func _process(_dt: float) -> void:
	_update_marker()


func _exit_tree() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null


func _update_marker() -> void:
	var want := active and cam != null and is_instance_valid(cam) and distance() > ARRIVED * 0.5
	if not want:
		if marker != null and is_instance_valid(marker):
			marker.visible = false
		return
	if marker == null or not is_instance_valid(marker):
		marker = build_marker()
		# In die 3D-Welt hängen (nicht unter das HUD), Lage absolut (top_level)
		var w: Node = cam.get_tree().current_scene if cam.get_tree().current_scene != null else cam.get_parent()
		w.add_child(marker)
	marker.visible = true
	var y := WorldGround.height_at(target.x, target.z)
	marker.global_position = Vector3(target.x, maxf(y, target.y - 1.0), target.z)
	var arrived := distance() <= ARRIVED
	var mat := (marker.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
	mat.albedo_color = Color(HudStyle.OK if arrived else HudStyle.ACCENT, 0.85)


## Ring (flach, 0,35 m breit, 4 cm über dem Boden) und dünner Pfosten mit Fähnchen.
static func build_marker() -> Node3D:
	var n := Node3D.new()
	n.name = "ParkingMarker"
	n.top_level = true
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(HudStyle.ACCENT, 0.85)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 48
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		# gestrichelt: jede vierte Lücke frei, wirkt wie aufgemalte Bodenmarke
		if k % 4 == 3:
			continue
		var p := [Vector3(cos(a0), 0, sin(a0)) * (RING_R - 0.18), Vector3(cos(a1), 0, sin(a1)) * (RING_R - 0.18),
			Vector3(cos(a1), 0, sin(a1)) * (RING_R + 0.18), Vector3(cos(a0), 0, sin(a0)) * (RING_R + 0.18)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex((p[i] as Vector3) + Vector3.UP * 0.04)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	ring.mesh = st.commit()
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(ring)
	var post := MeshInstance3D.new()
	post.name = "Post"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.05
	cyl.height = POST_H
	cyl.radial_segments = 8
	post.mesh = cyl
	post.position = Vector3(0, POST_H * 0.5, 0)
	post.material_override = mat
	n.add_child(post)
	var flag := MeshInstance3D.new()
	flag.name = "Flag"
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.45)
	flag.mesh = q
	flag.position = Vector3(0.37, POST_H - 0.25, 0)
	flag.material_override = mat
	n.add_child(flag)
	return n


func _draw() -> void:
	last_mode = ""
	if not active or cam == null or not is_instance_valid(cam):
		return
	var vs := get_viewport_rect().size
	var dist := distance()
	var arrived := dist <= ARRIVED
	if arrived:
		last_mode = "arrived"
		last_pos = Vector2(vs.x * 0.5, vs.y * SAFE_Y)
		# Ankunft: Hinweis im selben Band (nicht mehr am Himmel)
		HudStyle.text(self, last_pos, "Abstellplatz erreicht – Motor aus, aussteigen", 18 * s, HudStyle.OK, true, 1)
		return
	var txt := "Abstellplatz  " + HudStyle.distance(dist)
	var top := target + Vector3.UP * (POST_H + 0.6)
	if not cam.is_position_behind(top):
		var sp := cam.unproject_position(top)
		var r := Rect2(LABEL_RECT.position * vs, LABEL_RECT.size * vs)
		if r.has_point(sp):
			last_mode = "label"
			last_pos = sp
			HudStyle.text(self, sp, txt, 14 * s, HudStyle.VALUE, true, 1)
			return
	# Off-Screen (oder am Bildrand): kleiner Pfeil im sicheren Band oben Mitte
	var rb := relative_bearing(cam.global_transform, from, target)
	var c := safe_arrow_pos(vs, rb)
	last_mode = "arrow"
	last_pos = c
	var rr := 11.0 * s
	var tri := PackedVector2Array([Vector2(0, -rr), Vector2(rr * 0.7, rr * 0.6), Vector2(0, rr * 0.25),
		Vector2(-rr * 0.7, rr * 0.6)])
	var xf := Transform2D(rb, c)
	var out := PackedVector2Array()
	for p in tri:
		out.append(xf * p)
	draw_circle(c, rr * 1.5, Color(HudStyle.BG, 0.55))
	draw_colored_polygon(out, HudStyle.ACCENT)
	HudStyle.text(self, c + Vector2(0, rr * 1.5 + 16 * s), txt, 13 * s, HudStyle.VALUE, true, 1)
