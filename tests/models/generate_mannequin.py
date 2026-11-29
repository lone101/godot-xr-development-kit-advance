"""Genera con Meshy el maniquí de ejemplo del banco de testing (KIT-05): preview en T -> refine ->
rigging con dedos (plantilla mixamo). Gasta unos 20 créditos (5 + 10 + 5).

Lee MESHY_API_KEY del entorno (no la imprime ni la guarda). Trabaja en la carpeta actual (usa una
temporal, nunca el repo): deja preview/refine/rigged .glb y estado.json (ids y créditos, para
reanudar). Después, prepare_mannequin.py. Origen y licencia: DOC/testing/models-and-licenses.md.

  python generate_mannequin.py [preview|refine|rig|todo]
"""
import json
import os
import sys
import time
import urllib.request

API = "https://api.meshy.ai/openapi"
AQUI = os.getcwd()
ESTADO = os.path.join(AQUI, "estado.json")

PROMPT = ("Full body adult human test mannequin, gender-neutral, wearing a plain tight light grey "
          "bodysuit, standing in T-pose with arms straight out horizontally, palms facing down, "
          "five fingers clearly separated and slightly spread, bare hands, bald smooth head, "
          "neutral face, realistic human proportions, symmetrical, simple shoes")


def peticion(metodo, ruta, cuerpo=None):
    cab = {"Authorization": "Bearer " + os.environ["MESHY_API_KEY"].strip()}
    datos = None
    if cuerpo is not None:
        datos = json.dumps(cuerpo).encode()
        cab["Content-Type"] = "application/json"
    req = urllib.request.Request(API + ruta, data=datos, headers=cab, method=metodo)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        sys.exit(f"HTTP {e.code} en {ruta}: {e.read().decode()[:500]}")


def esperar(ruta, tid):
    while True:
        d = peticion("GET", f"{ruta}/{tid}")
        st = d.get("status")
        print(f"  {ruta} {tid}: {st} {d.get('progress', '')}", flush=True)
        if st == "SUCCEEDED":
            return d
        if st in ("FAILED", "CANCELED", "EXPIRED"):
            sys.exit(json.dumps(d.get("task_error"), ensure_ascii=False))
        time.sleep(5)


def bajar(url, nombre):
    with urllib.request.urlopen(url, timeout=300) as r, open(os.path.join(AQUI, nombre), "wb") as f:
        f.write(r.read())
    print("  descargado", nombre)


def cargar():
    return json.load(open(ESTADO, encoding="utf-8")) if os.path.exists(ESTADO) else {}


def guardar(e):
    json.dump(e, open(ESTADO, "w", encoding="utf-8"), indent=2, ensure_ascii=False)


def main():
    paso = sys.argv[1] if len(sys.argv) > 1 else "todo"
    e = cargar()
    if paso in ("preview", "todo") and "preview" not in e:
        p = {"mode": "preview", "prompt": PROMPT, "model_type": "smart-topology",
             "ai_model": "meshy-t2", "target_polycount": 15000, "pose_mode": "t-pose"}
        tid = peticion("POST", "/v2/text-to-3d", p)["result"]
        e["preview"] = {"id": tid, "parametros": p}
        guardar(e)
        d = esperar("/v2/text-to-3d", tid)
        e["preview"]["creditos"] = d.get("consumed_credits")
        guardar(e)
        bajar(d["model_urls"]["glb"], "preview.glb")
        if d.get("thumbnail_url"):
            bajar(d["thumbnail_url"], "preview.png")
    if paso in ("refine", "todo") and "refine" not in e:
        p = {"mode": "refine", "preview_task_id": e["preview"]["id"], "texture_resolution": "2k"}
        tid = peticion("POST", "/v2/text-to-3d", p)["result"]
        e["refine"] = {"id": tid, "parametros": p}
        guardar(e)
        d = esperar("/v2/text-to-3d", tid)
        e["refine"]["creditos"] = d.get("consumed_credits")
        guardar(e)
        bajar(d["model_urls"]["glb"], "refine.glb")
        if d.get("thumbnail_url"):
            bajar(d["thumbnail_url"], "refine.png")
    if paso in ("rig", "todo") and "rig" not in e:
        p = {"input_task_id": e["refine"]["id"], "height_meters": 1.7,
             "skeleton_template": "mixamo", "include_fingers": True}
        tid = peticion("POST", "/v1/rigging", p)["result"]
        e["rig"] = {"id": tid, "parametros": p}
        guardar(e)
        d = esperar("/v1/rigging", tid)
        e["rig"]["creditos"] = d.get("consumed_credits")
        guardar(e)
        bajar(d["result"]["rigged_character_glb_url"], "rigged.glb")
    print(json.dumps({k: {"id": v["id"], "creditos": v.get("creditos")} for k, v in e.items()}))


if __name__ == "__main__":
    main()
