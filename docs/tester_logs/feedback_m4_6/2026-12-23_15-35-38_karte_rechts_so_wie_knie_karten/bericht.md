# Feedback Flugkern M4.6

- **Datum:** 2026-12-23 15:35:38
- **Version:** M4.6
- **Ordner:** feedback/2026-12-23_15-35-38_karte_rechts_so_wie_knie_karten/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> karte rechts so wie knie karten in echt in so klarsicht hülle oder so mit leder band irgendwie sowas

## Kontext

- **Kontext:** Flug
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:19:01 (ohne Pausen 0:14:48)
- **Wetter:** Wind aus Nordost, mäßig, böig (aus 047°, 4.9 m/s in 10 m, Stufe Normal, Seed 1419982491, Trend -6 %)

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
- Atmosphäre/Schatten wirksam: Dunst auf 221 m: 2 km 10 %, 10 km 42 % (Godot-Nebel 5.8·10⁻⁵/m), Hügelschatten an, Schatten mittel 944 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 42 fps
- Mittel der letzten 60 s: 65.5 fps
- Minimum der letzten 60 s: 6.3 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 3, die längsten:
  - 158.0 ms bei Spielzeit 14:34: Fallschirm
  - 47.4 ms bei Spielzeit 14:34: Shader-Kompilierung ×13
  - 38.7 ms bei Spielzeit 14:21: Ursache nicht markiert

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 9.58 ms (CPU-Renderzeit 2.62 ms)
- viel Himmel im Bild (≥ 60 %): 8.80 ms über 220 s
- wenig Himmel im Bild (≤ 25 %): 8.11 ms über 313 s
- geschätzte Himmelskosten (Differenz): +0.69 ms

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
- Position: x -7795.3, y 220.6, z 8990.3 m
- Höhe: 221 m über NN, 96.1 m über Grund
- Geschwindigkeit: IAS 314 km/h, TAS 317 km/h, über Grund 287 km/h, Steigen +9.8 m/s, Mach 0.26
- Lage: Nick +6.6°, Roll +1.6°, Kurs 050°, Anstellwinkel +0.5°, Schiebewinkel -0.6°
- g-Last: 1.13 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 0 %, Schütteln 0 %
- Motor: Gas 98 %, Drehzahl ≈ 2666 U/min, Leistung 98 %, Kühlmittel 88.9 °C, Kühlerklappe 92 %, Zustand läuft, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter an, Pumpe an, Zündung an, Gemisch reich
- Treibstoff: 343 von 360 l (95 %), links 172 l, rechts 172 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk eingefahren (0 %), Klappenstufe 0, Parkbremse aus, Räder am Boden 0
- Wind am Ort: aus 060°, 8.7 m/s waagerecht, +0.3 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 3 (Jäger T1 "Falke"): 4745 m, Höhe 753 m, 260 km/h, Phase Kampf · Rückzug, ZERSTÖRT
  - Rot 2 (Jäger T1 "Falke"): 18319 m, Höhe 424 m, 275 km/h, Phase Rückflug, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 23854 m, Höhe 125 m, 20 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 4 (Jäger T1 "Falke"): 24492 m, Höhe 740 m, 221 km/h, Phase Kampf · Patrouille, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 1287 m
  - Mechaniker A: bereit, 1288 m
  - Mechaniker B: bereit, 1289 m
  - FuelTruck0 (FuelTruck): 0 km/h, Fahrer keiner, 1289 m
