# Flugkern – Arbeitsregeln für Agenten (kurz halten, nicht aufblähen)

Godot-4.7.2-Luftkampfspiel (GDScript, Jolt), späte 1930er, fiktive Nationen Blau/Rot. PO: Daniel (Deutsch). Alle Texte, Kommentare, Commits und Berichte auf **Deutsch**.

## Erst lesen – aber nur, was die Aufgabe braucht
- **Projektkarte: `docs/PROJEKTKARTE.md`** (aktueller Stand, wo was liegt, Bauen/Ausliefern, Doku- und Code-Karte)
- Architektur: `docs/architektur.md` · Vertrag/eingefrorene Dateien: `docs/m4_vertrag.md` (§14 Änderungen)
- PO-Entscheidungen: `docs/entscheidungen.md` (neue Zeilen **vor** `\n## GDD v2` einfügen)
- Änderungsprotokoll: `docs/changelog.md` (eigener Abschnitt je Paket)
- Themen: `docs/arbeitsplaetze_konzept.md`, `docs/ki_mitspieler_plan.md`, `docs/piloten_karriere_plan.md`, `docs/recherche_grafik.md`
- Nicht pauschal ganze Ordner lesen; mit `grep -rn` gezielt suchen. Große Logs/Tester-Logs nur bei Bedarf.

## Befehle
- Tests: `cd game && bash tests/run_tests.sh fast` (~13 min) · `--suite=slow` · `--file=res://…` · `--only=name`
- Wackelnde Zeitmess-Tests auf dem 2-Kern-Rechner (unter Last oft rot, **einzeln nachprüfen**): `test_query_cost`, `test_perf_1000_shots_8_targets`, `test_perf_75min`, `test_match_frame_cost`.
- Bilder: `MESA_SHADER_CACHE_DISABLE=true xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/screenshot_<x>.gd -- <out>` (1280×720 reicht, Rendern ist langsam – sparsam).
- Build macht nur der Projektleiter (nicht die Paket-Agenten).

## Regeln
- Arbeit im eigenen Worktree/Branch; **häufig committen und pushen** (`git push origin <branch>`); bei Stopp sofort WIP committen und pushen.
- Kein Versions-Bump, kein Build in Paket-Branches.
- Testläufer schaltet Hallenstart ab (`Game.match_start_in_hall=false`, `HangarService.start_in_hall=false`); eigene Tests schalten wieder ein.
- Balance/Determinismus: Partie-Hash darf sich ohne PO-Freigabe nicht ändern.
- Mehrspieler: UI → Server nur über `ServerRequests`.
- Keine externen Downloads/Repos/Assets ohne PO-Freigabe (freigegeben: Sunshine Clouds 2, CC0-Animationen z. B. Quaternius). Keine Passwörter/Tokens. Private Daten des PO nie nach außen.
- Paketgrenze: jede .pck ≤ 30 MB.
- Commit-Abschluss:
  ```
  Co-Authored-By: Claude <Modell> <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_01M12qmxMQDxbZr84LhYcGYJ
  ```
- Abschlussbericht: kurz, Deutsch — fertig / offen / Tests (Zahl grün) / Bilder (Pfade).
