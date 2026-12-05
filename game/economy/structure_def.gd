class_name StructureDef
extends Resource
## M4 (Paket 0b, docs/m4_vertrag.md §3.1, eingefroren): Daten eines Gebäudetyps (.tres in
## economy/data/). Alle Zahlen aus plan_m4 §6 liegen hier, nicht im Code. Strang W legt die
## .tres an und darf Felder ergänzen (nie umbenennen).

enum Armor { SOFT, HARD }
## Art (Gebäude der Kette, Lager am Platz, Verkehr, Verteidigung, Bauplatz-Neubau).
enum Category { PRODUCTION, STORAGE, BRIDGE, DEFENSE, SUPPORT, DECOY }

## Kennung = Dateiname ohne .tres, z. B. &"refinery", &"sawmill", &"depot", &"creek_bridge".
@export var id: StringName = &""
@export var display_name := ""
@export var category: Category = Category.PRODUCTION
@export var hp := 1000.0
@export var armor: Armor = Armor.HARD
## Rezept je Partieminute bei Tempo Normal: Eingang {ware: menge}, Ausgang {ware: menge}.
## Mehrere Betriebsarten (Munitionsfabrik): modes = [{id, inputs, outputs}], sonst leer.
@export var inputs := {}
@export var outputs := {}
@export var modes: Array[Dictionary] = []
## Puffer am Gebäude: Eingang/Ausgang {ware: kapazität}. Ausgang voll = Engpass output_full.
@export var input_buffer := {}
@export var output_buffer := {}
## Lagerkapazität/Startbestand für Lager-Gebäude (Depot, Tanklager …): {ware: menge}.
@export var store_caps := {}
@export var store_start := {}
## Bau (Partieminuten bei Tempo Normal, Bauholz in t). Behelf = makeshift_time_frac × Reparaturzeit.
@export var repair_min := 3.0
@export var rebuild_min := 10.0
@export var repair_timber_t := 1.0
@export var rebuild_timber_t := 3.0
@export var build_min := 0.0          ## Neubau an Bauplatz (0 = nicht baubar)
@export var build_timber_t := 0.0
## Anteil an der Industrie-Kriegskraft (Summe je Nation wird normiert).
@export var war_power_weight := 1.0
## Folgeschaden: Anteil des Inhalts, der beim Zerstören verbrennt.
@export var destroyed_stock_loss := 0.5
## Darstellung (Paket 7/19): Modellpfad, Grundfläche (m) für Hitbox und Entdeckung.
@export var model_path := ""
@export var footprint := Vector3(20, 8, 20)
## Wie gut von oben zu entdecken (1 = normal, Attrappe/Tarnung < 1, Raffinerie mit Rauch > 1).
@export var visibility := 1.0


func output_of(mode_id: StringName = &"") -> Dictionary:
	for m in modes:
		if m.get("id", &"") == mode_id:
			return m.get("outputs", {})
	return outputs


func input_of(mode_id: StringName = &"") -> Dictionary:
	for m in modes:
		if m.get("id", &"") == mode_id:
			return m.get("inputs", {})
	return inputs
