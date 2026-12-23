# Feedback Flugkern M4.6

- **Datum:** 2026-12-23 15:22:32
- **Version:** M4.6
- **Ordner:** feedback/2026-12-23_15-22-32_fertig_getankt_die_ki_aber_faehr/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> fertig getankt die ki aber fährt nicht zurück

## Kontext

- **Kontext:** Zu Fuß
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:06:07 (ohne Pausen 0:03:20)
- **Wetter:** Wind aus Nordost, mäßig, böig (aus 047°, 4.6 m/s in 10 m, Stufe Normal, Seed 1419982491, Trend -6 %)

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
- Atmosphäre/Schatten wirksam: Dunst auf 146 m: 2 km 11 %, 10 km 45 % (Godot-Nebel 6.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 302 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 79 fps
- Mittel der letzten 60 s: 120.7 fps
- Minimum der letzten 60 s: 33.0 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 6, die längsten:
  - 30.3 ms bei Spielzeit 2:57: F8-Bericht
  - 24.7 ms bei Spielzeit 3:10: Ursache nicht markiert
  - 22.9 ms bei Spielzeit 2:57: Ursache nicht markiert
  - 22.3 ms bei Spielzeit 2:53: F8-Bericht
  - 19.4 ms bei Spielzeit 2:57: Ursache nicht markiert
  Ursachen (alle 6 Spitzen): nicht markiert 4, F8-Bericht 2

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 8.20 ms (CPU-Renderzeit 1.46 ms)
- viel Himmel im Bild (≥ 60 %): 85.52 ms über 11 s
- wenig Himmel im Bild (≤ 25 %): 7.95 ms über 136 s
- geschätzte Himmelskosten (Differenz): +77.57 ms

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
- Geschwindigkeit: IAS 11 km/h, TAS 11 km/h, über Grund 0 km/h, Steigen +0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll +0.0°, Kurs 178°, Anstellwinkel -164.0°, Schiebewinkel -125.6°
- g-Last: 1.02 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 72.3 °C, Kühlerklappe 25 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter aus, Pumpe aus, Zündung aus, Gemisch reich
- Treibstoff: 178 von 360 l (49 %), links 89 l, rechts 89 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 0, Parkbremse an, Räder am Boden 3
- Wind am Ort: aus 051°, 3.0 m/s waagerecht, -0.1 m/s senkrecht

## Zu Fuß

- Position: x -9067.2, y 142.5, z 9028.5 m (0.0 m über Grund)
- Geschwindigkeit: 0.0 km/h, Blickrichtung 255°
- Zustand: idle
- Trägt: nichts
- Wind am Ort: aus 047°, 4.0 m/s waagerecht, +0.1 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 4 (Jäger T1 "Falke"): 24731 m, Höhe 125 m, 20 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 24751 m, Höhe 125 m, 17 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 24770 m, Höhe 125 m, 16 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 25820 m, Höhe 302 m, 241 km/h, Phase Start, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - FuelTruck0 (FuelTruck): 0 km/h, Fahrer keiner, 16 m
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 21 m
  - Mechaniker A: bereit, 33 m
  - Mechaniker B: bereit, 36 m
