# Flugkern – Projektkarte (zuerst lesen, auch in neuen Sitzungen)

Einstieg für jede neue Sitzung: **diese Datei** + `CLAUDE.md` (Arbeitsregeln) + Abschnitt „Aktueller Stand“ unten.
Pflege: Bei jeder neuen Version, jedem Merge und jeder PO-Entscheidung „Aktueller Stand“ aktualisieren (kurz!).

## Aktueller Stand (Stand 01.01.2027)
- **Letzte Version:** M4.12.1 (auf dem PC des PO). Enthält: Hallen/Schlepper/Kamera-Fixes (M4.11), Gesamtprüfung-Fixes, Bodenrauschen, Normal Mapping, Roughness, Ambient Occlusion, High-Poly+LOD, KI-Sprache (NobodyWho, Standard Aus).
- **In main, noch nicht gebaut:** Büro übersichtlicher (M4.13, Branch ui-buero gemergt).
- **Gestoppte WIP-Branches (auf PO-Wunsch 01.01. 16:39, fortsetzen per SendMessage):**
  - `ki-boden` (Agent a6e9234bf5970a1cd): Boden-KI fast fertig; offen: roter Dauerlauf test_apron_soak_no_hanging_jobs (keine Abfertigungswelle in 600 s), Bilder, voller fast-Lauf.
  - `ui-buero` v2 (Agent a2d0ae49f21b8d3f5): Lageplan Platzleitung gebaut, Kartenfläche wird noch nicht gezeichnet; offen: Aufräumen, Bilder, fast.
  - `grafik-clearcoat` (Agent a55b46da5ab0274ce): Klarlack/Oberflächen geschrieben, ungetestet.
- **Beim PO im Test:** KI-Sprache (Modell `ki_sprache\qwen2.5-1.5b-instruct-q4_k_m.gguf` liegt auf dem PC).
- **Offene PO-Fragen:** (1) Kampf-KI fester Takt (Hash-Änderung) freigeben? (2) Jede Partie zufälliger Seed? (3) Reiter am Lagetisch bei zugeklappter Mappe ausblenden?
- **Bekannte offene Punkte:** Start-Ruckler (Shader-Kompilierung), Cockpit-Kamera/brauner Fleck prüfen, „ABGESCHOSSEN“-Text läuft über Kasten, Sternbruch/Ölfilm in Außenkamera, Bäume/Anbau/Gebäude noch nicht High-Poly, Flügel-Rumpf-Übergang, Instrumente ohne Anzeige, Bergungsfahrzeug unsichtbar, Pilotname nur per Einstellungsdatei, Handschieben für Mitspieler, eigener NobodyWho-Build ohne GPL (vor Weitergabe), Sound-Überarbeitung (wartet auf PO-Downloads), M5 Koop/Speichern.

## PO & Zusammenarbeit
- PO/Tester: Daniel (Deutsch, Europe/Vienna). Antworten auf Deutsch, Fragen einzeln, kurze Updates.
- Agenten: max. 2–3 gleichzeitig. Modelle: Recherche/Doku/Tests/Routine → Sonnet; Suchen/Prüfen → Haiku; Architektur/Physik/Integration/großer UI-/KI-Umbau → Opus.
- „Nur anschauen/analysieren“ → nicht beheben, Ideen bringen, Entscheidung abwarten.
- Nutzung: PO meldet Prozent; ab ~85–90 % Agenten committen, pushen, stoppen. Nach Limit/Neustart per SendMessage fortsetzen.
- Sicherheit: keine externen Downloads ohne Freigabe (frei: Sunshine Clouds 2, CC0-Animationen z. B. Quaternius, NobodyWho + ein GGUF-Modell); keine Passwörter/Tokens; E-Mail des PO privat.

## Bauen & Ausliefern
- Repo: `/home/claude/fliegi` (Branch `main`, Remote `github.com/ShortyXtreme/fliegi`). Worktrees: `.claude/worktrees/<branch>`.
- Version an 3 Stellen: `game/ui/hud.gd` (VERSION), `game/tests/suites/ui/test_hit_debug.gd`, `docs/build_readme.md` (Zeile 1, Zeile 9 „Fenstertitel“, Abschnitt „Neu in …“ oben einfügen).
- Build (ohne hängenden Export-Selbsttest):
  `cd game && sed '/--script res:\/\/tests\/test_runner.gd -- --suite=export/d; /^FLUGKERN_PCK=/d' tools/build_windows.sh > tools/_build_tmp.sh && bash tools/_build_tmp.sh /home/claude/flugzeug/builds/m4_X; rm tools/_build_tmp.sh`
- Pakete (je ≤ 30 MB): Flugkern.pck, _modelle, _karte, _audio, _texturen, _wolken + README.md + „Tutorial starten.bat“. Die exe bleibt.
- Auf den PC: SendUserFile → `device_commit_files` **einzeln je .pck** (force) nach `C:\Users\Daniel\Desktop\fliegi\flugkern_m1_windows\Flugkern_M1\`. Gerät nicht verbunden → PO bitten, PC + Claude-App zu öffnen.
- F8-Berichte des Testers: `…\Flugkern_M1\feedback\<Datum>_<Text>\` (bericht.md, screenshot.png, log.txt, telemetrie.csv) → archivieren nach `docs/tester_logs/feedback_m4_X/`.
- Merge: `git merge --no-ff <branch>`; Konflikte in `docs/changelog.md`/`docs/entscheidungen.md` per Regex lösen, beide Seiten behalten.

## Tests
- `cd game && bash tests/run_tests.sh fast` (~13 min) · `--suite=slow` · `--file=res://…` · `--only=name`
- Wackelnde Zeitmessungen (unter Last rot, einzeln prüfen): test_query_cost, test_perf_1000_shots_8_targets, test_perf_75min, test_match_frame_cost.
- Partie-Hash-Referenz (Selbsttest Seed 1, 75 min): **3795061986** – Änderung nur mit PO-Freigabe.
- Bilder: `MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/screenshot_<x>.gd -- <out>` (nur OpenGL, kein SSAO; Tester nutzt Forward+/Vulkan).

## Dokumente nach Thema (alle unter `docs/`)
| Thema | Dateien |
|---|---|
| Vision/Design | game_design_v1–v3.md, entscheidungen.md (alle PO-Entscheidungen, neue Zeilen vor „## GDD v2“) |
| Architektur/Verträge | architektur.md, m2_vertrag.md, m3_vertrag.md, m4_vertrag.md (§14/§15 Änderungen eingefrorener Dateien), m2_hooks_*, m3_hooks_* |
| Pläne | plan_m2.md, plan_m3.md, plan_m4.md, ki_mitspieler_plan.md, piloten_karriere_plan.md, arbeitsplaetze_konzept.md, planungstisch_konzept.md, funk_konzept.md, ui_konzept_m3_2.md |
| Recherchen | recherche_*.md, sound_quellen_recherche.md, recherche_buero_ui.md (entsteht) |
| Grafik | recherche_grafik.md, grafik_schritt1/2.md, wolken_prototyp.md, grafik_normal_mapping.md, grafik_roughness.md, grafik_ao.md, grafik_mesh.md |
| Prüfungen/Befunde | pruefung_gesamt_31_12.md (22 Befunde, alle behoben in M4.11), pruefung_m4_9.md, pruefung_*.md, durchsicht_m3_16.md, diagnose_stall.md |
| Tester-Feedback | feedback_m*_analyse.md, feedback_tester.md (Datensammel-Liste), tester_logs/ (archivierte F8-Berichte) |
| KI-Sprache | ki_sprache_nobodywho.md, game/addons/nobodywho/LIESMICH.md |
| Lizenzen | asset_lizenzen.md, credits.md, art/licenses/ |
| Änderungen | changelog.md (je Paket ein Abschnitt), build_readme.md (Tester-Readme) |
| Bilder | screens_*/ je Paket (screens_grafik/ mit Präfixen noise_, normal_, rough_, ao_, mesh_) |

## Code-Karte (`game/`)
| Bereich | Ordner | Einstieg |
|---|---|---|
| Kern | core/ | sim_clock, sim_rng, entity_ids, authority, feedback (F8), frame_probe, app_shutdown |
| Welt | world/ | game.gd, camera_rig, airfield_ops, spawn_manager, match/ (match_setup, sortie_dispatcher), terrain/, sky/, vegetation/, structures/, materials/, graphics_quality |
| Flugzeuge | vehicles/aircraft/ | aircraft.gd, physics/ (flight_model, aero_surface, prop_engine), damage/, materials/, models/fighter_t1_game.glb |
| Bodenfahrzeuge | vehicles/ground/ | ground_vehicle, fuel_truck, ammo_cart, fuel_hose |
| Bodenbetrieb | ground_ops/ | hangar/ (hangar_service, tow_tug, tow_handle, hangar_geometry), Jobs, Abfertigung |
| KI | ai/ | air/ (squadron_planner), brain/ (ai_pilot_brain), ground/ (ground_nav, ground_crew_*), roles/ (Rollen-KIs), crewmates/ (CrewRoster, CrewMind, CrewVoice), perception |
| Figuren/Karriere | characters/ | parachute, pilot_record, career/ (career_service, pilot_skills, career_rules) |
| Rollen/Netz | roles/ | role_service, server_requests (einziger UI→Server-Weg), council (Abstimmung/Waffenstillstand), laufzettel, arms_wishes, radio_role_adapter |
| Wirtschaft | economy/ | economy, convoy/ (convoy_service), roads/, research, map_planner |
| Waffen | weapons/ | weapon_catalog, projectile_system, ballistics |
| Aufklärung | intel/ | Wissen/Meldungen |
| Oberfläche | ui/ | hud.gd, combat/ (HUD, Kniekarte), ground/ (radio_panel), strategy/table3d/ (Lagetisch), workplaces/ (Gefechtsstand, Pulte, Betriebsakte akte_*, office_annex, hall_props), crewmates/, career/ |
| Ton | audio/ | game_audio, sound_director, crew_sounds |
| Werkzeuge | tools/ | build_windows.sh, screenshot_*.gd, shader_check |
| Tests | tests/ | run_tests.sh, suites/<bereich>/, diag/ |
| Addons | addons/ | SunshineClouds2 (MIT), nobodywho (nur Lizenz/Vorlage) |
| Modell-Skripte | ../art/scripts/ | build_game_aircraft.py, build_airfield_props.py, build_crew.py, build_vegetation.py, cut_damage_parts.py, refine_*.py, mesh_refine.py |

## Versionsgeschichte (kurz)
M3.x Flug/Boden/Sound → Schadensmodell → M4.0–4.2 Wirtschaft/Angriff/Rollen → M4.3–4.5 Planungstisch 3D → M4.6–4.8 Gefechtsstand, Arbeitsplätze A/B → M4.9 Hallen, Büro-Anbau, Schleppen → M4.10 KI-Mitspieler, Piloten-Karriere → M4.11 Gesamtprüfung-Fixes → M4.12 Grafik (Normal/Roughness/AO/High-Poly) → M4.12.1 KI-Sprache-Test → M4.13 (in Arbeit: Boden-KI, Büro-UI).
