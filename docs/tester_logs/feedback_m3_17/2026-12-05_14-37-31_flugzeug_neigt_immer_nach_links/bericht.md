# Feedback Flugkern M3.17

- **Datum:** 2026-12-05 14:37:31
- **Version:** M3.17
- **Ordner:** feedback/2026-12-05_14-37-31_flugzeug_neigt_immer_nach_links/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe nein

## Text des Testers

> flugzeug neigt immer nach links

## Kontext

- **Kontext:** Flug
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Luftkampf 1 gegen 3, KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:04:23 (ohne Pausen 0:04:22)
- **Wetter:** Wind aus Nordwest, schwach (aus 300°, 3.4 m/s in 10 m, Stufe Normal, Seed 2172641808, Trend -22 %)

## Einstellungen

- Anzeigemodus: Vollbild
- Fenstergröße: 1920x1080
- V-Sync: An
- Realismus Flug: Realistisch
- Realismus Bodenbetrieb: Standard
- KI-Stufe: Rekrut
- Radar (Kreiskarte): Immer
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
- Vegetation: Hoch
- Texturqualität: Mittel
- Wind: Normal
- g-Effekte (Grauschleier/Blackout): An
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 144 fps
- Mittel der letzten 60 s: 143.8 fps
- Minimum der letzten 60 s: 38.6 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 48, die längsten:
  - 20.9 ms bei Spielzeit 4:17: Vegetation 10.6 ms
  - 20.3 ms bei Spielzeit 4:14: Vegetation 10.8 ms
  - 20.3 ms bei Spielzeit 4:21: Vegetation 13.0 ms
  - 20.1 ms bei Spielzeit 4:15: Vegetation 10.7 ms
  - 19.8 ms bei Spielzeit 4:14: Vegetation 12.3 ms

## Himmel

- Stufe Mittel: Wolken in halb Auflösung, 48 Schritte
- GPU-Bildzeit gleitend: 2.45 ms (CPU-Renderzeit 0.67 ms)
- viel Himmel im Bild (≥ 60 %): 2.71 ms über 89 s
- wenig Himmel im Bild (≤ 25 %): 4.60 ms über 31 s
- geschätzte Himmelskosten (Differenz): -1.88 ms

## Hardware

- Betriebssystem: Windows 10.0.22631 (x86_64)
- Grafikkarte: NVIDIA GeForce RTX 3070 (NVIDIA)
- Treiber: NVIDIA 32.0.16.1664, API 1.4.351, Renderer forward_plus
- Anzeige-Server: Windows, Grafik-Treiber vulkan
- CPU: Intel(R) Core(TM) i7-10700 CPU @ 2.90GHz, 16 Kerne
- Arbeitsspeicher: 34.2 GB (frei 36.8 GB), Spiel belegt 0 MB
- Auflösung: Bildschirm 1920x1080, Fenster 1920x1080, Bild 1920x1080
- Godot: 4.7.2-stable (official)

## Spielerflugzeug

- Typ: Jäger T1 "Falke"
- Position: x -7288.7, y 963.4, z 7886.6 m
- Höhe: 963 m über NN, 821.1 m über Grund
- Geschwindigkeit: IAS 214 km/h, TAS 224 km/h, über Grund 206 km/h, Steigen +9.8 m/s, Mach 0.19
- Lage: Nick +10.4°, Roll -5.2°, Kurs 339°, Anstellwinkel +1.3°, Schiebewinkel +0.8°
- g-Last: 0.59 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 0 %, Schütteln 0 %
- Motor: Gas 100 %, Drehzahl ≈ 2613 U/min, Leistung 100 %, Kühlmittel 89.6 °C, Kühlerklappe 97 %, Zustand läuft, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter an, Pumpe an, Zündung an, Gemisch reich
- Treibstoff: 351 von 360 l (98 %), links 176 l, rechts 176 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk eingefahren (0 %), Klappenstufe 0, Parkbremse aus, Räder am Boden 0
- Wind am Ort: aus 319°, 5.4 m/s waagerecht, -0.1 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 3
  - Rot 2 (Jäger T1 "Falke"): 21108 m, Höhe 1575 m, 267 km/h, Phase Kampf · Patrouille, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 22692 m, Höhe 125 m, 12 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 22731 m, Höhe 125 m, 13 km/h, Phase Abgestellt, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 0
