# M4-Vertrag (Paket 0 „Vertragsschnitt“, Teile 0a und 0b)

Stand: 05.12.2026 · Basis: `docs/plan_m4.md` (§2–4, §6, §8 PO-Antworten, §9 Unterstände), `docs/entscheidungen.md`, `docs/recherche_m4_wirtschaft.md`, `docs/recherche_m4_rollen.md`, `docs/m3_vertrag.md`, Code M3.18 (`d3cd0e0`) · Godot 4.7.2, Jolt, 60 Hz · Branch `m4-vertrag`

Dieses Dokument legt fest, welche Schnittstellen zwischen den M4-Systemen feststehen, wem welche Dateien gehören und in welchen Paketen danach **drei Agenten parallel** bauen, ohne sich zu blockieren. Der Code-Rahmen (Stubs mit Signaturen und Doku-Kommentaren) liegt im Branch und wird von `tests/suites/test_contract_m4.gd` (24 Tests, Suite fast) geprüft. Kein bestehendes Verhalten ist geändert: Die neuen Dienste sind noch nirgends in `game.gd` angelegt, und alle Hooks in heißen Dateien sind ohne neue Daten neutral (bitgenau wie M3).

> Hinweis: `architektur.md` liegt nur in den Projekt-Dokumenten, nicht im Repository, und war für diesen Schnitt nicht lesbar. Die Architekturregeln hier stammen aus `plan_m4.md` §3.7, `m2_vertrag.md`/`m3_vertrag.md` und dem Code.

## 1. Regeln (gelten für alle M4-Pakete)

1. **Eingefroren** sind ab jetzt zusätzlich zu M3-Vertrag §1: `core/*` (inkl. der neuen `sim_clock.gd`, `sim_rng.gd`, `economy_events.gd`, `damage_event.gd`, `entity_ids.gd`), `economy/structure.gd`, `economy/structure_def.gd`, `economy/goods.gd`, `weapons/ground_target_registry.gd`, `weapons/projectile_system.gd`, `weapons/ordnance/ordnance_def.gd`, `vehicles/aircraft/stores_state.gd`, `vehicles/aircraft/aircraft.gd`, `vehicles/aircraft/physics/flight_model.gd`, `intel/intel.gd`, `intel/intel_record.gd`, `roles/role_service.gd`, `roles/role_command.gd`, `roles/nation_view.gd`, `ai/roles/role_brain.gd`, `ai/roles/nation_ai.gd`, `ai/air/sortie.gd`, `ui/strategy/map_access.gd`, `ground_ops/radio/radio_channel.gd`, `world/terrain/terrain_data.gd`, `tests/test_runner.gd`, `core/app_shutdown.gd`, `tests/suites/test_contract_m4.gd`. Braucht ein Paket dort einen neuen Hook, notiert es ihn im Bericht für die Integration (Paket I) und baut bis dahin eine Ersatzlösung in eigenen Dateien. Neue **Felder/Methoden ergänzen** ist bei Stub-Dateien des eigenen Strangs erlaubt, **umbenennen oder Signaturen ändern nie**.
2. **Server-autoritativ.** Zustand ändert nur der Server (`Authority.is_server()`); jede neue öffentliche Änderungsfunktion lehnt einen simulierten Client ab (`Authority.simulate_client = true`) und hat dafür einen Test. Rollenaktionen laufen **ausschließlich** über `RoleService.submit()`, Bodenbetrieb weiter über `JobBoard`/`SeatService`. Offline ist das ein direkter Aufruf, in M5 ein RPC.
3. **Deterministisch.** Wirtschaft, Konvois, Bau, Forschung, Intel, Rollen-KIs und Partie laufen nur im `SimClock`-Schritt (1 s = 60 Ticks), in fester Reihenfolge (Phase → Nation → Id), mit Zufall nur aus `SimRng`. Verboten in `economy/`, `intel/`, `roles/`, `ai/roles/`, `ai/air/`: `randf()`, `randi()`, `randomize()`, `Time.*`, `OS.get_ticks*`, Jolt-Abfragen, Kamera, Floating Origin, Grafikstufe. Dictionaries werden vor dem Iterieren nach Schlüssel sortiert, wo die Reihenfolge Wirkung hat.
4. **Kompakte Zustände.** Jeder Dienst und jede Datenklasse hat `to_array()` (und wo nötig `from_array()`) – Grundlage für Replikation und Speichern/Laden in M5.
5. **Sichtbarkeit über Intel.** Fremde Boden-Entitäten kennt eine Nation nur über ihr `Intel` (PO-Antwort 5: alles entdecken, auch Standorte – für Spieler **und** KI). Rollen-KIs, Strategiekarte, Lagebesprechung und Funk lesen die Welt nur über `NationView`.
6. **Realismus-HUD.** Lagerzahlen nur für die zuständige Rolle am Tisch (`StockView`, `MapAccess.can_see_stocks`), Kriegskraft nur am Planungstisch (`MapAccess.can_see_war_power`), im Flug nur grobe Funkmeldungen ohne Zahlen (`RadioReports.coarse_*`).
7. **Mengen-Erhalt.** Waren bewegen sich nur über `Goods.take()/put()` bzw. die Lager-Methoden, die die tatsächlich bewegte Menge zurückgeben. Was nicht angenommen wird, geht zurück. Verlust nur durch Verbrauch (Bodenbetrieb, Flak, Bau) und Brand (zerstörtes Lager, Lkw-Verlust) – beides wird über `EconomyEvents` protokolliert.
8. **Tests** liegen unter `tests/suites/<ordner>/` (`extends TestSuite`). Der Läufer setzt vor jedem Test zusätzlich `EconomyEvents` und `EntityIds` zurück. Neue Node-Dienste melden sich als `<Klasse>.current` an und ab; `AppShutdown.release_statics()` leert alle `current`. Alle M1–M3-Tests und `export` bleiben grün.

## 2. Kern (0a, `core/`, eingefroren)

### 2.1 `MatchRules` (ergänzt)
`Tempo {SCHNELL, NORMAL, LANG}`, `tempo` (NORMAL), `tempo_mul(t = -1)` (1,5 / 1,0 / 0,6 – Produktion, Forschung, Bau, Reparatur; nie Fahren/Fliegen), `parse_tempo()`, `tempo_name()`, `time_limit_min` (75, 0 = aus), `protection_min` (10), `capitulation_min` (10), `capitulation_frac` (0,25), `match_seed` (1), `load_match_config(path, args)` (`[m4] tempo/zeitlimit/seed`, `--tempo=`, `--zeitlimit=`, `--seed=`; die Kommandozeile gewinnt). `reset()` setzt alles zurück.

### 2.2 `EconomyEvents` (Bus, nur Server sendet) und `DamageEvent`
Zugriff `EconomyEvents.bus()`, `reset()`, `log_enabled`, `event_log`, `log_hash()` (leer = 0). Das Log zählt **SimClock-Ticks**, Parameter sind Ids und StringNames (keine Nodes). Abnahme 10 vergleicht diesen Hash über zwei Läufe.

| Signal | Sender | Bedeutung |
|---|---|---|
| `damage_applied(ev: DamageEvent)` | GroundTargetRegistry | Schaden an einem Bodenziel nach Rüstklasse (`ev.applied` gesetzt) |
| `structure_damaged(id, amount, attacker_id)` | Structure | HP verloren |
| `structure_state(id, old, new)` | Structure | INTACT/DAMAGED/DESTROYED gewechselt |
| `production_stalled(id, reason)` | NationEconomy | Engpass geändert (`STALL_REASONS`: ok, input_missing, output_full, damaged, destroyed, no_crew, research_idle) |
| `stock_changed(nation, store_id, good)` | NationEconomy | spürbare Bestandsänderung (nicht je Liter) |
| `convoy_event(id, kind)` | ConvoyService | `CONVOY_KINDS`: departed, arrived, rerouted, halted, resumed, attacked, truck_lost, lost, returning, unloaded |
| `crew_event(crew_id, kind, target_id)` | BuildService | `CREW_KINDS`: queued, departed, arrived, started, done, blocked, lost, replaced |
| `research_done(nation, node_id)`, `tier_reached(nation, tier)` | Research | Knoten fertig, Meilenstein „Übergang Tier II“ |
| `aircraft_pool_changed(nation, ready, in_transit)` | AircraftPool | Kontingent geändert |
| `raid_announced(nation, target_hint, eta_s)` | SquadronPlanner | Sammeln vor einem Angriff |
| `plot_report(nation, plot_id)` | IntelService | Postenmeldung (Plot) |
| `entity_discovered(nation, id, source)`, `intel_updated(nation, id, source)` | IntelService | Entdeckung / neue Zustandsinfo |
| `war_power(nation, value)` | WarPower/Economy | Kriegskraft neu (nur am Tisch sichtbar) |
| `role_changed(nation, role, peer)`, `role_command(nation, role, peer, kind)` | RoleService | Besetzung, eingereichter Befehl (Aktionsprotokoll) |
| `request_posted/answered/expired(id[, choice])` | RequestBus | Anfragen zwischen Rollen |
| `radio_report(nation, report_id)` | RadioReports | Funkmeldung an eine Nation |
| `match_ended(winner, reason)` | MatchDirector | `END_REASONS`: capitulation, time_limit, abort |

**`DamageEvent` – gemeinsames Schadensformat.** Felder: `target_id`, `target_kind` (`TargetKind {AIRCRAFT, STRUCTURE, TRUCK, FLAK, BRIDGE, PARKED_AIRCRAFT, VEHICLE, CREW}`), `part` (StringName, Zone/Bauteil), `part_index`, `amount` (Nennschaden), `applied` (tatsächlich), `kind` (`Kind {BULLET, BLAST, FRAGMENT, FIRE, IMPACT, SECONDARY}`), `weapon` (`ammo_type`/`OrdnanceDef.id`), `attacker_id`, `attacker_nation`, `world_point`, `distance`, `flags` (`FLAG_FIRE`, `FLAG_DETACH`, `FLAG_KILL`, `FLAG_FRIENDLY`), `tick`. `make()`, `to_array()`/`from_array()` (16 Werte), `log_line()` (ohne Weltort, unabhängig vom Floating Origin).
Heute erzeugen es `ProjectileSystem` (Bordwaffen → Bodenziel) und `OrdnanceSystem` (Bomben). **Der Flugzeugschaden bleibt in M4 unverändert** (`DamageModel.apply_hit`). Für das parallel recherchierte Schadensmodell (Bauteil-Abtrennung) ist vorgesehen: `DamageModel.apply_damage_event(ev)` als zusätzlicher Eingang, `part`/`part_index` = Zone bzw. abtrennbares Bauteil, `FLAG_DETACH` = Teil abgetrennt, Meldung über denselben Bus-Typ. So nutzen Bodenziele und Flugzeuge ein Format für Log, Treffer-Debug (F3), Funk und Netz. Diese Umstellung gehört nicht zu M4.

### 2.3 `SimClock` und `SimRng`
- `SimClock` (Node unter Game, `current`): `TICKS_PER_STEP = 60`, `tick`, `step_index` (= Partie-s), `paused`, `sim_time()`, `now_tick()`/`now_s()` (statisch, 0 ohne Uhr), `register(phase, nation, id, call)`, `unregister()`, `advance_ticks(n)`, `advance_steps(n)` (Tests/Zeitraffer), Signal `stepped(step_index)`, `to_array()`. Taktet nur auf dem Server.
- Phasen in dieser Reihenfolge: `COMMANDS` (RoleService.drain, RequestBus.tick) → `PRODUCTION` (NationEconomy.tick) → `CONVOY` → `BUILD` → `RESEARCH` → `INTEL` → `WAR_POWER` → `BRAINS` (NationAI, dann SquadronPlanner) → `MATCH` → `REPORTS` (RadioReports). Befehle aus Schritt *n* wirken also ab Schritt *n* (vor der Produktion), KI-Entscheidungen aus Schritt *n* ab Schritt *n+1* – für Mensch und KI gleich.
- `SimRng.make(system, nation, salt)` → eigener `RandomNumberGenerator` je Teilsystem und Nation, `seed_for()`, `unit(system, a, b, c)` (zustandslos, z. B. Brandchance je Treffer).

### 2.4 `EntityIds`
Ein Id-Raum für alles, was getroffen, entdeckt, gemeldet oder repliziert wird. Flugzeuge behalten `Aircraft.entity_id` (1, 2, …). Boden-Entitäten (Gebäude, Brücken, Flak, Lkw, Bauaufträge, Bauplätze, Posten) bekommen `EntityIds.next()` ab `GROUND_BASE = 1.000.000`, in fester Erzeugungsreihenfolge (Standorte in Dateireihenfolge, dann Kolonnen nach Nation). `Structure.id` = Registry-Id = Intel-Id.

## 3. Systeme

Je System: **Verantwortung · Daten · Ereignisse · Autorität · betroffene Dateien · Tests.** „Stub“ heißt: Signatur und Doku stehen, der Rumpf ist `push_error("TODO …")` oder leer und gehört dem genannten Paket.

### 3.1 Wirtschaftskette (Strang W)
**Verantwortung:** 8 Gebäude je Nation, Rezepte, Puffer, Lager, Werksverkehr (abstrakt ≤ 1,5 km), Schadenszustände, Engpass, Folgeschaden, Tempo und Forschungs-Multiplikatoren.
**Daten:**
- `Goods` (eingefroren): Waren `ROUNDWOOD`, `TIMBER`, `CRUDE`, `AVGAS` (= `FuelSystem.GRADE_AVIATION`), `ERSATZ`, `AMMO_792` (= `AmmoBunker.AMMO_792`), `AMMO_20`, `BOMB50`, `BOMB250`, `AIRCRAFT`, `RESEARCH`; `CARGO`, `UNITS`, `PALLET` (Palette = 600 l / 5.000 Schuss / 4×50 kg / 1×250 kg / 600 Schuss 2 cm / 1 t), `TRUCK_PALLETS = 6`; einheitlicher Lagerzugriff `available/take/put(store, good, amount)` für `FuelSource`, `AmmoStore` und `GoodsStore`.
- `GoodsStore` (allgemeines Lager mit Kapazität je Ware, `burn(frac)`), `TimberStore` (Bauhof 12/6 t). Platz-Lager bleiben `FuelDepot`/`AmmoBunker` aus M3; `AmmoBunker.stock` nimmt zusätzlich `&"20mm"`, `&"bomb50"`, `&"bomb250"`.
- `StructureDef` (.tres in `economy/data/`, eingefroren): `id`, `category`, `hp`, `armor {SOFT, HARD}`, `inputs`/`outputs` je Partieminute oder `modes` (Munitionsfabrik), `input_buffer`/`output_buffer`, `store_caps`/`store_start`, `repair_min`/`rebuild_min`/`repair_timber_t`/`rebuild_timber_t`, `build_min`/`build_timber_t` (Neubau am Bauplatz), `war_power_weight`, `destroyed_stock_loss` (0,5), `model_path`, `footprint` (Hitbox, Entdeckung), `visibility`. **Alle Zahlen aus plan_m4 §6 liegen hier.**
- `Structure` (eingefroren, **Sim-Daten, kein Node**): `id`, `def`, `nation_id`, `site_id`, `position`, `yaw`, `hp`, `state {INTACT, DAMAGED, DESTROYED}`, `makeshift`, `mode`, `input_store`, `output_store`, `stall_reason`; `output_mul()` (1,0 / 0,5 / 0,0, Behelf 0,6), `take_damage(ev)` (Behelf + Treffer = zerstört, setzt `ev.applied`/`FLAG_KILL`), `repair(hp)`, `rebuild()`, `set_makeshift()`, Signale `state_changed`, `damaged`, `to_array()/from_array()`. Schwellen: < 70 % HP beschädigt, 0 HP zerstört.
- `NationEconomy` (Stub): `structures` (nach Id), `stores` (Structure-Id → Lager), `aircraft: AircraftPool`, `research`, `war_power`, `war_power_peak`, `stock(good)`, `stock_fill_fraction()`, `bottleneck(id)` (genau ein Grund, Reihenfolge destroyed > damaged > no_crew > output_full > input_missing > ok), `tick(step)`.
- `Economy` (Node, `current`, Stub): `nations`, `nation(n)`, `structure(id)` (nur Server-Systeme!), `add_structure(def, nation, site, pos, yaw)` (legt an **und** meldet als Bodenziel an), `load_def(id)`, `setup(terrain, clock)`, `tick(step)`.
- **Feste Bauplätze** (PO-Antwort 7): `TerrainData.sites[]` mit `type = &"build_slot"` (je 3 am Flugplatz und an der Industrie), dazu `&"post_slot"`, `&"flak_slot"`, `&"ford"`. Neubau = `BuildOrder.Kind.NEW_BUILD` mit `site_id` und `def_id`; der Bauplatz ist danach belegt. **Unterstände (§9):** je Platz 2 Splitterschutzwälle als StructureDef (`&"revetment"`, Kategorie SUPPORT) an festen Stellplätzen; ein Wagen im Wall setzt an seinem Bodenziel `blast_mul = 0,2` (Splitterschutz), im Freien 1,0.

**Ereignisse:** `structure_damaged`, `structure_state`, `production_stalled`, `stock_changed`.
**Autorität:** Nur Server; NationEconomy.tick im SimClock (PRODUCTION).
**Betroffen:** neu `economy/*`; Lager-Klassen `ground_ops/supply/fuel_depot.gd`, `ammo_bunker.gd` (Paket W1 darf Kapazitäten, Bombentypen, `to_array` für alle Typen ergänzen – Signaturen aus M3 bleiben).
**Tests (W1):** `test_chain_steady` (60 min, Depot-Zuflüsse ±2 %), `test_damage_states`, `test_tempo`, `test_conservation` (±0,1 % über 30 min), `test_bottleneck_single_reason`, `test_client_rejected`, `test_determinism_hash` (2 Läufe gleich).

### 3.2 Straßen, Lkw-Kolonnen und Bautrupps (Strang W)
**Verantwortung:** Straßengraph, Routen, Kolonnen fahren/laden/entladen automatisch, Umleitung bei Brückensperre (≤ 5 s), Furt, Wald-Halt, Angreifbarkeit; Bautrupps fahren echt und arbeiten nur am Ort.
**Daten:**
- `TerrainData.roads = {nodes: PackedVector3Array, edges: [{a, b, kind, width, speed_kmh, bridge_site}]}` und `TerrainData.sites` (siehe §3.1) – Felder angelegt, befüllt von Paket W5 (Karte).
- `RoadNet` (Stub): `EdgeKind {ROAD, TRACK, BRIDGE, FORD}`, `SPEED_KMH` (30/18/15/6), `from_dict()`, `from_terrain()`, `neighbors()`, `edge_time()`, `block_bridge(site, on)`, `nearest_node()`, `route(from, to, avoid, speed_mul) -> Route` (**TODO W2**: A*, deterministische Gleichstände), `eta()`, `to_dict()`.
- `Route`: `nodes`, `edges`, `length_m`, `point_at(net, progress_m) -> Transform3D` (**TODO W2**), `to_array()/from_array()`.
- `Convoy` (Daten): `State {LOADING, DRIVING, HALT, UNLOADING, RETURNING, LOST, IDLE}`, `Kind {TRUCKS, LOWLOADER, BUILD_CREW}`, `trucks: Array[Truck]` (je `id` = Registry-Id, `hp` 80, `cargo [{good, amount}]` ≤ 6 Paletten, `lost`, `driver_peer`, `position`, `yaw`), `from_store`, `to_store`, `route`, `progress_m`, `halt_left_s`, `escort_request`, `ordered_by_role/peer` (Kettenkredit). Konstanten: Abstand 25 m, Laden 60 s je Lkw, Wald-Halt 120 s, Erkennung ×0,3.
- `ConvoyService` (Node, `current`, Stub): `dispatch(nation, from_store, to_store, cargo, escort) -> id`, `convoys(nation)`, `get_convoy(id)`, `eta(id)`, `halt(id, forest)`, `resume(id)`, `on_bridge_state(site, passable)`, `tick(step)`.
- **Angreifbarkeit:** Jeder Lkw ist ein Bodenziel (`TargetKind.TRUCK`, weich). ConvoyService bewegt ihn je Schritt mit `GroundTargetRegistry.move()`; Treffer kommen als `DamageEvent` an den Lkw (Brandchance Tank-Lkw 15 %/Treffer über `SimRng.unit`, Munitions-Lkw explodiert nach 8 s Brand → `OrdnanceSystem.blast` mit `Kind.SECONDARY`). Die Darstellung (`ConvoyVisual`, Paket A6) folgt der Sim-Position nur im 6-km-Umkreis; Treffer hängen **nie** an der Darstellung.
- `BuildOrder`: `Kind {REPAIR, REBUILD, MAKESHIFT, NEW_BUILD, MAKESHIFT_BRIDGE}`, `State`, `target_id`, `site_id`, `def_id`, `work_done_s`, `blocked_reason`. `BuildService` (Node, `current`; im Plan „BuildCrew“): `queue(nation, order)`, `reorder(nation, ids)`, `cancel()`, `queue_of()`, `crews(nation)` (**TODO W3**), `tick(step)`.

**Ereignisse:** `convoy_event`, `crew_event`, `stock_changed`.
**Autorität:** Aufträge nur über RoleService-Befehle (`DISPATCH_CONVOY`, `CONVOY_HALT`, `QUEUE_BUILD` …) bzw. Rollen-KIs mit Peer 0.
**Tests (W2/W3):** `test_convoy_delivers`, `test_bridge_reroute` (≤ 5 s, ETA länger), `test_ford_speed`, `test_truck_lost_cargo_split`, `test_convoy_independent_of_camera`, `test_perf_8_convoys` (< 0,3 ms/Tick), `test_repair_times` (±10 %), `test_makeshift_breaks_on_hit`, `test_crew_drives_to_site`, `test_crew_lost_under_attack`, `test_no_timber_blocks`. Bis die Karte fertig ist, auf einem Test-Graphen unter `tests/suites/economy/`.

### 3.3 Flugzeug-Kontingent für alle (Strang W)
**Verantwortung:** PO-Antwort 3 – Flugzeuge sind Ware, für Mensch und KI gleich begrenzt. Ohne freie Maschine kann der Spieler einem KI-Piloten die Maschine abnehmen.
**Daten:** `AircraftPool` (je NationEconomy): `ready`, `in_transit`, `in_use` (entity_id → Peer, 0 = KI), `lost`, `HANGAR_MAX = 10`; `operational()`, `claim(aircraft_id, peer)`, `release(id)`, `take_over_from_ai(id, peer)`, `lose(id)`, `add_built(n)` (Werk), `deliver(n)` (Tieflader am Hangar), `to_array()/from_array()`.
**Ereignisse:** `aircraft_pool_changed`. **Autorität:** nur Server.
**Betroffen (Integration):** `world/spawn_manager.gd` fragt vor jedem Neustart `claim()`, Abschuss → `lose()`, Landung/Abstellen → `release()`. Bis dahin unverändert.
**Tests:** im Vertragstest; W1 ergänzt `test_pool_blocks_spawn`, `test_lowloader_delivers`.

### 3.4 Bodenziele und Bordwaffen (Strang A)
**Verantwortung:** Alle Bodenziele als Boxlisten ohne Physikkörper; Bordwaffen-Treffer, Rüstklassen, Eigenbeschuss, Splitterschutz.
**Daten:** `GroundTargetRegistry` (Node, `current`, eingefroren): innere Klasse `GroundTarget {id, kind, nation, armor, position, yaw, boxes [{center, half}], radius, visibility, blast_mul, enabled, receiver: Callable(ev), owner}`; `register(t)`, `register_box(...)`, `unregister()`, `get_target()`, `move()`, `set_enabled()`, `query_radius(p, r, nation)` (aufsteigende Ids), `intersect_segment(p0, p1)` (Slab-Test mit Gier), `armor_mul(armor, kind)` (Bordwaffe gegen hart ×0,1), `apply_damage(ev)` (Rüstklasse → Splitterschutz → Eigenbeschuss → `receiver` → `damage_applied`).
**Hook in `ProjectileSystem.step()` (0b, fertig):** bodennah (< 60 m über Grund, wie der Physik-Raycast) zusätzlich `intersect_segment`; Treffer → `DamageEvent(BULLET, w.damage, w.ammo_type)` → `apply_damage` (nur Server), Signal `ground_hit(shooter, target_id, ev, point)`, `impact` mit Art `WORLD` (Funken wie Gebäude), Zähler `ground_hits`. Ohne Registry oder ohne Ziele bitgenau M3.
**Tests (A1):** `test_strafe_truck_6_12_hits`, `test_mg_vs_hard_target`, `test_fuel_truck_fire`, `test_ammo_truck_explodes`, `test_ground_hits_server_only`, `test_revetment_blast_mul`.

### 3.5 Bomben am Jäger (Strang A)
**Verantwortung:** Jabo-Ausrüstung am vorhandenen Jäger (PO-Antwort 1): Aufhängung, Laden am Boden, Masse/Widerstand, Abwurf, Fall, Sprengwirkung auf Bodenziele (und Flugzeuge in der Nähe).
**Daten:**
- `OrdnanceDef` (.tres, eingefroren): `id` (= Ware), `mass_kg`, `rack_mass_kg`, `drag_area`, `ballistic_k`, `damage`, `blast_inner_m`, `blast_outer_m`, `aircraft_radius_m`, `fuse_delay_s`, `model_path`, `damage_at(d)`. Daten `weapons/ordnance/data/bomb50.tres` (50 + 5 kg, 0,018 m², 400 / 5–20 m) und `bomb250.tres` (250 + 20 kg, 0,065 m², 1.600 / 10–40 m).
- `StoresState` (eingefroren, je `Aircraft.stores`): `Loadout {FIGHTER, JABO_LIGHT, JABO_HEAVY}` mit `LOADOUTS` (Flügel 2×50 kg bzw. Rumpf 1×250 kg), `hardpoint_names/positions/max_kg` aus `AircraftMarkers`, `slots`, `racks`, `armed`; `mount(i, def, arm)` (nur Server, Höchstlast), `unmount(i)`, `clear_racks()`, `stores_mass_kg()`, `stores_drag_area()`, `next_release()` (Flügel paarweise, dann Rumpf), `release_next()`, `on_trigger(group, pressed)`, Signale `changed`, `released`, `to_array()/from_array()`.
- **Hooks (0b, fertig):** `Aircraft._build` legt `stores` an und verbindet `weapons.trigger_changed` → `stores.on_trigger` (Sekundärwaffe V / mittlere Maustaste / LT). `Aircraft._update_fuel` zieht `stores_mass_kg()` von der Massenminderung ab und setzt `flight.external_drag_area = stores_drag_area()`. `FlightModel.external_drag_area` (neu) geht in den Rumpfwiderstand ein – **getrennt von `FlightModifiers.extra_drag_area`**, weil DamageModel jenen Wert absolut schreibt und bei `reset()` löscht. `place()` ändert die Belegung nicht (Ausrüstung bleibt beim Neustart, bis die Werkstatt umrüstet). Offene Feinheit für A3: Trägheit mit Außenlast in `_current_inertia()` (Notiz für Integration).
- `OrdnanceSystem` (Node, `current`, Stub): `release_from(shooter, def, local_pos, armed)`, `release(shooter, def, pos, vel, armed)` (**TODO A2**: Struct-of-Arrays, Fall wie `Ballistics`, Aufschlag Boden/Wasser/Brücke, Zünder 0,5 s), `blast(pos, def, attacker_id, attacker_nation) -> Treffer` (fertig als Rundlauf: Registry → `DamageEvent(BLAST)` mit linearem Abfall), `fall_time(def, h)`, Signale `released`, `impacted`, `detonated`.
- `LoadOrdnanceJob` (M3-Stub, `ground_ops/jobs/`) wird in A4 echt: Bombe aus `AmmoBunker` (`&"bomb50"`/`&"bomb250"`) → Wagen (4×50 kg oder 1×250 kg) → `StoresState.mount()`; Schritte je Realismusstufe in `ground_rules_*.tres`; Werkstatt-Befehl `SET_LOADOUT`/`PREORDER` (Kanal 5).

**Ereignisse:** `damage_applied`, `structure_state`, OrdnanceSystem-Signale für Effekte und Funk.
**Autorität:** Laden, Abwurf, Sprengung nur Server.
**Tests:** Vertrag: Masse +270 kg/0,065 m², nach Abwurf +20 kg (Träger), 2 × 250 kg zerstören die Raffinerie, Fallzeit 1.000 m ≈ 14,5 s. A2/A3: `test_bomb_fall_time` (±5 %), `test_blast_falloff`, `test_bridge_one_250kg`, `test_refinery_two_hits`, `test_bomb_in_water`, `test_self_damage_low_release`, `test_jabo_mass_drag` (−25–40 km/h, Steigen −15–25 %), `test_release_pairs`, `test_impact_predictor_accuracy`; A4: `test_load_times_per_stage`, `test_bomb_conservation`, `test_cart_bomb_slots`, `test_ai_loads_for_sortie`, `test_client_rejected`.

### 3.6 Forschung und Tier-II-Bonus (Strang W)
**Daten:** `ResearchNodeDef` (.tres: `id`, `cost`, `requires_any`, `requires_count`, `effects [{target, field, mul, add}]`, `grants_tier`), `Research` (je Nation): `nodes`, `points`, `current`, `progress`, `done`, `tier`, `spent`; `can_choose()`, `cost_of(id, other_has)` (Technologiefluss −30 %), `choose(id)` (nur über `RoleCommand.CHOOSE_RESEARCH`), `add_points(p)` (**TODO W4**).
**Tier-II (PO-Antwort 8):** Meilenstein „Übergang Tier II“ (180 FP, 3 der 5 Knoten) setzt `tier = 2`, sendet `tier_reached` und gibt **dauerhaft `WarPower.TIER2_BONUS` = +15 Kriegskraft-Punkte**; RadioReports meldet es auf Kanal 0 (an alle, auch an den Gegner). Die Partie läuft weiter.
**Tests (W4):** `test_research_36min` (33–40 min ungestört), `test_tech_flow_discount`, `test_tier2_bonus_and_radio`.

### 3.7 Kriegskraft und Partie (Strang W)
**Verantwortung:** Stand der Partie, Kapitulation, Zeitlimit, Schutzphase.
**Daten:** `WarPower`: `KK = 100 × (0,4·Industrie + 0,2·Lager + 0,3·Flugzeuge + 0,1·Forschung) + Bonus`, Anteile je 0..1: Industrie = Σ Gewicht × `output_mul` / Σ Gewicht, Lager = mittlerer Füllstand der Schlüsselwaren, Flugzeuge = `operational()` / 7, Forschung = `spent` / 360. `combine(parts)`, `parts_of(ne)`, `value_of(ne)`. Ein Treffer wirkt **sofort** (Industrie-Anteil über `output_mul`). `MatchDirector` (Node, `current`, Stub): `Phase {PROTECTION, RUNNING, ENDED}`, `is_protected(defender, attacker)`, `notify_attack(attacker)` (eigene Schutzphase endet), `time_left_s()`, `tick()` (**TODO W4**), `end_match(winner, reason)`.
**Sichtbarkeit (PO-Antwort 4):** Zahl nur am Planungstisch und in der Lagebesprechung (`NationView.war_power(access)` liefert −1 ohne `MapAccess.PLAN`); im Flug nur `RadioReports.coarse_change()` („Feind-Kriegskraft deutlich gesunken“).
**Tests (W4):** `test_war_power_drops_on_hit`, `test_capitulation_10min`, `test_time_limit_winner`, `test_protection_phase`.

### 3.8 Entdeckung und Aufklärung (Strang R)
**Verantwortung:** PO-Antwort 5 (B) – alles muss erst entdeckt werden, auch Standorte, für beide Nationen gleich. Standorte bleiben bekannt, Zustand/Füllstand altern.
**Daten (eingefroren):**
- `IntelRecord`: `entity_id`, `kind`, `owner_nation`, `type` (erkannter Gebäudetyp), `position`, `discovered_s`, `seen_s`, `state` (−1 unbekannt), `state_seen_s`, `stock` (`Stock {UNKNOWN, EMPTY, LOW, GOOD, FULL}`), `source`, `quality`; `age_s()`, `state_age_s()`.
- `Plot`: `id`, `position`, `heading_deg`, `count_min/max` (±50 %), `alt_band {LOW, MID, HIGH}`, `seen_s`, `source`, `circling` (Sammeln).
- `Intel` (je Nation): `knows()`, `record()`, `report(...)` (→ neu entdeckt?), `known_ids(owner, kind)`, `age_s()`, `forget()`, `add_plot()`, `prune_plots()`, `to_array()`. Eigene Entitäten stehen nicht darin.
- `IntelService` (Node, `current`): `Source {START, PILOT_SIGHT, POST, RECON_FLIGHT, CONVOY_TRACE, PRISONER, RADIO_INTERCEPT}`, `intel(n)`, `knows(nation, id)` (eigene immer), `sight_range(agl, visibility)` (3 km bis 1.500 m über Grund), `observe(nation, pos, agl, source, quality)` (fertig: Registry-Abfrage, Zustand aus der Wahrheit, Ereignisse), `seed_start(terrain)` und `tick()` (**TODO R1**: Posten 8 km/20–40 s, Sichtmeldung aller Flugzeuge je Schritt, Wald-Halt ×0,3, Plot-Alterung).
- `NationView` (eingefroren): `own()`, `intel()`, `enemy_known(kind)`, `can_target(id)`, `plots()`, `stock_for(role, good)` (−1 ohne Recht), `war_power(access)`.
**Startwissen:** `TerrainData.sites[].known_at_start = [Nationen]` (siehe Frage 1).
**KI-Fairness:** Rollen-KIs, SquadronPlanner und `Sortie.validate()` sehen fremde Ziele nur über NationView; KI-Aufklärungsflüge sind normale Sorties (sichtbar, abfangbar).
**Tests (R1):** Vertrag: unentdeckt nicht sichtbar, Entdeckung nur ≤ 3 km und ≤ 1.500 m über Grund, Alter läuft, Rot weiß nichts. R1: `test_intel_ages`, `test_plot_fuzzy_count`, `test_post_reports_20_40s`, `test_ai_targets_only_known`, `test_forest_halt_hides`.

### 3.9 Rollen, Befehle, Anfragen (Strang R)
**Daten (eingefroren):**
- `RoleService` (Node, `current`): `Role {COMMAND, SUPPLY, FIELD, WORKSHOP, RECON, PILOT}`, `ROLE_KEYS` (`&"command"`, `&"supply"`, `&"field"`, `&"workshop"`, `&"recon"`, `&"pilot"`), `HUMAN_ROLES` (die ersten vier), `Automation {SUGGEST, ROUTINE, FULL}`, `Policy {AS_BEFORE, SPARING, AGGRESSIVE}`, `Result {OK, NOT_SERVER, BAD_NATION, BAD_ROLE, NOT_OCCUPANT, OCCUPIED, NOT_ALLOWED, INVALID}`; `occupant()`, `is_ai()`, `request_take(peer, nation, role)`, `release()`, `release_all(peer)`, `automation()`/`set_automation()`, `handover(peer, policy)`, `set_away(peer, away)` (Spieler fliegt), `ai_drives(nation, role)`, **`submit(peer, nation, role, cmd) -> Result`**, `register_handler(kind, callable)`, `drain()` (Phase COMMANDS), `action_log`, Signale `command_queued`, `command_applied`.
- `RoleCommand`: Befehlsarten als StringName-Konstanten, `KINDS` (Reihenfolge = Funk-Code `RADIO_BASE + i`, nur anhängen), `ALLOWED` (Rolle → Arten), `UNDOABLE` + `UNDO_WINDOW_S = 30`, `make()`, `is_allowed()`, `radio_code()`/`from_radio_code()`.
- `RequestBus` (Node, `current`): `post(nation, from_role, to_role, kind, payload, deadline_s, reward, ai_choice) -> id`, `answer(id, choice, peer)` (`accept`/`decline`/`ai`), `open_for(nation, role)`, `tick()` (Frist → KI entscheidet).
- `ServiceRecord` (Stub R4): Kennzahlen je Rolle, Highlight alle 10 min, Kettenkredit über `Convoy.ordered_by_*`.
**Handler-Zuordnung (wer `register_handler` aufruft):** W: `DISPATCH_CONVOY`, `SET_MIN_STOCK`, `SET_STORE_PRIORITY`, `CONVOY_HALT`, `CONVOY_RESUME`, `EXTRA_SHIFT`, `SET_FACTORY_MODE`, `QUEUE_BUILD`, `REORDER_BUILD`, `CANCEL_BUILD`, `CHOOSE_RESEARCH`, `ORDER_EMERGENCY_REPAIR`, `ORDER_SPECIAL_CONVOY`. A: `SET_LOADOUT`, `PREORDER`. R: `SET_FOCUS`, `CLEAR_FOCUS`, `ORDER_MAJOR_RAID`, `POST_BOUNTY`, `ACCEPT_BRIEFING`, `REQUEST_ESCORT`, `ALARM_START`, `VECTOR`, `UNDO`, `STATUS`.
**Tests:** Vertrag: Rechte-Matrix inkl. simuliertem Client, KI nur auf freien Sitzen bzw. bei abwesendem Inhaber. R2: `test_take_release`, `test_handover_policy`, `test_undo_30s`, `test_request_expires_to_ai`, je Befehl ein Test über `submit`.

### 3.10 Nations-KI = Summe der Rollen-KIs (Strang R, Sortie-Ausführung Strang A)
**Daten (eingefroren):**
- `RoleBrain`: `nation_id`, `role`, `view: NationView`, `rng` (`SimRng`, je Rolle/Nation), Reaktionszeit 60–120 s (`next_decision_s`), `suggestion {cmd, reason}` (Vorschlagsleiste), `policy`; `setup()`, `tick(step) -> eingereichte Befehle` (ruft `think()`, reicht über `RoleService.submit(0, …)` ein), `think(now) -> Array[Dictionary]`, `reason_for(cmd)`.
- `CommandBrain`, `SupplyBrain`, `FieldBrain`, `WorkshopBrain`, `ReconBrain` (Stubs R3), Aufgaben siehe Doku-Kopf der Dateien und plan_m4 Paket 14.
- `NationAI`: `create(nation)` legt die fünf Brains an – **für beide Nationen dieselben Klassen**; `ai_drives()`, `tick(step)`, `register(clock)`.
- `Sortie`: `Kind {PATROL, ESCORT, INTERCEPT, CONVOY_HUNT, STRIKE, RECON_FLIGHT}`, `State`, `target_id`, `plot_id`, `escort_of`, `target_pos`, `window_start_s/end_s`, `rally_s`, `loadout`, `aircraft_ids`, `bounty_pct`; `validate(view)` (Bodenziele nur, wenn bekannt).
- `SquadronPlanner` (Stub R3): `setup()`, `add(sortie)` (nur gültige), `active()`, `tick()`; Angriffe alle 8–12 min nach der Schutzphase, Sammeln 2–5 min (`raid_announced`), Mindestreserve 2, Maschinen nur aus dem AircraftPool.
- **Ausführung im Flug** (Strang A, A5): `AIPilotBrain` (`ai/brain/`) bekommt eine Sortie über ein neues Feld `sortie` und fliegt Tiefangriff/Sturzangriff; Bodenschutz hat Vorrang. Der Planer ruft nichts im AIPilotBrain auf außer diesem Feld.
**Tests:** Vertrag: gleiche Klassen, Reaktionsfenster, KI führt nur freie Sitze. R3: `test_ai_nation_full_match` (75 min), `test_reaction_time_window`, `test_raid_interval`, `test_raid_announced_2min`, `test_reaction_after_hit`, `test_no_bonus_resources`, `test_same_classes_both_nations`.

### 3.11 Planungstisch (Strang R)
**Verantwortung:** PO-Antwort 6 – planen nur am Tisch in Halle/Gefechtsstand; am Boden überall Karte ansehen und funken; im Flug nur funken.
**Daten:** `MapAccess` (eingefroren): `Access {NONE, VIEW, PLAN}`, `access_for(context, at_table)` (FLIGHT → NONE, CREW/DRIVE → VIEW, am Tisch → PLAN), `can_plan`, `can_view_map`, `can_see_war_power` (nur PLAN), `can_see_stocks(access, role)` (nur PLAN + StockView-Rolle). `PlanningTable` (Node3D-Stub R5): Interactable `table_use` mit Aktion `&"planning_table"` (0,6 s halten), `open_for(peer)`, `close()`, Signale `opened/closed`. `StrategyMap` (Control-Stub R5/R6): `setup(view, access, peer)`, `visible_entries(now)` (eigene + **nur entdeckte** fremde), `request(role, cmd)` → `RoleService.submit` (ohne PLAN abgelehnt).
**Betroffen (Integration):** Tisch-Modell in der Flugleitung, Input-Kontext „Planungstisch“ in `InputBindings` (eingefroren → Integration), F1-Hilfe, Karte-ansehen-Taste am Boden.
**Tests:** Vertrag: Zugangsregeln, Tisch-Interactable. R5/R6: `test_map_hides_unknown`, `test_map_hides_stocks_without_role`, Pad-Navigation, je Reiter ein Befehlstest.

### 3.12 Funkmeldungen (Strang R)
**Daten:** `RadioChannel.role_channels()` (eingefroren): Kanäle 5 Werkstatt (`workshop`), 6 Nachschub (`supply`), 7 Platzleitung (`field`), 8 Einsatzleiter (`command`) mit RoleCommand-Funk-Codes (≥ 100). **Noch nicht** in `default_channels()` – das Funkgerät zeigt bis R6 nur 1–4. `RadioReports` (Node, `current`): innere Klasse `RadioReport {id, nation, channel (0 = alle), priority, key, args, sim_s}`, `post()`, `get_report()`, `coarse_change(frac)`, `coarse_stock(fill)`, `text(report)` (Text erst beim Empfänger, ohne Zahlen außer Kolonnennummern).
**Regel:** Feindziele werden nur namentlich gemeldet, wenn das Intel sie kennt. Wirkung in Sekunden (Abnahme 4): Ein `structure_state` auf ein Schlüsselziel erzeugt im selben SimClock-Schritt eine Meldung an den Angreifer (≤ 1 s).
**Tests:** Vertrag: Kanäle 5–8, Codes, keine Ziffern in groben Texten. R6: `test_radio_8_channels`, `test_request_shortcut_in_flight`, `test_no_stock_numbers_in_hud`, `test_hit_report_within_3s`.

## 4. Datenfluss-Beispiel „Bombe trifft Raffinerie“
1. Spieler drückt Sekundärwaffe → `WeaponSystem.trigger_changed(SECONDARY)` → `StoresState.on_trigger` → `release_next()` → `OrdnanceSystem.release_from()`.
2. Aufschlag nach ≈ 14 s, Zünder 0,5 s → `OrdnanceSystem.blast()` → `GroundTargetRegistry.query_radius()` → je Ziel `DamageEvent(BLAST)` → `apply_damage()` → `Structure.take_damage()` → `structure_damaged` + `structure_state(DAMAGED)` + `damage_applied`.
3. Gleicher Physik-Tick: StructureVisual (A6) schaltet Rauch an (Abnahme 4: ≤ 3 s).
4. Nächster SimClock-Schritt: `NationEconomy.tick` produziert mit 50 % (`output_mul`), `WarPower` sinkt sofort, `RadioReports` meldet dem Angreifer „Raffinerie Ost beschädigt – Feind-Kriegskraft deutlich gesunken“, `IntelService` frischt den Zustand im Intel des Angreifers auf (er hat es gesehen), FieldBrain von Rot reiht eine Reparatur ein (nach 60–120 s Reaktionszeit über `RoleService.submit(0, …)`).

## 5. Eigentum je Strang (exklusiv)

| Strang | Dateien/Ordner | Tests |
|---|---|---|
| **W Wirtschaft & Karte** | `economy/` (alles außer den eingefrorenen `structure.gd`, `structure_def.gd`, `goods.gd` und außer `economy/convoy/convoy_visual.gd`), `economy/data/*.tres`, `ground_ops/supply/fuel_depot.gd`, `ground_ops/supply/ammo_bunker.gd`, `world/terrain/terrain_generator.gd`, `tools/build_terrain.gd`, `world/terrain/data/`, `tools/economy_sim.gd`, `tools/plot_roads.py` | `tests/suites/economy/`, `tests/suites/world_m4/` |
| **A Angriff & Welt** | `weapons/ordnance/` (ohne `ordnance_def.gd`), `weapons/ordnance/data/`, `weapons/ground/`, `weapons/flak/`, `ground_ops/jobs/load_ordnance_job.gd`, `ground_ops/data/` (Bombenschritte), `ai/ground/` (Bomben laden), `ai/brain/` (Tief-/Sturzangriff, Sortie-Ausführung), `world/structures/`, `world/terrain/roads*.gd`, `world/terrain/bridges.gd`, `economy/convoy/convoy_visual.gd`, `vehicles/ground/` (nur neue Dateien) | `tests/suites/weapons_m4/`, `tests/suites/ai_m4/`, `tests/suites/structures/` |
| **R Wissen, Rollen, KI-Führung, Oberfläche** | `intel/` (ohne eingefrorene), `roles/` (ohne eingefrorene), `ai/roles/` (ohne `role_brain.gd`, `nation_ai.gd`), `ai/air/` (ohne `sortie.gd`), `ui/strategy/` (ohne `map_access.gd`), `ui/match/`, `ui/ground/radio_panel.gd`, neue Dateien in `ui/combat/` | `tests/suites/roles/`, `tests/suites/intel/`, `tests/suites/ui_m4/` |
| **I Integration** | alle eingefrorenen Dateien, `world/game.gd`, `world/combat_scenario.gd` → `world/match_scenario.gd`, `world/spawn_manager.gd`, `ui/hud.gd`, `core/input_bindings.gd`, `project.godot`, F1-Hilfe, `docs/changelog.md`, `game/README.md` | Hauptszenen-Tests |
| **G Grafik** (parallel, eigener Agent) | `art/scripts/build_industry.py`, `build_vehicles_m4.py`, `art/models/`, `art/licenses/`, `game/assets/industry/`, `characters/crew/anim/` | `tests/suites/art/` (neue Dateien) |
| **S Selbsttest/Build** | `world/selbsttest.gd`, `tests/suites/export/`, `tools/soak.gd`, `docs/` (außer diesem Vertrag) | – |

Lesen darf jeder alles. Fremde Dateien nutzt ein Strang nur über die Schnittstellen aus §2–3.

## 6. Paketaufteilung für die Umsetzung (3 parallele Agenten)

Jedes Paket ist nach ≤ 45 min committbar (WIP-Commits), große Pakete sind geteilt. Reihenfolge innerhalb eines Strangs von oben nach unten. Zwischen den Strängen gibt es **keine harte Wartestelle**: Jeder Strang testet gegen die Vertrags-Stubs bzw. eigene Fake-Daten.

### Strang W – Wirtschaft & Karte
| # | Paket | Inhalt | Abnahme |
|---|---|---|---|
| W1 | Economy-Kern | 8 StructureDef + Platz-Lager-Defs (.tres), `NationEconomy.tick` (Rezepte, Puffer, Tempo, Werksverkehr, Engpass, Folgeschaden 50 %), `Economy.setup` mit Test-Standorten, AircraftPool im Werk, Handler `EXTRA_SHIFT`/`SET_FACTORY_MODE`/`SET_MIN_STOCK` | Tests §3.1 + Hash 2× gleich; 75 min headless < 1 s Rechenzeit |
| W2 | RoadNet + Konvoi-Sim | A*, `Route.point_at`, Kolonnen fahren/laden/entladen, Bodenziele je Lkw, Umleitung ≤ 5 s, Furt, Wald-Halt, Lkw-Verlust, Tieflader → `AircraftPool.deliver`; Handler `DISPATCH_CONVOY`, `CONVOY_HALT/RESUME`, `ORDER_SPECIAL_CONVOY` | Tests §3.2 (Konvoi), `test_perf_8_convoys` < 0,3 ms |
| W3 | Bau | BuildService mit 2 Trupps (als Convoy BUILD_CREW), Reparatur/Wiederaufbau/Behelf/Neubau an Bauplätzen/Behelfsbrücke, Bauholz; Handler `QUEUE_BUILD`, `REORDER_BUILD`, `CANCEL_BUILD`, `ORDER_EMERGENCY_REPAIR` | Tests §3.2 (Bau) |
| W4 | Forschung, Kriegskraft, Partie | Knoten-.tres, `Research.add_points`, Tier-II-Bonus, `WarPower` vollständig, `MatchDirector` (Schutzphase, Kapitulation, Zeitlimit); Handler `CHOOSE_RESEARCH`; `tools/economy_sim.gd` | Tests §3.6/3.7, Balance-Prüfwerte plan_m4 §6 (a–d) |
| W5 | Kartendaten | `TerrainData.roads/sites` erzeugen (Standorte, Bachbrücken, Furten, Bauplätze, Posten-/Flak-Plätze, `known_at_start`), Flugplätze unverändert | `test_roads_connected`, `test_road_slope_max`, `test_bridge_on_main_route`, `test_airfields_unchanged`, Paket ≤ 30 MB |

### Strang A – Angriff & Welt
| # | Paket | Inhalt | Abnahme |
|---|---|---|---|
| A1 | Bordwaffen gegen Bodenziele | Brand an Fässern/Tank-Lkw (SimRng), Munitions-Lkw explodiert, Treffer-Debug F3 für Bodenziele, Splitterschutz-Test | Tests §3.4 |
| A2 | Bomben-Sim | `OrdnanceSystem.release/step` (SoA, Fall, Aufschlag Boden/Wasser/Brücke, Zünder), `blast` verfeinert (Boxabstand, Flugzeuge in der Nähe über `DamageModel.apply_hit`), Krater/Fontäne (CrashFx) | Tests §3.5 (Bomben) |
| A3 | Jabo-Ausrüstung | Abwurf-Feinheiten, Trägheit mit Außenlast (Hook-Notiz für I), Aufschlagpunkt-Marker Arcade, Marke Realistisch | `test_jabo_mass_drag`, `test_release_pairs`, `test_impact_predictor_accuracy`, Bodenschutz-Regression |
| A4 | Bomben laden | `LoadOrdnanceJob` echt, Bomben auf Wagen/Bunker, KI-Personal lädt nach `SET_LOADOUT`/`PREORDER` (Handler) | Tests §3.5 (Laden) |
| A5 | KI-Bodenangriff | AIPilotBrain: Feld `sortie`, Tiefangriff/Konvoi-Jagd, Sturzangriff 45–60°, Abwurf 600–800 m, Begleitschutz, Abfangen auf Plot | 10 Seeds: ≥ 7/10 stoppen einen Lkw, ≥ 6/10 beschädigen die Raffinerie, 0 Bodenberührungen |
| A6 | Welt-Darstellung | `world/structures/` (StructureVisual: Platzhalter, Rauch/Brand/Trümmer/Gerüst nach `Structure.state`), `ConvoyVisual` (6-km-Umkreis), Straßen sichtbar + Bachbrücken mit Zuständen, Flak 2 cm (`weapons/flak/`, Structure + Geschütz, Vorrat aus Flak-Lager) | `test_structure_hitboxes_registered`, `test_state_visuals_switch`, `test_visual_follows_sim`, `test_flak_hit_rate` |

### Strang R – Wissen, Rollen, KI-Führung, Oberfläche
| # | Paket | Inhalt | Abnahme |
|---|---|---|---|
| R1 | Aufklärung | `IntelService.tick` (Sichtmeldung aller Flugzeuge, Posten → Plots, Alterung), `seed_start`, ReconBrain | Tests §3.8 |
| R2 | Rollen echt | Rückgängig 30 s, Übergabezettel, Bericht nach der Landung, Aktionsprotokoll, ServiceRecord-Grundlage, Handler der R-Befehle | Tests §3.9 |
| R3 | Rollen-KIs + Planer | Command/Supply/Field/Workshop-Brain (`think`), SquadronPlanner (Sorties, Sammeln, Reaktion nach Treffer) | Tests §3.10 (ohne Flugausführung: Sorties und Befehle prüfen) |
| R4 | Planungstisch + Strategiekarte | PlanningTable öffnet Karte, Reiter je Rolle, Übernehmen-Knopf, nur Bekanntes, Zahlen nur mit Recht | Tests §3.11 |
| R5 | Reiter-Inhalte | Einsatzleiter (Schwerpunkte, Befehlspunkte, Lagebesprechung, Kopfgeld), Nachschub (Fahrplan, Mindestbestände, Engpass), Platzleitung (Reparaturliste, Plot-Tisch, Alarmstart), Werkstatt (Ausrüstung je Maschine) | je Befehl ein `submit`-Test, `test_briefing_three_options` |
| R6 | Funk & Partieende | Funk 1–8 im Gerät, Anfragen im Flug mit Kurzbefehl, RadioReports-Texte, HUD-Ring/Auftragsmarker, Dienstbilanz, Partieende-Bildschirm | Tests §3.12 |

### Reihenfolge und Wartestellen
```
Phase 1 (3 Agenten):  W1 → W2 → W5      A1 → A2 → A3       R1 → R2 → R4
Phase 2 (3 Agenten):  W3 → W4           A4 → A6            R3 → R5
Phase 3 (2–3):        (W-Balance)       A5                 R6
Phase 4 (1 Agent):    I  Integration (Szenario „Partie“, game.gd, SpawnManager ↔ AircraftPool, Hooks aus den Berichten)
Phase 5 (1 Agent):    S  Selbsttest F–H, Partie-Soak 75 min, Leistung, Export
```
Weiche Abhängigkeiten (ersetzt durch Fakes, keine Wartezeit): W2 nutzt bis W5 einen Test-Straßengraphen; A6 nutzt Fake-Structures; R3 prüft Sorties ohne A5; A5 bekommt Sorties von Hand. Kritischer Pfad: W1 → W2 → W5 → I. Der Grafik-Agent (Modelle Prio 1–3) läuft parallel nach plan_m4 §2.4 und liefert nur Dateien unter seinem Eigentum; Markernamen (`fx_smoke_*`, `stack_*`, `seat_driver`, `cargo_*`, `table_use`, `pivot_yaw/pitch`, `muzzle`) sind hiermit festgelegt.

**Abnahme jedes Pakets:** eigene Tests grün, `bash game/tests/run_tests.sh fast` grün (inkl. `test_contract_m4`), keine Änderung an fremden oder eingefrorenen Dateien, Bericht mit Hook-Wünschen an I.

## 7. Was die Integration (Paket I) verdrahten muss (bewusst offen)
- In `game.gd`: `SimClock`, `GroundTargetRegistry`, `OrdnanceSystem`, `Economy`, `ConvoyService`, `BuildService`, `MatchDirector`, `IntelService`, `RoleService`, `RequestBus`, `RadioReports` anlegen; `MatchRules.load_match_config()` beim Start; Teilnehmer im SimClock in der Phasenfolge aus §2.3 anmelden; `NationAI` und `SquadronPlanner` je Nation.
- `SpawnManager` ↔ `AircraftPool` (claim/release/lose, Übernahme einer KI-Maschine), Startbestand je Nation.
- `PlayerSession`: beim Einsteigen ins Cockpit `RoleService.set_away(peer, true)` + Übergabezettel, nach der Landung Bericht.
- `InputBindings`: Kontext „Planungstisch“, Taste „Karte ansehen“ am Boden; F1-Hilfe.
- Funk: `role_channels()` an `default_channels()` anhängen, Empfänger-Adapter Funk-Code → `RoleService.submit`.
- Alarmstart-Takt aus M3 durch echte Angriffe ersetzen (F9 bleibt Debug), Szenario „Partie“ mit `--szenario=luftkampf` als Rückfall, Versionsanzeige „M4“.
- Notizen aus den Paketen (z. B. Trägheit mit Außenlast, `DamageModel.apply_damage_event` erst mit dem neuen Schadensmodell).

## 8. Abweichungen vom Plan (mit Grund)
1. **`Structure` ist Sim-Daten (RefCounted), kein Node3D.** Die Wirtschaft muss headless, deterministisch und ohne Szene laufen (Abnahme 10); die Darstellung ist `StructureVisual` in `world/structures/` (wie Convoy/ConvoyVisual).
2. **Außenlast-Widerstand über `FlightModel.external_drag_area`** statt über `FlightModifiers`, weil DamageModel `extra_drag_area` absolut schreibt und bei `reset()` löscht.
3. **`BuildService`** heißt der Dienst (plan_m4: „BuildCrew“), weil er Warteschlange und mehrere Trupps verwaltet; die Methodennamen `queue`/`reorder`/`crews` sind wie geplant.
4. **Rollen-Schlüssel `&"field"`** für die Platzleitung (funk_konzept §3 nannte `&"tower"`), einheitlich mit `RoleService.Role.FIELD`.
5. **Kanäle 5–8** stehen als Daten bereit, sind aber noch nicht im Funkgerät (Verhalten unverändert bis R6/I).
6. **Neue Dienste sind noch nicht in `game.gd`** (Plan 0b nannte `game.gd`): So bleibt das M3-Verhalten bis zur Integration sicher unverändert.
7. Ergänzt gegenüber dem Plan: `DamageEvent` (gemeinsames Schadensformat), `EntityIds`, `NationView`, `MapAccess`, `AircraftPool`, `RadioReports`, `GroundTarget.blast_mul` (Unterstände §9), `TerrainData.sites[].known_at_start` (PO-Antwort 5).

## 9. Offene Fragen an den Product Owner
1. **Was kennt man zu Partiebeginn vom Gegner?** (PO-Antwort 5 „alles entdecken“ – der Plan schlägt „1–2 grenznahe Ziele“ vor.)
   - **A (Empfehlung):** Den feindlichen Flugplatz und die beiden Flussbrücken (nur Standort, kein Zustand). Industrie, Depots, Straßen und Kolonnen muss man suchen. Die KI startet genauso.
   - B: Gar nichts – auch der feindliche Flugplatz muss erst gefunden werden.
   - C: Nur die Flussbrücken; Flugplatz und Industrie werden gesucht.
2. **Sieht man die feindliche Kriegskraft am Planungstisch?** (Eigene Kriegskraft als Zahl ist klar.)
   - **A (Empfehlung):** Nur als grobe Schätzung aus der Aufklärung („stark / mittel / schwach“, mit Alter), weil man den Gegner ja erst entdecken muss.
   - B: Genau als Zahl wie die eigene.
   - C: Gar nicht, erst am Partieende.
3. **Was passiert, wenn für dich keine Maschine frei ist und auch kein KI-Pilot eine hat?** (Kontingent für alle gleich.)
   - **A (Empfehlung):** Du wartest am Boden und spielst solange eine Rolle am Planungstisch oder hilfst beim Bodenpersonal; die nächste fertige Maschine bekommst du zuerst. Beide Nationen starten mit gleich vielen Maschinen (7, deine eingerechnet).
   - B: Du bekommst nach einer Wartezeit (z. B. 3 min) trotzdem eine Maschine, die KI nicht.
   - C: Wie A, aber Rot startet wie im Plan mit 7 und Blau mit 6 plus deiner.

## Antworten PO zu §9 (05.12.2026)
1. **Startwissen: nur grobe Richtung** des Gegners (ungefähres Gebiet, keine genauen Standorte) – auch der feindliche Flugplatz muss entdeckt werden. Gilt symmetrisch für die KI.
2. **Feindliche Kriegskraft am Planungstisch: grobe Schätzung** („stark / mittel / schwach“), abgeleitet nur aus dem Wissen der eigenen Aufklärung.
3. **Keine Maschine frei:** Der Spieler kann **einem KI-Piloten seine Maschine abnehmen** (wie Plan §8 (3)); ist auch keine KI-Maschine verfügbar, wartet er am Boden und spielt eine Rolle.

## 10. Abweichungen und Notizen Strang W (Wirtschaft & Karte)

### W1 Wirtschaftskern
1. **Balance-Werte ohne Gebäudebezug** liegen in `economy/data/rules.tres` (neue Klasse `EconomyRules`: Werksverkehr-Zuordnung, Sonderschicht, Startbestand Flugzeuge 7 je Nation, Kolonnen-, Brand- und Bautrupp-Werte). Gebäudezahlen bleiben in den 20 StructureDef-.tres (8 Kettengebäude, Platz-Lager `fuel_store`, `ammo_bunker`, `flak_store`, `timber_yard`, `hangar`, Brücken `creek_bridge`, `river_bridge`, `makeshift_bridge`, Neubauten `flak_position`, `reserve_store`, `decoy`, `revetment`).
2. **Werksverkehr ist rein abstrakt** (Ausgangspuffer → Abnehmer im selben Schritt, auch über mehr als 1,5 km, z. B. Sägewerk am alten Erzminen-Platz → Depot). Unterbrochen wird er nur durch Zerstörung von Absender oder Abnehmer.
3. **`stock_changed`** wird alle 5 SimClock-Schritte geprüft und nur beim Wechsel einer 5-%-Füllstandsstufe gesendet (Rechenzeit; deterministisch).
4. **Heißpfad ohne Autoritätsprüfung je Aufruf:** `GoodsStore.take_raw/put_raw` und `Research.add_points_raw` (neu) prüfen `Authority.is_server()` nicht selbst; `NationEconomy.tick` prüft einmal je Schritt. Grund: `is_server()` kostet unter Last bis zu 25 µs je Aufruf, 75 min Partie lagen sonst bei 2–3 s statt < 1 s.
5. **`AmmoBunker`** hat jetzt Kapazitäten je Typ (`caps`, `capacity()`, ohne Eintrag unbegrenzt wie in M3); `to_array()` hängt 2 cm, 50 kg, 250 kg an das M3-Format an (alte Arrays bleiben lesbar).
6. **Fertige Flugzeuge** liegen als Ware `aircraft` im Ausgangspuffer des Flugzeugwerks (Kapazität 4, danach „Ausgang voll“) und zählen ab Fertigstellung als `AircraftPool.in_transit`; erst der Tieflader macht sie startbereit.
7. **Forschung** (`Research.add_points`, Technologiefluss über `set_peers`) ist schon in W1 echt, weil das Institut ab W1 Punkte liefert; Knoten-Daten kommen mit W4.
8. **Hooks für die Integration (I):** `Economy.setup(terrain, clock)` + `Economy.register_handlers(RoleService)`; vorhandene M3-Lager eines Platzes mit `Economy.bind_store(structure_id, store)` an das Gebäude hängen (gleiches Objekt für Bodenbetrieb und Wirtschaft). Bodenbetrieb-Verbrauch braucht keinen Hook (er entnimmt direkt aus diesen Lagern).

### W2 Straßen und Kolonnen
1. **Feste Flotte je Nation** (`EconomyRules`): 3 Lkw-Kolonnen (Heimat Depot) + 1 Tieflader (Heimat Flugzeugwerk), angelegt in `ConvoyService.setup(economy, RoadNet.from_terrain(td), clock)`. `dispatch()` nimmt die erste freie Kolonne passender Art (bevorzugt eine am Ladelager); steht sie woanders, fährt sie erst leer hin (Abschnitt APPROACH). Nach dem Entladen fährt sie heim (Restladung zurück ins Heimatlager). Eine verlorene Kolonne wird nach 10 min am Heimatlager ersetzt (neue Lkw-Ids).
2. **Umleitung** geschieht im selben Aufruf wie die Sperre (`on_bridge_state`, 0 s statt ≤ 5 s): weiter über die laufende Kante oder umdrehen, je nachdem was schneller ist; ohne Weg zum Ziel fährt die Kolonne mit Ladung heim (`returning`), ohne Heimweg hält sie an (`halted`).
3. **Wald-Halt** hält die Kolonne an Ort und Stelle (2 min, Erkennung ×0,3 über `GroundTarget.visibility`); eine Suche nach der „nächsten Waldkante“ gibt es in der Sim nicht (Kartendaten-Maske wäre die Grundlage, später).
4. **Brand/Explosion der Lkw** (Haken für A1) liegt im ConvoyService, weil er den Lkw-Empfänger besitzt: Bordwaffen-Treffer auf Tank-/Munitions-Lkw zünden mit 15 % (`SimRng.unit(&"truck_fire", tick, truck_id, treffer)`), Tank-Lkw brennt nach 20 s aus (Ladung 100 % verbrannt), Munitions-Lkw explodiert nach 8 s über `OrdnanceSystem.blast` mit `bomb50.tres` (Art BLAST, nicht SECONDARY – `blast()` legt die Art fest). Signal `truck_hit(convoy_id, truck_id, ev)` für Effekte/Funk. Verlorener Lkw ohne Brand: 50 % verbrennt, 50 % liegt als Kisten (`wrecks`, noch nicht bergbar).
5. **Begleitschutz** bei `dispatch(..., escort = true)`: `RequestBus.post(nation, SUPPLY, COMMAND, &"escort", {convoy_id}, 120 s)`; die Antwort wertet Strang R aus.
6. **Tieflader fährt selbsttätig**, sobald 2 Maschinen im Werk warten oder eine 10 min wartet; Verlust des Tiefladers → `AircraftPool.lose_in_transit()` (neu).
7. **Sonderkonvoi** (`ORDER_SPECIAL_CONVOY`): Depot → Ziellager mit dem größten Bedarf (Mindestbestand, sonst Kapazität). Die 2 Befehlspunkte zieht der Befehlspunkte-Halter (Strang R) ab, nicht der ConvoyService.
8. **Hooks für I:** `ConvoyService.register_handlers(RoleService)`; Spieler am Steuer eines Kolonnen-Lkw: `Truck.driver_peer ≠ 0` ergibt +10 % Tempo (Übergabe an das Fahrmodell bleibt Paket 2b/A6).

### W5 Kartendaten
1. **Zwei neue Bäche** (`TerrainGenerator.STREAM_SOURCES`: „Wiesenbach“ Blau, Quelle (−6.000, 5.000); „Mühlbach“ Rot, Quelle (7.000, −2.500)). Grund: Keiner der drei alten Bäche liegt auf einem eigenen Nachschubweg (Nordbach/Südbach/Westbach sind 13–16 km von der Linie Industrie → Flugplatz entfernt); plan_m4 §2.3 verlangt aber je Nation eine Bachbrücke auf der Hauptroute. Die Quellen wurden per Suche über Quellpunkte gewählt (Schnitt mit der Luftlinie, Gefälle ≥ 50 m für `test_streams_flow_downhill_into_river`). Flugplätze, Pisten, Layouts und die alten Bachläufe sind bitgleich; geändert sind nur Höhen/Maske entlang der neuen Bäche. `tests/suites/world/test_river.gd` erlaubt deshalb bis zu 5 Bäche (vorher 3).
2. **Keine geebnete Trasse:** Straßen folgen dem Gelände; ≤ 12 % Steigung erreicht die Wegsuche (A* auf 50-m-Gitter) statt einer Glättung – so bleiben alle Gelände-, Wind- und Flugplatz-Tests unberührt. Brücken- und Furtkanten sind von der Steigungsprüfung ausgenommen.
3. **Engstelle:** Eine Sperrlinie verlängert jeden Bach 7 km hinter seine Quelle, damit keine Straße die Bachbrücke umfährt. Die **Furt liegt bachabwärts** (nicht bachaufwärts wie im Plan – die neuen Quellen liegen zu nah an der Hauptroute). Ergebnis: Blau Depot → Tanklager 8,4 km/17,2 min, ohne Bachbrücke 28,4 min (×1,65); Rot 6,4 km/13,1 min → 24,1 min (×1,83).
4. **Standorte** (66, Datei-Reihenfolge = Id-Reihenfolge): je Nation 8 Kettengebäude (Holzfäller/Sägewerk an der alten Erzminen-Fläche, Ölfeld/Raffinerie/Depot/Munitionsfabrik an der Raffinerie-Fläche, Flugzeugwerk an der Fabrik-Fläche, Institut 650 m westlich der Platzmitte), Platz-Lager an den M3-Stellen aus `AirfieldLayout` (Tanklager, Bunker, Hangar) plus Flak-Lager und Bauhof hinter den Hallen, 2 Splitterschutzwälle (`revetment`) an den Wagen-Stellplätzen (`vehicle_spawns`), 4 Flak-Stellungen als `flak_position` (2 Platz, 2 Industrie; die 2 weiteren entstehen über Bauplätze – der Typ `flak_slot` wird daher nicht benutzt), je 3 Bauplätze an Platz und Industrie, 5 Beobachtungsposten 2,5 km hinter dem Fluss, Bachbrücke und Furt. Flussbrücken: `river_bridge_north` gehört Blau, `river_bridge_south` Rot (näherer Flugplatz). `known_at_start` ist überall leer (PO-Antwort: nur grobe Richtung).
5. **Straßennetz** 923 Knoten, 110 km (Plan 60–80 km; mehr wegen der Anbindung von Flugzeugwerk, Holzfäller und beiden Flussbrücken). Posten haben keine Straße (Versorgung zu Fuß). Kantenfelder zusätzlich `ford_site` (Furt-Standort, für die Behelfsbrücke W3).
6. **Übersichtsbild** statt `tools/plot_roads.py`: `TERRAIN_PREVIEW=bild.png godot --headless --path . --script res://tools/build_terrain.gd -- --nur-karte` zeichnet Straßen (weiß/gelb), Brücken (rot), Furten (blau) und Standorte. `--nur-karte` plant nur neu (Höhen bleiben), der volle Lauf erzeugt das Gelände neu (≈ 2,5 min).

### W3 Bau
1. **Bautrupps sind Kolonnen der Art BUILD_CREW** (ein Lkw, Heimat Bauhof, sonst Depot): `BuildService.setup(economy, convoys, clock)` legt sie über `ConvoyService.create_crew()` an, gefahren wird mit `send_crew()`. Sie sind Bodenziele wie Kolonnen-Lkw; verloren → Auftrag zurück in die Warteschlange (Fortschritt bleibt, der andere Trupp darf ihn übernehmen), Ersatz nach 5 min am Bauhof (`replaced`).
2. **Bauholz** lädt der Trupp vor der Abfahrt aus dem Bauhof und verbaut es bei Arbeitsbeginn (`NationEconomy.consumed`). Fehlt es, bleibt der Auftrag `BLOCKED/no_timber` (eine Meldung `blocked`), der Trupp nimmt den nächsten machbaren Auftrag. Nachschub des Bauhofs ist Sache der Kolonnen (Depot → Bauhof).
3. **Arbeit nur am Ort:** Arbeitsbeginn erst, wenn der Trupp-Lkw ≤ 400 m vom Ziel steht (nächster Straßenknoten). Zeit = StructureDef-Minuten × 60 / Tempo / Forschung `build_crew.speed`; Behelf = 50 % von Zeit und Bauholz (`EconomyRules.makeshift_time_frac`). „Platzleitung vor Ort +25 %“ ist nicht umgesetzt (braucht die Figur-Position aus der Integration).
4. **Reparatur an einem inzwischen zerstörten Gebäude** wird automatisch zum Wiederaufbau. Ein Behelf an einem zerstörten Gebäude baut es behelfsmäßig wieder auf (volle HP, 60 % Leistung, nächster Treffer zerstört).
5. **Neubau** nur an freien `build_slot`-Standorten der eigenen Nation und nur für Typen mit `build_min > 0` (Flak-Stellung, Reservelager, Attrappe, Splitterschutzwall); ein Bauplatz kann nur einen offenen Auftrag haben. **Behelfsbrücke** (`MAKESHIFT_BRIDGE`, `site_id` = Furt) legt eine Structure `makeshift_bridge` am Furt-Standort an; die Furtkante fährt dann mit 15 statt 6 km/h (`ConvoyService.set_ford_bridge`), zerstört wieder mit 6 km/h (nie gesperrt).
6. **Notreparatur** (`ORDER_EMERGENCY_REPAIR`) zieht einen vorhandenen Auftrag für das Ziel an die Spitze bzw. legt dort Reparatur/Wiederaufbau an. Die 2 Befehlspunkte zieht Strang R ab.
7. **Unterstände (§9):** `Economy.shelter_mul(nation, pos)` liefert 0,2 in einem nicht zerstörten eigenen Splitterschutzwall (Grundfläche + 2 m), sonst 1. **Hook für I/A:** Tank- und Munitionswagen setzen damit beim Abstellen `GroundTarget.blast_mul`; die Wagen-Stellplätze (`AirfieldLayout.vehicle_spawns`) liegen schon in den Wällen (W5).

### W4 Forschung, Kriegskraft, Partie
1. **Knoten** (`economy/data/research/*.tres`, Reihenfolge `Research.NODE_IDS`): die fünf Tier-I-Knoten aus plan_m4 §6 (Wirkungen als `effects` mit `mul`/`add`: Raffinerie `output.aviation` ×1,25, Munitionsfabrik `output` ×1,25, `convoy.trucks` +1, `flak.dispersion` ×0,7, `build_crew.speed` ×1,25), Meilenstein `tier2` (180 FP, 3 der 5). Gewechselt wird verlustfrei (Fortschritt geht als Punkte zurück). Ungestört: Übergang Tier II nach 36,0 min (beide Nationen).
2. **Waffen-Upgrades als Platzhalter:** `weapon_127` (12,7 mm, 90 FP) und `weapon_20` (2 cm, 120 FP, braucht 12,7 mm) mit Wirkung `{target: &"aircraft_weapons", field: &"unlock", weapon}`; abfragbar über `Research.unlocked_weapons()`. Im Branch `schaden-1` gibt es noch keinen Upgrade-Haken – **Hook für I/Schadensmodell:** die Bewaffnung eines neu gestarteten Flugzeugs liest `Economy.nation(n).research.unlocked_weapons()`. Die Waffen-Knoten zählen nicht für den Meilenstein.
3. **Tier II:** `tier_reached` + dauerhaft `WarPower.TIER2_BONUS` (+15) + Funkmeldung `tier_reached` auf Kanal 0 an **jede** Nation (`RadioReports.post`, falls vorhanden).
4. **Kriegskraft** rechnet `Economy` im SimClock (Phase WAR_POWER, `WarPower.update`), Ereignis `war_power` nur bei Änderung des gerundeten Werts. Der Industrie-Anteil wirkt sofort (`output_mul`), der Lager-Anteil wird höchstens alle 5 s neu gerechnet (`stock_fill_cached`, Rechenzeit). Zerstörte Lager zählen nicht zum Füllstand. `WarPower.coarse_estimate()` liefert die grobe Feindschätzung (stark/mittel/schwach) für Strang R (PO-Antwort 2), aus dessen Intel-Wissen zu füttern.
5. **MatchDirector:** `setup(economy, clock)`; Schutzphase endet für eine Nation, sobald sie ein feindliches Bodenziel trifft (`damage_applied`, nicht bei Eigenbeschuss), für alle nach `protection_min`. Kapitulation nach `capitulation_min` unter 25 % des eigenen Höchstwerts → Sieger die stärkste andere Nation; Zeitlimit → höchste Kriegskraft (Gleichstand = keine).
6. **Balance-Skript** `tools/economy_sim.gd` (Logik `EconomySim`, Szenarien ruhig/raffinerie/kolonnen; 75 min in ≈ 2,5 s) mit einfachem Standardfahrplan, Verbrauch nach plan_m4 §6 und Umstellung der Munitionsfabrik. Stand der Prüfwerte: (a) **nicht erfüllt** – Platz-Lager bleiben meist im Band, das Depot läuft bei Flugbenzin, 2 cm und Bomben bis nahe 0 % (kleiner Startpuffer, Kolonnen ziehen ab) und Bauholz bis 100 % (ohne Bau-Verbrauch); 50-kg-Bomben fehlen ungestört gelegentlich (2–4 Stück/h). (b) teilweise – nach Zerstörung der Raffinerie steigt das Depot-Flugbenzin bis Minute 35 nicht mehr und bleibt um 2.000 l; Ersatz tankt der Platz im Skript nicht, weil der Fahrplan früh genug Flugbenzin bringt. (c)/(d) nicht als Test. Feinabstimmung gehört zur W-Balance nach R3 (SupplyBrain ersetzt den Skript-Fahrplan); die Werte liegen alle in .tres/`rules.tres`.
7. **Hooks für I:** `MatchDirector.setup(economy, clock)`, `BuildService.setup(...)`, Handler `CHOOSE_RESEARCH` über `Economy.register_handlers`.

## 10. Abweichungen und Notizen Strang A (Angriff & Welt)

### A1 Bordwaffen gegen Bodenziele
1. **Lkw-Brand und Munitions-Lkw** hatte Strang W schon im ConvoyService gebaut (§10 W2 Nr. 4); A1 prüft sie nur mit echten Geschossen (`tests/suites/weapons_m4/test_ground_attack.gd`: 7,92 mm stoppt einen Lkw mit 8 Treffern, 12,7 mm mit 3).
2. **Fässer-Brand** an Gebäuden: neuer Dienst `GroundFires` (`weapons/ground/ground_fires.gd`, `current`). Bordwaffen-Treffer auf `fuel_store` (8 %), `reserve_store` (5 %), `oil_field` (3 %) zünden über `SimRng.unit(&"drum_fire", Tick, Id, Treffer)`; ein Brand frisst 8 HP je SimClock-Schritt für 30 s (`DamageEvent.Kind.FIRE`). Den Lagerverlust rechnet weiter die Wirtschaft beim Zerstören. **Hook für I:** `GroundFires` unter Game anlegen, `setup(clock)` (Phase CONVOY, Id 900).
3. **Platzfahrzeuge als Bodenziel:** `VehicleTarget` (`weapons/ground/vehicle_target.gd`), Kind eines `GroundVehicle`: weiche Box, 80 HP, Brand 15 % je Bordwaffen-Treffer (Tankwagen voll / Munitionswagen beladen), Tankwagen brennt 20 s aus, Munitionswagen explodiert nach 8 s (`OrdnanceSystem.blast` mit 50 kg). Im Stand setzt er `blast_mul` aus `Economy.shelter_mul()` (0,2 im eigenen Wall). Wrack: Meta `wrecked` am Wagen, Ziel abgeschaltet. **Hook für I:** `VehicleTarget.attach(wagen)` für Tankwagen und Munitionswagen beim Aufbau des Bodenbetriebs; Bodenbetrieb/KI sollten `wrecked` beachten (Wagen nicht mehr benutzen).
4. **Treffer-Debug F3:** `HitDebug` verbindet zusätzlich `ProjectileSystem.ground_hit` (Eintrag „Lkw #Id“, Markierung am Weltpunkt, CSV-Zeile). Kleine Änderung in `ui/debug/hit_debug.gd` und `hit_debug_overlay.gd` (nicht im Eigentum eines Strangs).

### A2 Bomben
1. `OrdnanceSystem` ist fertig: Struct-of-Arrays (64 Plätze), Fall mit `Ballistics.advance` (k nach Abwurfhöhe), Aufschlag in der Reihenfolge Bodenziel-Box (Volltreffer, Fläche `structure`/`bridge`) → Wasser (Wasserspiegel) → Gelände, Zünder 0,5 s, Blindgänger bei `armed = false`. `fall_time()` rechnet mit derselben Integration (1.000 m: 14,5 s). `predict_impact()` für Zielhilfe und KI.
2. **Sprengabstand** = Abstand zum nächsten Punkt der Zielboxen (Volltreffer 0 m), nicht Mittelpunkt minus halber Radius.
3. **Flugzeuge** im Umkreis `aircraft_radius_m` (alle `ProjectileSystem.targets()` mit `DamageModel`) bekommen Schaden über `DamageModel.apply_damage_event` (gab es aus dem Schadensmodell Teil 1 schon) statt `apply_hit`: Nennschaden 3 je kg Bombe (höchstens 400), linear auf 0 am Radius, Zone nach Lage des Sprengpunkts. Die eigene Maschine trifft es immer, Verbündete nur mit `friendly_fire_damage`. Wegen des Zünders (0,5 s ≈ 50 m Flugweg) trifft es die eigene Maschine nur bei sehr tiefem Abwurf (Test: 12 m ja, 300 m nein).
4. **Wasser:** Bombe zündet am Wasserspiegel mit voller Wirkung (Brückenpfeiler); CrashFx zeigt die Fontäne (erkennt den Wasserspiegel selbst).
5. **Darstellung:** `OrdnanceFx` (legt `OrdnanceSystem._ready` selbst an, nur mit Bildschirm): fallende Bomben, Explosion/Krater über `CrashFx.impact` (Lebensdauer 25/40 s), hängt `StoresVisual` (Bomben und Träger an den Aufhängungen) an jedes Flugzeug mit Aufhängungen. Kein Hook nötig.

### A3 Jabo-Ausrüstung
1. **Flugleistung mit Außenlast weicht ab:** Mit den Vertragsdaten (`bomb250` 0,035 m², im Vertragstest `test_stores_mass_drag` festgeschrieben) misst das Flugmodell −16 km/h Höchstfahrt (300 m) und −15 % Steigen statt −25–40 km/h / −15–25 %. Für ≈ −30 km/h bräuchte die 250-kg-Last mit ETC-Träger ≈ 0,065 m² (2 × 50 kg ≈ 0,018 m² je Stück). **Frage an I/PO:** Vertragstest-Wert anheben (dann nur `bomb250.tres`/`bomb50.tres` ändern) oder Trägerwiderstand in `stores_drag_area()` einrechnen. Der Test `test_jabo_mass_drag` prüft bis dahin den Bereich der Vertragsdaten.
2. **Trägheit mit Außenlast:** `StoresState.stores_inertia()` (neu) liefert den Zuwachs je Achse. **Hook für I:** in `Aircraft._current_inertia()` addieren (aircraft.gd ist eingefroren).
3. **Abwurf nur in der Luft:** `StoresState.on_trigger` wirft am Boden nicht ab (Sicherung).
4. **Zielhilfe:** `BombSight` (`weapons/ordnance/bomb_sight.gd`, legt `OrdnanceFx` an): Arcade Ring an der vorhergesagten Aufschlagstelle mit Fallzeit, Realistisch nur feste Visiermarke 6° unter der Rumpfachse. Findet den Spieler über den Pilotensitz mit `PlayerController`.

### A4 Bomben laden
1. **`LoadOrdnanceJob`** echt (`ground_ops/jobs/load_ordnance_job.gd`): Schritte `rack` (Träger anbauen, nur ohne Träger) → `fetch` (Bombe aus dem Vorrat, `store.request`) → `hoist` (`StoresState.mount`) → `fuse` (nur Authentisch, überspringbar = Blindgänger). Abnehmen mit `unload = true` (Schritt `lower`, zurück in den Vorrat). 250 kg dauert ×1,5. Zeiten in `GroundRules` (neue Gruppe „Bomben“, in allen drei `ground_rules_*.tres` angehängt): Arbeitszeit 50 kg / 250 kg Einfach 6/9 s, Standard 31/39 s, Authentisch 64/77 s. Servicepunkt: Flügel an der Waffenklappe der Seite, Rumpf am Einstieg (Aufhängungen sind keine `points`-Marker).
2. **Munitionswagen trägt Bomben** (`BombLoading`, `weapons/ordnance/bomb_loading.gd`): 4 Plätze im vorhandenen `AmmoCart.store`, 50 kg belegt 1, 250 kg alle 4. Kein eigener Bombenwagen (kein Modell); der Wagen wird am Stellplatz (≤ 8 m von `dispatch.cart_pos`) aus dem Bunker nachgeladen, ohne eigene Ladezeit (`bomb_cart_load_s` ist vorbereitet).
3. **`OrdnancePlanner`** (`ai/ground/ordnance_planner.gd`, `current`): Handler `SET_LOADOUT` und `PREORDER` (`{aircraft_id, loadout[, gun]}`, Werkstatt), legt für abgestellte Maschinen die Jobs an (fehlende einhängen, falsche abnehmen); PREORDER erst nach der nächsten Landung. Quelle: Wagen mit Bomben, sonst `dispatch.store` (Bunker). Funk über `GroundCrewDispatch.report` (Kanal `ammo`): „… wird Jabo schwer ausgerüstet“, „Bomben an … eingehängt [– Zünder fehlt!]“. **Hook für I:** `OrdnancePlanner` unter Game anlegen, `register_handlers(RoleService)`.
4. **KI-Bodenpersonal:** `GroundCrewBrain` plant Wege für `LoadOrdnanceJob` (Bombe am Wagen/Bunker-Seite holen, an der Aufhängung arbeiten), Statuszeile „lädt Bomben / setzt Zünder / nimmt Bombe ab“, Aktivitätskanal `ammo`. Kleine Ergänzung in einer M3-Datei unter `ai/ground/`.
5. **Waffen-Upgrades:** `WeaponUpgrades` (`weapons/weapon_upgrades.gd`): `sync(economy)` überträgt `Research.unlocked_weapons()` (&"12.7mm" → `waffe_127`, &"20mm" → `waffe_20`) an `WeaponCatalog.unlock`, `best_wing_gun()`, `equip_best(aircraft)` (rüstet nur bei Wechsel um). MG FF/M (Minengeschoss) braucht einen eigenen Forschungsknoten und bleibt gesperrt. **Hook für I:** `SpawnManager` ruft beim (Neu-)Start `WeaponUpgrades.equip_best(a)`; die Werkstatt kann mit `SET_LOADOUT {gun}` gezielt umrüsten.

### A6 Darstellung der Welt und Flak
1. **`StructureVisual`/`StructureVisuals`** (`world/structures/`): je Gebäude ein Platzhalter aus der Grundfläche (oder `def.model_path`, sobald der Grafik-Agent liefert); Brücke als Deck mit Geländer und Pfeilern, zerstört mit Lücke. Beschädigt: grauer Rauch + Brand 60 s; zerstört: eingestürzt (flach, dunkel, Trümmer), schwarzer Rauch, Brand 120 s; Fässer-Brand aus `GroundFires`; Gerüst, solange ein Bauauftrag `WORKING` ist. Umschalten im selben Tick über `EconomyEvents.structure_state` (Abnahme 4 ≤ 3 s). Zustände sind auch headless prüfbar. **Hook für I:** `StructureVisuals` unter der Welt, `setup(economy)`.
2. **`ConvoyVisual`** (`economy/convoy/convoy_visual.gd`): Lkw-Modelle nur im 6-km-Umkreis der Kamera (`focus` für Tests), folgen der Sim-Position (weich nachgeführt), Brand = Flamme, verloren = dunkles Wrack (5 min). **Hook für I:** anlegen, `setup(ConvoyService)`.
3. **`RoadsVisual`** (`world/terrain/roads_visual.gd`): Straßen/Feldwege als Bänder auf dem Gelände aus `TerrainData.roads` (Brücken- und Furtkanten ausgenommen). **Hook für I:** `RoadsVisual.create(terrain_data.roads)` unter die Welt. `world/terrain/bridges.gd` (M3, Flussbrücken-Modelle) bleibt unverändert; Zustände der Bachbrücken zeigt `StructureVisual`.
4. **Flak 2 cm** (`weapons/flak/`): `FlakGun` je `flak_position` (`FlakBatteries.setup(economy)`, **Hook für I**), 280 Schuss/min, 900 m/s, 90 Schaden, Streuung 8 mrad × Forschung `flak.dispersion`, Erfassung 2 s, Feuerstöße 3 s / Pause 1,5 s, **Richtfehler je Feuerstoß 22 mrad** (neu: ohne ihn holte die Flak eine geradeaus fliegende Maschine in einem Anflug sicher herunter). Beschädigte Stellung halbe Kadenz, zerstörte schweigt. 600 Schuss am Geschütz, Nachladen aus dem Flak-Lager (`Goods.take`, Verbrauch). Zufall aus `SimRng`. Test über 4 Seeds: im Mittel 1,8 Treffer je Anflug, 4/4 überleben.

### A5 KI-Bodenangriff
1. **`AIPilotBrain.sortie`** (neues Feld, kleine Änderung an der Duell-KI-Datei: zwei Felder und ein Aufruf in `compute_intent` nach der Wahrnehmung). Ist es gesetzt, fliegt `GroundAttack` (`ai/brain/ground_attack.gd`) den Auftrag; Vorrang behalten Bodenschutz (GCAS), Feind am Heck und Rückzug – dann liefert `GroundAttack.tick()` false und die Kampf-KI fliegt wie bisher. Ohne Sortie ist das Verhalten unverändert.
2. **Sturzangriff** (STRIKE mit Bomben): Anflug 1.600 m über Ziel, Sturz ab 45° Sichtwinkel (ergibt ≈ 47° Bahnneigung), Bahnregler auf den Geschwindigkeitsvektor (Arcade-Knüppel = Drehrate, Schwerkraft-Vorsteuerung, großer Fehler über Auftriebsvektor), Vorhalt aus der Aufschlag-Vorhersage am geplanten Abwurfpunkt, Abwurf bei 600–800 m (sobald die Vorhersage ≤ 12 m trifft, spätestens 700 m), dann Abfangen und Tiefangriffe mit Bordwaffen auf dasselbe Ziel. Test 10 Seeds: 10/10 Raffinerie beschädigt, Ablage 0 m (Volltreffer), Abwurf 698–714 m.
3. **Tiefangriff** (CONVOY_HUNT, STRIKE ohne Bomben): Anflug 280 m, flacher Sturz 8–20° auf den nächsten Lkw der Kolonne (Position aus der Sim), Nasenregler mit Integrator, Feuer ab 900 m bei < 1,2° Zielfehler, Abfangen bei 260 m/90 m über Grund, Ablaufen 2,2 km und neuer Anflug (höchstens 6). Bodenschutz im Anflug mit 0,6 × Sicherheitsabstand. Test 10 Seeds: 8/10 Lkw gestoppt, tiefster Punkt 117 m, keine Abstürze.
4. **Begleitschutz/Abfangen/Streife:** ESCORT hält 350 m hinter/200 m über dem Schützling (Sortie mit `id == escort_of`), schließt erst auf gleicher Höhe auf; INTERCEPT/PATROL/RECON fliegen zu `target_pos` (Plot-Ort setzt der Planer) im Reiseflug (Gas 0,7); Feinde bekämpft der Brain. Sortie-Zustand wird gesetzt (EN_ROUTE → ATTACK → RETURN).
5. Die 10-Seed-Tests liegen in der Suite `slow` (≈ 52 s), in `fast` läuft je ein Seed (`test_ai_ground_attack_smoke`) und Begleitschutz/Abfangen.

**PO-Entscheidung 12.12.2026 zu §10 Strang A (1):** Außenlast realistisch: `bomb250` 0,065 m², `bomb50` 0,018 m² (≈ −30 km/h mit 250 kg). Vertragstest und `test_jabo_mass_drag` (−25–40 km/h) angepasst.

## 10. Abweichungen und Notizen Strang R (Wissen, Rollen, Oberfläche)

### R1 Aufklärung
1. **Startwissen** (PO 05.12.): `IntelService.seed_start()` legt je Nation einen **Gebietshinweis** je Feindnation an (`hints(n)`: Kreis um alle feindlichen Standorte + 3 km, Mitte aus `SimRng` um 15–35 % des Radius verschoben) – keine Standorte. Nur `known_at_start` (in den Kartendaten leer) meldet Standorte (Quelle START, ohne Zustand). Gilt für beide Nationen gleich.
2. **Sichtmeldung** je SimClock-Schritt für alle Flugzeuge über `observer_provider` (Standard `IntelService.aircraft_observers()`: Flugzeug-Knoten in absoluten Koordinaten `WorldOrigin.to_abs`, Höhe über Grund aus `WorldGround`). Das ist die einzige Stelle in `intel/`, die Knoten liest. Bodenziele ≤ 3 km × Sichtbarkeit (Raffinerie 1,3, Wald-Halt 0,3) bei ≤ 1.500 m über Grund; Füllstand nur bei Aufklärungsflug (Sortie `RECON_FLIGHT`, „Fotos“) oder Pilot ≤ 600 m über Grund und ≤ 1,5 km. Feindflugzeuge ≤ 5 km → Plot (Quelle PILOT_SIGHT, genaue Anzahl).
3. **Posten** = Standorte `post_slot` (kein Bodenziel, keine EntityId – nicht zerstörbar in M4). Erfassung im 5-s-Raster, Meldung 20–40 s später (gemessen 34–44 s inkl. Raster), Anzahl als Spanne, die die wahre Zahl enthält (Schätzung ×0,6–1,4, Spanne ×0,6…×1,5), Kurs auf 10°, Höhenband (tief < 1.000 m, mittel < 3.000 m), „kreist“ aus aufsummierter Kursänderung. Ein Verband innerhalb 3 km/90 s aktualisiert seinen Plot (gleiche Id). Plots verfallen nach 4 min.
4. **Kolonnenspur:** ein gesehener Lkw verrät Ziel- und Ladelager (Standort ohne Zustand, Quelle CONVOY_TRACE). Lkw-Meldungen verfallen nach 15 min (`Intel.forget`), Gebäude bleiben bekannt.
5. **Treffer frischen auf:** `damage_applied` mit Angreifer-Nation meldet dem Angreifer Ziel und Zustand (auch ein vorher unbekanntes Ziel).
6. `observe()` behält die Vertragssignatur (5 Parameter); `observe_ex(..., with_stock)` ist neu. `Plot` hat zusätzlich `owner_nation`, `first_s`, `from_array()`, `count_text()`.
7. **Feind-Kriegskraft grob:** `Knowledge.enemy_estimate(view, enemy, now)` (neu, `intel/knowledge.gd`) über `WarPower.coarse_estimate` aus den bekannten Feindgebäuden (unbekannter Zustand = intakt, gewichtet mit `war_power_weight` des erkannten Typs). `NationView.war_power` (eingefroren) bleibt für die eigene Zahl.
8. **Abdeckung:** 2-km-Raster je Nation „zuletzt aus der Luft gesehen“ (`cover_age`, `unexplored_points`, `Knowledge.next_search_point`) – Suchmuster für Aufklärungsflüge von Mensch (Lagebesprechung) und KI.
9. **Hook für I:** `IntelService` anlegen, `setup(economy, clock)` (Phase INTEL, Id 0), danach `seed_start(terrain_data)`.

### R2 Rollen
1. **`RoleDesk`** (`roles/role_desk.gd`, `current`) hält, was die eingefrorene `RoleService` nicht hat: Schwerpunkte (2, Verlegen 90 s gesperrt, nur bekannte Ziele oder Ort), Befehlspunkte (Start 2, +1/3 min, +1 je erfülltem Schwerpunkt, max. 5), Kopfgeld, Großangriff-Befehle (5 min, liest der Staffelplaner), Alarmstart- und Vektor-Wünsche (Signale `alarm_ordered`, `vector_ordered`, Funk Kanal 7), Lagebesprechung (`Briefing`, 3 Vorschläge alle 8–10 min), Dienstbilanz (`ServiceRecord` je Nation), Übergabezettel/Bericht nach der Landung (`begin_flight(peer, policy)` / `end_flight(peer)` → Zeilen aus dem Aktionsprotokoll).
2. **Notbehelf RoleService:** Befehlspunkte (Notreparatur, Sonderkonvoi) und Rückgängig brauchen einen Platz vor bzw. um die W-Handler. `RoleDesk.install()` liest dafür die privaten `RoleService._handlers` und meldet Hüllen an. **Reihenfolge:** erst `Economy/ConvoyService/BuildService.register_handlers`, dann `RoleDesk.create(parent, clock, rs)`. Die seq eines Befehls kommt aus `command_applied` (folgt direkt auf den Handler). Hook-Wunsch an I (M5): `RoleService.wrap_handler(kind, f)` und seq im Handler-Aufruf.
3. **Rückgängig (30 s):** nur derselbe Peer (KI = 0). Umgesetzt für SET/CLEAR_FOCUS, SET_MIN_STOCK, SET_STORE_PRIORITY, QUEUE_BUILD (solange nicht in Arbeit), REORDER_BUILD, CANCEL_BUILD (neuer Auftrag an alter Stelle), DISPATCH_CONVOY.
4. **Notbehelf ConvoyCancel:** `ConvoyService` hat kein `cancel`. `ConvoyCancel.cancel(cs, id)` ruft dessen private `_unload_into`/`_go_home`: Kolonne lädt am Ladelager zurück (Mengen-Erhalt, Test) bzw. kehrt leer heim; abgefahren = nicht rückgängig. Hook-Wunsch an W/I: `ConvoyService.cancel(id)`.
5. **PilotAssignment** (PO 05.12. Antwort 3): `decide(nation, peer, on_ground_ids)` → `new` (Hangar), sonst `take_over` (KI-Maschine, bevorzugt am Boden), sonst `ground_role` mit den freien Tisch-Rollen; `apply()` ruft `AircraftPool.take_over_from_ai`. **Hook für I:** SpawnManager fragt vor dem Spawn.
6. **RequestBus** unverändert (Frist → `ai_choice`). KI-geführte Rollen beantworten Anfragen in ihren Brains (R3), nicht im Bus.
7. RoleDesk läuft im SimClock Phase COMMANDS Id 10; **Hook für I:** `rs.drain` (Id 0) und `RequestBus.tick` (Id 1) dort anmelden.

### R4/R5 Planungstisch und Reiter
1. `PlanningTable.open_for()` legt eine `StrategyMap` (CanvasLayer 20, Zugang PLAN) an; ESC/B, „Schließen“ oder Weggehen (> 5 m) schließt. Den Eingabe-Kontext „Planungstisch“ (`InputBindings`, eingefroren) schaltet die Integration über `opened/closed` um. `show_map = false` für reine Logik-Tests.
2. `StrategyMap`: Zeichnung über `_draw` (Gelände-Relief fehlt noch – Hook-Wunsch an I: Höhenbild der Karte als Hintergrund), eigene Gebäude mit Ampel, Kolonnen mit Ankunft in Minuten, Feindbild verblasst über 30 min auf 30 %, Feindgebiet-Hinweis als Kreis, Plots (Kurs, grobe Anzahl, Höhenband, „kreist“), Schwerpunkt-Ringe. Maus: Rad zoomt um den Mauspunkt, rechte Taste zieht, linke wählt; Pad: linker Stick, LT/RT, LB/RB Reiter, A wählt, Y Übernehmen/Abgeben, B schließt. Kopfzeile: eigene Kriegskraft als Zahl und grobe Feindschätzung nur mit PLAN; Befehlspunkte im Reiter Einsatzleiter.
3. `RoleTabs.actions(map)` liefert die Befehle eines Reiters als Daten (Knöpfe in `fill()`), nur am Tisch und nur für den Rolleninhaber; sonst Hinweis „Die KI führt diese Rolle“. Lagerzahlen nur im Reiter Nachschub/Werkstatt (`StockView`). Werkstatt-Reiter zeigt Ausrüstung je Maschine im Einsatz (`AircraftPool.in_use`); `SET_LOADOUT` führt der `OrdnancePlanner` (Strang A) aus.
4. **Bauaufträge** gehen als `QUEUE_BUILD {order: {kind, target_id | site_id, def_id}}` – `RoleCommand.make` überschreibt den Schlüssel `kind` mit der Befehlsart.

### R3 Rollen-KIs und Staffelplaner
1. **NationAI = Summe der Rollen-KIs** für beide Nationen; jede liest nur `NationView`/`Knowledge` und handelt nur über `RoleService.submit(0, …)` (Reaktion 60–120 s). Anfragen an eine KI-geführte Rolle beantwortet deren Brain beim nächsten Entscheiden (`RequestBus.resolved` ist neu: Signal vor dem Entfernen).
2. **SupplyBrain** ersetzt den Fahrplan aus `EconomySim`: setzt einmal Mindestbestände = 80 % der Kapazität der Platz-Lager (Füllziel, Prüfwert d), fährt ab 60 % des Füllziels (sparsam 50 %, aggressiv 70 %), höchstens 2 Abfahrten je Entscheidung, je Kolonne frühestens alle 6 min, Ladung = `special_cargo` gekappt auf den Depotbestand; Munitionsfabrik wie im Skript; Plot ≤ 5 km an einer fahrenden Kolonne → Begleitschutz, ≤ 3 km → Wald-Halt, danach weiter.
3. **CommandBrain**: Forschung (schnellster Weg zu Stufe II), Schwerpunkt 1 auf `Briefing.best_target` (Gewicht ÷ (1 + bekannte Flak)), ohne Wissen Schwerpunkt 2 auf das nächste Suchgebiet, Großangriff ab 3 BP nach der Schutzphase, Notreparatur bei zerstörtem Schlüsselgebäude; nimmt Begleitschutz-/Aufklärungsanfragen an, wenn Maschinen frei sind. **FieldBrain**: Reparatur nach Gewicht (zerstörte Brücke: zusätzlich Behelfsbrücke an der nächsten Furt), Flak-Neubau am nächsten freien Bauplatz auf Wunsch des Staffelplaners, Alarmstart bei der zweiten Meldung eines Verbands ≤ 15 km vor einem Schlüsselgebäude (Sperre 5 min). **WorkshopBrain**: `SET_LOADOUT` für Maschinen geplanter Sorties. **ReconBrain**: Anfrage `recon_flight` an den Einsatzleiter, solange < 4 Feindgebäude bekannt oder alles älter als 20 min.
4. **SquadronPlanner**: Angriffe ab Schutzphasen-Ende alle 8–12 min (sparsam ×1,3, aggressiv ×0,8); ohne Ziel bzw. ohne Maschine Aufklärung und 1 min später erneut. Ziel: Großangriff > Schwerpunkt 1 > bestes bekanntes Ziel > bekannte Kolonne. 2–4 Maschinen (ab 3 eine als ESCORT), Sammeln 2–5 min (`raid_announced(nation, Typ, Sammelzeit)`). Maschinenbedarf steht in `want[sortie_id]` (Sortie ist eingefroren); Mindestreserve 2 über `AircraftPool.operational()`. Reaktion nach Treffer (Zustand ≠ intakt, Gewicht ≥ 1): Patrouille 15 min + `flak_wish` an die Platzleitung. Alarmstart → INTERCEPT auf den nächsten Plot, angenommener Begleitschutz → PATROL über der Kolonne. `aircraft_ids` setzt die Integration (Spawn); Zustandswechsel im Flug macht Strang A, der Planer setzt nur RALLY → EN_ROUTE → DONE nach Zeitfenster. **Hook für I:** je Nation `SquadronPlanner.new().setup(n).register(clock)` (BRAINS, Id 1) und `NationAI.create(n).register(clock)`.
5. **RoleSim** (`ai/roles/role_sim.gd`, erweitert `EconomySim` ohne dessen Datei zu ändern) + `tools/role_sim.gd [min] [szenario] [--ohne-fluege]`: Partie mit allen Rollen-KIs; ohne Flugbetrieb trifft ein Angriff sein bekanntes Ziel 5 min nach dem Sammeln mit 1.600 Schaden, ein Aufklärungsflug sieht 6 Suchpunkte. 75 min ≈ 2,5 s. Ergebnis 10 Seeds: Angriffsabstand Rot im Mittel 11,0 min (8,4–12,1), beide Nationen ≥ 6 Angriffe, Stufe II, je 10 Feindziele entdeckt (Test slow).
6. **Balance-Prüfwerte mit der Nachschub-KI** (Tempo Normal, ohne Flüge, Seed 1): **(a)** Platz-Bunker 7,92 mm und Flak-Lager jetzt im Band 25–90 %, keine Fehlmengen mehr (Skript: 2–4 Bomben 50 kg/h); weiter außerhalb: Depot (Umschlaglager, Flugbenzin 10–57 %, 2 cm 0–16 %, Bauholz bis 100 %), Tanklager-Flugbenzin Tiefpunkt 3–4 % (Raffinerie ≈ 1,1 × Verbrauch, Fahrzeit 17 min), Bunker-Bomben 50 kg 0–63 % (Fabrik „gemischt“ deckt Bomben nur auf Kosten der Gurte: Datenfrage an W). **(b)** nicht erfüllt: Depot-Flugbenzin liegt schon ab Minute 2 unter 2.000 l (Kolonnen laden dann anteilig Ersatz); nach Zerstörung der Raffinerie tankt der Platz in 75 min kein Ersatz, weil das Tanklager durch die Ersatz-Ladungen nicht leerläuft. **(c)** zwei verlorene Kolonnen: keine Fehlmengen, Bunker-Bomben 13–63 % (kein Prüfwert-Messpunkt „Teilbeladung“ vorhanden). **(d)** erfüllt für die Platz-Lager (max. 67–85 %), Depot-Bauholz läuft bis 100 % (kein Abnehmer genug). Test `test_balance_supply_ai` (slow) sichert Fehlmengen = 0, Bunker/Flak im Band, Platz-Lager ≤ 90 %. Weitere Feinabstimmung braucht W-Daten (Startpuffer Depot, Raffinerie-Leistung, Fabrik-Modi).

### R5 Ergänzung
1. **Vorschlagsleiste:** `StrategyMap.nation_ai` (setzt I) – der letzte Vorschlag der Rollen-KI steht als erster Knopf im Reiter („KI-Vorschlag: … – Grund“) und geht wie jeder Befehl über `submit`. Die KI schlägt nur vor, solange sie die Rolle zuletzt geführt hat (`NationAI.tick`, eingefroren, ruft Brains nur bei `ai_drives`); Hook-Wunsch an I/M5: Brains auch bei Mensch-Besetzung nur „denken“ lassen.

### R6 Funk und Partieende
1. **Funkgerät 1–8:** `RadioPanel` blättert ab mehr als 4 Kanälen seitenweise (Ziffern 1–4 je Seite, ←/→ bzw. LB/RB blättert in der Kanalwahl), damit die Zahlentasten 1–4 reichen (`InputBindings` eingefroren). Mit 4 Kanälen unverändert (M3-Tests grün). **Hook für I:** `RadioChannel.role_channels()` an die Kanäle hängen.
2. **`RadioRoleAdapter`** (`roles/radio_role_adapter.gd`): `attach(channels, nation, pilot_peer)` setzt die Empfänger der Kanäle 5–8 und `refresh()` den Bediener: Rolle von einem anderen Menschen am Tisch (nicht im Flug) → Anfrage (`RequestBus` &"radio", 60 s, Frist = abgelehnt), wird bei Annahme unter dessen Peer ausgeführt; sonst reicht der Adapter als KI ein (Peer 0). Argumente aus der Lage: Vektor → nächster Plot, Begleitschutz → erste fahrende Kolonne ohne Schutz, Lager auffüllen → `ORDER_SPECIAL_CONVOY` als Einsatzleiter (2 BP), Schwerpunkt → nächstes bekanntes Feindziel, Ausrüstung → nächste Stufe, Vorbestellung → Jabo schwer, „Lagebericht“ → Status des Einsatzleiters. Antworten der Rollen (RadioReports auf 5–8) erscheinen im Kanal-Log.
3. **RadioReports.attach()** (Hook für I) hört auf den Ereignisbus und meldet im selben SimClock-Schritt (Test: im selben Tick): Treffer an den Angreifer (Kanal 8, Name nur bei bekanntem Ziel, „Feind-Kriegskraft gesunken/deutlich gesunken“) und an den Getroffenen (Kanal 7), Reparatur fertig, Kolonnen (rollt/durch mit grobem Füllstand/angegriffen/verloren/Umweg, Kanal 6), Forschung (Kanal 8), Plots (Kanal 7: grobe Anzahl, Höhenband, Kurs als Himmelsrichtung, „kreist“), Anfragen. Texte ohne Ziffern außer Kolonnennummer und der Anzahl-Spanne eines Plots („2–4 Maschinen“).
4. **`RequestPrompt`** (`ui/combat/`): älteste offene Anfrage an den Piloten bzw. an seine Rollen mit „J annehmen · N ablehnen · K KI entscheidet“; `answer(choice)`. Tasten belegt I. **`FocusMarker`** (`ui/combat/`): Schwerpunkt-Ringe und Auftragsziel der eigenen Sortie (über `SquadronPlanner.of(n)` und `Sortie.aircraft_ids`), Beschriftung ohne Zahlen.
5. **`MatchEndScreen`** (`ui/match/`): `attach()` zeigt bei `match_ended` Sieger, Grund, Kriegskraft beider Nationen (am Ende offen), Dienstbilanz je Tisch-Rolle und Auszeichnungen (Stratege = Schwerpunkt erfüllt, Rückgrat = Lieferungen, Wiederaufbau = fertige Bauaufträge, Boxencrew = Umrüstungen); `time_text(now)` für die Partieuhr („Schutzphase · noch 19 min“, „Partie beendet“).
6. **Hooks für I (Zusammenfassung R):** `IntelService.setup + seed_start`, `RoleDesk.create` (nach W-Handlern), `rs.drain`/`RequestBus.tick` im SimClock, je Nation `NationAI.create(n).register(clock)` und `SquadronPlanner.new().setup(n).register(clock)`, `RadioReports.attach()`, `RadioRoleAdapter.attach()`, `PlanningTable` am Marker `table_use` (+ `nation_ai` an die Karte), `MatchEndScreen.attach()`, `RequestPrompt`/`FocusMarker` ins Flug-HUD, `PilotAssignment` im SpawnManager, `begin_flight/end_flight` in PlayerSession, Sortie-`aircraft_ids` beim Spawn der KI-Piloten.

## 11. Integration (Paket I, Branch m4-i)

1. **Anlege-Stelle:** `world/match/match_setup.gd` (`MatchSetup.create(game, terrain_data)` vor Szenario/Bodenbetrieb, `prepare_ops`/`attach_ops` je Platz, `start()` danach). Reihenfolge siehe Dateikopf; nur im Szenario „Partie“ (`Game.scenario_kind`, `--szenario=`). Luftkampf, Tutorial und Testwelt bleiben M3 (Tests laden `main.tscn` ohne Menü = Luftkampf).
2. **Hooks erledigt:** W1 Nr. 8 (Platz-Lager = Wirtschaftslager über `AirfieldOps.preset_depot/bunker` statt `bind_store` auf M3-Objekte – gleiche Wirkung, Startbestand aus den Daten), W2 Nr. 8, W3 Nr. 1/7, W4 Nr. 7, A1 Nr. 2/3, A3 Nr. 2 (`Aircraft._current_inertia` + `stores_inertia()`), A4 Nr. 3/5 (`WeaponUpgrades.equip_best` beim Start und nach jedem Neustart), A6 Nr. 1–4, R1 Nr. 9, R2 Nr. 2/4/5/7 (neu `RoleService.handler_of/wrap_handler`, `ConvoyService.cancel`), R3 Nr. 4, R5 Nr. 1, R6 Nr. 1–6.
3. **Sorties:** `SortieDispatcher` teilt Maschinen zu (Planer bleibt unverändert); KI-Maschinen warten abgestellt (`AirfieldPhases.launch_hold`), Bomben-Sorties bis 5 min aufs Laden. Zeitraffer (`MatchSetup.zeitraffer`) rechnet die Wirkung wie `RoleSim`.
4. **Kontingent:** jede Maschine in der Welt hält einen `claim` (auch abgestellt); Verlust → `lose` (`SpawnManager.lost_hook`), Neustart nur nach `claim` (`SpawnManager.spawn_gate`), Spieler: `PilotAssignment` (Übernahme nur einer abgestellten KI-Maschine, deren Körper entfällt).
5. **Eingabe:** `InputBindings.Context.PLAN` (Planungstisch, ohne eigene Aktionen), global `request_accept/decline/ai` (Y/N/U – J und K sind im Flug belegt), `map_view` (M / Pad X) zu Fuß und im Wagen. Vertragstest unverändert grün.
6. **Offen für M5/Nacharbeit:** Floating Origin (Sim-Positionen = Szenenkoordinaten, Standard aus), Funk im Flug (in M4.3 umgesetzt: Tab / L3, Kanäle 1–8; Anfragen weiter über Y/N/U), Brains nur „denken“ lassen bei Mensch-Besetzung (R5), Höhenbild als Kartenhintergrund (R4), Spieler wartet ohne Maschine im Wrack-Blick statt am Boden zu stehen, Platzleitung vor Ort +25 % (W3 Nr. 3), `AppShutdown` kennt `RoleDesk/GroundFires/OrdnancePlanner/StructureVisuals/MatchSetup.current` nicht (werden in `_exit_tree` geleert).

## 12. M4.2 Balance und Feinschliff (Branch m4-2)

### 12.1 Balance-Prüfwerte (a)–(d) mit der echten Nachschub-KI
Messung: `tools/balance_check.gd -- --seeds=1-5 --nation=0|1` (RoleSim ohne Flüge, Tempo Normal, Verbrauch nach plan_m4 §6, Auswertung `ai/roles/balance_probe.gd`), Test `economy/test_balance_m4_2.gd` (slow: Seeds 1–2, beide Nationen). Szenarien: **ruhig** 75 min ungestört; **raffinerie** Raffinerie zerstört bei 15 min (Wiederaufbau durch die Platzleitung-KI), die Kolonne zum Tanklager geht ab 17 min verloren; **kolonnen** zwei Kolonnen zum Munitionsbunker hintereinander verloren (ab 20 min). „Teilbeladung“ = Bunker < 4 Bomben 50 kg (keine zwei Jabo-Ladungen 2 × 50 kg) oder 7,92 mm < 25 %.

| Prüfwert | Ziel | Blau (Seeds 1–5) | Rot (Seeds 1–5) | Stand |
|---|---|---|---|---|
| (a) alle Lager ab min 15 im Band | 25–90 % | 0 Lager außerhalb (Depot, Tanklager, Bunker, Flak-Lager, Bauhof; alle Waren inkl. Ersatz und 250 kg) | 0 Lager außerhalb | erfüllt |
| (a) Bomben 50 kg am Platz | nie leer | Tiefpunkt 5–6 Stück | Tiefpunkt 6 Stück | erfüllt |
| (a) Fehlmengen am Platz | keine | keine | keine | erfüllt |
| (d) höchster Füllstand | ≤ 90 % | 81–88 % (Bunker 50 kg) | 84–88 % (Depot-Flugbenzin / Bunker) | erfüllt, Bauholz Depot ≤ 70 % |
| (b) Depot-Flugbenzin < 2.000 l | ≤ 10 min nach Zerstörung | 12–13 min | 12 min | knapp (die einzige freie Kolonne fährt zuerst Bauholz für den Wiederaufbau, die verlorene wird erst nach 10 min ersetzt) |
| (b) nächste Kolonne mit Ersatzanteil | ja | nach 14–17 min | nach 15–16 min | erfüllt |
| (b) Platz tankt Ersatz | 15–25 min nach Zerstörung | 17 min (1.400–1.800 l bis min 75) | 17 min (1.240–1.310 l) | erfüllt |
| (c) Teilbeladung nach 2 verlorenen Kolonnen | „eine Stunde lang“ | 17–27 min der Stunde danach, Bunker zeitweise ohne 50-kg-Bomben | 14–20 min | teilweise (die größeren Puffer aus (a) fangen den Rest ab) |

Leistungsverlust mit Ersatz: Test `test_avgas_reserve_refuels_ersatz` (Lager der Wirtschaft → RefuelJob → Tank 80 % Ersatz → Motorleistung ×0,90).

**Änderungen (nur Daten, Regeln und KI-Parameter):**
1. **Nachschub-KI** (`SupplyBrain`): schätzt den Verbrauch je Lager und Ware aus der beobachteten Abnahme (Lieferungen zählen nicht) und fährt, sobald der Bestand **bei Ankunft** (Bestand − Verbrauch × (Fahrzeit + 5 min)) unter 36 % der Kapazität fiele (sparsam 30 %, aggressiv 42 %; ohne Schätzung wie bisher 60/50/70 % des Füllziels). Ladung = Füllziel − erwarteter Ankunftsbestand (nie über 88 %), alle Waren eines Lagers in einer Fuhre, dringendste zuerst. Platz-Lager haben Vorrang (Treibstoff vor Munition vor Flak vor Bauholz), das Flugzeugwerk (15 km, 66 min Umlauf) bekommt nur eine Kolonne, wenn danach noch 2 frei sind. Erste Entscheidung plant schon mit den Füllzielen (vorher zählte die volle Kapazität und die erste Fuhre ging halb leer). Munitionsfabrik: „gemischt“ unter 45 % Bomben im Depot, „Gurte“ über 75 % oder unter 10 % Gurten (vorher blieb sie nach zwei Verlusten eine Stunde auf „Gurte“, es gab keine Bombe mehr). Füllziele auch für Ersatz und 250 kg (Ersatz lief im Tanklager auf 100 %).
2. **Regel `airfield_avgas_reserve_l` = 2.000 l** (`rules.tres`, `FuelSource.reserve_l`, nur Platz-Tanklager der Partie): unter der Reserve gibt der Tankwart Ersatz aus, solange welcher da ist (Flugbenzin bleibt für Alarmstarts). Ohne diese Regel wurde Ersatz erst bei leerem Flugbenzin getankt – mit Prüfwert (a) (Tanklager ≥ 25 %) also nie innerhalb von 25 min. M3-Lager unverändert (`reserve_l` 0).
3. **Kolonnen je Nation 3 → 4** (`rules.tres`): Umlauf Depot → Platz 34–38 min, Depot → Flugzeugwerk 66 min; mit 3 Kolonnen waren zeitweise alle unterwegs und das Tanklager fiel auf 3 %.
4. **Lager** (`*.tres`): Tanklager Flugbenzin 8.000 → 10.000 l (Start 5.000; eine Fuhre deckt ≈ 1 h), Depot Flugbenzin 16.000 → 8.000 l (Start 3.000 → 5.000; 25 % = 2.000 l = Ersatzschwelle, damit (a) und (b) zusammen gehen), Depot 7,92 mm 100.000 → 60.000, 2 cm 6.000 → 4.000, Bomben 50 kg 40 → 24 (Start 12 → 16), 250 kg 10 → 6 (es gibt keinen Verbraucher in der Sim und die Fabrik baut sie nur im Modus „schwer“), Bauholz 30 → 60 t (Start 10 → 20; Sägewerk 24 t/h, Werk braucht ≤ 12 t/h). Bunker Start 2 cm 3.000 → 4.500 und Bomben 8 → 10, Flak-Lager Start 1.500 → 2.000, Flugzeugwerk Eingang 8 → 12 t (eine volle Fuhre).
5. **Munitionsfabrik „gemischt“** 200 Schuss + 0,25 Bomben/min → 250 + 0,3: Mit den alten Werten war der Bedarf (300 Schuss + 0,2 Bomben/min) unerfüllbar (Bomben brauchen ≥ 80 % „gemischt“, Gurte ≤ 33 %); jetzt nach „Gurtfertigung“ (×1,25) knapp positiv.

### 12.2 Spielerlebnis Partie gegen Rot (Spieler-Stellvertreter)
Messung `world/match/player_events.gd` / `tools/player_events.gd`: echte Hauptszene, Szenario „Partie“, Spieler = Blau-Pilot ohne Tisch-Rolle (alle Rollen KI). Gezählt wird, was ihn erreicht: Meldungsfeld (`MatchSetup.feed_log`), Alarmstart, Anfragen. „Sinnvoll“ = Priorität ≥ 1 (Treffer, Angriff befohlen/erwartet, Alarm, Plot, Anfrage, Ziel entdeckt, erste Lagebesprechung, Ende der Schutzphase). Ziel recherche_m4_rollen P6: alle 2–4 min ein Ereignis.

| Lauf | erstes sinnvolles | sinnvolle | Median-Abstand | längste Pause | Leerlauf > 4 min |
|---|---|---|---|---|---|
| M4.1, Zeitraffer 75 min (Flüge abstrakt), Seed 1 | 19,2 min | 12 | 3,0 min | 19,2 min | 0–19, 20–37, 40–50, 50–59, 59–67, 68–75 |
| M4.2, Zeitraffer 75 min, Seeds 1/2/3 | 1,0 min | 36 / 28 / 29 | 0,8–1,2 min | 9,0–10,1 min | Schutzphase 2–10 und je ≈ 7 min zwischen zwei Angriffswellen |
| M4.1-Meldungen, echte Flüge 30 min (Physik, KI fliegt), Seed 1 | 1,0 min | 89 (davon 68 Plots) | 0,1 min | 4,9 min | 1–6 |
| M4.2, echte Flüge 30 min, Seed 1 | 1,0 min | 61 (27 Plots) | 0,2 min | 4,9 min → mit erster Lagebesprechung (2,4 min, Priorität 1) 3,6 min | keiner |

Befunde und Änderungen: (1) Ohne Flugbetrieb (Zeitraffer) fehlen Plots und Alarmstarts, daher die Lücken zwischen den Angriffswellen – in der echten Partie ist es nicht zu ruhig, im Gegenteil: ein kreisender Feindaufklärer erzeugte alle 10 s eine neue Zeile (Kurs ändert den Text). Jetzt höchstens eine Zeile je Verband und 2 min, außer er beginnt zu kreisen oder wird größer (`MatchSetup.PLOT_SAME_S`). (2) Neue Funkmeldungen: eigener Angriff befohlen mit Sammeln („freie Piloten können mitfliegen“, Kanal 8), Aufklärer startet (Richtung), Ziel entdeckt (Gebäude mit Namen), Horchdienst bemerkt das Sammeln eines Feindangriffs (75 %, Kanal 7), Schutzphase vorbei (Kanal 0), Lagebesprechung bereit (die erste mit Priorität 1), Posten ausgefallen, Kolonne birgt Kisten. Texte ohne Ziffern (außer Kolonnennummer). (3) KI-Takt unverändert (Angriffe alle 8–12 min je Nation): mit echten Flügen liegt die längste Pause bei 3,6 min, schnellerer Takt würde die Wirtschaft (Bomben) überziehen.

### 12.3 Kleinigkeiten und Notbehelfe
1. **Wald-Halt am Waldrand** (W2 Nr. 3): `ConvoyService.set_forest_mask(td)` (R-Kanal der Bodenmaske); ein Wald-Halt fährt bis zum nächsten Waldpunkt auf der Route (≤ 1,5 km, 50-m-Schritte, Meldung `seeking_cover`) und hält dort (Sichtbarkeit ×0,3); ohne Wald voraus hält die Kolonne sofort, aber nur halb versteckt (×0,6). Ohne Maske wie bisher.
2. **Kisten bergen** (W2 Nr. 4): eine eigene Kolonne, die ≤ 40 m an einem Wrack vorbeifährt, lädt die Kisten in freie Paletten (Mengen-Erhalt, `convoy_event salvaged`, Funk Kanal 6).
3. **Beobachtungsposten zerstörbar** (R1 Nr. 3): `IntelService.posts` – jeder `post_slot` ist ein weiches Bodenziel (Art CREW, 120 HP, Sichtbarkeit 0,5, `PostVisual` Sandsack-Stellung); außer Gefecht meldet er nichts (`manned_posts`), Funk „Beobachtungsposten ausgefallen“, nach 10 min neue Mannschaft. Der Angreifer erfährt ihn als Ziel „Beobachtungsposten“.
4. **Gelände-Relief der Strategiekarte** (R4 Nr. 2): `MapRelief` – Schummerung aus Nordwest über Höhenstufen, Wald dunkler, Wasser blau, 512², im WorkerThreadPool beim Partie-Aufbau (≈ 0,3 s), die Karte zeichnet es, sobald es fertig ist.
5. **KI-Vorschlag auf Knopfdruck bei menschlicher Rolle** (R5): Knopf „KI-Vorschlag erneuern“ im Reiter; `BrainPreview.refresh` lässt die Rollen-KI mit Marke „preview“ denken – ohne Anfragen zu beantworten/zu stellen und ohne ihr Gedächtnis zu ändern (NationAI/RoleBrain unverändert).
6. **Platzleitung vor Ort +25 %** (W3 Nr. 3): `BuildService.onsite_provider` + `EconomyRules.field_onsite_bonus/radius_m` (0,25 / 150 m); die Partie meldet den Spieler, wenn er die Platzleitung hält und zu Fuß oder im Wagen ist.
7. **AppShutdown** (§11 Nr. 6): `MatchSetup/StructureVisuals/RoleDesk/GroundFires/OrdnancePlanner.current`, Staffelplaner-Index und Kartenrelief werden jetzt auch in `release_statics()` geleert.
Offen bleiben (M5): Floating Origin für Sim-Positionen, Funk 5–8 im Flug, Spieler ohne Maschine im Wrack-Blick.

### 12.4 Einzelbild-Hänger beim Ein-/Aussteigen und F8
Diagnose `tests/diag/seat_switch_diag.gd [partie] [runden]` (Hauptthread, headless = ohne GPU): Der Sitzwechsel selbst kostet 1–2 ms. Das erste Aussteigen hatte ein Bild von 45–75 ms (Grundlast 15–17 ms im 2-Kern-Container): Ursache waren die HUD-Schriften, die erst beim ersten Messen in einer neuen Größe eingerichtet werden (17,6 ms für Inter 13 px; der Funk-Hinweis „nur auf Funk“ und das Statuspanel brauchen mehrere neue Größen auf einmal). Abhilfe: `HudFontWarmup` im Ladebildschirm (Bild 3, ≈ 40–50 ms hinter der Abdeckung), Zeilenumbruch des Hinweises linear und zwischengespeichert. Ergebnis erstes Aussteigen 71,6 → 19,4 ms, alle weiteren Wechsel ≤ 23 ms (= Grundlast). GPU-seitige Anteile (neue Kamera, Schatten) lassen sich headless nicht messen: der F8-Bericht markiert deshalb die 4 Bilder nach einem Sitzwechsel („Sitzwechsel (Aus-/Einsteigen)“) und die 3 Bilder um das F8-Speichern („F8-Bericht“, `FrameProbe.note_for`). F8: Bildschirmbild über `RenderingDevice.texture_get_data_async` ohne Warten auf die GPU (Rückfall OpenGL: blockierend), PNG und Telemetrie-CSV im WorkerThreadPool.

## 13. Gefechtsstand und Arbeitsplätze, Teil A (Branch gefechtsstand, `docs/arbeitsplaetze_konzept.md`)

Ergänzungen an eingefrorenen Dateien (nur angehängt, keine Signatur geändert; Vertragstests unverändert grün):
1. `RoleService.extra_human_roles` (Standard leer) und `human_roles()`: Die Partie hängt `RECON` an (Steckbrett);
   ohne Gefechtsstand bleibt `request_take(…, RECON)` = `NOT_ALLOWED` (Vertragstest).
2. `RoleCommand.PIN_TARGET` am Ende von `KINDS` (Funk-Code = letzter), erlaubt für `RECON` – Handler `ReconPins`.
3. `AppShutdown.release_statics()` leert `Council/ReconPins/Laufzettel.current` und den Material-Cache `HallProps._mats`.
4. Neue Dienste (Node, `current`, `to_array()`, Server-Prüfung): `Council` (COMMANDS Id 12, hüllt `ORDER_MAJOR_RAID`,
   `CHOOSE_RESEARCH`, `SET_FOCUS` nach `RoleDesk` ein), `ReconPins` (COMMANDS Id 13), `Laufzettel` (COMMANDS Id 14,
   hört `RequestBus.resolved`). Angelegt in `MatchSetup._services` über `Gefechtsstand.create_services` direkt nach
   `RoleDesk.create`.
5. Darstellung: `TableFigures.figures_for` und `StrategyMap.visible_entries` zeigen Feindziele nur gesteckt
   (`ReconPins`, ohne Dienst wie bisher); `NationView`/`Intel` unverändert.

## 14. Piloten-Karriere (Branch ki-mitspieler, `docs/piloten_karriere_plan.md`)

Ergänzung an einer eingefrorenen Datei (nur angehängt, keine Signatur geändert; Vertragstests unverändert grün):
1. `core/spotting.gd`: neue statische Funktion `pilot_mul(viewer)` und Faktor `× pilot_mul(viewer)` in `spot_range()`.
   Der Faktor ist die Fähigkeit „Beobachtung“ des Piloten (`PilotRecord.spot_range_mul()`, höchstens +12 %, Lobby
   „Fähigkeiten: aus“ = 1,0). Ohne Karriere-Piloten (kein `PilotRecord` mit Namen, `CareerRules.enabled = false`,
   M2/M3-Szenarien) ist er 1,0 – das bisherige Verhalten. Der Rang des Piloten wirkt nicht mehr auf die Sicht:
   `CareerService.board()` setzt `Aircraft.crew_level = 1`, damit `crew_level_mul` nicht doppelt zählt.
2. Nicht eingefroren, aber berührt: `vehicles/aircraft/pilot_g_tolerance.gd` (`tol_mul`), `vehicles/aircraft/damage/damage_model.gd`
   (`wound_mul`), `ground_ops/jobs/repair_job.gd` (Reparatur × Fähigkeit „Mechanik“), `ui/combat/knee_map.gd` (Koppelort),
   `economy/research/research.gd` (`NODE_IDS` + Fliegerschule, Sanitätswesen), `roles/radio_reports.gd` (Texte).

## 15. M4.11 Fehlerbehebung (Branch fix-ki-netz, `docs/pruefung_gesamt_31_12.md` S7)

Ergänzung an einer eingefrorenen Datei (nur angehängt, keine Signatur geändert):
1. `core/app_shutdown.gd`: `reset_session()` setzt zusätzlich `EntityIds.reset()` und `Aircraft._next_entity_id = 1`
   (Id-Räume für die nächste Partie derselben Sitzung). Dasselbe macht `Game._ready()` beim Partiestart. `aircraft.gd`
   und `entity_ids.gd` bleiben unverändert.
