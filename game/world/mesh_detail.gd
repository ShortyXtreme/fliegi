class_name MeshDetail
extends RefCounted
## Grafik „High-Poly + LOD“: Detailstufen der Modelle je Texturqualität (Niedrig/Mittel/Hoch).
## - Mesh-LOD (Godot erzeugt LODs beim Import): Schwelle in Bildpunkten je Stufe (Viewport).
## - Sichtweiten der Zusatzteile aus art/scripts/refine_aircraft.py: ckp_* (Cockpit innen),
##   hp_* (Auspufflippen, Trimmklappen, Scharniere, Scherenglied …). Nur Darstellung.

## Mesh-LOD-Schwelle (Bildpunkte): höher = früher gröbere Stufe
const LOD_THRESHOLD := [3.0, 1.5, 1.0]
## Sichtweite (m) je Präfix und Stufe
const RANGES := {"ckp_": [25.0, 45.0, 70.0], "hp_": [120.0, 250.0, 450.0]}
const MARGIN := 4.0


static func stage() -> int:
	return clampi(int(GroundTextures.level), 0, 2)


static func lod_threshold() -> float:
	return LOD_THRESHOLD[stage()]


static func apply_viewport(vp: Viewport) -> void:
	if vp != null:
		vp.mesh_lod_threshold = lod_threshold()


## Sichtweiten an einem frisch geladenen Modell setzen (Knotennamen aus dem GLB).
static func apply_ranges(root: Node) -> int:
	var n := 0
	var s := stage()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		for p in RANGES:
			if nm.begins_with(p):
				mi.visibility_range_end = RANGES[p][s]
				mi.visibility_range_end_margin = MARGIN
				n += 1
				break
	return n
