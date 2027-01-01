# Feedback Flugkern M4.10

- **Datum:** 2026-12-28 13:16:36
- **Version:** M4.10
- **Ordner:** feedback/2026-12-28_13-16-36_mappe_zu_trotzdem_sieht_man_dei/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> mappe zu trotzdem sieht man dei reiter noch

## Kontext

- **Kontext:** Planungstisch
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:06:41 (ohne Pausen 0:06:08)
- **Wetter:** Wind aus Nordwest, mäßig (aus 333°, 3.5 m/s in 10 m, Stufe Normal, Seed 2316199234, Trend -29 %)

## Einstellungen

- Anzeigemodus: Vollbild
- Fenstergröße: 1920x1080
- V-Sync: An
- Realismus Flug: Realistisch
- Realismus Bodenbetrieb: Standard
- KI-Stufe: Rekrut
- Radar (Kreiskarte, nur Arcade): Immer
- Kniekarte: eigene Position (nur Arcade): Aus
- Planungstisch: 3D-Kartentisch
- Drastische Darstellung: An
- Maus-Empfindlichkeit: 100 %
- Lautstärke Gesamt: 50 %
- Lautstärke Motor: 40 %
- Lautstärke Waffen: 40 %
- Lautstärke Umgebung: 40 %
- Lautstärke Menü/UI: 30 %
- Kamera-Rütteln: Aus
- Controller-Vibration: Leicht
- Hilfsmarkierungen: Aus
- Bodenpersonal (eigene Maschine): Nur auf Funk
- Funk-Klang: An
- Alarmton: Glocke
- Grafik-Voreinstellung: Benutzerdefiniert
- Kantenglättung: FSR2 nativ (100 %)
- Umgebungsverdeckung: Hoch
- Leuchten (Glow): An
- Schatten: Mittel
- Texturqualität: Hoch
- Vegetation: Hoch
- Wolken: Volumetrisch (Test)
- Wind: Normal
- g-Effekte (Grauschleier/Blackout): An
- Grafik wirksam: AA fsr2 (Skalierung 100 %), SSAO hoch, Glow an, Schatten mittel, Wolken volumetrisch, Renderer forward_plus
- Atmosphäre/Schatten wirksam: Dunst auf 145 m: 2 km 11 %, 10 km 45 % (Godot-Nebel 6.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 307 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 117 fps
- Mittel der letzten 60 s: 92.1 fps
- Minimum der letzten 60 s: 7.0 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 26, die längsten:
  - 142.1 ms bei Spielzeit 5:56: Shader-Kompilierung ×5
  - 34.7 ms bei Spielzeit 6:01: Ursache nicht markiert
  - 31.9 ms bei Spielzeit 5:42: Ursache nicht markiert
  - 31.7 ms bei Spielzeit 5:42: F8-Bericht
  - 27.4 ms bei Spielzeit 5:23: Ursache nicht markiert
  Ursachen (alle 26 Spitzen): nicht markiert 23, Shader-Kompilierung 1, F8-Bericht 1, Vegetation 1

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 7.21 ms (CPU-Renderzeit 1.44 ms)
- viel Himmel im Bild (≥ 60 %): 6.48 ms über 92 s
- wenig Himmel im Bild (≤ 25 %): 8.02 ms über 111 s
- geschätzte Himmelskosten (Differenz): -1.54 ms

## Hardware

- Betriebssystem: Windows 10.0.22631 (x86_64)
- Grafikkarte: NVIDIA GeForce RTX 3070 (NVIDIA)
- Treiber: NVIDIA 32.0.16.1664, API 1.4.351, Renderer forward_plus
- Anzeige-Server: Windows, Grafik-Treiber vulkan
- CPU: Intel(R) Core(TM) i7-10700 CPU @ 2.90GHz, 16 Kerne
- Arbeitsspeicher: 34.2 GB (frei 36.5 GB), Spiel belegt 0 MB
- Auflösung: Bildschirm 1920x1080, Fenster 1920x1080, Bild 1920x1080
- Godot: 4.7.2-stable (official)

## Spielerflugzeug

- Typ: Jäger T1 "Falke"
- Position: x -9096.6, y 144.1, z 9004.4 m
- Höhe: 144 m über NN, 1.7 m über Grund, am Boden
- Geschwindigkeit: IAS 11 km/h, TAS 11 km/h, über Grund 0 km/h, Steigen +0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll +0.0°, Kurs 089°, Anstellwinkel -150.6°, Schiebewinkel -106.4°
- g-Last: 0.98 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 83.7 °C, Kühlerklappe 53 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter aus, Pumpe aus, Zündung aus, Gemisch reich
- Treibstoff: 54 von 360 l (15 %), links 27 l, rechts 27 l
- Munition: MG 0 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 0, Parkbremse aus, Räder am Boden 3
- Wind am Ort: aus 342°, 2.9 m/s waagerecht, -0.3 m/s senkrecht

## Zu Fuß

- Position: x -9118.1, y 142.5, z 9009.8 m (0.0 m über Grund)
- Geschwindigkeit: 0.0 km/h, Blickrichtung 092°
- Zustand: idle
- Trägt: nichts
- Blickziel: table_use an Lagetisch (PlanningTable)
- Aktion: Planungstisch
- Wind am Ort: aus 341°, 3.3 m/s waagerecht, +0.1 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 1 (Jäger T1 "Falke"): 24761 m, Höhe 125 m, 10 km/h, Phase Rollen, Zelle 100 %
  - Rot 4 (Jäger T1 "Falke"): 24763 m, Höhe 125 m, 8 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 24811 m, Höhe 125 m, 9 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 24844 m, Höhe 125 m, 9 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 52 m
  - Mechaniker A: bereit, 63 m
  - Mechaniker B: bereit, 64 m
  - FuelTruck0 (FuelTruck): 0 km/h, Fahrer keiner, 74 m

## Ton

- Aktive Stimmen: 0
- Zuletzt gespielt: enter (vor 43 s), touchdown (vor 50 s), gear (vor 50 s), flaps (vor 74 s), flaps (vor 75 s), gear (vor 82 s), flaps (vor 96 s), engine_catch (vor 149 s)
- Am häufigsten: enter ×10, switch ×5, hatch ×3, starter_whine ×3, engine_catch ×3, flaps ×3

## Bodenaufträge

- Auftrag 1 refuel an Rot 1: Schritt „detach“, Rot-Mechaniker 1 (CrewCharacter), wartet: wartet: Propeller läuft
- Auftrag 4 refuel an Blau 2: Schritt „bring“, frei
