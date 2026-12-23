# Feedback Flugkern M4.6

- **Datum:** 2026-12-23 15:21:51
- **Version:** M4.6
- **Ordner:** feedback/2026-12-23_15-21-51_mann_kann_nicht_mit_der_mit_den/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> mann kann nicht mit der mit den pfeiltasten navigieren rechts

## Kontext

- **Kontext:** Planungstisch
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:05:17 (ohne Pausen 0:02:53)
- **Wetter:** Wind aus Nordost, mäßig, böig (aus 046°, 4.6 m/s in 10 m, Stufe Normal, Seed 1419982491, Trend -6 %)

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
- Atmosphäre/Schatten wirksam: Dunst auf 144 m: 2 km 11 %, 10 km 45 % (Godot-Nebel 6.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 302 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 134 fps
- Mittel der letzten 60 s: 130.3 fps
- Minimum der letzten 60 s: 37.8 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 10, die längsten:
  - 26.4 ms bei Spielzeit 2:28: Ursache nicht markiert
  - 23.1 ms bei Spielzeit 2:30: Ursache nicht markiert
  - 22.7 ms bei Spielzeit 2:27: Ursache nicht markiert
  - 22.0 ms bei Spielzeit 2:26: Ursache nicht markiert
  - 21.7 ms bei Spielzeit 2:29: Ursache nicht markiert
  Ursachen (alle 10 Spitzen): nicht markiert 10

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 6.35 ms (CPU-Renderzeit 1.12 ms)
- viel Himmel im Bild (≥ 60 %): 85.52 ms über 11 s
- wenig Himmel im Bild (≤ 25 %): 6.20 ms über 118 s
- geschätzte Himmelskosten (Differenz): +79.32 ms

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
- Geschwindigkeit: IAS 12 km/h, TAS 12 km/h, über Grund 0 km/h, Steigen -0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll +0.0°, Kurs 178°, Anstellwinkel -167.9°, Schiebewinkel -134.1°
- g-Last: 0.94 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 73.3 °C, Kühlerklappe 25 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter aus, Pumpe aus, Zündung aus, Gemisch reich
- Treibstoff: 178 von 360 l (50 %), links 89 l, rechts 89 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 0, Parkbremse an, Räder am Boden 3
- Wind am Ort: aus 043°, 3.3 m/s waagerecht, +0.0 m/s senkrecht

## Zu Fuß

- Position: x -9105.0, y 142.5, z 9007.3 m (0.0 m über Grund)
- Geschwindigkeit: 0.0 km/h, Blickrichtung 074°
- Zustand: idle
- Trägt: nichts
- Blickziel: workplace_bereitschaft an Arbeitsplatz_bereitschaft (Workplace)
- Aktion: Bereitschaft – Einsatztafel
- Wind am Ort: aus 050°, 4.1 m/s waagerecht, -0.1 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 4 (Jäger T1 "Falke"): 24744 m, Höhe 125 m, 12 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 24764 m, Höhe 125 m, 12 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 24783 m, Höhe 125 m, 11 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 24821 m, Höhe 126 m, 120 km/h, Phase Start, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 45 m
  - FuelTruck0 (FuelTruck): 0 km/h, Fahrer keiner, 53 m
  - Mechaniker A: bereit, 58 m
  - Mechaniker B: bereit, 61 m
