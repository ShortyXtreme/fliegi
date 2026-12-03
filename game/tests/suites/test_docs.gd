extends TestSuite
## M3.16 (Durchsicht S3): Readme, Build-Readme und Changelog auf Stand (keine veralteten Aussagen).


static func _doc(rel: String) -> String:
	var p := ProjectSettings.globalize_path("res://").path_join("..").path_join(rel).simplify_path()
	return FileAccess.get_file_as_string(p)


func test_docs_up_to_date() -> Array:
	var build := _doc("docs/build_readme.md")
	var log := _doc("docs/changelog.md")
	var game := _doc("game/README.md")
	var root := _doc("README.md")
	var miss := []
	if build == "":
		return [true, "SKIP: Doku nicht im Paket (Export)"]
	for k in ["Neu in M3.13 bis M3.16", "nur auf Funk", "Kompletter Ablauf", "wartet auf Funk", "Motor bleibt nach einem Neustart kalt",
			"Hilfsmarkierungen", "F8-Bericht unter „Himmel“"]:
		if not build.contains(k):
			miss.append("build_readme: " + k)
	if build.contains("Himmel aus einem echten Foto-Panorama"):
		miss.append("build_readme: Foto-Panorama-Himmel (veraltet)")
	for v in ["## M3.12", "## M3.13", "## M3.14", "## M3.15", "## M3.16"]:
		if not log.contains(v):
			miss.append("changelog: " + v)
	if game.contains("versorgt gelandete Maschinen ohne Befehl (Spieler-Maschine zuerst)"):
		miss.append("game/README: Automatik-Satz veraltet")
	if root.contains("Meilenstein 2"):
		miss.append("README: Stand M2")
	return [miss.is_empty(), "fehlt/veraltet: %s" % str(miss)]
