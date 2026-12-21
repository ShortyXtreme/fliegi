class_name CommandText
extends RefCounted
## M4 (Strang R): Kurztexte zu Befehlsarten (Aktionsprotokoll, Bericht nach der Landung, Tafeln).

const VERBS := {
	&"set_focus": "Schwerpunkt gesetzt", &"clear_focus": "Schwerpunkt aufgehoben",
	&"order_major_raid": "Großangriff befohlen", &"order_emergency_repair": "Notreparatur befohlen",
	&"order_special_convoy": "Sonderkonvoi geschickt", &"post_bounty": "Kopfgeld ausgesetzt",
	&"choose_research": "Forschung gewählt", &"accept_briefing": "Vorschlag der Lagebesprechung angenommen",
	&"dispatch_convoy": "Kolonne losgeschickt", &"set_min_stock": "Mindestbestand geändert",
	&"set_store_priority": "Lager-Rangfolge geändert", &"request_escort": "Begleitschutz angefordert",
	&"convoy_halt": "Kolonne angehalten", &"convoy_resume": "Kolonne weitergeschickt",
	&"extra_shift": "Sonderschicht angeordnet", &"set_factory_mode": "Munitionsfabrik umgestellt",
	&"queue_build": "Bauauftrag erteilt", &"reorder_build": "Bauliste umsortiert", &"cancel_build": "Bauauftrag gestrichen",
	&"alarm_start": "Alarmstart ausgelöst", &"vector": "Jäger vektoriert", &"set_loadout": "Ausrüstung geändert",
	&"preorder": "Vorbestellung aufgenommen", &"undo": "Befehl zurückgenommen", &"status": "Status gemeldet",
	&"pin_target": "Ziel auf den Lagetisch gesteckt",
}


static func verb(kind: StringName) -> String:
	return String(VERBS.get(kind, String(kind)))
