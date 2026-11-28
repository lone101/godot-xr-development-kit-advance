#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""Comprueba la documentación de GXDK Advance.

Uso (desde la raíz del repo):
    python .claude/skills/gxdk-documentar/comprobar_doc.py

Revisa index.md, CLAUDE.md, DOC/** y .claude/skills/**:
  - enlaces relativos rotos y anclas (#seccion) que no existen;
  - ficheros de DOC/ que no enlaza el index.md de su carpeta (huérfanos);
  - ficheros de tema de DOC/ sin la línea «> **Cuándo leer:**».
Código de salida 0 = todo bien, 1 = hay fallos.
"""

import os
import re
import sys

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
ENLACE = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)\)")
TITULO = re.compile(r"^#{1,6}\s+(.*)$")


def ancla(texto):
    texto = re.sub(r"[`*_]|\[([^\]]*)\]\([^)]*\)", r"\1", texto).strip().lower()
    texto = re.sub(r"[^\w\- ]", "", texto)
    return texto.replace(" ", "-")


def anclas_de(ruta):
    vistas, resultado = {}, set()
    dentro_codigo = False
    with open(ruta, encoding="utf-8") as f:
        for linea in f:
            if linea.lstrip().startswith("```"):
                dentro_codigo = not dentro_codigo
            m = None if dentro_codigo else TITULO.match(linea)
            if m:
                base = ancla(m.group(1))
                n = vistas.get(base, 0)
                resultado.add(base if n == 0 else f"{base}-{n}")
                vistas[base] = n + 1
    return resultado


def ficheros_md():
    lista = [os.path.join(RAIZ, "index.md"), os.path.join(RAIZ, "CLAUDE.md")]
    for carpeta in ("DOC", os.path.join(".claude", "skills")):
        for base, _, nombres in os.walk(os.path.join(RAIZ, carpeta)):
            lista += [os.path.join(base, n) for n in nombres if n.endswith(".md")]
    return [f for f in lista if os.path.isfile(f)]


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    fallos, enlazados, total = [], set(), 0
    for md in ficheros_md():
        rel_md = os.path.relpath(md, RAIZ).replace("\\", "/")
        dentro_codigo = False
        with open(md, encoding="utf-8") as f:
            for num, linea in enumerate(f, 1):
                if linea.lstrip().startswith("```"):
                    dentro_codigo = not dentro_codigo
                if dentro_codigo:
                    continue
                for destino in ENLACE.findall(re.sub(r"`[^`]*`", "", linea)):
                    if re.match(r"^[a-z]+:", destino):
                        continue  # http:, mailto:...
                    total += 1
                    camino, _, frag = destino.partition("#")
                    objetivo = os.path.normpath(os.path.join(os.path.dirname(md), camino)) \
                        if camino else md
                    objetivo = re.sub(r":\d+$", "", objetivo)
                    if not os.path.exists(objetivo):
                        fallos.append(f"{rel_md}:{num}: no existe {destino}")
                        continue
                    enlazados.add((os.path.normcase(objetivo), os.path.normcase(md)))
                    if frag and objetivo.endswith(".md") and frag not in anclas_de(objetivo):
                        fallos.append(f"{rel_md}:{num}: ancla #{frag} no está en {camino or rel_md}")

    # Huérfanos y cabeceras en DOC/
    for base, _, nombres in os.walk(os.path.join(RAIZ, "DOC")):
        indice = os.path.normcase(os.path.join(base, "index.md"))
        for n in nombres:
            if not n.endswith(".md"):
                continue
            ruta = os.path.join(base, n)
            rel = os.path.relpath(ruta, RAIZ).replace("\\", "/")
            if n == "index.md":
                continue
            if (os.path.normcase(ruta), indice) not in enlazados:
                carpeta = os.path.relpath(base, RAIZ).replace("\\", "/")
                fallos.append(f"{rel}: huérfano (no lo enlaza {carpeta}/index.md)")
            with open(ruta, encoding="utf-8") as f:
                if "> **Cuándo leer:**" not in f.read(2000):
                    fallos.append(f"{rel}: falta la línea «> **Cuándo leer:**»")

    for f in fallos:
        print(f"FALLO {f}")
    print(f"{len(ficheros_md())} ficheros, {total} enlaces, {len(fallos)} fallos")
    sys.exit(1 if fallos else 0)


if __name__ == "__main__":
    main()
