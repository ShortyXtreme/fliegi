# Feedback Flugkern M4.6

- **Datum:** 2026-12-23 15:25:27
- **Version:** M4.6
- **Ordner:** feedback/2026-12-23_15-25-27_bruecke_nicht_schoen_und_auch_ni/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> brücke nicht schön und auch nicht ordentlich verbunden

## Kontext

- **Kontext:** Flug
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:08:53 (ohne Pausen 0:05:48)
- **Wetter:** Wind aus Nordost, mäßig, böig (aus 047°, 4.7 m/s in 10 m, Stufe Normal, Seed 1419982491, Trend -6 %)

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
- Atmosphäre/Schatten wirksam: Dunst auf 293 m: 2 km 9 %, 10 km 39 % (Godot-Nebel 5.3·10⁻⁵/m), Hügelschatten an, Schatten mittel 1074 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 77 fps
- Mittel der letzten 60 s: 86.7 fps
- Minimum der letzten 60 s: 23.6 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 7, die längsten:
  - 42.3 ms bei Spielzeit 4:56: F8-Bericht
  - 29.2 ms bei Spielzeit 4:56: Ursache nicht markiert
  - 26.6 ms bei Spielzeit 4:56: Ursache nicht markiert
  - 25.3 ms bei Spielzeit 4:56: Ursache nicht markiert
  - 24.2 ms bei Spielzeit 4:56: Ursache nicht markiert
  Ursachen (alle 7 Spitzen): nicht markiert 5, F8-Bericht 1, Vegetation 1

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 6.70 ms (CPU-Renderzeit 2.37 ms)
- viel Himmel im Bild (≥ 60 %): 11.96 ms über 65 s
- wenig Himmel im Bild (≤ 25 %): 8.57 ms über 166 s
- geschätzte Himmelskosten (Differenz): +3.38 ms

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
- Position: x -6167.0, y 285.3, z 4100.4 m
- Höhe: 285 m über NN, 116.2 m über Grund
- Geschwindigkeit: IAS 454 km/h, TAS 460 km/h, über Grund 448 km/h, Steigen -21.2 m/s, Mach 0.38
- Lage: Nick -9.7°, Roll -15.9°, Kurs 002°, Anstellwinkel +0.2°, Schiebewinkel -0.4°
- g-Last: 2.34 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 0 %, Schütteln 0 %
- Motor: Gas 100 %, Drehzahl ≈ 2800 U/min, Leistung 100 %, Kühlmittel 86.6 °C, Kühlerklappe 75 %, Zustand läuft, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter an, Pumpe an, Zündung an, Gemisch reich
- Treibstoff: 169 von 360 l (47 %), links 84 l, rechts 84 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk eingefahren (0 %), Klappenstufe 0, Parkbremse aus, Räder am Boden 0
- Wind am Ort: aus 058°, 6.3 m/s waagerecht, +1.0 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 1 (Jäger T1 "Falke"): 11925 m, Höhe 1206 m, 353 km/h, Phase Kampf · Patrouille, Zelle 100 %
  - Rot 4 (Jäger T1 "Falke"): 19309 m, Höhe 125 m, 15 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 19326 m, Höhe 125 m, 9 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 19344 m, Höhe 125 m, 13 km/h, Phase Abgestellt, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 0
