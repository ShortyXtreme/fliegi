class_name ZoomRules
extends RefCounted
## M2.1: Regeln für den Ziel-Zoom (Taste halten: RMT, Z, Xbox R3).
##  Arcade: immer verfügbar (MatchRules.arcade_zoom_factor, Standard 70° → 30°).
##  Realistisch: nur mit Visier-Upgrade (AircraftData.has_zoom_sight, Faktor
##  sight_zoom_factor); Lobby-Option MatchRules.realistic_zoom kann es erzwingen/verbieten.
##  M3.17 (Tester-Feedback 13-17-47 „zoom geht nicht“, Controller, Realistisch): ohne Visier gibt es
##  in Realistisch jetzt den Blick-Zoom EYE_ZOOM (×1,5, etwa wie ein konzentrierter Blick in Flugsims);
##  das Visier-Upgrade vergrößert stärker. Nur die Lobby-Option „nie“ schaltet ihn ab.

## Weiche Überblendung (Zeitkonstante, s).
const BLEND_TIME := 0.12
## M3.17: Blick-Zoom in Realistisch ohne Visier-Upgrade (70° → ~49°).
const EYE_ZOOM := 1.5


static func allowed(assist_mode: int, data: Resource) -> bool:
	if assist_mode == FlightAssist.Mode.ARCADE:
		return true
	return MatchRules.realistic_zoom != MatchRules.RealisticZoom.NEVER


## Vergrößerung bei voll gedrückter Taste (1 = kein Zoom).
static func factor(assist_mode: int, data: Resource) -> float:
	if not allowed(assist_mode, data):
		return 1.0
	if assist_mode == FlightAssist.Mode.ARCADE:
		return MatchRules.arcade_zoom_factor
	if MatchRules.realistic_zoom == MatchRules.RealisticZoom.ALWAYS and not has_sight(data):
		return MatchRules.arcade_zoom_factor
	var f = data.get("sight_zoom_factor") if data != null else null
	return maxf(float(f), 1.0) if f != null and has_sight(data) else EYE_ZOOM


static func has_sight(data: Resource) -> bool:
	return data != null and bool(data.get("has_zoom_sight"))


## Sichtfeld (Grad) für eine Vergrößerung: tan(fov/2) skaliert mit 1/mul.
static func zoomed_fov(base_fov_deg: float, mul: float) -> float:
	if mul <= 1.0001:
		return base_fov_deg
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(base_fov_deg) * 0.5) / mul))
