"""Caps the shoulder cut of gxdk_test_mannequin_arms.glb (KIT-05, backlog of the squashed arm).

prepare_mannequin.py trims the arms keeping the faces that weigh mostly on the arm, forearm, hand
or fingers. The cut is left open and uneven, between 4 and 11 cm from the shoulder: seen edge-on
from outside it looks like a squashed plate stuck to the arm. This script closes each hole with a
flat cap, without touching the skeleton or the skin of the rest:

- it finds the open edges (edges of a single triangle, with the vertices welded by position);
- for each loop, it duplicates its vertices (same position, bones and weights, the cap's normal)
  and triangulates it by ear clipping in its mean plane, facing the torso;
- it rewrites the GLB (the same accessors, longer).

It only uses the standard library and numpy. Usage:
  python tests/models/cap_arms.py tests/models/gxdk_test_mannequin_arms.glb [output.glb]
"""
import json
import struct
import sys

import numpy as np

COMPONENT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32,
             5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read_glb(path):
    data = open(path, "rb").read()
    magic, _version, _length = struct.unpack("<III", data[:12])
    assert magic == 0x46546C67, "not a GLB"
    json_length = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + json_length])
    start = 20 + json_length
    bin_length = struct.unpack("<I", data[start:start + 4])[0]
    binary = data[start + 8:start + 8 + bin_length]
    return gltf, binary


def accessor(gltf, binary, i):
    a = gltf["accessors"][i]
    view = gltf["bufferViews"][a["bufferView"]]
    assert "byteStride" not in view, "interleaved accessor: not supported"
    kind = COMPONENT[a["componentType"]]
    width = WIDTH[a["type"]]
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    n = a["count"] * width
    return np.frombuffer(binary, dtype=kind, count=n, offset=start).reshape(a["count"], width)


def open_loops(pos, tri):
    """Loops of open edges, as lists of original vertex indices."""
    key = {}
    welded = np.empty(len(pos), dtype=np.int64)
    for i, p in enumerate(np.round(pos * 1e5).astype(np.int64)):
        welded[i] = key.setdefault(tuple(p), i)
    edges = {}
    for t in tri:
        for k in range(3):
            a, b = welded[t[k]], welded[t[(k + 1) % 3]]
            edge = (min(a, b), max(a, b))
            edges[edge] = edges.get(edge, 0) + 1
    neighbours = {}
    for (a, b), n in edges.items():
        if n == 1:
            neighbours.setdefault(a, []).append(b)
            neighbours.setdefault(b, []).append(a)
    loops = []
    seen = set()
    for start in neighbours:
        if start in seen:
            continue
        loop = [start]
        seen.add(start)
        current, previous = start, None
        while True:
            following = [v for v in neighbours[current] if v != previous and v not in seen]
            if not following:
                break
            previous, current = current, following[0]
            loop.append(current)
            seen.add(current)
        loops.append(loop)
    return loops


def ear_clip(points2d):
    """Ear clipping triangulation of a simple polygon (indices in the polygon, in its order)."""
    idx = list(range(len(points2d)))
    area = 0.0
    for i in range(len(points2d)):
        x1, y1 = points2d[i]
        x2, y2 = points2d[(i + 1) % len(points2d)]
        area += x1 * y2 - x2 * y1
    if area < 0:
        idx.reverse()

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    def inside(p, a, b, c):
        return cross(a, b, p) >= 0 and cross(b, c, p) >= 0 and cross(c, a, p) >= 0

    tris = []
    rounds = 0
    while len(idx) > 3 and rounds < 10000:
        rounds += 1
        done = False
        for k in range(len(idx)):
            a, b, c = idx[k - 1], idx[k], idx[(k + 1) % len(idx)]
            pa, pb, pc = points2d[a], points2d[b], points2d[c]
            if cross(pa, pb, pc) <= 1e-12:
                continue
            if any(inside(points2d[o], pa, pb, pc) for o in idx if o not in (a, b, c)):
                continue
            tris.append((a, b, c))
            idx.pop(k)
            done = True
            break
        if not done:
            # Polygon not simple in the projection: it is closed as a fan.
            for k in range(1, len(idx) - 1):
                tris.append((idx[0], idx[k], idx[k + 1]))
            return tris
    tris.append(tuple(idx))
    return tris


def cap(path, output):
    gltf, binary = read_glb(path)
    prim = gltf["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    names = ["POSITION", "NORMAL", "JOINTS_0", "WEIGHTS_0"]
    attrs = {n: accessor(gltf, binary, at[n]).copy() for n in names if n in at}
    tri = accessor(gltf, binary, prim["indices"]).reshape(-1, 3).copy()
    pos = attrs["POSITION"]
    loops = open_loops(pos, tri)
    print("open loops:", [len(l) for l in loops])
    added = {n: [] for n in attrs}
    faces = []
    next_index = len(pos)
    for loop in loops:
        if len(loop) < 3:
            continue
        p = pos[loop].astype(np.float64)
        c = p.mean(axis=0)
        _u, _s, vt = np.linalg.svd(p - c)
        normal = vt[2]
        # The cap faces the torso: opposite to the rest of the arm on that side.
        side = pos[(np.sign(pos[:, 0]) == np.sign(c[0])) & (np.abs(pos[:, 0]) > abs(c[0]))]
        if np.dot(normal, c - side.mean(axis=0)) < 0:
            normal = -normal
        e1, e2 = vt[0], np.cross(normal, vt[0])
        plane = [(float(np.dot(q - c, e1)), float(np.dot(q - c, e2))) for q in p]
        for a, b, d in ear_clip(plane):
            t = [next_index + a, next_index + b, next_index + d]
            n = np.cross(p[b] - p[a], p[d] - p[a])
            if np.dot(n, normal) < 0:
                t = [t[0], t[2], t[1]]
            faces.append(t)
        for name, data in attrs.items():
            row = data[loop].copy()
            if name == "NORMAL":
                row[:] = normal.astype(data.dtype)
            added[name].append(row)
        next_index += len(loop)
    if not faces:
        print("nothing to cap")
        return
    for name in attrs:
        attrs[name] = np.concatenate([attrs[name]] + added[name])
    tri = np.concatenate([tri, np.array(faces, dtype=tri.dtype)])
    assert len(attrs["POSITION"]) < 65536 or tri.dtype != np.uint16
    print("caps: %d triangles, %d new vertices" % (len(faces), next_index - len(pos)))
    # Rewrites the views, in the same order and aligned to 4 bytes.
    changes = {at[n]: attrs[n] for n in attrs}
    changes[prim["indices"]] = tri.reshape(-1, 1)
    view_of = {gltf["accessors"][i]["bufferView"]: i for i in changes}
    parts = []
    offset = 0
    for v, view in enumerate(gltf["bufferViews"]):
        if v in view_of:
            i = view_of[v]
            data = np.ascontiguousarray(changes[i]).tobytes()
            gltf["accessors"][i]["count"] = len(changes[i])
        else:
            start = view.get("byteOffset", 0)
            data = binary[start:start + view["byteLength"]]
        padding = (-len(data)) % 4
        view["byteOffset"] = offset
        view["byteLength"] = len(data)
        parts.append(data + b"\0" * padding)
        offset += len(data) + padding
    new_bin = b"".join(parts)
    gltf["buffers"][0]["byteLength"] = len(new_bin)
    a_pos = gltf["accessors"][at["POSITION"]]
    a_pos["min"] = attrs["POSITION"].min(axis=0).astype(float).tolist()
    a_pos["max"] = attrs["POSITION"].max(axis=0).astype(float).tolist()
    text = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    text += b" " * ((-len(text)) % 4)
    total = 12 + 8 + len(text) + 8 + len(new_bin)
    with open(output, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        f.write(struct.pack("<II", len(new_bin), 0x004E4942) + new_bin)
    left = open_loops(attrs["POSITION"], tri)
    print("saved %s (%d bytes); open edges left: %d" % (output, total, len(left)))


if __name__ == "__main__":
    cap(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else sys.argv[1])
