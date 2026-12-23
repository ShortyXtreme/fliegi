# Feedback Flugkern M4.6

- **Datum:** 2026-12-23 15:16:54
- **Version:** M4.6
- **Ordner:** feedback/2026-12-23_15-16-54_kamera_kann_in_den_boden/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> kamera kann in den boden

## Kontext

- **Kontext:** Flug
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:00:25 (ohne Pausen 0:00:12)
- **Wetter:** Wind aus Nordost, mäßig, böig (aus 045°, 4.5 m/s in 10 m, Stufe Normal, Seed 1419982491, Trend -6 %)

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
- Atmosphäre/Schatten wirksam: Dunst auf 137 m: 2 km 11 %, 10 km 45 % (Godot-Nebel 6.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 302 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 80 fps
- Mittel der letzten 60 s: 66.1 fps
- Minimum der letzten 60 s: 0.1 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 3, die längsten:
  - 42.4 ms bei Spielzeit 0:12: Ursache nicht markiert
  - 37.7 ms bei Spielzeit 0:12: Ursache nicht markiert
  - 29.6 ms bei Spielzeit 0:04: Shader-Kompilierung ×4

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 25.56 ms (CPU-Renderzeit 2.46 ms)
- viel Himmel im Bild (≥ 60 %): 100.47 ms über 7 s
- wenig Himmel im Bild (≤ 25 %): 9.98 ms über 4 s
- geschätzte Himmelskosten (Differenz): +90.49 ms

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
- Position: x -9062.0, y 144.1, z 9046.0 m
- Höhe: 144 m über NN, 1.7 m über Grund, am Boden
- Geschwindigkeit: IAS 10 km/h, TAS 10 km/h, über Grund 0 km/h, Steigen -0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll +0.0°, Kurs 180°, Anstellwinkel -164.9°, Schiebewinkel -139.1°
- g-Last: 0.94 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 79.5 °C, Kühlerklappe 25 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter aus, Pumpe aus, Zündung aus, Gemisch reich
- Treibstoff: 180 von 360 l (50 %), links 90 l, rechts 90 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 0, Parkbremse an, Räder am Boden 3
- Wind am Ort: aus 040°, 2.9 m/s waagerecht, -0.1 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 4 (Jäger T1 "Falke"): 24740 m, Höhe 125 m, 15 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 24759 m, Höhe 125 m, 11 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 24778 m, Höhe 125 m, 11 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 24797 m, Höhe 125 m, 12 km/h, Phase Abgestellt, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - FuelTruck0 (FuelTruck): 23 km/h, Fahrer KI, 16 m
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 18 m
  - Mechaniker B: bereit, 24 m
  - Mechaniker A: unterwegs, Auftrag 2, 34 m
