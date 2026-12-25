// Schadensmodell P5 (docs/recherche_schadensmodell.md §4.7.1, Variante C): Flugzeughaut mit
// Lochliste im Objektraum. Ersetzt das Material (Albedo/Normal/ORM aus dem Bake) nur an
// getroffenen Bauteilen (HoleSkin legt die Materialkopie beim ersten Loch an).
// Löcher: Abstand der Netz-Position zu bis zu MAX Lochmittelpunkten; große Löcher werden
// ausgestanzt (discard, man sieht durch Ein- und Austritt), kleine (< 7,5 mm) nur als dunkler Punkt.
// Ränder: Blankmetall (abgeplatzter Lack), Ruß bei Brand-/Sprenggeschossen, Zacken bzw.
// Blütenblätter je Seed, Stoff reißt in Flugrichtung (Modell-z). Innenseite Zinkchromat.
// Ab lod_distance (Kamera) entfällt die Schleife: nur die Grundhaut (Löcher sind dort < 1 Pixel).
// Grafik G9: Lack und Verwitterung aus aircraft_skin.gdshaderinc (gleich wie die intakte Haut).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
#define HOLES
#include "res://vehicles/aircraft/materials/aircraft_skin.gdshaderinc"
