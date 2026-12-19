# Audio – Herkunft und Lizenz (M3.3, M3.14)

**M3.14:** Der Unterordner `real/` enthält aufbereitete **echte Aufnahmen** (Hauptschicht; Quellen, Autoren und
Lizenzen in `docs/asset_lizenzen.md`, Namensnennung CC BY 4.0 in `docs/credits.md`; erzeugt mit
`tools/build_real_audio.py`, Messbericht `real/manifest.json`). Die prozeduralen Klänge unten bleiben Rückfall
und Quelle für alles, was es nicht als Aufnahme gibt.

**Klänge austauschen (ohne Codeänderung):** Ogg nach `real/` legen, Name wie in `GameAudio.SOUNDS`
(Varianten `<name>_1.ogg` … `<name>_9.ogg`, zufällig gewählt). Pegel/Loop je Klang optional in `real/sounds.json`
(`{"<name>": {"gain_db": -3, "loop": true}}`). Motor: Layer in `real/engines.json` eintragen – je Layer `file`,
`ref_rpm` (Drehzahl, bei der die Aufnahme unverändert klingt), `load` any/on/off, `part` mix/prop/exhaust,
`view` any/inside/outside, `dist` any/near/far, `gain_db`; dazu `near_m`, `far_m`, `cockpit_lowpass_hz`. Fehlt eine
Layer-Datei, fällt der ganze Typ auf die prozeduralen Layer zurück (Meldung in `GameAudio.manifest_errors`).
Prüfen: `tests/run_tests.sh --file=test_audio` (Nähte, Pegel, Manifest).

Alle Klänge in diesem Ordner sind **selbst prozedural erzeugt** mit `game/tools/gen_audio.py`
(Python, numpy/scipy-Synthese: Zündimpulse, gefiltertes Rauschen, Sinus-Partiale, Hüllkurven;
Kodierung Ogg Vorbis über ffmpeg/libvorbis). Für diese prozeduralen Klänge wurden **keine Fremdaufnahmen oder
Sample-Bibliotheken** verwendet.

Lizenz: **CC0 1.0** (gemeinfrei) – frei nutzbar ohne Namensnennung.

Neu erzeugen (aus `game/`): `python3 tools/gen_audio.py` (v1-Klänge) und `python3 tools/gen_audio_v2.py` (Motoren, Alarm,
Tankwagen, Pumpe: Zündfolge, Auspuffresonanz, Propellerschlag, exakt periodische Loops); fester Zufallsstartwert.

**Echte Aufnahmen** (z. B. Warbird-Pakete) ersetzen einen Motortyp, indem `engines/<typ>/idle|mid|full.ogg`
ausgetauscht werden (nahtlose Loops); die Bezugsdrehzahl je Layer steht in `GameAudio.ENGINE_RPM`. Neuer Typ:
Ordner + Eintrag in `ENGINE_RPM`, im Flugzeug `AircraftData.engine_sound = "<typ>"`.

| Datei | Inhalt | Loop |
|---|---|---|
| engines/v12/idle, mid, full | Reihenmotor V12 (fighter_t1), Drehzahl-Layer 850/1800/2750 U/min (v2) | ja |
| engines/radial/idle, mid, full | Sternmotor 9 Zyl., Drehzahl-Layer 700/1550/2450 U/min (v2, für spätere Typen) | ja |
| wind | Fahrtwind/Propellerrauschen | ja |
| gear, flaps, touchdown, crash | Fahrwerk, Klappen, Aufsetzen, Bauchlandung | nein |
| mg_loop | MG-Feuer (2 MG, ≈ 20 Schuss/s) | ja |
| hit_own, hit_enemy, explosion, eject | Treffer, Absturz, Notausstieg | nein |
| fire | Brand/Knistern | ja |
| step_grass, crate_up, crate_down, hatch, belt, enter | Boden-Aktionen | nein |
| truck_idle, pump | Tankwagen-Vierzylinder, Tankpumpe (v2) | ja |
| tool | Ratsche | ja |
| alarm_siren | Alarm: mechanische Rotorsirene, auf- und abschwellend (v2, Standard) | ja |
| alarm_bell | Alarm: Alarmglocke (v2, Einstellung „Alarmton: Glocke“) | ja |
| ambient | Wind + Vögel am Boden | ja |
| ui_click, ui_confirm, ui_step | Menü, Bestätigung, Tutorial-Schritt | nein |
| starter_whine, engine_catch, engine_stop, switch | M3.5 Schwungkraft-Anlasser, Anspringen, Abstellen, Kippschalter (`tools/gen_audio_m3_5.py`, prozedural, eigene Erzeugung) | nein |
| flak_shot, flak_burst, bomb_impact, building_hit | M4.3 Flak-Schuss, Luftdetonation, Bombeneinschlag, Gebäudetreffer (`tools/gen_audio_m4_3.py`, prozedural, eigene Erzeugung) | nein |

Mono, 22 050 Hz, Vorbis q0–q2; zusammen ≈ 380 KB.
