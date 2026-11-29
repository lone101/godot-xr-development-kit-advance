#!/usr/bin/env python3
# MIT License
#
# Copyright (c) 2026-present Bastiaan Olij, Malcolm A Nixon and contributors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

"""gdlint de los .gd indicados, comparado con su versión en una referencia (GXDK Advance, KIT-20).

Uso: python misc/workflow_scripts/gdlint_changed.py [--base REF] fichero.gd ...

Un fichero falla si tiene más avisos que en REF (por defecto, godotvr/main), o alguno si en REF
no existe. Así, los avisos heredados de upstream no ponen el CI en rojo y los nuevos sí. Si gdlint
no puede analizar el fichero, falla salvo que tampoco pudiera analizar la versión de REF.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

AVISO = re.compile(r":\d+: Error: ")


def lint(gdlint, path):
    """Devuelve (avisos, analizable, salida)."""
    r = subprocess.run([gdlint, path], capture_output=True, text=True, encoding="utf-8",
                       errors="replace")
    out = (r.stdout + r.stderr).strip()
    avisos = sum(1 for line in out.splitlines() if AVISO.search(line))
    analizable = avisos > 0 or r.returncode == 0 and "Success" in out
    return avisos, analizable, out


def version_base(base, path):
    r = subprocess.run(["git", "show", f"{base}:{path}"], capture_output=True)
    return r.stdout if r.returncode == 0 else None


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--base", default="godotvr/main")
    parser.add_argument("files", nargs="*")
    args = parser.parse_args()
    gdlint = shutil.which("gdlint")
    if not gdlint:
        print("gdlint no está instalado: python -m pip install 'gdtoolkit==4.*'")
        return 1
    files = [f.replace("\\", "/") for f in args.files if f.endswith(".gd") and os.path.isfile(f)]
    if not files:
        print("Nada que comprobar")
        return 0
    fallos = 0
    with tempfile.TemporaryDirectory() as tmp:
        for f in files:
            avisos, ok, out = lint(gdlint, f)
            antes = version_base(args.base, f)
            if antes is None:
                base_avisos, base_ok = 0, True
            else:
                copia = os.path.join(tmp, os.path.basename(f))
                with open(copia, "wb") as g:
                    g.write(antes)
                base_avisos, base_ok, _ = lint(gdlint, copia)
            if not ok and base_ok:
                estado = "FALLO (no se puede analizar)"
            elif not ok:
                estado = "aviso: no se puede analizar, como en la base"
            elif avisos > base_avisos:
                estado = f"FALLO ({avisos} avisos; {base_avisos} en {args.base})"
            else:
                estado = f"OK ({avisos} avisos; {base_avisos} en {args.base})"
            print(f"{f}: {estado}")
            if estado.startswith("FALLO"):
                fallos += 1
                print("  " + out.replace("\n", "\n  "))
    print(f"{len(files)} ficheros, {fallos} con avisos nuevos")
    return 1 if fallos else 0


if __name__ == "__main__":
    sys.exit(main())
