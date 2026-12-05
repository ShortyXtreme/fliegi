class_name ResearchNodeDef
extends Resource
## M4 (Paket 0b, docs/m4_vertrag.md §3.6; .tres legt Strang W an): ein Forschungsknoten.
## Wirkung als Multiplikatoren auf StructureDef-/Konvoi-/Bau-Werte, nie als Code-Sonderfall.

@export var id: StringName = &""
@export var display_name := ""
## Kosten in Forschungspunkten (Tempo Normal).
@export var cost := 60.0
## Meilenstein: braucht requires_count der Knoten aus requires_any (leer = keine Voraussetzung).
@export var requires_any: Array[StringName] = []
@export var requires_count := 0
## Wirkungen: [{target: StringName (StructureDef.id, &"convoy", &"build_crew", &"flak"),
##   field: StringName (z. B. &"output.aviation", &"trucks", &"speed", &"dispersion"), mul: float, add: float}]
@export var effects: Array[Dictionary] = []
## Meilenstein „Übergang Tier II“: setzt die Stufe der Nation (0 = kein Meilenstein).
@export var grants_tier := 0
