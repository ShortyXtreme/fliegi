class_name TimberStore
extends GoodsStore
## M4 (Paket 0b): Bauhof am Flugplatz (Bauholz für Bautrupps). plan_m4 §6: 12 t / Start 6 t.
## Gehört Strang W.


func _init(capacity_t := 12.0, start_t := 6.0) -> void:
	super._init({Goods.TIMBER: capacity_t}, {Goods.TIMBER: start_t})
	label = "Bauhof"
