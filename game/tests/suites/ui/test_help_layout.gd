extends TestSuite
## M4.3 (Feedback K17): F1-Hilfe – Beschriftungen überdecken die Tastensymbole nicht (Zeile
## „Realistisch: Haupt · Pumpe …“ lag unter H P L K, „Anfrage annehmen / ablehnen / K…“ war abgeschnitten).
## Plus: die neuen Flug-Zeilen (Funk, Kniekarte, Umsehen) stehen in der Tafel.

const SUITE := "fast"


func test_labels_fit_before_the_key_column() -> Array:
	InputBindings.setup()
	var too_wide := []
	var shrunk := []
	for ctx in [InputBindings.Context.FLIGHT, InputBindings.Context.CREW, InputBindings.Context.DRIVE]:
		for r in GroundHelp.help_rows(ctx):
			var t := String(r[0])
			if HudStyle.text_width(t, GroundHelp.label_size(t)) > GroundHelp.LABEL_MAX_W:
				too_wide.append(t)
			if GroundHelp.label_size(t) < 15.0:
				shrunk.append(t)
	return [too_wide.is_empty() and shrunk.is_empty(), "zu breit: %s, verkleinert: %s" % [too_wide, shrunk]]


func test_flight_help_lists_radio_map_and_look() -> Array:
	InputBindings.setup()
	var rows := GroundHelp.help_rows(InputBindings.Context.FLIGHT)
	var text := " | ".join(rows.map(func(r): return "%s=%s/%s" % [r[0], r[1], r[2]]))
	var has := func(part: String) -> bool: return text.contains(part)
	var look_row := rows.filter(func(r): return String(r[0]).begins_with("Umsehen"))
	var ok: bool = has.call("Funkgerät öffnen") and has.call("Kniekarte") and not look_row.is_empty() \
		and String(look_row[0][2]) == "rechter Stick" and has.call("L3")
	return [ok, text.substr(0, 300)]
