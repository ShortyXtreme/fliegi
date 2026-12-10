# Flugzeug-Spiel – Technische Architektur (Entwurf v1, 31.10.2026)

(Kopie aus dem claude.ai-Projekt, damit Agenten sie im Repo lesen können.)

Engine: Godot 4.7, GDScript, Jolt-Physik. Szenen möglichst im Code bauen, Daten in .tres.

## Netzwerk
- Listen-Server (ein Spieler hostet); Transport hinter `NetBootstrap`: ENet für Tests, GodotSteam SteamMultiplayerPeer für Release. Dedicated Server optional später (nur über ENet).
- Flugzeuge: Besitzer des Pilotensitzes simuliert Physik, sendet Snapshots 20–30 Hz; andere interpolieren (~100 ms) + Dead Reckoning. KI-Flugzeuge simuliert der Server.
- Waffen: nur Feuer-Ereignisse übers Netz, deterministische Ballistik lokal; Schütze meldet Treffer, Server prüft und vergibt Schaden. Bomben/Raketen als Server-Objekte.
- Bodenobjekte: immer Server-Autorität, Clients senden Anfragen per RPC.
- Physik 60 Hz mit physics_interpolation.

## Sitz-/Crew-System: Controller → Intent → Seat
- `Seat` + `SeatDef` (Rolle: PILOT, GUNNER_TAIL, BOMBARDIER …), liest pro Tick einen Intent (`PilotIntent`, `GunnerIntent`).
- `PlayerController` und `AIController` erzeugen denselben Intent → Sitz weiß nicht, ob Mensch oder KI.
- `CrewManager` (Server) vergibt Sitze; freie Sitze sofort KI, Spieler verdrängt KI.
- Gleiches System für Bodenfahrzeuge (Tankwagen, Bombenwagen).

## Bodenbetrieb
- Komponenten: `FuelSystem` (wirkt auf Masse/Schwerpunkt), `AmmoStore`, `Hardpoint`/`BombRack`, `CargoHold`; Sync nur bei Änderung.
- `Interactable` + serverseitige `Job`-Zustandsmaschinen (z. B. `RefuelJob` mit Durchflussrate).
- Tragbare Objekte gehören dem Server, hängen beim Tragen am Charakter.
- Start nur möglich, wenn Treibstoff/Bewaffnung tatsächlich geladen.

## Ordnerstruktur
core/, net/, control/ (+intents/), vehicles/ (aircraft/, ground/), weapons/, ground_ops/ (jobs/), characters/, ai/, world/, ui/, tests/

## Meilensteine (ursprünglicher Entwurf)
1. Flugkern (Einzelspieler, Intents lokal)
2. Waffen + Schaden + KI-Gegner → erster spielbarer Kern
3. Netz-Grundgerüst (ENet, Snapshots, Treffer-Prüfung, Multi-Instanz-Tests)
4. Sitz-System + Bomber-Crew, KI↔Spieler-Übergabe
5. Bodenbetrieb (Charakter, Tankwagen, Laden)
6. Steam (Lobbys, Einladungen)
7. Optional Dedicated Server, mehr Inhalte

Regel ab M1: Eingaben immer über Intents, Zustandsänderungen immer serverseitig (offline = Peer 1).

## Top-Risiken
1. Physik-Autoritätsübergabe beim Sitzwechsel (Jolt nicht deterministisch) → Blending, Übergabe an Tick-Grenzen
2. Präzision großer Welten → Floating Origin (bevorzugt, da Double-Precision-Build GodotSteam erschwert)
3. Schummeln durch Client-Physik → für Koop ok, PvP braucht mehr Prüfung
4. Steam-Einschränkungen (kein Host-Wechsel, Versionen müssen passen)
5. Entwicklung ohne Editor → headless-Tests, Logs, Debug-Overlay, Tester-Feedback mit Screenshots
