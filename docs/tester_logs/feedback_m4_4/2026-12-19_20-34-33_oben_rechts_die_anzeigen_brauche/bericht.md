# Feedback Flugkern M4.4

- **Datum:** 2026-12-19 20:34:33
- **Version:** M4.4
- **Ordner:** feedback/2026-12-19_20-34-33_oben_rechts_die_anzeigen_brauche/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> oben rechts die anzeigen brauchen wir glaubich nicht

## Kontext

- **Kontext:** Zu Fuß
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:00:51 (ohne Pausen 0:00:24)
- **Wetter:** Wind aus Nordost, mäßig, böig (aus 053°, 4.8 m/s in 10 m, Stufe Normal, Seed 383042629, Trend +28 %)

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
- Atmosphäre/Schatten wirksam: Dunst auf 145 m: 2 km 11 %, 10 km 45 % (Godot-Nebel 6.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 302 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 98 fps
- Mittel der letzten 60 s: 77.9 fps
- Minimum der letzten 60 s: 0.1 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 6, die längsten:
  - 33.5 ms bei Spielzeit 0:04: F8-Bericht
  - 33.0 ms bei Spielzeit 0:23: Ursache nicht markiert
  - 29.8 ms bei Spielzeit 0:24: Ursache nicht markiert
  - 27.8 ms bei Spielzeit 0:04: Ursache nicht markiert
  - 27.2 ms bei Spielzeit 0:04: F8-Bericht
  Ursachen (alle 6 Spitzen): nicht markiert 3, F8-Bericht 2, Vegetation 1

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 11.18 ms (CPU-Renderzeit 1.40 ms)
- viel Himmel im Bild (≥ 60 %): 44.79 ms über 14 s
- wenig Himmel im Bild (≤ 25 %): – über 0 s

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
- Geschwindigkeit: IAS 11 km/h, TAS 12 km/h, über Grund 0 km/h, Steigen +0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll +0.0°, Kurs 180°, Anstellwinkel -179.0°, Schiebewinkel -149.3°
- g-Last: 0.98 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 79.0 °C, Kühlerklappe 25 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter an, Pumpe an, Zündung an, Gemisch reich
- Treibstoff: 180 von 360 l (50 %), links 90 l, rechts 90 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 0, Parkbremse aus, Räder am Boden 3
- Wind am Ort: aus 031°, 3.2 m/s waagerecht, +0.5 m/s senkrecht

## Zu Fuß

- Position: x -9072.0, y 142.5, z 9039.2 m (0.0 m über Grund)
- Geschwindigkeit: 0.0 km/h, Blickrichtung 359°
- Zustand: idle
- Trägt: nichts
- Wind am Ort: aus 059°, 4.8 m/s waagerecht, +0.1 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 4 (Jäger T1 "Falke"): 24742 m, Höhe 125 m, 13 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 24761 m, Höhe 125 m, 16 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 24781 m, Höhe 125 m, 14 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 24800 m, Höhe 125 m, 13 km/h, Phase Abgestellt, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 10 m
  - Mechaniker B: bereit, 25 m
  - FuelTruck0 (FuelTruck): 18 km/h, Fahrer KI, 34 m
  - Mechaniker A: unterwegs, Auftrag 2, 36 m
