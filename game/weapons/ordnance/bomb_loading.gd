class_name BombLoading
extends RefCounted
## M4 Paket A4: Bomben auf dem Munitionswagen. Der Wagen trägt Bomben in seinem Vorrat
## (AmmoCart.store, ein AmmoBunker) neben den Kisten: 4 Plätze, eine 50-kg-Bombe belegt einen,
## eine 250-kg-Bombe alle vier (plan_m4 §4.3 Paket 9b: „4 × 50 kg oder 1 × 250 kg“).
## Beladen am Bunker (Platz-AmmoBunker mit &"bomb50"/&"bomb250") nur durch den Server,
## Mengen-Erhalt über request()/give_back().

const CART_SLOTS := 4
const SLOT_COST := {&"bomb50": 1, &"bomb250": 4}
const TYPES: Array[StringName] = [&"bomb50", &"bomb250"]


static func slots_used(store: AmmoStore) -> int:
	var n := 0
	for t in TYPES:
		n += store.available(t) * int(SLOT_COST[t])
	return n


## Wie viele Bomben des Typs passen noch auf den Wagen?
static func cart_space(store: AmmoStore, type: StringName) -> int:
	if not SLOT_COST.has(type) or store == null:
		return 0
	return maxi(CART_SLOTS - slots_used(store), 0) / int(SLOT_COST[type])


## Bis zu n Bomben vom Bunker auf den Wagen (nur Server). Rückgabe: geladene Anzahl.
static func load_cart(cart_store: AmmoStore, bunker: AmmoStore, type: StringName, n: int) -> int:
	if not Authority.is_server() or cart_store == null or bunker == null or n <= 0:
		return 0
	var k := mini(n, cart_space(cart_store, type))
	var got := bunker.request(type, k)
	if got <= 0:
		return 0
	var put := cart_store.give_back(type, got)
	if put < got:
		bunker.give_back(type, got - put)
	return put


## Bomben vom Wagen zurück in den Bunker (Umrüsten, Feierabend). Rückgabe: Anzahl.
static func unload_cart(cart_store: AmmoStore, bunker: AmmoStore, type: StringName) -> int:
	if not Authority.is_server() or cart_store == null or bunker == null:
		return 0
	var n := cart_store.request(type, cart_store.available(type))
	var back := bunker.give_back(type, n)
	if back < n:
		cart_store.give_back(type, n - back)
	return back
