// Grafik G9: intakte Flugzeughaut (ohne Lochliste, mit Rückseiten-Culling und frühem Z-Test).
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
#include "res://vehicles/aircraft/materials/aircraft_skin.gdshaderinc"
