#!/usr/bin/env python3
"""Converts Quaternius glTF characters and animals (CC0) into Coto's compact .rig format.

    python3 Coto/tools/rigconvert.py model in.gltf out.rig [--clips Idle,Walk] [--attach name:Joint:clip]
    python3 Coto/tools/rigconvert.py anims in.gltf out.rig --clips Idle,Walk,...

A .rig file is: b"CRIG", uint32 version, uint32 header length, JSON header, padding to 4 bytes, then three
little-endian arrays one after the other: float32 (positions, normals, weights, colours, matrices, animation
keys), uint16 (bone indices) and uint32 (triangle indices). The header gives offsets in elements.
Everything is in the model's own units; the app scales it to the size it wants.
"""
import os
import base64, json, math, struct, sys

FPS = 30

def load(path):
    """A .gltf (embedded or external buffers) or a binary .glb."""
    if path.endswith(".glb"):
        d = open(path, "rb").read()
        n = struct.unpack_from("<I", d, 12)[0]
        g = json.loads(d[20:20 + n])
        off = 20 + n
        bin_len = struct.unpack_from("<I", d, off)[0]
        return g, [d[off + 8:off + 8 + bin_len]]
    g = json.load(open(path))
    bufs = []
    folder = os.path.dirname(path)
    for b in g["buffers"]:
        uri = b["uri"]
        bufs.append(base64.b64decode(uri.split(",", 1)[1]) if uri.startswith("data:") else open(os.path.join(folder, uri), "rb").read())
    return g, bufs

COMP = {5126: ("f", 4), 5125: ("I", 4), 5123: ("H", 2), 5121: ("B", 1), 5122: ("h", 2), 5120: ("b", 1)}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

def accessor(g, bufs, i):
    a = g["accessors"][i]
    v = g["bufferViews"][a["bufferView"]]
    fmt, size = COMP[a["componentType"]]
    n = NCOMP[a["type"]]
    stride = v.get("byteStride", size * n)
    base = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    data = bufs[v["buffer"]]
    out = []
    for k in range(a["count"]):
        vals = struct.unpack_from("<" + fmt * n, data, base + k * stride)
        if a.get("normalized"):
            div = {"B": 255, "H": 65535, "b": 127, "h": 32767}[fmt]
            vals = tuple(x / div for x in vals)
        out.append(vals)
    return out

# --- quaternion / matrix helpers (x, y, z, w) ---
def qmul(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return (aw*bx + ax*bw + ay*bz - az*by, aw*by - ax*bz + ay*bw + az*bx, aw*bz + ax*by - ay*bx + az*bw, aw*bw - ax*bx - ay*by - az*bz)

def qnorm(q):
    l = math.sqrt(sum(c * c for c in q)) or 1
    return tuple(c / l for c in q)

def slerp(a, b, t):
    d = sum(x * y for x, y in zip(a, b))
    if d < 0: b = tuple(-x for x in b); d = -d
    if d > 0.9995: return qnorm(tuple(x + (y - x) * t for x, y in zip(a, b)))
    th = math.acos(d); s = math.sin(th)
    return tuple((math.sin((1 - t) * th) * x + math.sin(t * th) * y) / s for x, y in zip(a, b))

def qinv(q): return (-q[0], -q[1], -q[2], q[3])

def qrot(q, v):
    p = qmul(qmul(q, (v[0], v[1], v[2], 0)), qinv(q))
    return p[:3]

def mat_from_trs(t, r, s):
    x, y, z, w = r
    m = [[1 - 2*(y*y + z*z), 2*(x*y - z*w), 2*(x*z + y*w)],
         [2*(x*y + z*w), 1 - 2*(x*x + z*z), 2*(y*z - x*w)],
         [2*(x*z - y*w), 2*(y*z + x*w), 1 - 2*(x*x + y*y)]]
    return [[m[0][0]*s[0], m[0][1]*s[1], m[0][2]*s[2], t[0]],
            [m[1][0]*s[0], m[1][1]*s[1], m[1][2]*s[2], t[1]],
            [m[2][0]*s[0], m[2][1]*s[1], m[2][2]*s[2], t[2]],
            [0, 0, 0, 1]]

def norm3(v):
    l = math.sqrt(sum(c * c for c in v)) or 1
    return tuple(c / l for c in v)

def matmul(a, b):
    return [[sum(a[r][k] * b[k][c] for k in range(4)) for c in range(4)] for r in range(4)]

def world_matrix(g, parent, i):
    chain = []; k = i
    while k is not None: chain.append(k); k = parent.get(k)
    m = [[1 if r == c else 0 for c in range(4)] for r in range(4)]
    for k in reversed(chain): m = matmul(m, mat_from_trs(*node_trs(g["nodes"][k])))
    return m

def node_trs(n):
    if "matrix" in n: raise SystemExit("matrix nodes not supported")
    return tuple(n.get("translation", (0, 0, 0))), tuple(n.get("rotation", (0, 0, 0, 1))), tuple(n.get("scale", (1, 1, 1)))

def skeleton(g):
    """Skin joints plus every ancestor, parents first."""
    parent = {}
    for i, n in enumerate(g["nodes"]):
        for c in n.get("children", []): parent[c] = i
    skin = g["skins"][0]
    wanted = set()
    for j in skin["joints"]:
        k = j
        while k is not None:
            wanted.add(k); k = parent.get(k)
    order = []
    def visit(i):
        if i in wanted and i not in order: order.append(i)
        for c in g["nodes"][i].get("children", []): visit(c)
    for r in g["scenes"][0]["nodes"]: visit(r)
    return order, parent

def world_rot(g, parent, i, local):
    """World rotation of node i with local rotations from `local` (node -> quat)."""
    q = (0, 0, 0, 1); chain = []
    k = i
    while k is not None: chain.append(k); k = parent.get(k)
    for k in reversed(chain): q = qmul(q, local.get(k, node_trs(g["nodes"][k])[1]))
    return q

def world_pos(g, parent, i, localT, localR):
    chain = []; k = i
    while k is not None: chain.append(k); k = parent.get(k)
    p = (0, 0, 0); q = (0, 0, 0, 1)
    for k in reversed(chain):
        t = localT.get(k, node_trs(g["nodes"][k])[0]); r = localR.get(k, node_trs(g["nodes"][k])[1])
        rt = qrot(q, t); p = (p[0] + rt[0], p[1] + rt[1], p[2] + rt[2]); q = qmul(q, r)
    return p

def sample_clip(g, bufs, anim, order):
    """Resample a glTF animation at FPS for every node in `order`. Returns frames and tracks."""
    chans = {}
    dur = 0
    for ch in anim["channels"]:
        smp = anim["samplers"][ch["sampler"]]
        times = [t[0] for t in accessor(g, bufs, smp["input"])]
        vals = accessor(g, bufs, smp["output"])
        if smp.get("interpolation") == "CUBICSPLINE": vals = vals[1::3]
        chans[(ch["target"]["node"], ch["target"]["path"])] = (times, vals)
        dur = max(dur, times[-1])
    frames = max(2, int(round(dur * FPS)) + 1)
    def at(times, vals, t, rot):
        if t <= times[0]: return vals[0]
        if t >= times[-1]: return vals[-1]
        lo = 0
        while times[lo + 1] < t: lo += 1
        f = (t - times[lo]) / (times[lo + 1] - times[lo])
        a, b = vals[lo], vals[lo + 1]
        return slerp(a, b, f) if rot else tuple(x + (y - x) * f for x, y in zip(a, b))
    tracks = []
    for ji, node in enumerate(order):
        tr = {}
        for path, size in (("translation", 3), ("rotation", 4), ("scale", 3)):
            if (node, path) not in chans: continue
            times, vals = chans[(node, path)]
            keys = [at(times, vals, f / FPS * (dur / ((frames - 1) / FPS)) if frames > 1 else 0, path == "rotation") for f in range(frames)]
            if all(max(abs(a - b) for a, b in zip(k, keys[0])) < 1e-5 for k in keys):
                rest = node_trs(g["nodes"][node])[{"translation": 0, "rotation": 1, "scale": 2}[path]]
                if max(abs(a - b) for a, b in zip(keys[0], rest)) < 1e-5: continue
            tr[path] = keys
        if tr: tracks.append((ji, tr))
    return frames, dur, tracks

class Blob:
    def __init__(self): self.f = []; self.h = []; self.i = []
    def floats(self, vals):
        o = len(self.f); self.f.extend(vals); return o

def write(path, header, blob):
    header["floatCount"] = len(blob.f); header["shortCount"] = len(blob.h); header["intCount"] = len(blob.i)
    js = json.dumps(header, separators=(",", ":")).encode()
    with open(path, "wb") as out:
        out.write(b"CRIG"); out.write(struct.pack("<II", 1, len(js))); out.write(js)
        out.write(b"\0" * ((4 - (12 + len(js)) % 4) % 4))
        out.write(struct.pack("<%df" % len(blob.f), *blob.f))
        out.write(struct.pack("<%dH" % len(blob.h), *blob.h))
        if len(blob.h) % 2: out.write(b"\0\0")
        out.write(struct.pack("<%dI" % len(blob.i), *blob.i))

def clips_block(g, bufs, order, names, blob, root_joint=None):
    clips = []
    for anim in g.get("animations", []):
        if names and anim["name"] not in names: continue
        if names == ["__none__"]: continue
        frames, dur, tracks = sample_clip(g, bufs, anim, order)
        info = {"name": anim["name"], "frames": frames, "duration": round(dur, 4), "tracks": []}
        for ji, tr in tracks:
            t = {"joint": ji}
            for path, key in (("translation", "t"), ("rotation", "r"), ("scale", "s")):
                if path in tr:
                    vals = tr[path]
                    if path == "translation" and root_joint is not None and ji == root_joint:
                        # In-place: no drift forwards or sideways (the game moves the character).
                        vals = [(vals[0][0], v[1], vals[0][2]) for v in vals]
                    t[key] = blob.floats([c for v in vals for c in v])
            info["tracks"].append(t)
        clips.append(info)
    if names and names != ["__none__"]:
        missing = set(names) - {c["name"] for c in clips}
        if missing: raise SystemExit("missing clips: %s" % missing)
    return clips

def model(src, dst, clip_names, attaches):
    g, bufs = load(src)
    order, parent = skeleton(g)
    index = {n: k for k, n in enumerate(order)}
    blob = Blob()
    joints = []
    for n in order:
        t, r, s = node_trs(g["nodes"][n])
        joints.append({"name": g["nodes"][n].get("name", ""), "parent": index.get(parent.get(n), -1), "t": t, "r": r, "s": s})
    skin = g["skins"][0]
    ibm = accessor(g, bufs, skin["inverseBindMatrices"])
    skin_nodes = [index[j] for j in skin["joints"]]
    ibm_off = blob.floats([c for m in ibm for c in m])  # column-major 4x4 each
    # Merge every skinned primitive, grouped by material.
    pos, nor, col, bw, groups = [], [], [], [], {}
    bi = []
    has_color = False
    skin_index = {n: k for k, n in enumerate(skin["joints"])}
    for ni, n in enumerate(g["nodes"]):
        if "mesh" not in n: continue
        rigid = None
        if "skin" not in n:
            # A mesh hanging from a bone (antlers…): bake its rest transform and bind it fully to that bone.
            k = parent.get(ni)
            while k is not None and k not in skin_index: k = parent.get(k)
            if k is None: raise SystemExit("unskinned mesh %s" % n.get("name"))
            rigid = (skin_index[k], world_matrix(g, parent, ni))
        for p in g["meshes"][n["mesh"]]["primitives"]:
            a = p["attributes"]
            base = len(pos)
            vp = accessor(g, bufs, a["POSITION"]); vn = accessor(g, bufs, a["NORMAL"])
            if rigid:
                m = rigid[1]
                vp = [tuple(m[r][0]*v[0] + m[r][1]*v[1] + m[r][2]*v[2] + m[r][3] for r in range(3)) for v in vp]
                vn = [norm3(tuple(m[r][0]*v[0] + m[r][1]*v[1] + m[r][2]*v[2] for r in range(3))) for v in vn]
            pos += vp; nor += vn
            cnt = len(pos) - base
            if "COLOR_0" in a:
                c = accessor(g, bufs, a["COLOR_0"])
                c = [tuple(list(x) + [1.0])[:4] for x in c]
                if any(min(x[:3]) < 0.98 for x in c): has_color = True
                col += c
            else:
                col += [(1, 1, 1, 1)] * cnt
            if rigid:
                bi += [(rigid[0], 0, 0, 0)] * cnt; bw += [(1.0, 0, 0, 0)] * cnt
            else:
                bi += accessor(g, bufs, a["JOINTS_0"]); bw += accessor(g, bufs, a["WEIGHTS_0"])
            idx = [x[0] + base for x in accessor(g, bufs, p["indices"])]
            groups.setdefault(p.get("material", 0), []).extend(idx)
    mats = []
    for k, m in enumerate(g["materials"]):
        pbr = m.get("pbrMetallicRoughness", {})
        mats.append({"name": m.get("name", "m%d" % k), "color": [round(c, 4) for c in pbr.get("baseColorFactor", [1, 1, 1, 1])],
                     "metal": pbr.get("metallicFactor", 0), "rough": pbr.get("roughnessFactor", 0.8)})
    parts = []
    for mat, idx in sorted(groups.items()):
        parts.append({"material": mat, "start": len(blob.i), "count": len(idx)})
        blob.i.extend(idx)
    header = {"kind": "model", "joints": joints, "skin": skin_nodes, "inverseBind": ibm_off, "materials": mats, "parts": parts,
              "vertexCount": len(pos),
              "positions": blob.floats([c for v in pos for c in v]),
              "normals": blob.floats([c for v in nor for c in v]),
              "weights": blob.floats([c for v in bw for c in v]),
              "colors": blob.floats([round(c, 3) for v in col for c in v]) if has_color else -1,
              "boneIndices": len(blob.h)}
    blob.h.extend(c for v in bi for c in v)
    ys = [p[1] for p in pos]; zs = [p[2] for p in pos]; xs = [p[0] for p in pos]
    header["bounds"] = [min(xs), min(ys), min(zs), max(xs), max(ys), max(zs)]
    root = 0
    header["clips"] = clips_block(g, bufs, order, clip_names, blob, root_joint=index.get(skin["joints"][0]))
    # Attachment points: a joint, plus the local rotation that makes the attached thing face world +z (and stand upright)
    # in the first frame of a given clip.
    header["attachments"] = []
    for spec in attaches:
        name, joint_name, clip = spec.split(":")
        j = next(k for k, jt in enumerate(joints) if jt["name"] == joint_name)
        localR, localT = {}, {}
        anim = next((a for a in g["animations"] if a["name"] == clip), None)
        if anim:
            for ch in anim["channels"]:
                smp = anim["samplers"][ch["sampler"]]
                v = accessor(g, bufs, smp["output"])[0]
                if ch["target"]["path"] == "rotation": localR[ch["target"]["node"]] = v
                if ch["target"]["path"] == "translation": localT[ch["target"]["node"]] = v
        wr = world_rot(g, parent, order[j], localR)
        header["attachments"].append({"name": name, "joint": j, "r": [round(c, 6) for c in qinv(wr)],
                                      "world": [round(c, 4) for c in world_pos(g, parent, order[j], localT, localR)]})
    write(dst, header, blob)
    print(dst, "verts", len(pos), "tris", len(blob.i) // 3, "joints", len(joints), "clips", len(header["clips"]),
          "KB", round((len(blob.f) * 4 + len(blob.h) * 2 + len(blob.i) * 4) / 1024))

def anims(src, dst, clip_names):
    g, bufs = load(src)
    order, parent = skeleton(g)
    index = {n: k for k, n in enumerate(order)}
    blob = Blob()
    joints = [{"name": g["nodes"][n].get("name", ""), "parent": index.get(parent.get(n), -1)} for n in order]
    header = {"kind": "anims", "joints": joints,
              "clips": clips_block(g, bufs, order, clip_names, blob, root_joint=index.get(g["skins"][0]["joints"][0]))}
    write(dst, header, blob)
    print(dst, "clips", len(header["clips"]), "KB", round(len(blob.f) * 4 / 1024))

HEAD_JOINTS = {"Head", "neck_01"}

def character(dst, parts, anim_src, attaches, rename=None):
    """Merges skinned glTF pieces that share one skeleton (an outfit, a base body's head, hair, eyebrows) into one
    textured .rig. A part "path:head" keeps only the triangles bound to the head and neck (the body under the clothes
    is dropped). Attachments ("name:joint:clip") are measured on the animation file's skeleton in that clip's first frame."""
    blob = Blob()
    main = None
    joints, skin_nodes, ibm_off = [], [], 0
    pos, nor, uv, bw, bi = [], [], [], [], []
    groups, mats, mat_index = {}, [], {}
    for spec in parts:
        path, _, mode = spec.partition("::")
        skip = mode[5:] if mode.startswith("skip=") else None
        tex_override = mode[4:] if mode.startswith("tex=") else None
        g, bufs = load(path)
        order, parent = skeleton(g)
        skin = g["skins"][0]
        names = [g["nodes"][j].get("name", "") for j in skin["joints"]]
        if main is None:
            main = names
            index = {n: k for k, n in enumerate(order)}
            for n in order:
                t, r, sc = node_trs(g["nodes"][n])
                joints.append({"name": g["nodes"][n].get("name", ""), "parent": index.get(parent.get(n), -1), "t": t, "r": r, "s": sc})
            skin_nodes = [index[j] for j in skin["joints"]]
            ibm = accessor(g, bufs, skin["inverseBindMatrices"])
            ibm_off = blob.floats([c for m in ibm for c in m])
        remap = [main.index(n) for n in names]
        folder = os.path.dirname(path)
        def material_of(k):
            m = g["materials"][k]
            name = m.get("name", "m%d" % k)
            if name in mat_index: return mat_index[name]
            pbr = m.get("pbrMetallicRoughness", {})
            info = {"name": name, "color": [round(c, 4) for c in pbr.get("baseColorFactor", [1, 1, 1, 1])],
                    "metal": pbr.get("metallicFactor", 0), "rough": pbr.get("roughnessFactor", 0.8)}
            def image(ref):
                img = g["images"][g["textures"][ref["index"]]["source"]]
                file = os.path.join(folder, img["uri"])
                return rename(file) if rename else os.path.basename(file)
            if "baseColorTexture" in pbr: info["texture"] = image(pbr["baseColorTexture"])
            if tex_override and "texture" in info and tex_override.split("|")[0] in info["texture"]:
                old_name, new_file = tex_override.split("|")
                info["texture"] = rename(new_file) if rename else os.path.basename(new_file)
                name = name + "_" + os.path.splitext(os.path.basename(new_file))[0]
                info["name"] = name
                if name in mat_index: return mat_index[name]
            if "normalTexture" in m: info["normal"] = image(m["normalTexture"])
            mats.append(info); mat_index[name] = len(mats) - 1
            return mat_index[name]
        for n in g["nodes"]:
            if "mesh" not in n or "skin" not in n: continue
            if skip and skip in n.get("name", ""): continue
            for p in g["meshes"][n["mesh"]]["primitives"]:
                a = p["attributes"]
                vp = accessor(g, bufs, a["POSITION"]); vn = accessor(g, bufs, a["NORMAL"])
                vt = accessor(g, bufs, a["TEXCOORD_0"]) if "TEXCOORD_0" in a else [(0, 0)] * len(vp)
                vj = accessor(g, bufs, a["JOINTS_0"]); vw = accessor(g, bufs, a["WEIGHTS_0"])
                idx = [x[0] for x in accessor(g, bufs, p["indices"])]
                if mode == "head":
                    def dominant(v): return names[vj[v][max(range(4), key=lambda q: vw[v][q])]]
                    keep = [dominant(v) in HEAD_JOINTS for v in range(len(vp))]
                    tris = [idx[t:t + 3] for t in range(0, len(idx), 3)]
                    idx = [v for tri in tris if all(keep[x] for x in tri) for v in tri]
                    if not idx: continue
                base = len(pos)
                pos += vp; nor += vn; uv += [(t[0], t[1]) for t in vt]
                bi += [tuple(remap[j] for j in js) for js in vj]; bw += vw
                groups.setdefault(material_of(p.get("material", 0)), []).extend(x + base for x in idx)
    parts_out = []
    for mat, idx in sorted(groups.items()):
        parts_out.append({"material": mat, "start": len(blob.i), "count": len(idx)})
        blob.i.extend(idx)
    header = {"kind": "model", "joints": joints, "skin": skin_nodes, "inverseBind": ibm_off, "materials": mats, "parts": parts_out,
              "vertexCount": len(pos),
              "positions": blob.floats([c for v in pos for c in v]),
              "normals": blob.floats([c for v in nor for c in v]),
              "uvs": blob.floats([c for v in uv for c in v]),
              "weights": blob.floats([c for v in bw for c in v]),
              "colors": -1, "boneIndices": len(blob.h), "clips": []}
    blob.h.extend(c for v in bi for c in v)
    xs = [p[0] for p in pos]; ys = [p[1] for p in pos]; zs = [p[2] for p in pos]
    header["bounds"] = [min(xs), min(ys), min(zs), max(xs), max(ys), max(zs)]
    # Attachments, measured on the animation skeleton.
    ga, ba = load(anim_src)
    order_a, parent_a = skeleton(ga)
    by_name = {ga["nodes"][n].get("name"): n for n in order_a}
    header["attachments"] = []
    for spec in attaches:
        name, joint_name, clip = spec.split(":")
        j = next(k for k, jt in enumerate(joints) if jt["name"] == joint_name)
        localR, localT = {}, {}
        anim = next((a for a in ga["animations"] if a["name"] == clip), None)
        if anim:
            for ch in anim["channels"]:
                smp = anim["samplers"][ch["sampler"]]
                v = accessor(ga, ba, smp["output"])[0]
                if ch["target"]["path"] == "rotation": localR[ch["target"]["node"]] = v
                if ch["target"]["path"] == "translation": localT[ch["target"]["node"]] = v
        node = by_name[joint_name]
        wr = world_rot(ga, parent_a, node, localR)
        header["attachments"].append({"name": name, "joint": j, "r": [round(c, 6) for c in qinv(wr)],
                                      "world": [round(c, 4) for c in world_pos(ga, parent_a, node, localT, localR)]})
    write(dst, header, blob)
    print(dst, "verts", len(pos), "tris", len(blob.i) // 3, "joints", len(joints), "mats", [m["name"] for m in mats],
          "height", round(max(ys) - min(ys), 3))

def anims_renamed(src, dst, mapping):
    """Animations of a library, renamed to the names the game plays (mapping "Game=Library", several may share one)."""
    g, bufs = load(src)
    order, parent = skeleton(g)
    index = {n: k for k, n in enumerate(order)}
    blob = Blob()
    joints = [{"name": g["nodes"][n].get("name", ""), "parent": index.get(parent.get(n), -1)} for n in order]
    clips = []
    cache = {}
    for pair in mapping:
        game, lib = pair.split("=")
        if lib not in cache:
            cache[lib] = clips_block(g, bufs, order, [lib], blob, root_joint=index.get(g["skins"][0]["joints"][0]))[0]
        c = dict(cache[lib]); c["name"] = game
        clips.append(c)
    write(dst, {"kind": "anims", "joints": joints, "clips": clips}, blob)
    print(dst, "clips", [c["name"] for c in clips], "KB", round(len(blob.f) * 4 / 1024))

TEXTURES = {"Bark": "Tree_Bark.jpg", "Tree_Leaves": "Tree_Leaves.png", "Pine_Leaves": "Pine_Leaves.png",
            "Birch_Bark": "Birch_Bark.png", "Birch_Leaves": "Birch_Leaves_Green.png"}

def parse_obj(src):
    """Reads an OBJ and its MTL: vertices, faces grouped by material, and each material's colour and textures."""
    vs, vts, vns = [], [], []
    groups = {}
    mat = None
    for line in open(src):
        p = line.split()
        if not p: continue
        if p[0] == "v": vs.append(tuple(map(float, p[1:4])))
        elif p[0] == "vt": vts.append(tuple(map(float, p[1:3])))
        elif p[0] == "vn": vns.append(tuple(map(float, p[1:4])))
        elif p[0] == "usemtl": mat = p[1]
        elif p[0] == "f":
            corners = []
            for c in p[1:]:
                k = c.split("/")
                corners.append((int(k[0]) - 1, int(k[1]) - 1 if len(k) > 1 and k[1] else -1, int(k[2]) - 1 if len(k) > 2 and k[2] else -1))
            for k in range(1, len(corners) - 1):
                groups.setdefault(mat, []).extend([corners[0], corners[k], corners[k + 1]])
    info = {}
    mtl = src[:-4] + ".mtl"
    try:
        cur = None
        for line in open(mtl):
            p = line.split()
            if not p: continue
            if p[0] == "newmtl": cur = p[1]; info[cur] = {"color": [0.64, 0.64, 0.64, 1]}
            elif cur is None: continue
            elif p[0] == "Kd": info[cur]["color"] = [float(x) for x in p[1:4]] + [1]
            elif p[0] == "map_Kd": info[cur]["texture"] = os.path.basename(line.split(None, 1)[1].strip().replace("\\", "/"))
            elif p[0] == "map_d": info[cur]["cutout"] = True
            elif p[0] == "map_Bump": info[cur]["normal"] = os.path.basename(line.strip().split(" ")[-1].replace("\\", "/"))
    except FileNotFoundError:
        pass
    return vs, vts, vns, groups, info

def emit_static(dst, pieces, rename=None):
    """pieces: [(vs, vts, vns, groups, info, matrix3x3, translation)] merged into one static model, grouped by material."""
    blob = Blob()
    pos, nor, uv = [], [], []
    bymat = {}
    for vs, vts, vns, groups, info, M, T in pieces:
        index = {}
        for name, corners in groups.items():
            tris = bymat.setdefault(name, {"info": info.get(name, {}), "idx": []})
            for c in corners:
                if c not in index:
                    index[c] = len(pos)
                    v = vs[c[0]]
                    pos.append(tuple(sum(M[r][k] * v[k] for k in range(3)) + T[r] for r in range(3)))
                    n = vns[c[2]] if c[2] >= 0 else (0, 1, 0)
                    nr = [sum(M[r][k] * n[k] for k in range(3)) for r in range(3)]
                    l = math.sqrt(sum(x * x for x in nr)) or 1
                    nor.append(tuple(x / l for x in nr))
                    t = vts[c[1]] if c[1] >= 0 else (0, 0)
                    uv.append((t[0], 1 - t[1]))
                tris["idx"].append(index[c])
    parts, mats = [], []
    for name, g in bymat.items():
        start = len(blob.i)
        blob.i.extend(g["idx"])
        i = g["info"]
        tex = TEXTURES.get(name) or i.get("texture")
        if rename and tex: tex = rename(tex)
        nrm = i.get("normal")
        if rename and nrm: nrm = rename(nrm)
        m = {"name": name, "color": i.get("color", [0.64, 0.64, 0.64, 1]), "metal": 0, "rough": 0.9, "texture": tex}
        if nrm: m["normal"] = nrm
        if i.get("cutout"): m["cutout"] = True
        mats.append(m)
        parts.append({"material": len(mats) - 1, "start": start, "count": len(blob.i) - start})
    xs = [p[0] for p in pos]; ys = [p[1] for p in pos]; zs = [p[2] for p in pos]
    header = {"kind": "static", "joints": [], "clips": [], "materials": mats, "parts": parts, "vertexCount": len(pos),
              "positions": blob.floats([c for v in pos for c in v]), "normals": blob.floats([c for v in nor for c in v]),
              "uvs": blob.floats([c for v in uv for c in v]), "bounds": [min(xs), min(ys), min(zs), max(xs), max(ys), max(zs)]}
    write(dst, header, blob)
    print(dst, "verts", len(pos), "tris", len(blob.i) // 3, "size", [round(max(xs) - min(xs), 2), round(max(ys) - min(ys), 2), round(max(zs) - min(zs), 2)])

IDENTITY = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]

def yaw(deg, s=1.0):
    c, n = math.cos(math.radians(deg)) * s, math.sin(math.radians(deg)) * s
    return [[c, 0, n], [0, s, 0], [-n, 0, c]]

def static(src, dst, rename=None):
    """An OBJ (+MTL) without bones: trees, rocks… Faces are triangulated, vertices shared per (v, vt, vn)."""
    vs, vts, vns, groups, info = parse_obj(src)
    emit_static(dst, [(vs, vts, vns, groups, info, IDENTITY, (0, 0, 0))], rename)

def composite(spec, dst, rename=None):
    """Several OBJ pieces placed by a list of (path, x, y, z, yaw degrees[, scale]) merged into one model."""
    cache, pieces = {}, []
    for item in spec:
        path, x, y, z, deg = item[:5]
        sc = item[5] if len(item) > 5 else 1.0
        if path not in cache: cache[path] = parse_obj(path)
        pieces.append((*cache[path], yaw(deg, sc), (x, y, z)))
    emit_static(dst, pieces, rename)

if __name__ == "__main__":
    args = sys.argv[1:]
    mode, src, dst = args[0], args[1], args[2]
    if mode == "static":
        static(src, dst); sys.exit(0)
    clip_names, attaches = [], []
    k = 3
    while k < len(args):
        if args[k] == "--clips": clip_names = [c for c in args[k + 1].split(",") if c] or ["__none__"]; k += 2
        elif args[k] == "--attach": attaches.append(args[k + 1]); k += 2
        else: raise SystemExit("unknown " + args[k])
    if mode == "model": model(src, dst, clip_names, attaches)
    else: anims(src, dst, clip_names)
