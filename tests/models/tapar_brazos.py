"""Tapa el corte del hombro de gxdk_test_mannequin_arms.glb (KIT-05, backlog del brazo aplastado).

preparar_maniqui.py recorta los brazos quedándose con las caras que pesan sobre todo en brazo,
antebrazo, mano o dedos. El corte queda abierto e irregular, entre 4 y 11 cm del hombro: visto de
canto desde fuera parece una placa aplastada pegada al brazo. Este script cierra cada agujero con
una tapa plana, sin tocar el esqueleto ni la piel del resto:

- busca los bordes abiertos (aristas de un solo triángulo, con los vértices soldados por posición);
- por cada lazo, duplica sus vértices (misma posición, huesos y pesos, normal de la tapa) y lo
  triangula con orejas en su plano medio, con la cara hacia el torso;
- reescribe el GLB (los mismos accesores, más largos).

Solo usa la biblioteca estándar y numpy. Uso:
  python tests/models/tapar_brazos.py tests/models/gxdk_test_mannequin_arms.glb [salida.glb]
"""
import json
import struct
import sys

import numpy as np

COMPONENT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32,
             5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def leer_glb(ruta):
    datos = open(ruta, "rb").read()
    magia, _version, _largo = struct.unpack("<III", datos[:12])
    assert magia == 0x46546C67, "no es un GLB"
    largo_json = struct.unpack("<I", datos[12:16])[0]
    gltf = json.loads(datos[20:20 + largo_json])
    inicio = 20 + largo_json
    largo_bin = struct.unpack("<I", datos[inicio:inicio + 4])[0]
    binario = datos[inicio + 8:inicio + 8 + largo_bin]
    return gltf, binario


def accesor(gltf, binario, i):
    a = gltf["accessors"][i]
    vista = gltf["bufferViews"][a["bufferView"]]
    assert "byteStride" not in vista, "accesor entrelazado: no soportado"
    tipo = COMPONENT[a["componentType"]]
    ancho = WIDTH[a["type"]]
    inicio = vista.get("byteOffset", 0) + a.get("byteOffset", 0)
    n = a["count"] * ancho
    return np.frombuffer(binario, dtype=tipo, count=n, offset=inicio).reshape(a["count"], ancho)


def lazos_abiertos(pos, tri):
    """Lazos de bordes abiertos, como listas de índices de vértice originales."""
    clave = {}
    soldado = np.empty(len(pos), dtype=np.int64)
    for i, p in enumerate(np.round(pos * 1e5).astype(np.int64)):
        soldado[i] = clave.setdefault(tuple(p), i)
    aristas = {}
    for t in tri:
        for k in range(3):
            a, b = soldado[t[k]], soldado[t[(k + 1) % 3]]
            arista = (min(a, b), max(a, b))
            aristas[arista] = aristas.get(arista, 0) + 1
    vecinos = {}
    for (a, b), n in aristas.items():
        if n == 1:
            vecinos.setdefault(a, []).append(b)
            vecinos.setdefault(b, []).append(a)
    lazos = []
    vistos = set()
    for inicio in vecinos:
        if inicio in vistos:
            continue
        lazo = [inicio]
        vistos.add(inicio)
        actual, previo = inicio, None
        while True:
            siguiente = [v for v in vecinos[actual] if v != previo and v not in vistos]
            if not siguiente:
                break
            previo, actual = actual, siguiente[0]
            lazo.append(actual)
            vistos.add(actual)
        lazos.append(lazo)
    return lazos


def orejas(puntos2d):
    """Triangulación por orejas de un polígono simple (índices en el polígono, en su orden)."""
    idx = list(range(len(puntos2d)))
    area = 0.0
    for i in range(len(puntos2d)):
        x1, y1 = puntos2d[i]
        x2, y2 = puntos2d[(i + 1) % len(puntos2d)]
        area += x1 * y2 - x2 * y1
    if area < 0:
        idx.reverse()

    def cruz(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    def dentro(p, a, b, c):
        return cruz(a, b, p) >= 0 and cruz(b, c, p) >= 0 and cruz(c, a, p) >= 0

    tris = []
    vueltas = 0
    while len(idx) > 3 and vueltas < 10000:
        vueltas += 1
        hecho = False
        for k in range(len(idx)):
            a, b, c = idx[k - 1], idx[k], idx[(k + 1) % len(idx)]
            pa, pb, pc = puntos2d[a], puntos2d[b], puntos2d[c]
            if cruz(pa, pb, pc) <= 1e-12:
                continue
            if any(dentro(puntos2d[o], pa, pb, pc) for o in idx if o not in (a, b, c)):
                continue
            tris.append((a, b, c))
            idx.pop(k)
            hecho = True
            break
        if not hecho:
            # Polígono no simple en la proyección: se cierra en abanico.
            for k in range(1, len(idx) - 1):
                tris.append((idx[0], idx[k], idx[k + 1]))
            return tris
    tris.append(tuple(idx))
    return tris


def tapar(ruta, salida):
    gltf, binario = leer_glb(ruta)
    prim = gltf["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    nombres = ["POSITION", "NORMAL", "JOINTS_0", "WEIGHTS_0"]
    attrs = {n: accesor(gltf, binario, at[n]).copy() for n in nombres if n in at}
    tri = accesor(gltf, binario, prim["indices"]).reshape(-1, 3).copy()
    pos = attrs["POSITION"]
    lazos = lazos_abiertos(pos, tri)
    print("lazos abiertos:", [len(l) for l in lazos])
    nuevos = {n: [] for n in attrs}
    caras = []
    siguiente = len(pos)
    for lazo in lazos:
        if len(lazo) < 3:
            continue
        p = pos[lazo].astype(np.float64)
        c = p.mean(axis=0)
        _u, _s, vt = np.linalg.svd(p - c)
        normal = vt[2]
        # La tapa mira hacia el torso: al contrario que el resto del brazo de ese lado.
        lado = pos[(np.sign(pos[:, 0]) == np.sign(c[0])) & (np.abs(pos[:, 0]) > abs(c[0]))]
        if np.dot(normal, c - lado.mean(axis=0)) < 0:
            normal = -normal
        e1, e2 = vt[0], np.cross(normal, vt[0])
        plano = [(float(np.dot(q - c, e1)), float(np.dot(q - c, e2))) for q in p]
        for a, b, d in orejas(plano):
            t = [siguiente + a, siguiente + b, siguiente + d]
            n = np.cross(p[b] - p[a], p[d] - p[a])
            if np.dot(n, normal) < 0:
                t = [t[0], t[2], t[1]]
            caras.append(t)
        for nombre, datos in attrs.items():
            fila = datos[lazo].copy()
            if nombre == "NORMAL":
                fila[:] = normal.astype(datos.dtype)
            nuevos[nombre].append(fila)
        siguiente += len(lazo)
    if not caras:
        print("nada que tapar")
        return
    for nombre in attrs:
        attrs[nombre] = np.concatenate([attrs[nombre]] + nuevos[nombre])
    tri = np.concatenate([tri, np.array(caras, dtype=tri.dtype)])
    assert len(attrs["POSITION"]) < 65536 or tri.dtype != np.uint16
    print("tapas: %d triángulos, %d vértices nuevos" % (len(caras), siguiente - len(pos)))
    # Reescribe las vistas, en el mismo orden y alineadas a 4 bytes.
    cambios = {at[n]: attrs[n] for n in attrs}
    cambios[prim["indices"]] = tri.reshape(-1, 1)
    vista_de = {gltf["accessors"][i]["bufferView"]: i for i in cambios}
    partes = []
    desplazamiento = 0
    for v, vista in enumerate(gltf["bufferViews"]):
        if v in vista_de:
            i = vista_de[v]
            datos = np.ascontiguousarray(cambios[i]).tobytes()
            gltf["accessors"][i]["count"] = len(cambios[i])
        else:
            inicio = vista.get("byteOffset", 0)
            datos = binario[inicio:inicio + vista["byteLength"]]
        relleno = (-len(datos)) % 4
        vista["byteOffset"] = desplazamiento
        vista["byteLength"] = len(datos)
        partes.append(datos + b"\0" * relleno)
        desplazamiento += len(datos) + relleno
    nuevo_bin = b"".join(partes)
    gltf["buffers"][0]["byteLength"] = len(nuevo_bin)
    a_pos = gltf["accessors"][at["POSITION"]]
    a_pos["min"] = attrs["POSITION"].min(axis=0).astype(float).tolist()
    a_pos["max"] = attrs["POSITION"].max(axis=0).astype(float).tolist()
    texto = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    texto += b" " * ((-len(texto)) % 4)
    total = 12 + 8 + len(texto) + 8 + len(nuevo_bin)
    with open(salida, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(texto), 0x4E4F534A) + texto)
        f.write(struct.pack("<II", len(nuevo_bin), 0x004E4942) + nuevo_bin)
    quedan = lazos_abiertos(attrs["POSITION"], tri)
    print("guardado %s (%d bytes); bordes abiertos que quedan: %d" % (salida, total, len(quedan)))


if __name__ == "__main__":
    tapar(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else sys.argv[1])
