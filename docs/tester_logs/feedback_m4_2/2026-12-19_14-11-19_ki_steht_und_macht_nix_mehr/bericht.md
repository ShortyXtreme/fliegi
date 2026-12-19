# Feedback Flugkern M4.2

- **Datum:** 2026-12-19 14:11:19
- **Version:** M4.2
- **Ordner:** feedback/2026-12-19_14-11-19_ki_steht_und_macht_nix_mehr/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe nein

## Text des Testers

> ki steht und macht nix mehr

## Kontext

- **Kontext:** Zu Fuß
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:20:45 (ohne Pausen 0:20:04)
- **Wetter:** Wind aus Nord, mäßig, böig (aus 358°, 4.9 m/s in 10 m, Stufe Normal, Seed 3902259022, Trend -1 %, Front bei 98 min (+30°, ×1.22))

## Einstellungen

- Anzeigemodus: Vollbild
- Fenstergröße: 1920x1080
- V-Sync: An
- Realismus Flug: Realistisch
- Realismus Bodenbetrieb: Standard
- KI-Stufe: Rekrut
- Radar (Kreiskarte): Immer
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
- Atmosphäre/Schatten wirksam: Dunst auf 145 m: 2 km 11 %, 10 km 45 % (Godot-Nebel 6.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 306 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 80 fps
- Mittel der letzten 60 s: 89.0 fps
- Minimum der letzten 60 s: 26.7 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 3, die längsten:
  - 37.5 ms bei Spielzeit 19:29: F8-Bericht
  - 31.2 ms bei Spielzeit 20:04: Ursache nicht markiert
  - 24.5 ms bei Spielzeit 19:46: Sitzwechsel (Aussteigen)

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 9.35 ms (CPU-Renderzeit 1.43 ms)
- viel Himmel im Bild (≥ 60 %): 7.11 ms über 381 s
- wenig Himmel im Bild (≤ 25 %): 9.08 ms über 270 s
- geschätzte Himmelskosten (Differenz): -1.97 ms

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
- Position: x -9062.0, y 144.1, z 8990.0 m
- Höhe: 144 m über NN, 1.7 m über Grund, am Boden
- Geschwindigkeit: IAS 15 km/h, TAS 15 km/h, über Grund 0 km/h, Steigen -0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll -0.0°, Kurs 180°, Anstellwinkel -173.5°, Schiebewinkel +163.0°
- g-Last: 0.94 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 69.0 °C, Kühlerklappe 25 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter aus, Pumpe aus, Zündung aus, Gemisch reich
- Treibstoff: 52 von 360 l (15 %), links 26 l, rechts 26 l
- Munition: MG 500 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 0, Parkbremse an, Räder am Boden 3
- Wind am Ort: aus 343°, 4.1 m/s waagerecht, +0.4 m/s senkrecht

## Zu Fuß

- Position: x -9055.7, y 142.5, z 8989.7 m (0.0 m über Grund)
- Geschwindigkeit: 0.0 km/h, Blickrichtung 168°
- Zustand: idle
- Trägt: nichts
- Wind am Ort: aus 342°, 4.2 m/s waagerecht, +0.4 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 1 (Jäger T1 "Falke"): 9022 m, Höhe 873 m, 409 km/h, Phase Kampf · Anflug, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 20644 m, Höhe 424 m, 270 km/h, Phase Rückflug, Zelle 25 %
  - Rot 4 (Jäger T1 "Falke"): 23860 m, Höhe 233 m, 167 km/h, Phase Platzrunde, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 25030 m, Höhe 150 m, 195 km/h, Phase Start, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - Mechaniker B: bereit, 5 m
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 16 m
  - Mechaniker A: arbeitet, Auftrag 28, 29 m
  - FuelTruck0 (FuelTruck): 0 km/h, Fahrer keiner, 127 m
