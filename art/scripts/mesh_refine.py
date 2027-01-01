# -*- coding: utf-8 -*-
"""
Grafik „High-Poly + LOD“ (PO-Wunsch 01.01.2027): Netz-Verfeinerung auf fertigen GLBs, reines
Python/numpy ohne Blender (Muster wie cut_damage_parts.py). Bakes, UVs, Materialien, Knotennamen
und Marker bleiben erhalten; nur die Dreiecke werden feiner und die Umrisse runder.

Verfahren je Stufe (jedes Dreieck -> 4):
  - glatte Kante (gleiche Normalen auf beiden Seiten): Phong-Tessellation, alpha = 0,5 (auf einem
    Kreis fast genau, kein Überschwingen),
  - harte Kante (Normalen verschieden, z. B. Zylinderdeckel, Hinterkante): Hermite-Kurve entlang der
    Knickrichtung (Kreuzprodukt der beiden Normalen) -> runde Deckelränder ohne Risse,
  - Kanten werden im Modellraum über alle Netze verschweißt betrachtet, daher keine Risse zwischen
    Teilen, die aus einem Netz geschnitten wurden (Flügel-Wurzel/-Außen/-Spitze).
  - UV, Tangenten (neu orthogonalisiert), Vertexfarben, Gelenke/Gewichte werden mitgeteilt.

Als Bibliothek: refine_aircraft.py, refine_props.py nutzen subdivide() und den Netzbauer Geo.
"""
import json, math, os, struct, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from cut_damage_parts import glb_read, glb_write, compact, acc, node_idx, parent_of  # noqa: E402

ALPHA = 0.5
FLOAT_ATTRS = ("POSITION", "NORMAL", "TANGENT", "TEXCOORD_0", "TEXCOORD_1", "COLOR_0")


# ---------------------------------------------------------------------------- Knoten/Transformationen
def trs_matrix(n):
    if "matrix" in n:
        return np.array(n["matrix"], float).reshape(4, 4).T
    t = np.array(n.get("translation", [0, 0, 0]), float)
    q = np.array(n.get("rotation", [0, 0, 0, 1]), float)
    s = np.array(n.get("scale", [1, 1, 1]), float)
    x, y, z, w = q
    R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    M = np.eye(4)
    M[:3, :3] = R * s
    M[:3, 3] = t
    return M


def world_matrices(j):
    W = {}
    def walk(i, P):
        M = P @ trs_matrix(j["nodes"][i])
        W[i] = M
        for c in j["nodes"][i].get("children", []):
            walk(c, M)
    for r in j["scenes"][j.get("scene", 0)]["nodes"]:
        walk(r, np.eye(4))
    return W


# ---------------------------------------------------------------------------- Accessoren
def read_prim(j, binb, p):
    d = {}
    for k, a in p["attributes"].items():
        arr = acc(j, binb, a)
        if k.startswith("JOINTS"):
            d[k] = np.array(arr, np.int64)
        else:
            arr = np.array(arr, np.float64)
            a_ = j["accessors"][a]
            if a_.get("normalized") and a_["componentType"] == 5121:
                arr = arr / 255.0
            elif a_.get("normalized") and a_["componentType"] == 5123:
                arr = arr / 65535.0
            d[k] = arr
    I = np.array(acc(j, binb, p["indices"]), np.int64).reshape(-1, 3) if "indices" in p else \
        np.arange(len(d["POSITION"])).reshape(-1, 3)
    return d, I


def add_acc(j, binb, arr, kind, target=None, ctype=None):
    while len(binb) % 4:
        binb += b"\0"
    if ctype == 5123:
        data = np.ascontiguousarray(arr, np.uint16).tobytes()
    elif ctype == 5121:
        data = np.ascontiguousarray(arr, np.uint8).tobytes()
    elif kind == "SCALAR":
        ctype = 5125
        data = np.ascontiguousarray(arr, np.uint32).tobytes()
    else:
        ctype = 5126
        data = np.ascontiguousarray(arr, np.float32).tobytes()
    bv = {"buffer": 0, "byteOffset": len(binb), "byteLength": len(data)}
    if target:
        bv["target"] = target
    binb += data
    j["bufferViews"].append(bv)
    a = {"bufferView": len(j["bufferViews"]) - 1, "componentType": ctype, "count": int(len(arr)), "type": kind}
    if kind == "VEC3" and ctype == 5126:
        a["min"] = [float(v) for v in np.min(arr, 0)]
        a["max"] = [float(v) for v in np.max(arr, 0)]
    j["accessors"].append(a)
    return len(j["accessors"]) - 1


KIND = {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4"}


def write_prim(j, binb, p, d, I):
    """Ersetzt die Attribute/Indizes eines Primitivs (neue Accessoren)."""
    att = {}
    for k, arr in d.items():
        if k.startswith("JOINTS"):
            att[k] = add_acc(j, binb, arr, "VEC4", 34962, 5123 if arr.max() > 255 else 5121)
        else:
            arr2 = arr if arr.ndim > 1 else arr[:, None]
            att[k] = add_acc(j, binb, arr2, KIND[arr2.shape[1]], 34962)
    p["attributes"] = att
    p["indices"] = add_acc(j, binb, I.reshape(-1), "SCALAR", 34963)
    p.pop("targets", None)


# ---------------------------------------------------------------------------- Unterteilung
def _norm(v):
    ln = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(ln, 1e-12)


def _merge_weights(Ja, Wa, Jb, Wb):
    """Gelenke/Gewichte zweier Punkte je zur Hälfte mischen, die 4 stärksten behalten."""
    n = len(Ja)
    J = np.concatenate([Ja, Jb], 1)
    W = np.concatenate([Wa, Wb], 1) * 0.5
    # gleiche Gelenke zusammenfassen
    for i in range(8):
        for k in range(i + 1, 8):
            same = (J[:, i] == J[:, k]) & (W[:, k] > 0)
            W[same, i] += W[same, k]
            W[same, k] = 0
    order = np.argsort(-W, 1)[:, :4]
    rows = np.arange(n)[:, None]
    Jo, Wo = J[rows, order], W[rows, order]
    s = Wo.sum(1, keepdims=True)
    Wo = np.where(s > 0, Wo / np.maximum(s, 1e-12), Wo)
    Jo = np.where(Wo > 0, Jo, 0)
    return Jo, Wo


def subdivide(items, alpha=ALPHA, pos_tol=2e-5, nrm_tol=2e-3, clamp=True):
    """items: Liste von dicts {d: Attribute, I: Dreiecke (m,3), M: Modellmatrix 4x4}.
    Teilt alle gemeinsam (Kanten im Modellraum verschweißt). Ändert d und I in den items.
    clamp: neue Punkte bleiben in der alten Box des Netzes (Maße für Wegsuche/Kollision/Stellplatz
    bleiben bitgleich)."""
    if not items:
        return
    # Modellraum-Positionen/Normalen und globale Punkt-Ids
    Pw, Nw, off = [], [], []
    o = 0
    for it in items:
        M = it["M"]
        P = it["d"]["POSITION"]
        N = it["d"].get("NORMAL", np.zeros_like(P))
        Pw.append(P @ M[:3, :3].T + M[:3, 3])
        Ninv = np.linalg.inv(M[:3, :3]).T
        Nw.append(_norm(N @ Ninv.T))
        off.append(o)
        o += len(P)
    Pw = np.concatenate(Pw)
    Nw = np.concatenate(Nw)
    _, pid = np.unique(np.round(Pw / pos_tol).astype(np.int64), axis=0, return_inverse=True)
    _, nid = np.unique(np.round(Nw / nrm_tol).astype(np.int64), axis=0, return_inverse=True)
    pid = pid.reshape(-1)
    nid = nid.reshape(-1)
    # alle Kanten
    EA, EB, EI = [], [], []
    for k, it in enumerate(items):
        I = it["I"] + off[k]
        for a, b in ((0, 1), (1, 2), (2, 0)):
            EA.append(I[:, a]); EB.append(I[:, b]); EI.append(np.full(len(I), k))
    EA = np.concatenate(EA); EB = np.concatenate(EB)
    ka, kb = pid[EA], pid[EB]
    swap = ka > kb
    A = np.where(swap, EB, EA)   # globaler Vertex am kleineren Punkt
    B = np.where(swap, EA, EB)
    key = np.minimum(ka, kb).astype(np.int64) * (int(pid.max()) + 1) + np.maximum(ka, kb)
    ukey, kinv = np.unique(key, return_inverse=True)
    kinv = kinv.reshape(-1)
    # glatt, wenn alle Einträge derselben Kante dieselben Normalen-Ids haben
    pair = nid[A].astype(np.int64) * (int(nid.max()) + 1) + nid[B]
    pmin = np.full(len(ukey), np.iinfo(np.int64).max); np.minimum.at(pmin, kinv, pair)
    pmax = np.full(len(ukey), -1, np.int64); np.maximum.at(pmax, kinv, pair)
    crease = pmin != pmax
    # Vertreter je Kante: erster Eintrag und (bei Knick) ein Eintrag mit anderem Normalenpaar
    first = np.full(len(ukey), -1, np.int64)
    order = np.arange(len(key))[::-1]
    first[kinv[order]] = order
    other = first.copy()
    diff = pair != pair[first[kinv]]
    idx = np.nonzero(diff)[0]
    other[kinv[idx]] = idx
    fa, fb = A[first], B[first]
    pa, pb = Pw[fa], Pw[fb]
    na, nb = Nw[fa], Nw[fb]
    lin = (pa + pb) * 0.5
    # Phong
    pra = lin - np.sum((lin - pa) * na, 1, keepdims=True) * na
    prb = lin - np.sum((lin - pb) * nb, 1, keepdims=True) * nb
    mid = (1 - alpha) * lin + alpha * (pra + prb) * 0.5
    # Knick: Hermite entlang der Knickrichtung
    if crease.any():
        ci = np.nonzero(crease)[0]
        oa, ob = A[other[ci]], B[other[ci]]
        ch = pb[ci] - pa[ci]
        L = np.linalg.norm(ch, axis=1, keepdims=True)
        cd = ch / np.maximum(L, 1e-12)
        def tdir(n1, n2):
            t = np.cross(n1, n2)
            ln = np.linalg.norm(t, axis=1, keepdims=True)
            t = t / np.maximum(ln, 1e-12)
            t = np.where(np.sum(t * cd, 1, keepdims=True) < 0, -t, t)
            ok = (ln > 0.08) & (np.sum(t * cd, 1, keepdims=True) > 0.6)
            return np.where(ok, t, cd)
        ta = tdir(na[ci], Nw[oa])
        tb = tdir(nb[ci], Nw[ob])
        mid[ci] = lin[ci] + L / 8.0 * (ta - tb)
    # Begrenzung gegen Ausreißer (falsche Normalen)
    L = np.linalg.norm(pb - pa, axis=1, keepdims=True)
    dv = mid - lin
    dl = np.linalg.norm(dv, axis=1, keepdims=True)
    mid = lin + dv * np.minimum(1.0, 0.2 * L / np.maximum(dl, 1e-12))
    # je Item neue Punkte
    e0 = 0
    for k, it in enumerate(items):
        d, I = it["d"], it["I"]
        m = len(I)
        nv = len(d["POSITION"])
        # lokale Kanten (a<b) eindeutig
        loc = np.stack([I[:, [0, 1]], I[:, [1, 2]], I[:, [2, 0]]], 1).reshape(-1, 2)
        lo, hi = loc.min(1), loc.max(1)
        lkey = lo * nv + hi
        ul, linv = np.unique(lkey, return_inverse=True)
        linv = linv.reshape(-1)
        ua, ub = ul // nv, ul % nv
        # Kanten-Id (global) für jede lokale Kante
        gk = np.empty(len(ul), np.int64)
        kk = np.concatenate([kinv[e0 + 0 * m:e0 + 1 * m], kinv[e0 + 1 * m:e0 + 2 * m], kinv[e0 + 2 * m:e0 + 3 * m]])
        # Reihenfolge von kk: erst alle (0,1), dann (1,2), dann (2,0); loc ist je Dreieck verschränkt
        kk = kk.reshape(3, m).T.reshape(-1)
        gk[linv] = kk
        e0 += 3 * m
        Minv = np.linalg.inv(it["M"])
        newP = mid[gk] @ Minv[:3, :3].T + Minv[:3, 3]
        if clamp:
            used = np.unique(I)
            lo_, hi_ = d["POSITION"][used].min(0), d["POSITION"][used].max(0)
            newP = np.clip(newP, lo_, hi_)
        # größte Verschiebung gegenüber der geraden Kante (Nutzen der Stufe, Modellmaß)
        lin_l = (d["POSITION"][ua] + d["POSITION"][ub]) * 0.5
        it["disp"] = float(np.max(np.linalg.norm((newP - lin_l) @ it["M"][:3, :3].T, axis=1))) if len(ua) else 0.0
        nd = {}
        for name, arr in d.items():
            if name == "POSITION":
                nd[name] = np.concatenate([arr, newP])
            elif name.startswith("JOINTS") or name.startswith("WEIGHTS"):
                continue
            else:
                av = (arr[ua] + arr[ub]) * 0.5
                if name == "NORMAL":
                    av = _norm(av)
                nd[name] = np.concatenate([arr, av])
        if "TANGENT" in d and "NORMAL" in nd:
            T = nd["TANGENT"][nv:]
            n_ = nd["NORMAL"][nv:]
            t3 = T[:, :3] - np.sum(T[:, :3] * n_, 1, keepdims=True) * n_
            t3 = _norm(t3)
            nd["TANGENT"][nv:, :3] = t3
            nd["TANGENT"][nv:, 3] = d["TANGENT"][ua, 3]
        for jn in [x for x in d if x.startswith("JOINTS")]:
            wn = "WEIGHTS" + jn[6:]
            Jm, Wm = _merge_weights(d[jn][ua], d[wn][ua], d[jn][ub], d[wn][ub])
            nd[jn] = np.concatenate([d[jn], Jm])
            nd[wn] = np.concatenate([d[wn], Wm])
        mids = (nv + linv).reshape(m, 3)   # ab, bc, ca
        a, b, c = I[:, 0], I[:, 1], I[:, 2]
        ab, bc, ca = mids[:, 0], mids[:, 1], mids[:, 2]
        it["d"] = nd
        it["I"] = np.concatenate([np.stack([a, ab, ca], 1), np.stack([ab, b, bc], 1),
                                  np.stack([ca, bc, c], 1), np.stack([ab, bc, ca], 1)])


def smooth_normals(d, I, angle_deg=35.0, pos_tol=2e-5):
    """Kantig gebaute Bögen (flache Felder) weich schattieren: Normale je Punkt = Mittel der
    Flächennormalen am selben Ort, die weniger als angle_deg von der eigenen abweichen.
    Harte Kanten (größere Winkel) bleiben hart. Danach rundet subdivide() den Umriss."""
    P, N = d["POSITION"], d["NORMAL"]
    fn = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])
    area = np.linalg.norm(fn, axis=1, keepdims=True)
    fnn = fn / np.maximum(area, 1e-12)
    _, pid = np.unique(np.round(P / pos_tol).astype(np.int64), axis=0, return_inverse=True)
    pid = pid.reshape(-1)
    cosl = math.cos(math.radians(angle_deg))
    # je Ortspunkt: Liste der Flächen
    corner_p = pid[I.reshape(-1)]
    corner_f = np.repeat(np.arange(len(I)), 3)
    order = np.argsort(corner_p, kind="stable")
    cp, cf = corner_p[order], corner_f[order]
    starts = np.searchsorted(cp, np.arange(pid.max() + 1))
    ends = np.searchsorted(cp, np.arange(pid.max() + 1), side="right")
    newN = N.copy()
    for v in range(len(P)):
        fs = cf[starts[pid[v]]:ends[pid[v]]]
        if len(fs) == 0:
            continue
        ok = fnn[fs] @ N[v] > cosl
        if ok.any():
            acc_ = (fnn[fs][ok] * area[fs][ok]).sum(0)
            ln = np.linalg.norm(acc_)
            if ln > 1e-12:
                newN[v] = acc_ / ln
    d["NORMAL"] = newN
    if "TANGENT" in d:
        T = d["TANGENT"]
        t3 = _norm(T[:, :3] - np.sum(T[:, :3] * newN, 1, keepdims=True) * newN)
        d["TANGENT"] = np.concatenate([t3, T[:, 3:]], 1)


def isolated(items, group, pos_tol=2e-5):
    """Für jedes Item in group: True, wenn keiner seiner Punkte (Modellraum) mit einem Punkt
    eines Items außerhalb von group zusammenfällt (dann ist eine weitere Stufe rissfrei)."""
    keys = []
    for it in items:
        M = it["M"]
        Pw = it["d"]["POSITION"] @ M[:3, :3].T + M[:3, 3]
        keys.append(set(map(tuple, np.round(Pw / pos_tol).astype(np.int64))))
    res = {}
    for gi in group:
        others = set()
        for k, s in enumerate(keys):
            if k != gi:
                others |= s
        res[gi] = not (keys[gi] & others)
    return res


# ---------------------------------------------------------------------------- Netzbauer (glatt, indiziert)
class Geo:
    """Indizierte Netze mit Normalen/UV je Material. Teile werden mit eigenen (harten) Kanten
    erzeugt, runde Flächen glatt."""
    def __init__(self):
        self.parts = {}

    def _p(self, mat):
        return self.parts.setdefault(mat, {"P": [], "N": [], "UV": [], "I": []})

    def add(self, mat, P, N, I, UV=None):
        d = self._p(mat)
        o = sum(len(x) for x in d["P"])
        P = np.asarray(P, float); N = _norm(np.asarray(N, float))
        d["P"].append(P); d["N"].append(N)
        d["UV"].append(np.zeros((len(P), 2)) if UV is None else np.asarray(UV, float))
        d["I"].append(np.asarray(I, np.int64).reshape(-1, 3) + o)

    def grid(self, mat, P, N, closed_u=False, flip=False, UV=None):
        """P, N: (nv, nu, 3) Gitter -> Vierecke (zwei Dreiecke)."""
        P = np.asarray(P, float); N = np.asarray(N, float)
        nv, nu = P.shape[:2]
        if closed_u:
            P = np.concatenate([P, P[:, :1]], 1); N = np.concatenate([N, N[:, :1]], 1)
            if UV is not None:
                UV = np.concatenate([UV, UV[:, :1]], 1)
            nu += 1
        idx = np.arange(nv * nu).reshape(nv, nu)
        a, b, c, d_ = idx[:-1, :-1], idx[:-1, 1:], idx[1:, 1:], idx[1:, :-1]
        T = np.concatenate([np.stack([a, b, c], -1).reshape(-1, 3), np.stack([a, c, d_], -1).reshape(-1, 3)])
        Pf, Nf = P.reshape(-1, 3), N.reshape(-1, 3)
        fn = np.cross(Pf[T[:, 1]] - Pf[T[:, 0]], Pf[T[:, 2]] - Pf[T[:, 0]])
        if np.sum(fn * (Nf[T[:, 0]] + Nf[T[:, 1]] + Nf[T[:, 2]])) < 0:
            T = T[:, [0, 2, 1]]
        if flip:
            T = T[:, [0, 2, 1]]
        self.add(mat, P.reshape(-1, 3), N.reshape(-1, 3), T, None if UV is None else np.asarray(UV).reshape(-1, 2))

    def fan(self, mat, center, ring, normal):
        ring = np.asarray(ring, float)
        P = np.vstack([center, ring])
        N = np.tile(normal, (len(P), 1))
        n = len(ring)
        I = np.array([[0, 1 + i, 1 + (i + 1) % n] for i in range(n)])
        # Umlaufsinn nach der Normale
        a, b = ring[0] - center, ring[1 % n] - center
        if np.dot(np.cross(a, b), normal) < 0:
            I = I[:, [0, 2, 1]]
        self.add(mat, P, N, I)

    @staticmethod
    def frame(axis):
        axis = _norm(np.asarray(axis, float))
        ref = np.array([0, 1.0, 0]) if abs(axis[1]) < 0.9 else np.array([1.0, 0, 0])
        t1 = _norm(np.cross(axis, ref))
        t2 = np.cross(axis, t1)
        return axis, t1, t2

    def lathe(self, mat, c, axis, prof, seg=32, cap0=False, cap1=False, smooth_caps=False):
        """Drehkörper: prof = [(h, r), ...] entlang axis; Normalen aus dem Profil."""
        c = np.asarray(c, float)
        ax, t1, t2 = self.frame(axis)
        prof = np.asarray(prof, float)
        ang = 2 * np.pi * np.arange(seg) / seg
        rad = np.cos(ang)[:, None] * t1 + np.sin(ang)[:, None] * t2     # (seg, 3)
        # Profilnormalen (in der Meridianebene)
        h, r = prof[:, 0], prof[:, 1]
        dh = np.gradient(h); dr = np.gradient(r)
        nr, nh = dh, -dr
        ln = np.hypot(nr, nh); nr, nh = nr / np.maximum(ln, 1e-12), nh / np.maximum(ln, 1e-12)
        P = c + h[:, None, None] * ax + r[:, None, None] * rad[None]
        N = nr[:, None, None] * rad[None] + nh[:, None, None] * ax
        self.grid(mat, P, N, closed_u=True)
        if cap0:
            self.fan(mat, c + h[0] * ax, c + h[0] * ax + r[0] * rad, -ax)
        if cap1:
            self.fan(mat, c + h[-1] * ax, c + h[-1] * ax + r[-1] * rad, ax)

    def cyl(self, mat, p0, p1, r, seg=24, caps=True, r1=None, bevel=0.0):
        p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
        L = np.linalg.norm(p1 - p0)
        r1 = r if r1 is None else r1
        if bevel > 0 and caps:
            b = min(bevel, 0.3 * min(r, r1), 0.3 * L)
            prof = [(0, r - b), (b * 0.29, r - b * 0.29), (b, r), (L - b, r1), (L - b * 0.29, r1 - b * 0.29), (L, r1 - b)]
        else:
            prof = [(0, r), (L, r1)]
        self.lathe(mat, p0, p1 - p0, prof, seg, cap0=caps, cap1=caps)

    def tube(self, mat, pts, r, seg=12, caps=True):
        """Rohr entlang einer Punktfolge (parallel transportierter Rahmen)."""
        pts = np.asarray(pts, float)
        T = np.gradient(pts, axis=0)
        T = _norm(T)
        _, u, _ = self.frame(T[0])
        rings, norms = [], []
        for i in range(len(pts)):
            u = _norm(u - np.dot(u, T[i]) * T[i])
            v = np.cross(T[i], u)
            a = 2 * np.pi * np.arange(seg) / seg
            n = np.cos(a)[:, None] * u + np.sin(a)[:, None] * v
            rings.append(pts[i] + r * n)
            norms.append(n)
        self.grid(mat, np.array(rings), np.array(norms), closed_u=True)
        if caps:
            self.fan(mat, pts[0], rings[0], -T[0])
            self.fan(mat, pts[-1], rings[-1], T[-1])

    def rbox(self, mat, c, size, r, seg=3, basis=None):
        """Abgerundeter Quader (Kantenradius r, seg Teilungen je Rundung), glatte Normalen."""
        c = np.asarray(c, float)
        hs = np.asarray(size, float) * 0.5
        r = float(min(r, *(hs * 0.999)))
        inner = hs - r
        t = np.sin(np.linspace(0, np.pi / 2, seg + 1))
        def coords(k):
            ends = inner[k] + r * t
            return np.concatenate([-ends[::-1], ends]) if inner[k] > 1e-9 else np.concatenate([-ends[::-1], ends[1:]])
        B = np.eye(3) if basis is None else np.asarray(basis, float)
        for ax in range(3):
            u_ax, v_ax = (ax + 1) % 3, (ax + 2) % 3
            U, V = np.meshgrid(coords(u_ax), coords(v_ax))
            for s in (-1.0, 1.0):
                S = np.zeros(U.shape + (3,))
                S[..., ax] = s * hs[ax]
                S[..., u_ax] = U
                S[..., v_ax] = V
                core = np.clip(S, -inner, inner)
                dv = S - core
                dn = _norm(dv)
                P = core + dn * r
                self.grid(mat, P @ B.T + c, dn @ B.T)

    def box(self, mat, c, size, basis=None):
        """Harte Kanten (flach)."""
        c = np.asarray(c, float); hs = np.asarray(size, float) * 0.5
        B = np.eye(3) if basis is None else np.asarray(basis, float)
        for ax in range(3):
            for s in (-1.0, 1.0):
                u_ax, v_ax = (ax + 1) % 3, (ax + 2) % 3
                n = np.zeros(3); n[ax] = s
                cs = []
                for (a, b) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = np.zeros(3); p[ax] = s * hs[ax]; p[u_ax] = a * hs[u_ax]; p[v_ax] = b * hs[v_ax]
                    cs.append(p)
                P = np.array(cs) @ B.T + c
                nn = n @ B.T
                I = np.array([[0, 1, 2], [0, 2, 3]])
                if np.dot(np.cross(P[1] - P[0], P[2] - P[0]), nn) < 0:
                    I = I[:, [0, 2, 1]]
                self.add(mat, P, np.tile(nn, (4, 1)), I)

    def sheet(self, mat, P, toward=None, away=None, closed_u=False):
        """Gitterfläche (nv, nu, 3) mit Normalen aus den Ableitungen; zeigt zu toward (Punkt)
        bzw. weg von away."""
        P = np.asarray(P, float)
        du = np.gradient(P, axis=1)
        dv = np.gradient(P, axis=0)
        N = _norm(np.cross(du, dv))
        ref = toward if toward is not None else away
        if ref is not None:
            s = np.sum(N * (np.asarray(ref, float) - P), -1)
            if (np.mean(s) < 0) == (toward is not None):
                N = -N
        self.grid(mat, P, N, closed_u=closed_u)

    def transform(self, M):
        for d in self.parts.values():
            d["P"] = [p @ M[:3, :3].T + M[:3, 3] for p in d["P"]]
            Ninv = np.linalg.inv(M[:3, :3]).T
            d["N"] = [_norm(n @ Ninv.T) for n in d["N"]]
            if "T" in d:
                d["T"] = [np.concatenate([_norm(t[:, :3] @ M[:3, :3].T), t[:, 3:]], 1) for t in d["T"]]

    def merged(self, mat):
        d = self.parts[mat]
        return np.concatenate(d["P"]), np.concatenate(d["N"])

    def set_uv(self, mat, UV, T=None):
        """UV (und Tangenten) eines Materials als Ganzes setzen (Reihenfolge wie merged)."""
        d = self.parts[mat]
        sizes = [len(p) for p in d["P"]]
        cut = np.cumsum(sizes)[:-1]
        d["UV"] = np.split(np.asarray(UV, float), cut)
        if T is not None:
            d["T"] = np.split(np.asarray(T, float), cut)

    def tri_count(self):
        return sum(sum(len(i) for i in d["I"]) for d in self.parts.values())

    def to_mesh(self, j, binb, name, mat_idx, tangents=True):
        prims = []
        for mat, d in self.parts.items():
            P = np.concatenate(d["P"]); N = np.concatenate(d["N"]); UV = np.concatenate(d["UV"])
            I = np.concatenate(d["I"])
            att = {"POSITION": add_acc(j, binb, P, "VEC3", 34962), "NORMAL": add_acc(j, binb, N, "VEC3", 34962),
                   "TEXCOORD_0": add_acc(j, binb, UV, "VEC2", 34962)}
            if "T" in d:
                T = np.concatenate(d["T"])
                t3 = _norm(T[:, :3] - np.sum(T[:, :3] * N, 1, keepdims=True) * N)
                att["TANGENT"] = add_acc(j, binb, np.concatenate([t3, T[:, 3:]], 1), "VEC4", 34962)
            prims.append({"attributes": att, "indices": add_acc(j, binb, I.reshape(-1), "SCALAR", 34963),
                          "material": mat_idx[mat]})
        j["meshes"].append({"name": name, "primitives": prims})
        return len(j["meshes"]) - 1


def ensure_materials(j, want):
    """want: {name: (rgba, metallic, roughness)} -> {name: index}"""
    names = [m["name"] for m in j["materials"]]
    for nm, (col, met, rou) in want.items():
        if nm not in names:
            j["materials"].append({"name": nm, "pbrMetallicRoughness": {
                "baseColorFactor": list(col), "metallicFactor": met, "roughnessFactor": rou}})
            names.append(nm)
    return {nm: names.index(nm) for nm in names}


def add_node(j, parent, name, mesh=None, translation=None, rotation=None):
    n = {"name": name}
    if mesh is not None:
        n["mesh"] = mesh
    if translation is not None:
        n["translation"] = [float(v) for v in translation]
    if rotation is not None:
        n["rotation"] = [float(v) for v in rotation]
    j["nodes"].append(n)
    j["nodes"][node_idx(j, parent)].setdefault("children", []).append(len(j["nodes"]) - 1)
    return len(j["nodes"]) - 1


def tri_total(j):
    t = 0
    for n in j["nodes"]:
        if "mesh" in n and not n["name"].startswith("col_"):
            for p in j["meshes"][n["mesh"]]["primitives"]:
                t += j["accessors"][p["indices"]]["count"] // 3
    return t


def mesh_tris(j, name):
    n = j["nodes"][node_idx(j, name)]
    return sum(j["accessors"][p["indices"]]["count"] // 3 for p in j["meshes"][n["mesh"]]["primitives"]) if "mesh" in n else 0
