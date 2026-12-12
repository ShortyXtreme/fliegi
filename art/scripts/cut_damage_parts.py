# -*- coding: utf-8 -*-
"""
Schadensmodell P4: Modellschnitt des Jaegers "Falke" fuer Bauteil-Schaden und Abtrennung
(docs/recherche_schadensmodell.md §4.7.3). Reines Python/numpy, ohne Blender: arbeitet
verlustfrei auf den fertigen GLBs (Muster wie --add-service-parts in build_game_aircraft.py),
Geometrie, UVs, gebackene Texturen und Materialien bleiben unveraendert.

Aufruf (aus dem Repo-Wurzelordner):
  python3 art/scripts/cut_damage_parts.py            # schneidet eigene + Gegner-GLB, kopiert ins Spiel
  python3 art/scripts/cut_damage_parts.py --check    # nur pruefen/ausgeben, nichts schreiben

Schnitte (Modellsystem: Y oben, Nase +Z, Pilot-links = +X):
  - Fluegel je Seite: wing_L (Wurzel, |x| < 2,9) -> Kind wing_outer_L (2,9 .. 4,65) -> Kind wing_tip_L
    (Bauteil-Id wingtip_L; der Knotenname wingtip_L ist schon der Marker der Fluegelspitze).
    Querruder und Abzeichen haengen am Aussenfluegel, Klappe/Fahrwerk/MG-Klappe an der Wurzel.
  - Hoehenleitwerk: stabilizer (ohne Netz) -> stab_L / stab_R.
  - Hoehenruder: elevator (Drehpunkt, ohne Netz) -> elevator_L / elevator_R (drehen gemeinsam).
  - Seitenleitwerk: fin (aus dem Rumpfnetz herausgeloest) -> Kinder rudder, decal_fin_L/R.
  - Kabinendach: canopy (schon getrennt).
  - Bruchkappen je Schnitt: cap_<teil>_stump (am Elternteil) und cap_<teil>_break (am Teil):
    gezackter Querschnitt plus Holmstummel, Material M_BreakEdge (Zinkchromat/Rohmetall).
    Im Spiel standardmaessig versteckt (AircraftVisual), beim Abtrennen sichtbar (P6).
  - rig.json: Abschnitt "damage_parts" (Knoten, Elternknoten, Kappen, Material).
Die Teilung erfolgt je Dreieck nach dem Schwerpunkt; die Vereinigung aller Teile ist exakt das
alte Netz (keine sichtbare Aenderung, solange nichts abgetrennt ist). Der Rand entlang der
Dreieckskanten ergibt die unregelmaessige Bruchkante.
"""
import json, os, struct, sys, shutil
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.abspath(os.path.join(HERE, ".."))
MODELS = os.path.join(ART, "models")
GAME_GLB = os.path.abspath(os.path.join(ART, "..", "game", "vehicles", "aircraft", "models", "fighter_t1_game.glb"))
CHECK = "--check" in sys.argv
COMPACT_ONLY = "--compact" in sys.argv

ROOT_END = 2.9
OUTER_END = 4.65
STAB_CAP_X = 0.3
SEED = 1940


# ---------------------------------------------------------------------------- GLB
def glb_read(path):
    b = open(path, "rb").read()
    off, j, binb = 12, None, b""
    while off < len(b):
        ln, ty = struct.unpack_from("<II", b, off)
        if ty == 0x4E4F534A:
            j = json.loads(b[off + 8:off + 8 + ln].decode("utf-8"))
        elif ty == 0x004E4942:
            binb = b[off + 8:off + 8 + ln]
        off += 8 + ln
    return j, bytearray(binb)


def glb_write(path, j, binb):
    while len(binb) % 4:
        binb += b"\0"
    j["buffers"][0]["byteLength"] = len(binb)
    js = json.dumps(j, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(binb))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binb), 0x004E4942) + bytes(binb)
    open(path, "wb").write(out)


def compact(j, binb):
    """Schadensmodell Teil 2: nach dem Schnitt nicht mehr benutzte Netze (alte Gesamtnetze wing_L,
    fuselage ...) samt ihrer Accessoren/Puffer-Abschnitte entfernen und den Binärpuffer neu packen."""
    used_m = sorted({n["mesh"] for n in j["nodes"] if "mesh" in n})
    mmap = {o: i for i, o in enumerate(used_m)}
    j["meshes"] = [j["meshes"][o] for o in used_m]
    for n in j["nodes"]:
        if "mesh" in n:
            n["mesh"] = mmap[n["mesh"]]
    used_a = set()
    for m in j["meshes"]:
        for p in m["primitives"]:
            used_a.update(p["attributes"].values())
            if "indices" in p:
                used_a.add(p["indices"])
            for t in p.get("targets", []):
                used_a.update(t.values())
    for sk in j.get("skins", []):
        if "inverseBindMatrices" in sk:
            used_a.add(sk["inverseBindMatrices"])
    for an in j.get("animations", []):
        for sm in an["samplers"]:
            used_a.update((sm["input"], sm["output"]))
    used_a = sorted(used_a)
    amap = {o: i for i, o in enumerate(used_a)}
    j["accessors"] = [j["accessors"][o] for o in used_a]
    def remap_a(d):
        return {k: amap[v] for k, v in d.items()}
    for m in j["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = remap_a(p["attributes"])
            if "indices" in p:
                p["indices"] = amap[p["indices"]]
            if "targets" in p:
                p["targets"] = [remap_a(t) for t in p["targets"]]
    for sk in j.get("skins", []):
        if "inverseBindMatrices" in sk:
            sk["inverseBindMatrices"] = amap[sk["inverseBindMatrices"]]
    for an in j.get("animations", []):
        for sm in an["samplers"]:
            sm["input"], sm["output"] = amap[sm["input"]], amap[sm["output"]]
    used_bv = sorted({a["bufferView"] for a in j["accessors"] if "bufferView" in a}
                     | {im["bufferView"] for im in j.get("images", []) if "bufferView" in im})
    bmap = {}
    nb = bytearray()
    views = []
    for o in used_bv:
        bv = dict(j["bufferViews"][o])
        while len(nb) % 4:
            nb += b"\0"
        start = bv.get("byteOffset", 0)
        data = binb[start:start + bv["byteLength"]]
        bv["byteOffset"] = len(nb)
        nb += data
        bmap[o] = len(views)
        views.append(bv)
    j["bufferViews"] = views
    for a in j["accessors"]:
        if "bufferView" in a:
            a["bufferView"] = bmap[a["bufferView"]]
    for im in j.get("images", []):
        if "bufferView" in im:
            im["bufferView"] = bmap[im["bufferView"]]
    return nb


def acc(j, binb, i):
    T = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}
    N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    a = j["accessors"][i]
    bv = j["bufferViews"][a["bufferView"]]
    o = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    n = N[a["type"]]
    arr = np.frombuffer(bytes(binb), T[a["componentType"]], a["count"] * n, o)
    return arr.reshape(-1, n) if n > 1 else arr


def add_acc(j, binb, arr, kind, target=None):
    while len(binb) % 4:
        binb += b"\0"
    if kind == "SCALAR":
        data = np.ascontiguousarray(arr, np.uint32).tobytes()
        ct = 5125
    else:
        data = np.ascontiguousarray(arr, np.float32).tobytes()
        ct = 5126
    bv = {"buffer": 0, "byteOffset": len(binb), "byteLength": len(data)}
    if target:
        bv["target"] = target
    binb += data
    j["bufferViews"].append(bv)
    a = {"bufferView": len(j["bufferViews"]) - 1, "componentType": ct, "count": len(arr), "type": kind}
    if kind == "VEC3":
        a["min"] = [float(v) for v in np.min(arr, 0)]
        a["max"] = [float(v) for v in np.max(arr, 0)]
    j["accessors"].append(a)
    return len(j["accessors"]) - 1


def node_idx(j, name):
    return next((i for i, n in enumerate(j["nodes"]) if n.get("name") == name), None)


def parent_of(j, idx):
    for i, n in enumerate(j["nodes"]):
        if idx in n.get("children", []):
            return i
    return None


def reparent(j, name, new_parent):
    c = node_idx(j, name)
    if c is None:
        return False
    old = parent_of(j, c)
    if old is not None:
        j["nodes"][old]["children"].remove(c)
    j["nodes"][node_idx(j, new_parent)].setdefault("children", []).append(c)
    return True


def add_node(j, parent, name, mesh=None):
    n = {"name": name}
    if mesh is not None:
        n["mesh"] = mesh
    j["nodes"].append(n)
    j["nodes"][node_idx(j, parent)].setdefault("children", []).append(len(j["nodes"]) - 1)
    return len(j["nodes"]) - 1


def split_mesh(j, binb, mesh_idx, classify, names):
    """Teilt alle Primitive eines Netzes je Dreieck: classify(centroids) -> Index in names.
    Rueckgabe: {name: neuer Mesh-Index oder None}, Dreiecke je Teil."""
    prims = j["meshes"][mesh_idx]["primitives"]
    out = {nm: [] for nm in names}
    tris = {nm: 0 for nm in names}
    for p in prims:
        P = acc(j, binb, p["attributes"]["POSITION"])
        I = acc(j, binb, p["indices"]).reshape(-1, 3)
        C = P[I].mean(1)
        cls = classify(C)
        for k, nm in enumerate(names):
            sel = I[cls == k]
            if len(sel) == 0:
                continue
            q = {"attributes": dict(p["attributes"]), "indices": add_acc(j, binb, sel.reshape(-1), "SCALAR", 34963)}
            if "material" in p:
                q["material"] = p["material"]
            out[nm].append(q)
            tris[nm] += len(sel)
    res = {}
    for nm in names:
        if out[nm]:
            j["meshes"].append({"name": nm, "primitives": out[nm]})
            res[nm] = len(j["meshes"]) - 1
        else:
            res[nm] = None
    return res, tris


# ---------------------------------------------------------------------------- Kappen
def hull2d(pts):
    pts = sorted(set(map(tuple, np.round(pts, 4))))
    if len(pts) < 3:
        return np.array(pts)
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, up = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(up) >= 2 and cross(up[-2], up[-1], p) <= 0:
            up.pop()
        up.append(p)
    return np.array(lo[:-1] + up[:-1])


class MB:
    """Flach schattierte Dreiecke (Position, Normale, UV 0)."""
    def __init__(self):
        self.P, self.N = [], []

    def tri(self, a, b, c, out):
        a, b, c = (np.asarray(v, float) for v in (a, b, c))
        n = np.cross(b - a, c - a)
        if np.dot(n, out) < 0:
            b, c = c, b
            n = -n
        ln = np.linalg.norm(n)
        if ln < 1e-12:
            return
        n /= ln
        self.P += [a, b, c]
        self.N += [n, n, n]

    def box(self, c, h):
        c, h = np.asarray(c, float), np.asarray(h, float)
        for ax in range(3):
            for s in (-1, 1):
                o = np.zeros(3); o[ax] = s
                u = np.zeros(3); u[(ax + 1) % 3] = 1
                v = np.zeros(3); v[(ax + 2) % 3] = 1
                f = c + o * h[ax]
                du, dv = u * h[(ax + 1) % 3], v * h[(ax + 2) % 3]
                self.tri(f - du - dv, f + du - dv, f + du + dv, o)
                self.tri(f - du - dv, f + du + dv, f - du + dv, o)

    def mesh(self, j, binb, name, mat):
        P = np.array(self.P)
        prim = {"attributes": {"POSITION": add_acc(j, binb, P, "VEC3", 34962),
                               "NORMAL": add_acc(j, binb, np.array(self.N), "VEC3", 34962),
                               "TEXCOORD_0": add_acc(j, binb, np.zeros((len(P), 2)), "VEC2", 34962)},
                "indices": add_acc(j, binb, np.arange(len(P)), "SCALAR", 34963), "material": mat}
        j["meshes"].append({"name": name, "primitives": [prim]})
        return len(j["meshes"]) - 1


def near_plane(P, axis, c, extra=None, need=8):
    """Punkte nahe der Ebene axis = c (Fenster waechst, bis genug Punkte da sind)."""
    m = np.ones(len(P), bool) if extra is None else extra
    for w in (0.06, 0.1, 0.15, 0.22, 0.3, 0.45):
        sel = P[m & (np.abs(P[:, axis] - c) < w)]
        if len(sel) >= need:
            return sel
    return P[m][:0]


def cap_mesh(pts3, axis, c, outward, rng, spar=None):
    """Gezackter Querschnitt in der Ebene axis = c aus den Punkten nahe der Ebene, nach
    outward (±1) gerichtet, plus Holmstummel (spar = (Mitte, Halbmasse))."""
    a2 = [k for k in range(3) if k != axis]
    h = hull2d(pts3[:, a2])
    if len(h) < 3:
        return None
    cen = h.mean(0)
    ring = []
    for i in range(len(h)):
        p, q = h[i], h[(i + 1) % len(h)]
        for t in (0.0, 0.5):
            r = p + (q - p) * t
            k = rng.uniform(0.78, 1.0) if t > 0 else rng.uniform(0.9, 1.0)
            ring.append(cen + (r - cen) * k)
    mb = MB()
    nrm = np.zeros(3); nrm[axis] = outward
    def P3(v2, off=0.0):
        p = np.zeros(3); p[axis] = c + off; p[a2[0]] = v2[0]; p[a2[1]] = v2[1]
        return p
    cc = P3(cen)
    for i in range(len(ring)):
        mb.tri(cc, P3(ring[i]), P3(ring[(i + 1) % len(ring)]), nrm)
        # ausgefranste Hautkante: kleine Zacken nach aussen
        if i % 2 == 1:
            tip = P3(ring[i], outward * rng.uniform(0.01, 0.04))
            mb.tri(P3(ring[i - 1]), tip, P3(ring[(i + 1) % len(ring)]), nrm)
    if spar is not None:
        sc, sh = np.asarray(spar[0], float), np.asarray(spar[1], float)
        sc = sc.copy(); sc[axis] = c + outward * sh[axis]
        mb.box(sc, sh)
    return mb


# ---------------------------------------------------------------------------- Schnitt
def cut(path):
    j, binb = glb_read(path)
    if node_idx(j, "wing_outer_L") is not None:
        print("schon geschnitten:", path)
        return None
    rng = np.random.default_rng(SEED)
    stats = {}
    mats = [m["name"] for m in j["materials"]]
    if "M_BreakEdge" not in mats:
        j["materials"].append({"name": "M_BreakEdge", "pbrMetallicRoughness": {
            "baseColorFactor": [0.27, 0.31, 0.22, 1.0], "metallicFactor": 0.55, "roughnessFactor": 0.62},
            "doubleSided": True})
    m_break = [m["name"] for m in j["materials"]].index("M_BreakEdge")
    parts = {}

    # --- Fluegel
    for side, sg in (("L", 1.0), ("R", -1.0)):
        wn = node_idx(j, "wing_" + side)
        mesh = j["nodes"][wn]["mesh"]
        P0 = None
        def cls(C):
            ax = np.abs(C[:, 0])
            return np.where(ax < ROOT_END, 0, np.where(ax < OUTER_END, 1, 2))
        # Spitze heisst im Modell wing_tip_* (wingtip_* ist schon ein Marker-Knoten)
        names = ["wing_" + side, "wing_outer_" + side, "wing_tip_" + side]
        res, tris = split_mesh(j, binb, mesh, cls, names)
        # Punkte fuer die Kappen (M_Wings-Primitiv)
        for p in j["meshes"][mesh]["primitives"]:
            if j["materials"][p["material"]]["name"] == "M_Wings":
                P0 = acc(j, binb, p["attributes"]["POSITION"]).astype(float)
        j["nodes"][wn]["mesh"] = res[names[0]]
        add_node(j, "wing_" + side, "wing_outer_" + side, res[names[1]])
        add_node(j, "wing_outer_" + side, "wing_tip_" + side, res[names[2]])
        for ch in ("aileron_" + side, "decal_wing_%s_top" % side, "decal_wing_%s_bottom" % side):
            reparent(j, ch, "wing_outer_" + side)
        stats.update({k: v for k, v in tris.items()})
        # Kappen an |x| = ROOT_END und OUTER_END
        for cut_x, part, parent in ((ROOT_END, "wing_outer_" + side, "wing_" + side),
                                    (OUTER_END, "wingtip_" + side, "wing_outer_" + side)):
            owner_node = {"wingtip_" + side: "wing_tip_" + side}.get(part, part)
            near = near_plane(P0, 0, sg * cut_x)
            spar_y = float(np.mean(near[:, 1])) if len(near) else 0.0
            spar = ((0.0, spar_y, 0.2), (0.06, 0.05, 0.05))
            for kind, outward, owner in (("stump", sg, parent), ("break", -sg, owner_node)):
                mb = cap_mesh(near, 0, sg * cut_x, outward, rng, spar)
                if mb is not None:
                    nm = "cap_%s_%s" % (part, kind)
                    add_node(j, owner, nm, mb.mesh(j, binb, nm, m_break))
            parts[part] = {"node": owner_node, "parent_node": parent,
                           "caps": ["cap_%s_stump" % part, "cap_%s_break" % part], "material": "metal"}
        parts["wing_root_" + side] = {"node": "wing_" + side, "parent_node": "fuselage", "caps": [], "material": "metal"}
        parts["aileron_" + side] = {"node": "aileron_" + side, "parent_node": "wing_outer_" + side, "caps": [], "material": "fabric"}
        parts["flap_" + side] = {"node": "flap_" + side, "parent_node": "wing_" + side, "caps": [], "material": "metal"}

    # --- Hoehenleitwerk
    sn = node_idx(j, "stabilizer")
    smesh = j["nodes"][sn]["mesh"]
    SP = None
    for p in j["meshes"][smesh]["primitives"]:
        SP = acc(j, binb, p["attributes"]["POSITION"]).astype(float)
    res, tris = split_mesh(j, binb, smesh, lambda C: np.where(C[:, 0] >= 0.0, 0, 1), ["stab_L", "stab_R"])
    del j["nodes"][sn]["mesh"]
    stats.update(tris)
    for side, sg in (("L", 1.0), ("R", -1.0)):
        add_node(j, "stabilizer", "stab_" + side, res["stab_" + side])
        near = near_plane(SP, 0, sg * STAB_CAP_X)
        if len(near) == 0:
            print("WARNUNG: keine Punkte fuer Kappe stab_" + side)
            continue
        for kind, outward, owner in (("stump", sg, "stabilizer"), ("break", -sg, "stab_" + side)):
            mb = cap_mesh(near, 0, sg * STAB_CAP_X, outward, rng, ((0, float(near[:, 1].mean()), -5.35), (0.04, 0.03, 0.04)))
            if mb is not None:
                nm = "cap_stab_%s_%s" % (side, kind)
                add_node(j, owner, nm, mb.mesh(j, binb, nm, m_break))
        parts["stab_" + side] = {"node": "stab_" + side, "parent_node": "stabilizer",
                                 "caps": ["cap_stab_%s_stump" % side, "cap_stab_%s_break" % side], "material": "metal"}

    # --- Hoehenruder (lokal um 180° gedreht: lokal x < 0 = Modell links)
    en = node_idx(j, "elevator")
    emesh = j["nodes"][en]["mesh"]
    res, tris = split_mesh(j, binb, emesh, lambda C: np.where(C[:, 0] < 0.0, 0, 1), ["elevator_L", "elevator_R"])
    del j["nodes"][en]["mesh"]
    stats.update(tris)
    for side in ("L", "R"):
        add_node(j, "elevator", "elevator_" + side, res["elevator_" + side])
        parts["elevator_" + side] = {"node": "elevator_" + side, "parent_node": "elevator", "caps": [], "material": "fabric"}

    # --- Seitenleitwerk aus dem Rumpf
    fn = node_idx(j, "fuselage")
    fmesh = j["nodes"][fn]["mesh"]
    def fin_cls(C):
        top = np.interp(C[:, 2], [-5.9, -4.5], [0.26, 0.47])
        return np.where((C[:, 2] < -4.3) & (C[:, 1] > top + 0.04) & (np.abs(C[:, 0]) < 0.12), 1, 0)
    FP = None
    for p in j["meshes"][fmesh]["primitives"]:
        if j["materials"][p["material"]]["name"] == "M_Fuselage":
            FP = acc(j, binb, p["attributes"]["POSITION"]).astype(float)
    res, tris = split_mesh(j, binb, fmesh, fin_cls, ["fuselage", "fin"])
    j["nodes"][fn]["mesh"] = res["fuselage"]
    stats.update(tris)
    add_node(j, "fuselage", "fin", res["fin"])
    for ch in ("rudder", "decal_fin_L", "decal_fin_R"):
        reparent(j, ch, "fin")
    sel = near_plane(FP, 1, 0.5, (FP[:, 2] < -4.6) & (np.abs(FP[:, 0]) < 0.12))
    for kind, outward, owner in (("stump", -1.0, "fuselage"), ("break", 1.0, "fin")):
        mb = cap_mesh(sel, 1, 0.5, -outward, rng, ((0, 0.5, -5.3), (0.03, 0.04, 0.05)))
        if mb is not None:
            nm = "cap_fin_%s" % kind
            add_node(j, owner, nm, mb.mesh(j, binb, nm, m_break))
    parts["fin"] = {"node": "fin", "parent_node": "fuselage", "caps": ["cap_fin_stump", "cap_fin_break"], "material": "metal"}
    parts["rudder"] = {"node": "rudder", "parent_node": "fin", "caps": [], "material": "fabric"}
    parts["canopy"] = {"node": "canopy", "parent_node": "fuselage", "caps": [], "material": "glass"}
    return j, binb, parts, stats


def main():
    own = os.path.join(MODELS, "fighter_t1_game.glb")
    enemy = os.path.join(MODELS, "fighter_t1_game_enemy.glb")
    if COMPACT_ONLY:
        # nur aufräumen (bereits geschnittene Modelle, kein zweiter Schnitt)
        for path in (own, enemy):
            if not os.path.exists(path):
                continue
            j, binb = glb_read(path)
            before = len(binb)
            nb = compact(j, binb)
            glb_write(path, j, nb)
            print(os.path.basename(path), "Puffer", before, "->", len(nb))
        shutil.copyfile(own, GAME_GLB)
        print("kopiert:", GAME_GLB)
        return
    out = {}
    for path in (own, enemy):
        r = cut(path)
        if r is None:
            continue
        j, binb, parts, stats = r
        caps = sum(1 for n in j["nodes"] if n.get("name", "").startswith("cap_"))
        tri = 0
        for n in j["nodes"]:
            if n.get("name", "").startswith("cap_") and "mesh" in n:
                for p in j["meshes"][n["mesh"]]["primitives"]:
                    tri += j["accessors"][p["indices"]]["count"] // 3
        print(os.path.basename(path), "Teile", sorted(stats.items()), "Kappen", caps, "Kappen-Dreiecke", tri)
        out[path] = (j, binb, parts, tri)
    if CHECK or not out:
        return
    for path, (j, binb, parts, tri) in out.items():
        binb = compact(j, binb)
        glb_write(path, j, binb)
        print("geschrieben:", path)
    shutil.copyfile(own, GAME_GLB)
    print("kopiert:", GAME_GLB)
    rp = os.path.join(MODELS, "fighter_t1_rig.json")
    rig = json.load(open(rp, encoding="utf-8"))
    rig["damage_parts"] = out[own][2]
    rig["damage_parts_note"] = ("Schadensmodell P4 (art/scripts/cut_damage_parts.py): Knoten je abtrennbarem Bauteil "
                                "(DamageLayout-Id), Elternknoten, Bruchkappen cap_*_stump/_break (im Spiel versteckt, "
                                "beim Abtrennen sichtbar), Material metal/fabric/glass.")
    rig.setdefault("triangles", {})
    if isinstance(rig["triangles"], dict):
        rig["triangles"]["break_caps"] = out[own][3]
    json.dump(rig, open(rp, "w", encoding="utf-8"), indent=2, ensure_ascii=False)
    print("rig.json ergaenzt")


if __name__ == "__main__":
    main()
