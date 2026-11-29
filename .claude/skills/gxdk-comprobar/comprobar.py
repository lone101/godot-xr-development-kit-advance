#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""Comprobaciones locales de GXDK Advance, equivalentes al CI y algo más.

Uso (desde la raíz del repo):
    python .claude/skills/gxdk-comprobar/comprobar.py [--godot RUTA] [--sin-godot]
                                                       [--copiar-uid] [--salida DIR]
                                                       [--pruebas [PATRON]]

Pasos:
  1. Cabeceras MIT de los .gd (misc/workflow_scripts/copyright_headers.py, sin tocar el repo).
  2. Finales de línea LF en los tipos que marca .gitattributes.
  3. gdlint sobre los .gd cambiados respecto a origin/main (si gdtoolkit está instalado); solo
     fallan los avisos nuevos respecto a godotvr/main (misc/workflow_scripts/gdlint_changed.py).
  4. Proyecto anfitrión temporal con el kit en addons/godot-xr-development-kit/ y
     `godot --headless --import`: errores de parseo, recursos rotos y UID que faltan.
  5. Con --pruebas: copia tests/ a res://tests/ del anfitrión y ejecuta cada tests/test_*.tscn
     (o las que casen con PATRON) sin casco; cada una imprime OK o FALLO y sale con 0 o 1 (KIT-05).
     Después, cada tests/editor/<nombre>/ (un plugin de prueba) se activa y se abre el editor sin
     ventana; el plugin hace la prueba, imprime OK o FALLO y cierra el editor.

No modifica el repositorio, salvo con --copiar-uid (copia al repo los .uid que Godot genere para
scripts o recursos nuevos). Código de salida 0 = todo bien, 1 = hay fallos.
"""

import argparse
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
RUTA_ADDON = "addons/godot-xr-development-kit"
EXCLUIR = ("DOC/", ".claude/", ".github/", "misc/workflow_scripts/")
EXT_LF = (".gd", ".tscn", ".cfg", ".godot", ".tres", ".import", ".gdshader", ".yaml", ".yml",
          ".py", ".uid", ".gltf")
PATRON_ERROR = re.compile(r"(SCRIPT ERROR|Parse Error|ERROR:|Failed to load|Cannot open file|"
                          r"Invalid UID|Unrecognized UID)", re.IGNORECASE)

fallos = []

CARGAR_TODO = """extends SceneTree

func _init() -> void:
	var cuenta := 0
	var pendientes : Array[String] = [$RAICES]
	while not pendientes.is_empty():
		var dir := pendientes.pop_back() as String
		for sub in DirAccess.get_directories_at(dir):
			if not FileAccess.file_exists(dir.path_join(sub).path_join(".gdignore")):
				pendientes.append(dir.path_join(sub))
		for f in DirAccess.get_files_at(dir):
			if f.get_extension() in ["gd", "tscn", "tres", "material", "gdshader"]:
				var ruta := dir.path_join(f)
				var recurso := ResourceLoader.load(ruta)
				cuenta += 1
				if recurso == null:
					printerr("ERROR: no carga ", ruta)
				elif recurso is GDScript and not (recurso as GDScript).can_instantiate():
					printerr("ERROR: script no válido ", ruta)
	print("CARGADOS ", cuenta)
	quit()
"""


def git(*args):
    return subprocess.run(["git", *args], cwd=RAIZ, capture_output=True, text=True,
                          encoding="utf-8").stdout


def ficheros_repo():
    """Ficheros versionados y nuevos no ignorados."""
    salida = git("ls-files", "-co", "--exclude-standard")
    return [f for f in salida.splitlines() if f and os.path.isfile(os.path.join(RAIZ, f))]


def ficheros_cambiados():
    base = git("merge-base", "HEAD", "origin/main").strip() or "HEAD"
    salida = git("diff", "--name-only", base) + git("ls-files", "-o", "--exclude-standard")
    return sorted({f for f in salida.splitlines() if f and os.path.isfile(os.path.join(RAIZ, f))})


def paso(titulo):
    print(f"\n== {titulo}")


def comprobar_cabeceras(ficheros, temporal):
    paso("Cabeceras MIT")
    gds = [f for f in ficheros if f.endswith(".gd") and not f.startswith(EXCLUIR)]
    copia = os.path.join(temporal, "cabeceras")
    for f in gds:
        destino = os.path.join(copia, f)
        os.makedirs(os.path.dirname(destino), exist_ok=True)
        shutil.copyfile(os.path.join(RAIZ, f), destino)
    script = os.path.join(RAIZ, "misc", "workflow_scripts", "copyright_headers.py")
    subprocess.run([sys.executable, script, *[os.path.join(copia, f) for f in gds]], check=True)
    malos = []
    for f in gds:
        with open(os.path.join(RAIZ, f), "rb") as a, open(os.path.join(copia, f), "rb") as b:
            if a.read().replace(b"\r\n", b"\n") != b.read():
                malos.append(f)
    for f in malos:
        print(f"  FALLO cabecera: {f}  (arréglalo con: python misc/workflow_scripts/"
              f"copyright_headers.py {f})")
    if malos:
        fallos.append(f"{len(malos)} cabeceras")
    else:
        print(f"  OK ({len(gds)} ficheros)")


def comprobar_lf(ficheros):
    paso("Finales de línea LF")
    malos = []
    for f in ficheros:
        if f.endswith(EXT_LF) and not f.startswith(".claude/"):
            with open(os.path.join(RAIZ, f), "rb") as a:
                if b"\r\n" in a.read():
                    malos.append(f)
    for f in malos:
        print(f"  FALLO CRLF: {f}")
    if malos:
        fallos.append(f"{len(malos)} ficheros con CRLF")
    else:
        print("  OK")


def comprobar_gdlint(cambiados):
    paso("gdlint (ficheros cambiados)")
    gds = [f for f in cambiados if f.endswith(".gd") and not f.startswith(EXCLUIR)]
    if not gds:
        print("  Nada que comprobar")
        return
    gdlint = shutil.which("gdlint")
    if not gdlint:
        print("  AVISO: gdlint no está instalado; el CI sí lo pasa. Instálalo con:")
        print('    python -m pip install --user "gdtoolkit==4.*"')
        return
    # Solo cuentan los avisos nuevos respecto a GodotVR (KIT-20): el mismo script que el CI.
    base = "godotvr/main" if git("rev-parse", "--verify", "-q", "godotvr/main").strip() \
        else "origin/main"
    script = os.path.join(RAIZ, "misc", "workflow_scripts", "gdlint_changed.py")
    r = subprocess.run([sys.executable, script, "--base", base, *gds], cwd=RAIZ,
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    print("  " + (r.stdout + r.stderr).strip().replace("\n", "\n  "))
    if r.returncode != 0:
        fallos.append("gdlint")


def buscar_godot(ruta):
    candidatos = [ruta, os.environ.get("GODOT")]
    candidatos += sorted(glob.glob("C:/GODOT/Godot_v4*/*_console.exe"), reverse=True)
    candidatos += sorted(glob.glob("C:/GODOT/Godot_v4*_console.exe"), reverse=True)
    candidatos += [shutil.which("godot"), shutil.which("godot4")]
    for c in candidatos:
        if c and os.path.isfile(c):
            return c
    return None


def comprobar_godot(ficheros, temporal, godot, copiar_uid, pruebas=None):
    paso(f"Importación en proyecto anfitrión ({os.path.basename(godot)})")
    anfitrion = os.path.join(temporal, "anfitrion")
    addon = os.path.join(anfitrion, *RUTA_ADDON.split("/"))
    propios = [f for f in ficheros if not f.startswith(EXCLUIR) and not f.startswith(".")]
    for f in propios:
        destino = os.path.join(addon, f)
        os.makedirs(os.path.dirname(destino), exist_ok=True)
        shutil.copyfile(os.path.join(RAIZ, f), destino)
    raices = [f"res://{RUTA_ADDON}"]
    if pruebas is not None:
        # tests/ lleva .gdignore dentro del addon; en el anfitrión va a res://tests/ sin él.
        for f in propios:
            if f.startswith("tests/") and not f.endswith(".gdignore"):
                destino = os.path.join(anfitrion, f)
                os.makedirs(os.path.dirname(destino), exist_ok=True)
                shutil.copyfile(os.path.join(RAIZ, f), destino)
        raices.append("res://tests")
    with open(os.path.join(anfitrion, "project.godot"), "w", encoding="utf-8", newline="\n") as p:
        p.write('config_version=5\n\n[application]\n\nconfig/name="GXDK anfitrion"\n\n'
                '[editor_plugins]\n\n'
                f'enabled=PackedStringArray("res://{RUTA_ADDON}/plugin.cfg")\n\n'
                '[xr]\n\nopenxr/enabled=false\nshaders/enabled=true\n')
    # La primera importación llena la caché de UID y da errores falsos (un recurso que se carga
    # antes de que se registre el UID de su dependencia). Solo cuenta la segunda.
    for _ in range(2):
        r = subprocess.run([godot, "--headless", "--path", anfitrion, "--import"],
                           capture_output=True, text=True, encoding="utf-8", errors="replace",
                           timeout=600)
    log = r.stdout + r.stderr

    # --import no compila los scripts que nadie usa: se cargan todos, con escenas y recursos.
    with open(os.path.join(anfitrion, "cargar_todo.gd"), "w", encoding="utf-8", newline="\n") as c:
        c.write(CARGAR_TODO.replace("$RAICES", ", ".join(f'"{r}"' for r in raices)))
    r = subprocess.run([godot, "--headless", "--path", anfitrion, "--script", "res://cargar_todo.gd"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace",
                       timeout=600)
    log += "\n--- cargar_todo.gd ---\n" + r.stdout + r.stderr
    resumen = re.search(r"CARGADOS (\d+)", r.stdout)
    if not resumen:
        fallos.append("cargar_todo.gd no terminó")
        print("  FALLO: cargar_todo.gd no terminó; mira el log")
    else:
        print(f"  Recursos cargados: {resumen.group(1)}")
    with open(os.path.join(temporal, "godot_import.log"), "w", encoding="utf-8") as g:
        g.write(log)
    errores = [l.strip() for l in log.splitlines() if PATRON_ERROR.search(l)]
    for l in errores[:40]:
        print(f"  {l}")
    if errores:
        fallos.append(f"{len(errores)} errores de Godot")
    else:
        print("  OK, sin errores")
    print(f"  Log completo: {os.path.join(temporal, 'godot_import.log')}")

    # UID que Godot ha generado y no están en el repo
    nuevos = []
    for base, _, nombres in os.walk(addon):
        for n in nombres:
            if n.endswith(".uid"):
                rel = os.path.relpath(os.path.join(base, n), addon).replace("\\", "/")
                if not os.path.exists(os.path.join(RAIZ, rel)):
                    nuevos.append(rel)
    for rel in sorted(nuevos):
        if copiar_uid:
            shutil.copyfile(os.path.join(addon, rel), os.path.join(RAIZ, rel))
            print(f"  UID copiado al repo: {rel}")
        else:
            print(f"  FALTA UID: {rel}  (vuelve a lanzar con --copiar-uid)")
    if nuevos and not copiar_uid:
        fallos.append(f"{len(nuevos)} .uid sin versionar")
    if pruebas is not None:
        ejecutar_pruebas(anfitrion, temporal, godot, pruebas)
        ejecutar_pruebas_editor(anfitrion, temporal, godot, pruebas)


def ejecutar_pruebas(anfitrion, temporal, godot, patron):
    paso("Pruebas sin casco (tests/)")
    escenas = sorted(glob.glob(os.path.join(anfitrion, "tests", "test_*.tscn")))
    if patron:
        escenas = [e for e in escenas if patron in os.path.basename(e)]
    if not escenas:
        print("  No hay pruebas que ejecutar")
        return
    for e in escenas:
        nombre = os.path.basename(e)
        try:
            r = subprocess.run([godot, "--headless", "--xr-mode", "off", "--path", anfitrion,
                                f"res://tests/{nombre}"], capture_output=True, text=True,
                               encoding="utf-8", errors="replace", timeout=600)
            salida, codigo = r.stdout + r.stderr, r.returncode
        except subprocess.TimeoutExpired as t:
            salida, codigo = str(t.stdout or "") + " TIMEOUT", -1
        with open(os.path.join(temporal, nombre + ".log"), "w", encoding="utf-8") as g:
            g.write(salida)
        errores = [l.strip() for l in salida.splitlines() if "SCRIPT ERROR" in l]
        final = [l.strip() for l in salida.splitlines() if l.startswith(("OK ", "FALLO "))]
        resultado = final[-1] if final else "sin resultado"
        bien = codigo == 0 and not errores and resultado.startswith("OK ")
        print(f"  {'OK   ' if bien else 'FALLO'} {nombre}: {resultado}")
        for l in errores[:5]:
            print(f"    {l}")
        if not bien:
            fallos.append(f"prueba {nombre}")
    print(f"  Logs: {os.path.join(temporal, '<escena>.tscn.log')}")


def ejecutar_pruebas_editor(anfitrion, temporal, godot, patron):
    """Cada tests/editor/<nombre>/ es un plugin de prueba: se copia a addons/, se activa y se
    abre el editor sin ventana; el plugin hace la prueba, imprime OK o FALLO y cierra el editor."""
    cfgs = sorted(glob.glob(os.path.join(anfitrion, "tests", "editor", "*", "plugin.cfg")))
    if patron:
        cfgs = [c for c in cfgs if patron in os.path.basename(os.path.dirname(c))]
    if not cfgs:
        return
    paso("Pruebas en el editor sin ventana (tests/editor/)")
    proyecto = os.path.join(anfitrion, "project.godot")
    with open(proyecto, encoding="utf-8") as f:
        original = f.read()
    for cfg in cfgs:
        nombre = os.path.basename(os.path.dirname(cfg))
        destino = os.path.join(anfitrion, "addons", nombre)
        shutil.copytree(os.path.dirname(cfg), destino, dirs_exist_ok=True)
        with open(proyecto, "w", encoding="utf-8", newline="\n") as f:
            f.write(original.replace('plugin.cfg")',
                                     f'plugin.cfg", "res://addons/{nombre}/plugin.cfg")', 1))
        try:
            r = subprocess.run([godot, "--headless", "--editor", "--path", anfitrion],
                               capture_output=True, text=True, encoding="utf-8",
                               errors="replace", timeout=300)
            salida, codigo = r.stdout + r.stderr, r.returncode
        except subprocess.TimeoutExpired as t:
            salida, codigo = str(t.stdout or "") + " TIMEOUT", -1
        finally:
            with open(proyecto, "w", encoding="utf-8", newline="\n") as f:
                f.write(original)
            shutil.rmtree(destino, ignore_errors=True)
        with open(os.path.join(temporal, f"editor_{nombre}.log"), "w", encoding="utf-8") as g:
            g.write(salida)
        errores = [l.strip() for l in salida.splitlines() if "SCRIPT ERROR" in l]
        final = [l.strip() for l in salida.splitlines() if l.startswith(("OK ", "FALLO "))]
        resultado = final[-1] if final else "sin resultado"
        bien = codigo == 0 and not errores and resultado.startswith("OK ")
        print(f"  {'OK   ' if bien else 'FALLO'} editor/{nombre}: {resultado}")
        for l in errores[:5]:
            print(f"    {l}")
        if not bien:
            fallos.append(f"prueba editor/{nombre}")
    print(f"  Logs: {os.path.join(temporal, 'editor_<nombre>.log')}")


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", help="ruta al ejecutable de Godot 4 (consola)")
    parser.add_argument("--sin-godot", action="store_true", help="salta la importación")
    parser.add_argument("--copiar-uid", action="store_true",
                        help="copia al repo los .uid nuevos que genere Godot")
    parser.add_argument("--salida", help="carpeta de trabajo (por defecto, una temporal)")
    parser.add_argument("--pruebas", nargs="?", const="", metavar="PATRON",
                        help="ejecuta las pruebas sin casco de tests/ (las que contengan PATRON)")
    args = parser.parse_args()

    temporal = args.salida or tempfile.mkdtemp(prefix="gxdk_comprobar_")
    if args.salida and os.path.isdir(temporal):
        shutil.rmtree(temporal)
    os.makedirs(temporal, exist_ok=True)

    ficheros = ficheros_repo()
    comprobar_cabeceras(ficheros, temporal)
    comprobar_lf(ficheros)
    comprobar_gdlint(ficheros_cambiados())
    if not args.sin_godot:
        godot = buscar_godot(args.godot)
        if godot:
            comprobar_godot(ficheros, temporal, godot, args.copiar_uid, args.pruebas)
        else:
            print("\nAVISO: no encuentro Godot; pásalo con --godot o la variable GODOT.")

    print("\n== Resultado: " + ("FALLOS: " + ", ".join(fallos) if fallos else "todo OK"))
    sys.exit(1 if fallos else 0)


if __name__ == "__main__":
    main()
