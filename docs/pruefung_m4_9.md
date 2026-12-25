# Prüfung M4.9 (Gesamtprüfung Code und Spielablauf, 25.12.2026)

Ausgangsstand M4.8: Suite `fast` 726/726 grün, beim Beenden 45 ObjectDB-Instanzen, 3 CanvasItem-RIDs, 4 Ressourcen.

Umfang: Testlauf je Datei (Lecksuche), Signale/Null-Zugriffe/unbenutzter Code per Suchmuster mit Stichproben, Tester-Berichte
und `feedback_m3_*`/`feedback_m4_*`-Analysen, Durchsicht M3.16. **Nicht** geprüft: Spiel am Bildschirm, Vulkan/Forward+,
Steam/Mehrspieler im echten Netz; nicht jede Datei wurde Zeile für Zeile gelesen.

## Behoben

| Befund | Datei | Test |
|---|---|---|
| Funk-Kanäle 5–8 hielten sich selbst (RefCounted-Kreis) | `roles/radio_role_adapter.gd` | Lecksuche `test_radio_match_r6` |
| Abfertigungsanzeige: Banner/Zettel ohne Eltern nie freigegeben | `ui/ground/turnaround_display.gd` | Lecksuche `test_ground_hud` |
| Test gab Strategiekarte nicht frei | `tests/suites/ui_m4/test_radio_match_r6.gd` | – |
| `test_help_rows` rot, wenn einzeln gestartet | `tests/suites/ui_ground/test_ground_hud.gd` | – |
| Flugdaten laufen am Wrack weiter (L16, Durchsicht K12) | `ui/combat/combat_hud.gd` | `test_wreck_hides_flight_data` |
| Verzögerte Klänge/Meldung liefen in der Pause (Durchsicht K15) | `audio/sound_director.gd`, `world/game.gd` | – |
| Möglicher NaN-Klang bei Datenfehler (K17) | `audio/aircraft_sound.gd` | – |
| F8-Bericht ohne Ton- und Auftragsdiagnose (Vorschlag aus K10/L9/L24) | `core/feedback_report.gd`, `audio/sound_director.gd` | `test_report_names_sounds_and_jobs_m4_9` |
| Unbenutzter Code, verwaiste `.uid` (K18) | `ui/hud.gd`, `ui/ground/ground_hud.gd`, `ui/strategy/table3d/*`, `ai/ground/ground_crew_brain.gd`, `intel/radio_intercept.gd` | – |
| Teil B Punkt 6: Stecknadel und Melder-Figur | `ui/strategy/table3d/*`, `roles/recon_pins.gd` | `test_fresh_pin_and_melder_figure` |
| Teil B Punkt 7: Zettel „Begleitschutz“ | `roles/laufzettel.gd`, `ui/workplaces/workplace.gd` | `test_laufzettel_escort` |

## Offen (notiert, nicht geändert)

**Bedienung**
- **Anfragen im Flug sind mit dem Controller nicht beantwortbar.** `request_accept/decline/ai` haben nur Tasten (Y/N/U),
  die Einblendung nennt nur diese (`core/input_bindings.gd`, `ui/combat/request_prompt.gd`). Am Pad geht es nur für
  Piloten-Anfragen an der Einsatztafel. Braucht eine Belegungs-Entscheidung; Vorschlag: bei offener Anfrage die
  Antworten als erste Seite ins Funkgerät (L3).

**Aus den Tester-Berichten**
- M4.2 K14 Streifen in den Wolken, K15 überstrahlter Boden beim Blick senkrecht nach unten, K16 weißer Quader am Platz:
  am Bildschirm nachzuprüfen (Grafik).
- M4.2 K19 Bildspitzen (Start, Fallschirm 158 ms laut M4.6): keine eigene Messung.
- Kartenrand/Horizont (M4.0): laut Changelog M4.7 behoben, auf dem PC des Testers noch zu bestätigen.

**Code**
- `player_auto` ist statisch und kommt aus der lokalen Einstellung, steuert aber Serverlogik (Durchsicht K14; vor dem
  Mehrspieler nötig). `GroundCrewDispatch._auto_on` behält Einträge freigegebener Maschinen (K13).
- Angenommener Begleitschutz ohne freie Maschine meldet „erledigt“, der Staffelplaner tut dann nichts
  (`ai/air/squadron_planner.gd::_on_request`); gilt ebenso für „Aufklärungsflug“.
- Unbenutzte öffentliche Werte, teils vermutlich nie verdrahtet: `DamageProfile.engine_seize_time`,
  `broken_outer_lift`, `broken_root_lift`, `rear_plate_cover`, `blast_hollow_mul`; `BuildService.CREW_REPLACE_S`;
  `DamageNet.apply_late_join` (Mehrspieler). `AirfieldDressing._flat_mat` ungenutzt (Grafik-Bereich).

**Bereiche anderer Agenten (nicht angefasst):** Gefechtsstand-Umbau, Hallen, `world/airfield_ops.gd`,
`ground_ops/airfield/`, Kartenrand, Straßen auf Karten, Brücken, Gebäudeformen. Dort keine neuen Befunde außer den oben
genannten.

## Testergebnis

Suite `fast`: 727/730. Beim Beenden keine Meldung mehr über verbliebene Objekte, RIDs oder Ressourcen.
Rot waren nur die drei Zeitmess-Tests (`test_perf_75min`, `test_query_cost`, `test_perf_1000_shots_8_targets`); der
Rechner war durch parallele Läufe voll ausgelastet (Last ≈ 8 auf 2 Kernen). Einzeln nachgeprüft:
`test_perf_1000_shots_8_targets` grün; die beiden anderen schwanken mit der Last und sind unter gleicher Last auch auf
dem unveränderten Stand M4.8 (`dc42644`) rot.
