# -*- coding: utf-8 -*-
"""
Grafik „High-Poly + LOD“: Jäger „Falke“ (fighter_t1) feiner und runder, ohne Blender und ohne Neu-Bake.
Läuft nach cut_damage_parts.py auf den fertigen GLBs (eigen + Gegner) und kopiert das eigene ins Spiel.

  python3 art/scripts/refine_aircraft.py            # verfeinern, schreiben, kopieren
  python3 art/scripts/refine_aircraft.py --check    # nur zählen

Schritte:
  1. Cockpit-Öffnung: Rumpfhaut über dem Sitz exakt ausgeschnitten (Ebenen-Schnitt mit Interpolation
     aller Attribute, UV/Bake bleiben gültig).
  2. Unterteilung (mesh_refine.subdivide): Stufe 1 für alle sichtbaren Teile, Stufe 2 für dünne runde
     Teile ohne gemeinsame Punkte mit anderen (Fahrwerksbeine, Spornradgabel, MG, Tankstutzen).
  3. Neue Geometrie: Cockpit innen (Wanne, Instrumentenbrett mit Instrumenten, Sitz, Knüppel, Pedale,
     Gashebel, Süllrand), Kühlerklappe, Trimmklappen, Ruderscharniere, Scherenglieder, Bremsleitung,
     MG-Mündungen, Auspuff-Flammrohre. Eigene Knoten (ckp_*, hp_*), schlichte Materialien M_Ckp*/M_Hp*.
  4. rig.json: Abschnitt "hp" (Dreiecke je Teil, Sichtweiten).
Kollision (col_*), Marker, Bauteilnamen, Bruchkappen und Schadenszonen bleiben unverändert.
"""
import json, math, os, shutil, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mesh_refine as mr  # noqa: E402
from cut_damage_parts import glb_read, glb_write, compact, node_idx  # noqa: E402

ART = os.path.abspath(os.path.join(HERE, ".."))
MODELS = os.path.join(ART, "models")
GAME_GLB = os.path.abspath(os.path.join(ART, "..", "game", "vehicles", "aircraft", "models", "fighter_t1_game.glb"))
CHECK = "--check" in sys.argv
VERSION = 1

# Blender-Rohkoordinaten (Z oben, Nase -Y) -> Modell (glTF: Y oben, Nase +Z, Ursprung Schwerpunkt)
OFF_Y, OFF_Z = 0.10, -1.3993591


def B(x, y, z):
    return np.array([x, z + OFF_Y, -y + OFF_Z], float)


def from_model(p):
    p = np.asarray(p, float)
    return np.array([p[0], -(p[2] - OFF_Z), p[1] - OFF_Y])


# nicht unterteilen: Kollision, Munitionskästen (nur bei offener Klappe), Abzeichen, Bruchkappen, Propellerscheibe
SKIP_PREFIX = ("col_", "ammo_box_", "decal_", "cap_", "prop_disc",
               # dünne, fast ebene Ruder/Klappen: Rundung kaum sichtbar, Budget für Rumpf/Flügel
               "aileron_", "flap_", "elevator_", "rudder", "ammo_hatch_", "gear_door_")
# Stufe 2 nur für diese (wenn rissfrei möglich)
L2_NODES = {"tailwheel", "gear_main_L", "gear_main_R", "fuel_filler"}
L2_PRIM = {("fuselage", "M_Details"), ("wing_L", "M_Details"), ("wing_R", "M_Details"),
           ("wing_outer_L", "M_Details"), ("fin", "M_Details")}

# Cockpit-Öffnung (Blender-Koordinaten): zwischen Brett und Kopfstütze, oberhalb der Sülllinie
CKP_Y0, CKP_Y1, CKP_Z = -0.70, 0.40, 0.405


# ---------------------------------------------------------------------------- Rumpfform (wie build_game_aircraft.py)
def catmull(points, per_seg=12):
    P = np.array(points, dtype=float)
    P = np.vstack([P[0] * 2 - P[1], P, P[-1] * 2 - P[-2]])
    out = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(per_seg):
            t = k / per_seg
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(P[-2])
    return np.array(out)


FUS_TAB = [(-4.10, 0.29, 0.20, -0.33), (-3.95, 0.37, 0.29, -0.43), (-3.50, 0.45, 0.38, -0.55),
           (-2.70, 0.50, 0.44, -0.63), (-1.70, 0.53, 0.48, -0.68), (-0.80, 0.54, 0.50, -0.70),
           (0.00, 0.52, 0.52, -0.67), (0.90, 0.45, 0.50, -0.57), (1.90, 0.36, 0.44, -0.44),
           (2.90, 0.27, 0.37, -0.30), (3.80, 0.17, 0.31, -0.16), (4.45, 0.075, 0.26, -0.02),
           (4.72, 0.012, 0.22, 0.07)]
FUS = catmull(FUS_TAB, 4)
EX = 2.4


def fus(y):
    """(w, zt, zb) des Rumpfquerschnitts bei Blender-y."""
    return (float(np.interp(y, FUS[:, 0], FUS[:, 1])), float(np.interp(y, FUS[:, 0], FUS[:, 2])),
            float(np.interp(y, FUS[:, 0], FUS[:, 3])))


def fus_pt(y, a, sc=1.0):
    w, zt, zb = fus(y)
    zc, h = (zt + zb) / 2, (zt - zb) / 2
    c_, s_ = math.cos(a), math.sin(a)
    return (w * sc * math.copysign(abs(c_) ** (2 / EX), c_), y, zc + h * sc * math.copysign(abs(s_) ** (2 / EX), s_))


def fus_half_width_at(y, z, sc=1.0):
    w, zt, zb = fus(y)
    zc, h = (zt + zb) / 2, (zt - zb) / 2
    t = min(abs((z - zc) / (h * sc)), 1.0)
    return w * sc * (1 - t ** EX) ** (1 / EX)


# ---------------------------------------------------------------------------- Ebenen-Schnitt
def clip_tris(d, I, f):
    """Schneidet Dreiecke an der Fläche f(P) = 0 (linear in P) und behält f <= 0.
    Rückgabe neues (d, I) (nicht indiziert verschweißt: gemeinsame Schnittpunkte werden je Kante
    einmal erzeugt)."""
    P = d["POSITION"]
    fv = f(P)
    keep = []
    newv = {}
    add = {k: [] for k in d}
    nv = len(P)

    def cut(a, b):
        key = (min(a, b), max(a, b))
        if key in newv:
            return newv[key]
        t = fv[a] / (fv[a] - fv[b])
        for k, arr in d.items():
            v = arr[a] + (arr[b] - arr[a]) * t
            if k == "NORMAL":
                v = v / max(np.linalg.norm(v), 1e-12)
            if k == "TANGENT":
                v = v.copy(); v[3] = arr[a][3]
            add[k].append(v)
        newv[key] = nv + len(newv)
        return newv[key]

    for tri in I:
        s = fv[tri] <= 0
        n_in = int(s.sum())
        if n_in == 3:
            keep.append(tri)
        elif n_in == 0:
            continue
        else:
            # rotieren, sodass Sonderfall vorn steht
            for r in range(3):
                t = np.roll(tri, -r)
                ss = fv[t] <= 0
                if n_in == 1 and ss[0]:
                    break
                if n_in == 2 and not ss[0]:
                    break
            a, b, c = t
            if n_in == 1:
                keep.append([a, cut(a, b), cut(a, c)])
            else:
                ab, ac = cut(a, b), cut(a, c)
                keep.append([ab, b, c])
                keep.append([ab, c, ac])
    nd = {k: (np.concatenate([arr, np.array(add[k]).reshape(-1, arr.shape[1])]) if add[k] else arr) for k, arr in d.items()}
    return nd, np.array(keep, np.int64).reshape(-1, 3)


def drop_unused(d, I):
    used = np.unique(I)
    remap = np.full(len(d["POSITION"]), -1, np.int64)
    remap[used] = np.arange(len(used))
    return {k: v[used] for k, v in d.items()}, remap[I]


def cut_cockpit(d, I):
    """Rumpfhaut über dem Sitz entfernen (nur Haut der Rumpfröhre, nicht Rahmen/Kühler)."""
    Pm = d["POSITION"]
    Pb = np.array([from_model(p) for p in Pm])
    # Haut: Punkt liegt auf dem Rumpfquerschnitt (Superellipse) – Rahmen der Haube liegen außerhalb
    def on_skin(p):
        w, zt, zb = fus(p[1])
        zc, h = (zt + zb) / 2, (zt - zb) / 2
        v = abs(p[0] / w) ** EX + abs((p[2] - zc) / h) ** EX
        return abs(v - 1.0) < 0.06
    C = Pb[I].mean(1)
    skin = np.array([on_skin(c) for c in C])
    near = skin & (C[:, 1] > CKP_Y0 - 0.15) & (C[:, 1] < CKP_Y1 + 0.15) & (C[:, 2] > CKP_Z - 0.12)
    rest, cand = I[~near], I[near]
    # Öffnung = z > CKP_Z und Y0 < y < Y1: behalten, was z <= CKP_Z ODER y <= Y0 ODER y >= Y1
    fz = lambda P: np.array([from_model(p)[2] for p in P]) - CKP_Z
    fy0 = lambda P: np.array([from_model(p)[1] for p in P]) - CKP_Y0
    fy1 = lambda P: CKP_Y1 - np.array([from_model(p)[1] for p in P])
    d1, low = clip_tris(d, cand, fz)
    d2, high = clip_tris(d1, cand, lambda P: -fz(P))
    d3, front = clip_tris(d2, high, fy0)
    d4, back = clip_tris(d3, high, fy1)
    I2 = np.concatenate([rest, low, front, back])
    return drop_unused(d4, I2)


# ---------------------------------------------------------------------------- Verfeinerung
def collect(j, binb, W, pred):
    items = []
    for ni, n in enumerate(j["nodes"]):
        if "mesh" not in n or not pred(n["name"]):
            continue
        for pi, p in enumerate(j["meshes"][n["mesh"]]["primitives"]):
            d, I = mr.read_prim(j, binb, p)
            mat = j["materials"][p["material"]]["name"] if "material" in p else ""
            items.append({"d": d, "I": I, "M": W[ni], "node": n["name"], "mat": mat, "prim": p})
    return items


def refine(j, binb, stats):
    W = mr.world_matrices(j)
    items = collect(j, binb, W, lambda nm: not nm.startswith(SKIP_PREFIX))
    for it in items:
        it["d"], it["I"] = drop_unused(it["d"], it["I"])   # geschnittene Teile teilen sich Punktpuffer
        if it["node"] == "fuselage" and it["mat"] == "M_Fuselage":
            n0 = len(it["I"])
            it["d"], it["I"] = cut_cockpit(it["d"], it["I"])
            stats["cockpit_cut"] = (n0, len(it["I"]))
    t0 = sum(len(it["I"]) for it in items)
    mr.subdivide(items)
    cand = [k for k, it in enumerate(items) if it["node"] in L2_NODES or (it["node"], it["mat"]) in L2_PRIM]
    iso = mr.isolated(items, cand)
    l2 = [items[k] for k in cand if iso[k]]
    stats["l2"] = sorted("%s/%s" % (it["node"], it["mat"]) for it in l2)
    stats["l2_rejected"] = sorted("%s/%s" % (items[k]["node"], items[k]["mat"]) for k in cand if not iso[k])
    mr.subdivide(l2)
    for it in items:
        mr.write_prim(j, binb, it["prim"], it["d"], it["I"])
    stats["refined_tris"] = (t0, sum(len(it["I"]) for it in items))



# ---------------------------------------------------------------------------- neue Geometrie
MB2M = np.array([[1, 0, 0, 0], [0, 0, 1, OFF_Y], [0, -1, 0, OFF_Z], [0, 0, 0, 1]], float)

HP_MATS = {
    "M_CkpPaint": ([0.105, 0.115, 0.095, 1], 0.15, 0.72),  # Innenanstrich graugrün (linear)
    "M_CkpBlack": ([0.045, 0.045, 0.043, 1], 0.25, 0.55),  # Brett, Gehäuse
    "M_CkpFloor": ([0.10, 0.065, 0.035, 1], 0.0, 0.85),    # Bodenbretter
    "M_CkpDial": ([0.018, 0.018, 0.018, 1], 0.0, 0.28),    # Zifferblatt (glasig)
    "M_CkpWhite": ([0.86, 0.83, 0.70, 1], 0.0, 0.5),       # Zeiger, Teilstriche
    "M_CkpLeather": ([0.13, 0.065, 0.03, 1], 0.0, 0.62),   # Süllrand, Polster, Manschette
    "M_HpSteel": ([0.40, 0.40, 0.39, 1], 1.0, 0.42),       # Rohre, Stangen, Pedale
    "M_HpSoot": ([0.06, 0.045, 0.035, 1], 0.3, 0.85),      # Auspuffinneres, Mündungen
    "M_HpExhaust": ([0.24, 0.13, 0.075, 1], 0.55, 0.72),   # Flammrohr-Lippen (Rost)
    "M_HpRubber": ([0.03, 0.03, 0.03, 1], 0.0, 0.8),       # Bremsschlauch
}
# Sichtweiten (Spiel): ckp_* nur nah, hp_* mittel (AircraftVisual.HP_RANGES)


def node_items(j, binb, W, name):
    n = j["nodes"][node_idx(j, name)]
    out = []
    if "mesh" in n:
        for p in j["meshes"][n["mesh"]]["primitives"]:
            d, I = mr.read_prim(j, binb, p)
            d, I = drop_unused(d, I)
            M = W[node_idx(j, name)]
            P = d["POSITION"] @ M[:3, :3].T + M[:3, 3]
            Nn = mr._norm(d["NORMAL"] @ np.linalg.inv(M[:3, :3]))
            T = None
            if "TANGENT" in d:
                T = np.concatenate([mr._norm(d["TANGENT"][:, :3] @ M[:3, :3].T), d["TANGENT"][:, 3:]], 1)
            out.append({"mat": j["materials"][p["material"]]["name"], "P": P, "N": Nn, "UV": d.get("TEXCOORD_0"), "T": T})
    return out


def uv_from(geo, mat, src, probe=(0.0, 0.0, 0.0), single=False):
    """UV/Tangenten für neue Teile im Lackmaterial: vom nächsten Punkt gleicher Ausrichtung des
    Spenders (Modellraum) -> Lack, Bake, Verwitterung und Gegner-Bemalung passen."""
    P, N = geo.merged(mat)
    S = np.concatenate([s["P"] for s in src]); SN = np.concatenate([s["N"] for s in src])
    SU = np.concatenate([s["UV"] for s in src]); ST = np.concatenate([s["T"] for s in src])
    UV = np.zeros((len(P), 2)); T = np.zeros((len(P), 4))
    for a in range(0, len(P), 256):
        p, n = P[a:a + 256] + np.asarray(probe, float), N[a:a + 256]
        d2 = np.sum((p[:, None, :] - S[None]) ** 2, -1)
        d2 = d2 + 0.02 * (1.0 - np.clip(n @ SN.T, -1, 1))   # gleiche Seite bevorzugen
        k = np.argmin(d2, 1)
        UV[a:a + 256] = SU[k]; T[a:a + 256] = ST[k]
    if single:
        # kleine Teile: je Seite eine Lackstelle (Normal-Map des Spenders passt sonst nicht zur Form)
        for sgn in (1.0, -1.0):
            m = np.sum(N * N[0], 1) * sgn > 0.3 if sgn > 0 else np.sum(N * N[0], 1) <= 0.3
            if m.any():
                k = np.nonzero(m)[0][0]
                UV[m] = UV[k]
    geo.set_uv(mat, UV, T)


def place(j, binb, W, geo, parent, name, mats, translation_model=None, stats=None):
    """geo im Modellraum -> Knoten name unter parent (optional mit eigenem Drehpunkt)."""
    Mp = W[node_idx(j, parent)]
    Minv = np.linalg.inv(Mp)
    t_local = None
    if translation_model is not None:
        t_local = Minv[:3, :3] @ np.asarray(translation_model, float) + Minv[:3, 3]
        T = np.eye(4); T[:3, 3] = -t_local
        Minv = T @ Minv
    geo.transform(Minv)
    mesh = geo.to_mesh(j, binb, name, mats)
    mr.add_node(j, parent, name, mesh, translation=t_local)
    if stats is not None:
        stats.setdefault("hp_parts", {})[name] = geo.tri_count()


def gauge(g, cx, cz, y, R, rng, ticks=8):
    """Rundinstrument auf dem Brett (Blender-Koordinaten, Blick +y)."""
    c = np.array([cx, y, cz])
    ax = np.array([0, 1.0, 0])
    prof = [(0.0, R + 0.008), (0.011, R + 0.008), (0.0135, R + 0.002), (0.004, R)]
    g.lathe("M_CkpBlack", c, ax, prof, 28)
    _, t1, t2 = mr.Geo.frame(ax)
    ang = 2 * np.pi * np.arange(28) / 28
    ring = c + 0.004 * ax + R * (np.cos(ang)[:, None] * t1 + np.sin(ang)[:, None] * t2)
    g.fan("M_CkpDial", c + 0.004 * ax, ring, ax)
    for k in range(ticks):
        a = -2.4 + 4.8 * k / (ticks - 1)
        dirv = np.array([math.sin(a), 0, math.cos(a)])
        L = 0.16 * R if k % 2 == 0 else 0.09 * R
        p = c + 0.0048 * ax + dirv * (0.86 * R - L / 2)
        side = np.cross(ax, dirv)
        g.box("M_CkpWhite", p, (0.0035, L, 0.0008), basis=np.stack([side, dirv, ax], 1))
    a = rng.uniform(-2.0, 2.0)
    dirv = np.array([math.sin(a), 0, math.cos(a)])
    side = np.cross(ax, dirv)
    g.box("M_CkpWhite", c + 0.0056 * ax + dirv * 0.33 * R, (0.0032, 0.78 * R, 0.0008), basis=np.stack([side, dirv, ax], 1))
    g.cyl("M_CkpBlack", c + 0.005 * ax, c + 0.0075 * ax, 0.08 * R, 16)


def build_cockpit(j, binb, W, mats, stats):
    rng = np.random.default_rng(1939)
    g = mr.Geo()
    zf = 0.0
    ys = np.linspace(CKP_Y0 - 0.004, CKP_Y1 + 0.004, 16)
    # Wannenwände (innen, 4,5 % unter der Haut) und Boden
    for s in (1.0, -1.0):
        zs = np.linspace(zf, CKP_Z + 0.004, 12)
        P = np.array([[(s * fus_half_width_at(y, z, 0.955), y, z) for y in ys] for z in zs])
        g.sheet("M_CkpPaint", P, toward=(0, 0.0, 0.2))
        # Stringer/Spanten innen (flache Leisten)
        for yy in (CKP_Y0 + 0.3, CKP_Y1 - 0.2):
            pts = [(s * (fus_half_width_at(yy, z, 0.955) - 0.006), yy, z) for z in np.linspace(zf + 0.03, CKP_Z - 0.02, 10)]
            g.tube("M_CkpPaint", pts, 0.008, 6)
    xs = np.linspace(-1, 1, 9)
    P = np.array([[(u * fus_half_width_at(y, zf, 0.955), y, zf) for u in xs] for y in ys])
    g.sheet("M_CkpFloor", P, toward=(0, 0, 1.0))
    # Brett (D-Form) und Rückwand
    def dplate(y, top_sc, mat, toward):
        w, zt, zb = fus(y)
        zc, h = (zt + zb) / 2, (zt - zb) / 2
        zs = np.linspace(zf, zc + h * top_sc - 0.002, 14)
        P = np.array([[(u * fus_half_width_at(y, z, 0.95), y, z) for u in xs] for z in zs])
        g.sheet(mat, P, toward=toward)
    YP = CKP_Y0 + 0.035
    dplate(YP, 0.95, "M_CkpBlack", (0, 1.0, 0.3))
    dplate(CKP_Y1 - 0.004, 0.95, "M_CkpPaint", (0, -1.0, 0.3))
    # Instrumente
    for (x, z, R) in ((0.115, 0.37, 0.040), (0.0, 0.375, 0.042), (-0.115, 0.37, 0.040),
                      (0.175, 0.265, 0.034), (0.06, 0.262, 0.036), (-0.06, 0.262, 0.036), (-0.175, 0.265, 0.034),
                      (0.11, 0.165, 0.026), (-0.11, 0.165, 0.026), (0.0, 0.17, 0.03)):
        gauge(g, x, z, YP + 0.002, R, rng)
    # Schalter und Kipphebel unten am Brett
    for k in range(5):
        x = -0.12 + k * 0.06
        g.cyl("M_HpSteel", (x, YP + 0.002, 0.085), (x, YP + 0.03, 0.093), 0.004, 10)
    # Sitz (Schale, Polster, Stützen)
    g.rbox("M_CkpPaint", (0, 0.24, 0.31), (0.36, 0.27, 0.035), 0.014, 2)
    rot = np.array([[1, 0, 0], [0, math.cos(0.18), -math.sin(0.18)], [0, math.sin(0.18), math.cos(0.18)]])
    g.rbox("M_CkpPaint", (0, 0.375, 0.47), (0.37, 0.03, 0.30), 0.013, 2, basis=rot)
    for s in (1, -1):
        g.rbox("M_CkpPaint", (s * 0.18, 0.27, 0.38), (0.025, 0.27, 0.15), 0.01, 2)
        g.tube("M_HpSteel", [(s * 0.14, 0.2, 0.295), (s * 0.14, 0.24, 0.15), (s * 0.14, 0.28, zf + 0.005)], 0.011, 10)
    g.rbox("M_CkpLeather", (0, 0.235, 0.335), (0.30, 0.22, 0.03), 0.013, 2)
    g.rbox("M_CkpLeather", (0, 0.352, 0.47), (0.30, 0.025, 0.22), 0.011, 2, basis=rot)
    # Gurte über den Sitzrand
    for s in (1, -1):
        g.tube("M_CkpLeather", [(s * 0.09, 0.40, 0.6), (s * 0.09, 0.37, 0.55), (s * 0.085, 0.33, 0.5)], 0.008, 6)
    # Pedale
    g.tube("M_HpSteel", [(-0.17, -0.52, 0.04), (0.17, -0.52, 0.04)], 0.010, 12)
    for s in (1, -1):
        rp = np.array([[1, 0, 0], [0, math.cos(-0.5), -math.sin(-0.5)], [0, math.sin(-0.5), math.cos(-0.5)]])
        g.rbox("M_HpSteel", (s * 0.12, -0.55, 0.09), (0.075, 0.012, 0.12), 0.005, 2, basis=rp)
        g.tube("M_HpSteel", [(s * 0.12, -0.52, 0.04), (s * 0.12, -0.55, 0.05)], 0.008, 8)
    # Gashebel-Quadrant links (+x = Pilot links), Trimmrad, Funkgerät rechts
    g.rbox("M_CkpBlack", (0.37, -0.28, 0.29), (0.05, 0.24, 0.06), 0.01, 2)
    g.tube("M_HpSteel", [(0.36, -0.26, 0.31), (0.355, -0.30, 0.37), (0.35, -0.32, 0.41)], 0.0065, 8)
    g.lathe("M_SvcRed", (0.35, -0.32, 0.41), (0, 0, 1), [(-0.018, 0.0005), (-0.012, 0.013), (0.0, 0.018), (0.012, 0.013), (0.018, 0.0005)], 20)
    g.lathe("M_CkpBlack", (0.385, 0.02, 0.22), (1, 0, 0), [(-0.012, 0.045), (-0.010, 0.058), (0.010, 0.058), (0.012, 0.045)], 32, cap0=True, cap1=True)
    g.rbox("M_CkpBlack", (-0.36, -0.05, 0.27), (0.07, 0.26, 0.11), 0.012, 2)
    for k in range(3):
        g.cyl("M_HpSteel", (-0.325, -0.13 + k * 0.07, 0.28), (-0.31, -0.13 + k * 0.07, 0.28), 0.011, 16, bevel=0.003)
    # Süllrand (Leder) rund um die Öffnung
    def arc(y, a0, a1, n=22):
        return [fus_pt(y, a) for a in np.linspace(a0, a1, n)]
    w, zt, zb = fus(CKP_Y0)
    def a_at(y, z):
        w, zt, zb = fus(y)
        zc, h = (zt + zb) / 2, (zt - zb) / 2
        sv = min(1.0, max(0.0, (z - zc) / h)) ** (EX / 2)
        return math.asin(sv)
    for s in (1, -1):
        pts = [(s * fus_half_width_at(y, CKP_Z, 1.0), y, CKP_Z + 0.004) for y in np.linspace(CKP_Y0 - 0.01, CKP_Y1 + 0.01, 18)]
        g.tube("M_CkpLeather", pts, 0.019, 10)
    for y in (CKP_Y0, CKP_Y1):
        a0 = a_at(y, CKP_Z)
        pts = [(p[0], p[1], p[2] + 0.004) for p in arc(y, a0 - 0.02, math.pi - a0 + 0.02)]
        g.tube("M_CkpLeather", pts, 0.019, 10)
    g.transform(MB2M)
    place(j, binb, W, g, "fuselage", "ckp_interior", mats, stats=stats)
    # Knüppel (eigener Knoten, Drehpunkt am Fuß)
    piv = np.array([0, -0.13, zf + 0.02])
    g = mr.Geo()
    g.lathe("M_CkpLeather", piv, (0, 0, 1), [(0, 0.055), (0.02, 0.05), (0.05, 0.03), (0.075, 0.016), (0.085, 0.013)], 24, cap0=True)
    g.tube("M_HpSteel", [piv, piv + (0, -0.005, 0.15), piv + (0, -0.012, 0.32)], 0.011, 14)
    top = piv + (0, -0.012, 0.32)
    g.cyl("M_CkpBlack", top, top + (0, -0.006, 0.10), 0.017, 20, bevel=0.006)
    g.rbox("M_CkpBlack", top + (0, -0.03, 0.065), (0.012, 0.02, 0.025), 0.004, 2)
    g.cyl("M_SvcRed", top + (0, -0.006, 0.10), top + (0, -0.006, 0.108), 0.007, 12)
    g.transform(MB2M)
    place(j, binb, W, g, "fuselage", "ckp_stick", mats, translation_model=B(*piv), stats=stats)


def build_exterior(j, binb, W, mats, stats):
    # --- Auspuff: Flammrohr-Mündungen (Lippe, rußiges Inneres)
    g = mr.Geo()
    for sgn in (1, -1):
        for k in range(6):
            y = -3.55 + k * 0.17
            w, zt, zb = fus(y)
            x0 = sgn * w * 0.93
            p0 = np.array([x0, y, 0.10]); p1 = np.array([x0 + sgn * 0.085, y + 0.06, 0.08])
            ax = (p1 - p0) / np.linalg.norm(p1 - p0)
            g.lathe("M_HpExhaust", p1, ax,
                    [(-0.004, 0.0345), (0.004, 0.0355), (0.007, 0.033), (0.006, 0.026), (-0.02, 0.025)], 16)
            g.fan("M_HpSoot", p1 - 0.02 * ax, [p1 - 0.02 * ax + 0.025 * v for v in _ring(ax, 16)], ax)
    g.transform(MB2M)
    place(j, binb, W, g, "fuselage", "hp_exhaust", mats, stats=stats)
    # --- Kühlerklappe und Einlaufgitter
    g = mr.Geo()
    rk = np.array([[1, 0, 0], [0, math.cos(0.2), -math.sin(0.2)], [0, math.sin(0.2), math.cos(0.2)]])
    g.rbox("M_Fuselage", (0, 0.56, -0.855), (0.54, 0.20, 0.012), 0.005, 2, basis=rk)
    for s in (1, -1):
        g.box("M_Fuselage", (s * 0.265, 0.55, -0.82), (0.008, 0.18, 0.07), basis=rk)
    g.box("M_HpSoot", (0, 0.49, -0.77), (0.50, 0.01, 0.15))
    for k in range(13):
        x = -0.216 + k * 0.036
        g.box("M_CkpBlack", (x, -1.02, -0.76), (0.004, 0.02, 0.16))
    for z in (-0.81, -0.76, -0.71):
        g.box("M_CkpBlack", (0, -1.025, z), (0.46, 0.012, 0.004))
    g.transform(MB2M)
    uv_from(g, "M_Fuselage", [s for s in node_items(j, binb, W, "fuselage") if s["mat"] == "M_Fuselage"])
    place(j, binb, W, g, "fuselage", "hp_radiator", mats, stats=stats)
    # --- Antenne: Isolatoren
    g = mr.Geo()
    for c in ((0, 1.12, 0.98), (0, 4.45, 1.45)):
        g.lathe("M_CkpWhite", c, (0, 1, 0), [(-0.025, 0.002), (-0.018, 0.009), (0.018, 0.009), (0.025, 0.002)], 16)
    g.transform(MB2M)
    place(j, binb, W, g, "fuselage", "hp_antenna", mats, stats=stats)
    # --- MG-Mündungen (Mündungsfeuerdämpfer) und Pitotrohr
    for side in ("L", "R"):
        src = [s for s in node_items(j, binb, W, "wing_" + side) if s["mat"] == "M_Details"]
        P = np.concatenate([s["P"] for s in src])
        sel = P[np.abs(np.abs(P[:, 0]) - 2.35) < 0.08]
        tip = sel[np.argmax(sel[:, 2])]
        base = sel[np.argmin(sel[:, 2])]
        ax = np.array([0, 0, 1.0])
        c = np.array([np.mean(sel[:, 0]), np.median(sel[sel[:, 2] > tip[2] - 0.2][:, 1]), tip[2]])
        g = mr.Geo()
        g.lathe("M_HpSteel", c - ax * 0.09, ax, [(0.0, 0.0205), (0.075, 0.0215), (0.085, 0.025), (0.118, 0.025), (0.12, 0.018), (0.105, 0.012)], 28)
        g.fan("M_HpSoot", c + ax * 0.105, [c + ax * 0.105 + 0.012 * v for v in _ring(ax, 28)], ax)
        for k in range(6):
            a = k * math.pi / 3
            d = np.array([math.cos(a), math.sin(a), 0]) * 0.0255
            g.box("M_HpSoot", c + ax * 0.03 + d, (0.004, 0.004, 0.05) if False else (0.006, 0.006, 0.05),
                  basis=np.stack([np.cross(ax, d / np.linalg.norm(d)), d / np.linalg.norm(d), ax], 1))
        place(j, binb, W, g, "wing_" + side, "hp_muzzle_" + side, mats, stats=stats)
    src = [s for s in node_items(j, binb, W, "wing_outer_L") if s["mat"] == "M_Details"]
    if src:
        P = np.concatenate([s["P"] for s in src])
        tip = P[np.argmax(P[:, 2])]
        root = P[np.argmin(P[:, 2])]
        g = mr.Geo()
        ax = mr._norm(tip - root)
        g.lathe("M_HpSteel", root, ax, [(0.0, 0.016), (0.08, 0.014), (np.linalg.norm(tip - root) - 0.06, 0.0115),
                                        (np.linalg.norm(tip - root), 0.007), (np.linalg.norm(tip - root) + 0.004, 0.0035)], 24)
        # Mast unter dem Flügel
        mast0 = root + ax * 0.10 + np.array([0, 0.045, 0])
        g.rbox("M_HpSteel", mast0 + np.array([0, -0.03, 0]), (0.012, 0.07, 0.06), 0.005, 2)
        place(j, binb, W, g, "wing_outer_L", "hp_pitot", mats, stats=stats)
    # --- Trimmklappen (Höhenruder L/R, Seitenruder, Querruder links), Lack vom Ruder
    def te_tab(node, span_axis, lo, hi, chord=0.065, th=0.006, name=None, mat="M_Wings"):
        src = [s for s in node_items(j, binb, W, node) if s["mat"] == mat]
        P = np.concatenate([s["P"] for s in src])
        # Hinterkante: je Spannweiten-Station (gerundet) der hinterste Punkt, dazwischen interpoliert
        key = np.round(P[:, span_axis], 3)
        te = []
        for u in np.unique(key):
            q = P[key == u]
            te.append(q[np.argmin(q[:, 2])])
        te = np.array(sorted(te, key=lambda v: v[span_axis]))
        stations = np.linspace(lo, hi, 7)
        C = np.stack([np.interp(stations, te[:, span_axis], te[:, k]) for k in range(3)], 1)
        aft = np.array([0, 0, -1.0])
        thick = np.zeros(3); thick[1 if span_axis == 0 else 0] = 1.0
        g = mr.Geo()
        front = C - aft * 0.012
        back = C + aft * chord
        for sgn in (1, -1):
            Pg = np.stack([front + thick * sgn * th * 0.5, back + thick * sgn * th * 0.15], 0)
            g.sheet(mat, Pg, toward=C.mean(0) + thick * sgn)
        g.sheet(mat, np.stack([back + thick * th * 0.15, back - thick * th * 0.15], 0), toward=C.mean(0) + aft)
        for e in (0, -1):
            out = np.zeros(3); out[span_axis] = -1.0 if e == 0 else 1.0
            Pe = np.stack([[front[e] + thick * th * 0.5, back[e] + thick * th * 0.15],
                           [front[e] - thick * th * 0.5, back[e] - thick * th * 0.15]], 0)
            g.sheet(mat, Pe, toward=C[e] + out)
        # Scharnierspalt (dunkle Linie oben und unten)
        for sgn in (1, -1):
            gap = front + aft * 0.012 + thick * sgn * (th * 0.5 + 0.0006)
            g.sheet("M_HpSoot", np.stack([gap - aft * 0.0015, gap + aft * 0.0015], 0), toward=C.mean(0) + thick * sgn * 2)
        # Ruderhorn und Stoßstange auf der Oberseite
        mid = C[3]
        g.box("M_HpSteel", mid + thick * 0.016 + aft * 0.005, (0.003, 0.03, 0.025) if span_axis == 0 else (0.03, 0.003, 0.025),
              basis=np.eye(3) if span_axis == 0 else np.array([[0, 1, 0], [1, 0, 0], [0, 0, 1.0]]))
        g.tube("M_HpSteel", [mid + thick * 0.024 + aft * 0.005, mid + thick * 0.012 - aft * 0.14], 0.0025, 8)
        uv_from(g, mat, src, probe=-aft * 0.07, single=True)   # Lack etwas vor der Hinterkante (nicht Atlasrand)
        place(j, binb, W, g, node, name, mats, stats=stats)
    te_tab("elevator_L", 0, 0.45, 0.95, name="hp_trim_elev_L")
    te_tab("elevator_R", 0, -0.95, -0.45, name="hp_trim_elev_R")
    te_tab("aileron_L", 0, 3.55, 3.95, chord=0.05, name="hp_trim_ail_L")
    te_tab("rudder", 1, 0.55, 1.0, chord=0.06, name="hp_trim_rudder", mat="M_Fuselage")
    # --- Scharnierverkleidungen unter den Querrudern (Spaltabdeckung)
    for side, sg in (("L", 1.0), ("R", -1.0)):
        src = [s for s in node_items(j, binb, W, "wing_outer_" + side) if s["mat"] == "M_Wings"]
        P = np.concatenate([s["P"] for s in src]); Nn = np.concatenate([s["N"] for s in src])
        g = mr.Geo()
        for x in (3.2, 3.8, 4.4):
            q = (np.abs(P[:, 0] - sg * x) < 0.06) & (Nn[:, 1] < -0.5)
            Q = P[q]
            if len(Q) == 0:
                continue
            k = np.argmin(Q[:, 2])
            p = Q[k]
            g.lathe("M_Wings", p + np.array([0, -0.005, 0.07]), (0, 0, -1), [(0, 0.004), (0.03, 0.016), (0.08, 0.017), (0.10, 0.01), (0.105, 0.002)], 16)
        uv_from(g, "M_Wings", src)
        place(j, binb, W, g, "wing_outer_" + side, "hp_hinges_" + side, mats, stats=stats)
    # --- Fahrwerk: Scherenglied, Bremsleitung, Achsmutter
    for side, sgn in (("L", 1.0), ("R", -1.0)):
        Pt = np.array([sgn * 1.85, -1.45, -0.24]); Bt = np.array([sgn * 1.84, -1.75, -1.58])
        W_ = np.array([sgn * 1.70, -1.75, -1.58])
        K = Pt + 0.55 * (Bt - Pt)
        g = mr.Geo()
        front = np.array([0, -1.0, 0])
        a = K + (Bt - K) * 0.15 + front * 0.05
        b = K + (Bt - K) * 0.55 + front * 0.11
        c = Bt + np.array([0, 0, 0.10]) + front * 0.05
        g.tube("M_HpSteel", [K + front * 0.03, a, b], 0.009, 10)
        g.tube("M_HpSteel", [b, c, Bt + np.array([0, 0, 0.08]) + front * 0.03], 0.009, 10)
        g.cyl("M_HpSteel", b - np.array([0.015, 0, 0]), b + np.array([0.015, 0, 0]), 0.011, 14)
        line = [Pt + np.array([-sgn * 0.05, 0.03, 0]), K + np.array([-sgn * 0.055, 0.035, 0]),
                Bt + np.array([-sgn * 0.045, 0.035, 0.12]), W_ + np.array([sgn * 0.06, 0.03, 0.07])]
        from_pts = []
        for i in range(len(line) - 1):
            for t in np.linspace(0, 1, 6, endpoint=False):
                from_pts.append(line[i] + (line[i + 1] - line[i]) * t)
        from_pts.append(line[-1])
        g.tube("M_HpRubber", from_pts, 0.0055, 8)
        g.transform(MB2M)
        place(j, binb, W, g, "gear_main_" + side, "hp_gear_" + side, mats, stats=stats)
        g = mr.Geo()
        hub = W_ - np.array([sgn * 0.066, 0, 0])
        g.lathe("M_HpSteel", hub, (-sgn, 0, 0), [(0, 0.05), (0.012, 0.05), (0.02, 0.03), (0.028, 0.012), (0.03, 0.001)], 24)
        for k in range(6):
            a_ = k * math.pi / 3
            bolt = hub + np.array([0, math.cos(a_), math.sin(a_)]) * 0.11
            g.cyl("M_HpSteel", bolt, bolt - np.array([sgn * 0.012, 0, 0]), 0.009, 8)
        g.transform(MB2M)
        place(j, binb, W, g, "wheel_main_" + side, "hp_hub_" + side, mats, stats=stats)


def _ring(ax, n):
    _, t1, t2 = mr.Geo.frame(ax)
    a = 2 * np.pi * np.arange(n) / n
    return np.cos(a)[:, None] * t1 + np.sin(a)[:, None] * t2


def add_details(j, binb, stats):
    mats = mr.ensure_materials(j, HP_MATS)
    W = mr.world_matrices(j)
    build_cockpit(j, binb, W, mats, stats)
    W = mr.world_matrices(j)
    build_exterior(j, binb, W, mats, stats)


def process(path):
    j, binb = glb_read(path)
    ex = j["asset"].setdefault("extras", {})
    if ex.get("hp_refine", 0) >= VERSION:
        print("schon verfeinert:", path)
        return None
    stats = {"before": mr.tri_total(j)}
    refine(j, binb, stats)
    add_details(j, binb, stats)
    ex["hp_refine"] = VERSION
    stats["after"] = mr.tri_total(j)
    return j, binb, stats


def main():
    own = os.path.join(MODELS, "fighter_t1_game.glb")
    enemy = os.path.join(MODELS, "fighter_t1_game_enemy.glb")
    res = {}
    for path in (own, enemy):
        r = process(path)
        if r is None:
            continue
        j, binb, stats = r
        print(os.path.basename(path), json.dumps(stats, ensure_ascii=False))
        res[path] = r
    if CHECK or not res:
        return
    for path, (j, binb, stats) in res.items():
        nb = compact(j, binb)
        glb_write(path, j, nb)
        print("geschrieben:", path, os.path.getsize(path))
    if own in res:
        shutil.copyfile(own, GAME_GLB)
        print("kopiert:", GAME_GLB)
        st = res[own][2]
        rp = os.path.join(MODELS, "fighter_t1_rig.json")
        rig = json.load(open(rp, encoding="utf-8"))
        rig["hp"] = {"note": ("Grafik High-Poly + LOD (art/scripts/refine_aircraft.py, ohne Blender): Unterteilung "
                              "Stufe 1 (Phong/Hermite), Stufe 2 für dünne runde Teile, Cockpit-Öffnung und -Einbauten "
                              "(ckp_*), Kleinteile (hp_*). Sichtweiten im Spiel: MeshDetail.RANGES."),
                     "triangles_before": st["before"], "triangles_after": st["after"],
                     "refined": st["refined_tris"], "level2": st["l2"], "parts": st.get("hp_parts", {})}
        rig["lod"] = ("LOD0 aus refine_aircraft.py; Godot erzeugt LOD1..n beim Import (meshes/generate_lods = an), "
                      "Schwelle je Texturstufe (MeshDetail.LOD_THRESHOLD); ckp_*/hp_* mit Sichtweite.")
        rig["file_sizes_mb"] = {os.path.basename(pth): round(os.path.getsize(pth) / 1e6, 2) for pth in res}
        json.dump(rig, open(rp, "w", encoding="utf-8"), indent=2, ensure_ascii=False)
        print("rig.json ergänzt")


if __name__ == "__main__":
    main()
