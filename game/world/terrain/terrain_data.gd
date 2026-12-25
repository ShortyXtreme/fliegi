class_name TerrainData
extends Resource
## Gespeicherte Höhenkarte (erzeugt von tools/build_terrain.gd, Paket 12).
## Koordinaten "Gelände-lokal": x, z in Metern, Kartenmitte = (0, 0), Rand bei ±size_m/2.
## Höhen liegen als float32 (auf 1/64 m gerundet) zstd-komprimiert vor, die Bodenmaske
## (R Wald, G Platz/gemäht, B Wasser/Aue, A Felder erlaubt) als PNG.

@export var seed: int = 0
@export var size_m: float = 40000.0
@export var samples: int = 2049
@export var tiles: int = 16
@export var heights_zstd := PackedByteArray()
@export var heights_raw_size: int = 0
@export var mask_png := PackedByteArray()
## Je Kachel [min, max] Höhe (für AABBs), Reihenfolge tz * tiles + tx.
@export var tile_minmax := PackedFloat32Array()
## Flugplätze: {name, center: Vector3 (y = Pistenhöhe), length, width, nation}
@export var airfields: Array[Dictionary] = []
## Ziel-Marker: {type ("erzmine", "raffinerie", "fabrik", "bruecke"), name, pos: Vector3, radius, nation}
@export var targets: Array[Dictionary] = []
## Talzug/Flusslauf als Mittellinie (x, z), von Nordwest nach Südost.
@export var river := PackedVector2Array()
## M3.8: Gewässernetz (Hauptfluss + Bäche), Format siehe RiverNet.
@export var waters: Array[Dictionary] = []
## M3.8: Uferabstand/Wasserspiegel je Höhenpunkt (samples², RGBA8-PNG, siehe TerrainGenerator._build_shore).
@export var shore_png := PackedByteArray()
## M4 (Paket 0b, docs/m4_vertrag.md §3.2; befüllt Paket 5): Straßengraph.
## {nodes: PackedVector3Array (y = Fahrbahnhöhe), edges: Array[{a: int, b: int,
##  kind: RoadNet.EdgeKind, width: float, speed_kmh: float, bridge_site: StringName (leer = keine)}]}
## Leer = keine Straßen (Karte vor M4).
@export var roads: Dictionary = {}
## M4: Standorte. Array[{id: StringName (eindeutig, z. B. &"blue_refinery"), type: StringName
## (StructureDef.id bzw. &"build_slot", &"post_slot", &"flak_slot", &"ford"), nation: int,
## pos: Vector3, yaw: float, radius: float, road_node: int (-1 = keiner), group: StringName
## (&"industry", &"airfield", &"forest" …), known_at_start: Array[int] (Nationen, die den
## Standort zu Beginn kennen; PO-Antwort 5: „alles entdecken“, nur grenznahe Ausnahmen)}]
@export var sites: Array[Dictionary] = []


## Grafik-Reste: Straßengraph samt Rampenfüßen der Flussbrücken – Eingabe für RoadShape (Kolonnen-Netz,
## Straßen-Mesh, Karten). Die gespeicherten roads bleiben unverändert.
func road_data() -> Dictionary:
	if roads.is_empty():
		return roads
	var d := roads.duplicate()
	d["ramps"] = Bridges.ramp_ends(self)
	return d


func spacing() -> float:
	return size_m / float(samples - 1)


func decode_heights() -> PackedFloat32Array:
	return heights_zstd.decompress(heights_raw_size, FileAccess.COMPRESSION_ZSTD).to_float32_array()


func decode_mask() -> Image:
	var img := Image.new()
	img.load_png_from_buffer(mask_png)
	return img


func decode_shore() -> Image:
	var img := Image.new()
	if not shore_png.is_empty():
		img.load_png_from_buffer(shore_png)
	return img
