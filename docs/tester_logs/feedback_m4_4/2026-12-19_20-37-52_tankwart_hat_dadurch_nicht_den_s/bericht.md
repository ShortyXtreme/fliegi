# Feedback Flugkern M4.4

- **Datum:** 2026-12-19 20:37:52
- **Version:** M4.4
- **Ordner:** feedback/2026-12-19_20-37-52_tankwart_hat_dadurch_nicht_den_s/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> tankwart hat dadurch nicht den schlauch abgeschlossen und andere wart fährt weg

## Kontext

- **Kontext:** Flug
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:04:03 (ohne Pausen 0:03:04)
- **Wetter:** Wind aus Nordost, mäßig, böig (aus 057°, 4.8 m/s in 10 m, Stufe Normal, Seed 383042629, Trend +28 %)

## Einstellungen

- Anzeigemodus: Vollbild
- Fenstergröße: 1920x1080
- V-Sync: An
- Realismus Flug: Realistisch
- Realismus Bodenbetrieb: Standard
- KI-Stufe: Rekrut
- Radar (Kreiskarte, nur Arcade): Immer
- Kniekarte: eigene Position (nur Arcade): Aus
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
- Atmosphäre/Schatten wirksam: Dunst auf 153 m: 2 km 11 %, 10 km 45 % (Godot-Nebel 6.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 302 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 88 fps
- Mittel der letzten 60 s: 89.6 fps
- Minimum der letzten 60 s: 26.2 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 8, die längsten:
  - 38.2 ms bei Spielzeit 2:42: F8-Bericht
  - 27.7 ms bei Spielzeit 3:04: Ursache nicht markiert
  - 27.7 ms bei Spielzeit 3:04: Ursache nicht markiert
  - 27.4 ms bei Spielzeit 2:54: Ursache nicht markiert
  - 27.3 ms bei Spielzeit 3:04: Ursache nicht markiert
  Ursachen (alle 8 Spitzen): nicht markiert 7, F8-Bericht 1

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 9.55 ms (CPU-Renderzeit 1.83 ms)
- viel Himmel im Bild (≥ 60 %): 26.51 ms über 28 s
- wenig Himmel im Bild (≤ 25 %): 9.57 ms über 111 s
- geschätzte Himmelskosten (Differenz): +16.94 ms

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
- Geschwindigkeit: IAS 15 km/h, TAS 15 km/h, über Grund 0 km/h, Steigen +0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll +0.0°, Kurs 176°, Anstellwinkel -171.8°, Schiebewinkel -116.5°
- g-Last: 0.98 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 72.9 °C, Kühlerklappe 25 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter an, Pumpe an, Zündung an, Gemisch reich
- Treibstoff: 178 von 360 l (49 %), links 89 l, rechts 89 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 1, Parkbremse aus, Räder am Boden 3
- Wind am Ort: aus 059°, 4.1 m/s waagerecht, +0.1 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 4 (Jäger T1 "Falke"): 24740 m, Höhe 125 m, 16 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 24759 m, Höhe 125 m, 18 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 24778 m, Höhe 125 m, 11 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 25163 m, Höhe 156 m, 197 km/h, Phase Start, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 18 m
  - Mechaniker A: bereit, 22 m
  - Mechaniker B: unterwegs, Auftrag 1, 27 m
  - FuelTruck0 (FuelTruck): 6 km/h, Fahrer KI, 43 m
