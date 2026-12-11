#!/usr/bin/env python3
"""Schadensmodell P1: erzeugt die Geschossarten, Gurte und Waffen (Upgrades) als .tres.
Aufruf aus game/: python3 tools/make_ammo_data.py   (Werte = Gestaltungswerte, docs/recherche_schadensmodell.md §2, §4.3)"""
import os
OUT = "weapons/data"
KIND = dict(BALL=0, AP=1, INCENDIARY=2, TRACER=3, OBSERVATION=4, HE=5, MINE=6, API=7, HEI=8)
FUSE = dict(NONE=0, CONTACT=1, DELAY=2)
# id: (Name, Art, Kaliber, Masse kg, Wucht, v_ref, Durchschlag mm, Sprengstoff g, Brand, Zünder, Verz. m, Leuchtspur, Blitz, Loch ein/aus cm)
AMMO = {
    "792_smk_l": ("SmK L'spur", "AP", 7.92, 0.0115, 10, 700, 6.0, 0, 0.03, "NONE", 0, True, False, 0.9, 1.5),
    "792_smk":   ("SmK (Stahlkern)", "AP", 7.92, 0.0115, 10, 700, 6.0, 0, 0.01, "NONE", 0, False, False, 0.9, 1.5),
    "792_pmk":   ("PmK (Phosphor-Brand)", "INCENDIARY", 7.92, 0.0101, 10, 700, 2.5, 0, 0.10, "NONE", 0, False, False, 0.9, 2.0),
    "792_b":     ("B-Patrone (Beobachtung)", "OBSERVATION", 7.92, 0.0106, 10, 700, 1.0, 0, 0.20, "CONTACT", 0, False, True, 1.0, 2.5),
    "127_api_t": ("12,7 mm Brand-Panzer L'spur", "API", 12.7, 0.046, 30, 780, 16.0, 0, 0.10, "NONE", 0, True, False, 1.3, 3.0),
    "127_api":   ("12,7 mm Brand-Panzer", "API", 12.7, 0.046, 30, 780, 18.0, 0, 0.12, "NONE", 0, False, False, 1.3, 3.0),
    "127_ap":    ("12,7 mm Panzer", "AP", 12.7, 0.046, 30, 780, 20.0, 0, 0.01, "NONE", 0, False, False, 1.3, 3.0),
    "20_he":     ("20 mm Sprenggranate", "HE", 20.0, 0.134, 20, 560, 0.0, 6.0, 0.15, "CONTACT", 0, False, False, 15.0, 2.0),
    "20_hei_t":  ("20 mm Brandsprenggranate L'spur", "HEI", 20.0, 0.134, 20, 560, 0.0, 4.5, 0.25, "CONTACT", 0, True, False, 12.0, 2.0),
    "20_ap":     ("20 mm Panzergranate", "AP", 20.0, 0.148, 45, 560, 20.0, 0, 0.02, "NONE", 0, False, False, 2.2, 4.0),
    "20_mine":   ("20 mm Minengeschoss", "MINE", 20.0, 0.092, 15, 650, 0.0, 18.0, 0.12, "DELAY", 0.15, False, False, 32.0, 0.0),
}
BELTS = {
    "belt_792_jaeger": ("Jäger-MG (SmK/PmK/B)", ["792_smk_l", "792_pmk", "792_smk", "792_pmk", "792_b"]),
    "belt_127_api": ("12,7 mm Brand-Panzer", ["127_api_t", "127_api", "127_ap", "127_api"]),
    "belt_20_he": ("MG FF Spreng/Panzer", ["20_hei_t", "20_he", "20_he", "20_he", "20_ap"]),
    "belt_20_mine": ("MG FF/M Mine", ["20_hei_t", "20_mine", "20_mine"]),
}
# Waffen: Datei: (Name, Kaliber, rpm, v0, Masse, k, Streuung, damage(alt), Schuss-Masse, ammo_type, Gurt, Forschung)
WEAPONS = {
    "hmg_127": ("sMG 12,7 mm", 12.7, 800, 860, 0.046, 5.1e-4, 1.6, 30, 0.115, "12.7mm", "belt_127_api", "waffe_127"),
    "mgff_20": ("MG FF 20 mm", 20.0, 530, 600, 0.134, 5.0e-4, 2.2, 60, 0.21, "20mm", "belt_20_he", "waffe_20"),
    "mgff_m_20": ("MG FF/M 20 mm (Mine)", 20.0, 540, 700, 0.092, 7.3e-4, 2.2, 80, 0.18, "20mm", "belt_20_mine", "waffe_20_mine"),
}

def b(v): return "true" if v else "false"

os.makedirs(OUT + "/ammo", exist_ok=True)
for k, a in AMMO.items():
    nm, kind, cal, m, imp, vref, pen, he, fire, fuse, dl, tr, fl, hi, ho = a
    open(f"{OUT}/ammo/{k}.tres", "w").write(f'''[gd_resource type="Resource" script_class="AmmoDef" load_steps=2 format=3]

[ext_resource type="Script" path="res://weapons/ammo_def.gd" id="1"]

[resource]
script = ExtResource("1")
id = &"{k}"
display_name = "{nm}"
kind = {KIND[kind]}
caliber_mm = {cal}
mass_kg = {m}
impact_damage = {float(imp)}
ref_speed = {float(vref)}
pen_mm = {float(pen)}
he_g = {float(he)}
fire_mul = {fire}
fuse = {FUSE[fuse]}
fuse_delay_m = {float(dl)}
tracer = {b(tr)}
flash = {b(fl)}
hole_in_cm = {float(hi)}
hole_out_cm = {float(ho)}
frag_mul = {0.3 if kind == "MINE" else 1.0}
''')
for k, (nm, rounds) in BELTS.items():
    uniq = list(dict.fromkeys(rounds))
    ext = "\n".join(f'[ext_resource type="Resource" path="res://weapons/data/ammo/{r}.tres" id="a{i}"]' for i, r in enumerate(uniq))
    arr = ", ".join(f'ExtResource("a{uniq.index(r)}")' for r in rounds)
    open(f"{OUT}/ammo/{k}.tres", "w").write(f'''[gd_resource type="Resource" script_class="Belt" load_steps={len(uniq) + 3} format=3]

[ext_resource type="Script" path="res://weapons/belt.gd" id="1"]
[ext_resource type="Script" path="res://weapons/ammo_def.gd" id="2"]
{ext}

[resource]
script = ExtResource("1")
display_name = "{nm}"
rounds = Array[ExtResource("2")]([{arr}])
''')
for k, w in WEAPONS.items():
    nm, cal, rpm, v0, m, kk, disp, dmg, rm, at, belt, rk = w
    open(f"{OUT}/{k}.tres", "w").write(f'''[gd_resource type="Resource" script_class="WeaponDef" load_steps=3 format=3]

[ext_resource type="Script" path="res://weapons/weapon_def.gd" id="1"]
[ext_resource type="Resource" path="res://weapons/data/ammo/{belt}.tres" id="2"]

[resource]
script = ExtResource("1")
display_name = "{nm}"
caliber_mm = {cal}
rpm = {float(rpm)}
muzzle_velocity = {float(v0)}
projectile_mass = {m}
round_mass = {rm}
ballistic_k = {kk}
dispersion_mrad = {disp}
damage = {float(dmg)}
tracer_every = 4
max_range = 1500.0
ammo_type = &"{at}"
belt = ExtResource("2")
research_key = &"{rk}"
''')
print("ok", len(AMMO), "Geschossarten", len(BELTS), "Gurte", len(WEAPONS), "Waffen")
