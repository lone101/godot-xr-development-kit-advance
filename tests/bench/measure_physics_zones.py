"""Medidas de activar las físicas de los agarrables por zonas (KIT-09).

Monta un proyecto anfitrión desechable con el kit en addons/ y tests/bench/ en res://tests/bench/,
lanza las ejecuciones de una en una (en serie, para no medir ruido de otras) y resume los
resultados. Resultados e informe: DOC/testing/physics-zones-measurements.md.

  python tests/bench/measure_physics_zones.py --salida <scratchpad>/fisica principal
  python tests/bench/measure_physics_zones.py --salida <scratchpad>/fisica resumen

Planes: principal (10 variantes x N 50/200/1000/5000 x Jolt y Godot x 5 semillas, unos 15 min),
pilas, reposo (3000 frames x 3, para el ahorro en reposo), areas, o uno suelto como
jolt:B1s:1000. Cada ejecución añade una línea a <salida>/<plan>.jsonl. «resumen» saca la tabla
neta (restando la variante A, que lleva la misma instrumentación) de principal.jsonl y reposo.jsonl.
"""
import argparse
import collections
import glob
import json
import os
import shutil
import statistics as st
import subprocess
import time

RAIZ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ADDON = "addons/godot-xr-development-kit"
EXCLUIR = ("DOC/", "tests/", ".claude/", ".github/")
MOTORES = {"jolt": "Jolt Physics", "godot": "GodotPhysics3D"}
VARIANTES = ["A", "A0", "B1", "B1s", "B2", "C1", "C2", "C3", "C4", "D"]
PROYECTO = """config_version=5

[application]

config/name="GXDK medidas de fisica"
run/low_processor_mode_sleep_usec=0

[physics]

common/physics_ticks_per_second=90
common/max_physics_steps_per_frame=1

[xr]

openxr/enabled=false
"""


def buscar_godot(ruta):
    candidatos = [ruta, os.environ.get("GODOT")]
    candidatos += sorted(glob.glob("C:/GODOT/Godot_v4*/*_console.exe"), reverse=True)
    for c in candidatos:
        if c and os.path.isfile(c):
            return c
    raise SystemExit("No encuentro Godot: usa --godot o la variable GODOT")


def montar(anfitrion, godot):
    """Copia el kit versionado (sin DOC/ ni tests/) y tests/bench/, y lo importa."""
    if os.path.isdir(anfitrion):
        shutil.rmtree(anfitrion)
    salida = subprocess.run(["git", "ls-files"], cwd=RAIZ, capture_output=True, text=True,
                            encoding="utf-8").stdout
    for f in salida.splitlines():
        if f.startswith(EXCLUIR) and not f.startswith("tests/bench/"):
            continue
        if f.startswith("."):
            continue
        destino = os.path.join(anfitrion, f if f.startswith("tests/") else f"{ADDON}/{f}")
        os.makedirs(os.path.dirname(destino), exist_ok=True)
        shutil.copyfile(os.path.join(RAIZ, f), destino)
    # Los ficheros nuevos aún sin versionar de tests/bench/ también cuentan.
    os.makedirs(os.path.join(anfitrion, "tests", "bench"), exist_ok=True)
    for f in glob.glob(os.path.join(RAIZ, "tests", "bench", "*")):
        shutil.copyfile(f, os.path.join(anfitrion, "tests", "bench", os.path.basename(f)))
    with open(os.path.join(anfitrion, "project.godot"), "w", encoding="utf-8", newline="\n") as p:
        p.write(PROYECTO)
    for _ in range(2):  # la primera importación llena la caché de UID
        subprocess.run([godot, "--headless", "--path", anfitrion, "--import"],
                       capture_output=True, timeout=600)


def correr(godot, anfitrion, motor, escena, args, salida):
    with open(os.path.join(anfitrion, "override.cfg"), "w", newline="\n") as f:
        f.write('[physics]\n\n3d/physics_engine="%s"\n' % MOTORES[motor])
    t = time.time()
    try:
        r = subprocess.run([godot, "--headless", "--fixed-fps", "90", "--path", anfitrion,
                            f"res://tests/bench/{escena}.tscn", "--", *args, "out=" + salida],
                           capture_output=True, text=True, encoding="utf-8", errors="replace",
                           timeout=400)
        texto = r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        texto = "TIMEOUT"
    ok = "DONE" in texto and "SCRIPT ERROR" not in texto
    print(f"{motor} {escena} {' '.join(args)} {time.time() - t:.1f}s {'OK' if ok else 'FALLO'}",
          flush=True)
    return ok


def ejecuciones(plan):
    zonas = "bench_physics_zones"
    if plan == "principal":
        for semilla in range(1, 6):
            for motor in MOTORES:
                for n in [50, 200, 1000, 5000]:
                    for v in VARIANTES:
                        yield motor, zonas, [f"variant={v}", f"n={n}", f"seed={semilla}"]
    elif plan == "pilas":
        for semilla in [1, 2]:
            for motor in MOTORES:
                for n in [200, 1000]:
                    for v in ["A", "B1", "B1s", "B2", "C1", "C3", "D"]:
                        yield motor, zonas, [f"variant={v}", f"n={n}", "layout=stacks",
                                             f"seed={semilla}"]
    elif plan == "reposo":
        for semilla in [1, 2, 3]:
            for motor in MOTORES:
                for n in [1000, 5000]:
                    for v in ["A", "B1", "B1s", "C1", "C3", "D"]:
                        yield motor, zonas, [f"variant={v}", f"n={n}", f"seed={semilla}",
                                             "rest_frames=3000", "cycles=1"]
    elif plan == "areas":
        for _ in range(3):
            for motor in MOTORES:
                for m in [0, 10, 100, 1000]:
                    for modo in (["area", "distance"] if m else ["none"]):
                        yield motor, "bench_zone_detection", [f"m={m}", f"mode={modo}"]
    else:
        motor, v, n = plan.split(":")
        yield motor, zonas, [f"variant={v}", f"n={n}"]


def cargar(ruta):
    d = collections.defaultdict(list)
    if os.path.isfile(ruta):
        for linea in open(ruta, encoding="utf-8"):
            r = json.loads(linea)
            d[(r["engine"], r["layout"], r["n"], r["variant"])].append(r)
    return d


def resumen(carpeta):
    """Tabla neta: ahorro en reposo y picos por encima de la variante A."""
    principal = cargar(os.path.join(carpeta, "principal.jsonl"))
    reposo = cargar(os.path.join(carpeta, "reposo.jsonl"))
    for motor in MOTORES:
        for n in sorted({k[2] for k in principal if k[0] == motor}):
            ref = principal[(motor, "loose", n, "A")]
            ca = [c for r in ref for c in r["cycles"]]
            pico_a = st.median(c["act_peak_over_rest_us"] for c in ca)
            ventana_a = st.mean(c["mean_120_us"] for c in ca)
            desact_a = st.median(c["deact_peak_over_rest_us"] for c in ca)
            fuente_a = reposo.get((motor, "loose", n, "A")) or ref
            reposo_a = st.mean(r["rest_frame"]["mean"] for r in fuente_a)
            print(f"\n{motor} · N={n} ({n // 10} por zona) · reposo de A = {reposo_a:.0f} µs/frame")
            print("| Var. | Ahorro reposo µs | Pico neto act. µs (mediana / máx.) | "
                  "Σ 120 fr µs | Pico neto desact. µs | Despiertos | Frames hasta dormir | "
                  "Se coge al activar |")
            print("|---|---|---|---|---|---|---|---|")
            for v in VARIANTES[1:]:
                rs = principal.get((motor, "loose", n, v))
                if not rs:
                    continue
                cs = [c for r in rs for c in r["cycles"]]
                fuente = reposo.get((motor, "loose", n, v))
                marca = "" if fuente else "*"
                ahorro = reposo_a - st.mean(r["rest_frame"]["mean"] for r in (fuente or rs))
                picos = [c["act_peak_over_rest_us"] - pico_a for c in cs]
                ventana = (st.mean(c["mean_120_us"] for c in cs) - ventana_a) * 120
                desact = st.median(c["deact_peak_over_rest_us"] for c in cs) - desact_a
                dormir = [c["frames_to_sleep"] for c in cs]
                coge = sum(1 for r in rs if r["grab_activated"].get("grabbed")
                           and r["grab_activated"].get("lift_m", 0) > 0.25)
                print(f"| {v} | {ahorro:+.0f}{marca} | {st.median(picos):.0f} / {max(picos):.0f} | "
                      f"{ventana:.0f} | {desact:.0f} | "
                      f"{st.mean(c['awake'][0] for c in cs if c['awake']):.0f} | "
                      f"{'nunca' if min(dormir) < 0 else round(st.mean(dormir))} | "
                      f"{coge}/{len(rs)} |")
    print("\n* Ahorro de la batería corta (300 frames, ruido de ±30 µs); el resto, del plan reposo.")


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("plan")
    p.add_argument("--salida", required=True, help="carpeta de trabajo (nunca el repo)")
    p.add_argument("--godot")
    p.add_argument("--sin-montar", action="store_true", help="reutiliza el anfitrión ya montado")
    a = p.parse_args()
    carpeta = os.path.abspath(a.salida)
    if a.plan == "resumen":
        resumen(carpeta)
        return
    godot = buscar_godot(a.godot)
    anfitrion = os.path.join(carpeta, "anfitrion")
    if not a.sin_montar or not os.path.isdir(anfitrion):
        montar(anfitrion, godot)
    nombre = a.plan if ":" not in a.plan else "sueltas"
    salida = os.path.join(carpeta, f"{nombre}.jsonl")
    fallos = sum(not correr(godot, anfitrion, *e, salida) for e in ejecuciones(a.plan))
    print(f"== {fallos} fallos; datos en {salida}")
    raise SystemExit(1 if fallos else 0)


if __name__ == "__main__":
    main()
