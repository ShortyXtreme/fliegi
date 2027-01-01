# -*- coding: utf-8 -*-
"""
Grafik „High-Poly + LOD“: Platz-Modelle und Bodenpersonal feiner und runder (numpy, ohne Blender,
ohne Neu-Bake). Läuft auf den fertigen GLBs aus build_airfield_props.py / build_crew.py und kopiert
ins Spiel (game/assets/ground/).

  python3 art/scripts/refine_props.py            # alle
  python3 art/scripts/refine_props.py fuel_truck # einzeln
  python3 art/scripts/refine_props.py --check

Je Modell: Unterteilung (mesh_refine.subdivide, Stufe 1; Box bleibt bitgleich -> Kollision, Wegsuche,
Stellplätze unverändert). Fahrzeuge zusätzlich Profilstollen als Geometrie auf jedem Rad (als weiteres
Primitiv im Radnetz, Lack per UV-Übertrag vom Reifen -> Verwitterung/Relief wie das Rad).
Figur: Gelenke/Gewichte werden mitgeteilt (Skelett, Animationen unverändert).
"""
import json, math, os, shutil, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mesh_refine as mr  # noqa: E402
from cut_damage_parts import glb_read, glb_write, compact, node_idx  # noqa: E402

ART = os.path.abspath(os.path.join(HERE, ".."))
GAME = os.path.abspath(os.path.join(ART, "..", "game", "assets", "ground"))
VERSION = 1
MIN_DISP = 0.0015   # m: kleinere Rundung lohnt die vierfachen Dreiecke nicht
CHECK = "--check" in sys.argv

# Modell -> (Datei, Knoten mit Stufe 1 (None = alle), Profilstollen an Knoten mit diesem Präfix)
# Bögen aus flachen Feldern: erst weich schattieren, dann zwei Stufen (Umriss rund)
SMOOTH = {"hangar": ({"roof", "frame"}, {"roof": 2, "frame": 1})}
JOBS = {
    "fuel_truck": ("ground/fuel_truck.glb", None, "wheel_"),
    "ammo_cart": ("ground/ammo_cart.glb", None, "wheel_"),
    "fuel_drum": ("ground/fuel_drum.glb", None, None),
    "extinguisher": ("ground/extinguisher.glb", None, None),
    "toolbox": ("ground/toolbox.glb", None, None),
    "hangar": ("ground/hangar.glb", {"roof", "frame"}, None),
    "fuel_depot": ("ground/fuel_depot.glb", {"depot", "drum_stack"}, None),
    "ammo_bunker": ("ground/ammo_bunker.glb", {"mound"}, None),
    "crew_mechanic": ("crew/crew_mechanic.glb", None, None),
}


def tread(j, binb, node_name, stats):
    """Profilstollen (zwei versetzte Reihen, schräg) auf dem Reifen des Radknotens."""
    n = j["nodes"][node_idx(j, node_name)]
    mesh = j["meshes"][n["mesh"]]
    p0 = mesh["primitives"][0]
    d, I = mr.read_prim(j, binb, p0)
    used = np.unique(I)
    P = d["POSITION"][used]
    c = (P.min(0) + P.max(0)) * 0.5
    C = np.cov((P - c).T)
    w, V = np.linalg.eigh(C)
    ax = V[:, 0]                      # dünnste Richtung = Achse
    ax = ax * np.sign(ax[np.argmax(np.abs(ax))])
    rel = P - c
    along = rel @ ax
    radial = rel - along[:, None] * ax
    rr = np.linalg.norm(radial, axis=1)
    R = rr.max()
    width = along.max() - along.min()
    # Lauffläche: Punkte am Außenrand -> ihre Breite
    tread_pts = rr > R * 0.955
    tw = (along[tread_pts].max() - along[tread_pts].min()) if tread_pts.sum() > 4 else width * 0.8
    tw = max(tw, width * 0.6)
    _, t1, t2 = mr.Geo.frame(ax)
    nblk = max(14, int(2 * math.pi * R / 0.11))
    g = mr.Geo()
    h = max(0.006, 0.025 * R)
    for row, off in ((0, 0.0), (1, 0.5)):
        for k in range(nblk):
            a = 2 * math.pi * (k + off) / nblk
            rd = math.cos(a) * t1 + math.sin(a) * t2
            tg = np.cross(ax, rd)
            side = (-1 if row == 0 else 1) * tw * 0.24
            ctr = c + ax * side + rd * (R - h * 0.1)
            ang = 0.35 * (1 if row == 0 else -1)
            u = math.cos(ang) * ax + math.sin(ang) * tg
            v = np.cross(rd, u)
            L = 2 * math.pi * R / nblk * 0.45
            g.box("TREAD", ctr, (tw * 0.42, h, L), basis=np.stack([u, rd, v], 1))
    # UV/Tangenten vom Reifen (nächster Punkt, gleiche Ausrichtung)
    src = {"P": d["POSITION"][used], "N": d["NORMAL"][used], "UV": d["TEXCOORD_0"][used],
           "T": d["TANGENT"][used] if "TANGENT" in d else np.tile([1.0, 0, 0, 1], (len(used), 1))}
    Pg, Ng = g.merged("TREAD")
    UV = np.zeros((len(Pg), 2)); T = np.zeros((len(Pg), 4))
    # nur Lauffläche als Spender
    m = tread_pts
    SP, SN, SU, ST = src["P"][m], src["N"][m], src["UV"][m], src["T"][m]
    for a0 in range(0, len(Pg), 256):
        dd = np.sum((Pg[a0:a0 + 256, None, :] - SP[None]) ** 2, -1)
        k = np.argmin(dd, 1)
        UV[a0:a0 + 256] = SU[k]; T[a0:a0 + 256] = ST[k]
    g.set_uv("TREAD", UV, T)
    # Stollen nicht über den alten Reifenradius hinaus (Box des Rades bleibt bitgleich): Spitzen abflachen
    dd = g.parts["TREAD"]
    for i, Pp in enumerate(dd["P"]):
        rel_ = Pp - c
        al = rel_ @ ax
        rad_ = rel_ - al[:, None] * ax
        rn = np.linalg.norm(rad_, axis=1)
        k = np.where(rn > R, R / np.maximum(rn, 1e-12), 1.0)
        dd["P"][i] = c + al[:, None] * ax + rad_ * k[:, None]
    tmp = g.to_mesh(j, binb, "_tmp", {"TREAD": p0.get("material", 0)})
    mesh["primitives"].append(j["meshes"][tmp]["primitives"][0])
    j["meshes"].pop(tmp)
    stats.setdefault("tread", {})[node_name] = g.tri_count()


def process(key):
    rel, only, tread_prefix = JOBS[key]
    path = os.path.join(ART, "models", rel)
    j, binb = glb_read(path)
    ex = j["asset"].setdefault("extras", {})
    if ex.get("hp_refine", 0) >= VERSION:
        print("schon verfeinert:", rel)
        return None
    stats = {"before": mr.tri_total(j)}
    W = mr.world_matrices(j)
    skinned = {i for i, n in enumerate(j["nodes"]) if "skin" in n}
    items = []
    for ni, n in enumerate(j["nodes"]):
        if "mesh" not in n or (only is not None and n["name"] not in only):
            continue
        for p in j["meshes"][n["mesh"]]["primitives"]:
            d, I = mr.read_prim(j, binb, p)
            used = np.unique(I)
            remap = np.full(len(d["POSITION"]), -1, np.int64); remap[used] = np.arange(len(used))
            d = {k: v[used] for k, v in d.items()}
            items.append({"d": d, "I": remap[I], "M": np.eye(4) if ni in skinned else W[ni], "prim": p, "node": n["name"]})
    orig = [(it["d"], it["I"]) for it in items]
    if key in SMOOTH:
        names, lv = SMOOTH[key]
        for it in items:
            if it["node"] in names:
                it["d"] = dict(it["d"])
                mr.smooth_normals(it["d"], it["I"])
        mr.subdivide(items)
        disp1 = {id(it): it["disp"] for it in items}
        mr.subdivide([it for it in items if lv.get(it["node"], 1) >= 2])
        for it in items:
            it["disp"] = max(it.get("disp", 0.0), disp1[id(it)])
    else:
        mr.subdivide(items)
    kept = 0
    for it, (d0, I0) in zip(items, orig):
        # ohne sichtbaren Nutzen (kantige Kästen, ebene Wände): alte Dreiecke behalten
        if it["disp"] < MIN_DISP:
            it["d"], it["I"] = d0, I0
            kept += 1
        mr.write_prim(j, binb, it["prim"], it["d"], it["I"])
    stats["unchanged_prims"] = kept
    if tread_prefix:
        for n in j["nodes"]:
            if "mesh" in n and n["name"].startswith(tread_prefix):
                tread(j, binb, n["name"], stats)
    ex["hp_refine"] = VERSION
    stats["after"] = mr.tri_total(j)
    return j, binb, stats, path


def main():
    keys = [a for a in sys.argv[1:] if not a.startswith("--")] or list(JOBS)
    report = {}
    for k in keys:
        r = process(k)
        if r is None:
            continue
        j, binb, stats, path = r
        report[k] = stats
        print(k, json.dumps(stats, ensure_ascii=False))
        if CHECK:
            continue
        nb = compact(j, binb)
        glb_write(path, j, nb)
        dst = os.path.join(GAME, os.path.basename(path))
        shutil.copyfile(path, dst)
        print("  geschrieben + kopiert:", os.path.basename(path), os.path.getsize(path))
    if not CHECK and report:
        rp = os.path.join(ART, "models", "ground", "ground_props.json")
        if os.path.exists(rp):
            meta = json.load(open(rp, encoding="utf-8"))
            hp = meta.setdefault("hp", {"note": "Grafik High-Poly + LOD: art/scripts/refine_props.py (Dreiecke vorher/nachher)"})
            for k, s in report.items():
                hp[k] = {"before": s["before"], "after": s["after"]}
            json.dump(meta, open(rp, "w", encoding="utf-8"), indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main()
