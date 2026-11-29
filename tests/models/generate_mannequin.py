"""Generates with Meshy the sample mannequin of the test bench (KIT-05): T-pose preview -> refine ->
rigging with fingers (mixamo template). It spends about 20 credits (5 + 10 + 5).

It reads MESHY_API_KEY from the environment (it never prints or stores it). It works in the current
folder (use a temporary one, never the repository): it leaves preview/refine/rigged .glb and
state.json (ids and credits, to resume). Then, prepare_mannequin.py. Origin and licence:
DOC/testing/models-and-licenses.md.

  python generate_mannequin.py [preview|refine|rig|all]
"""
import json
import os
import sys
import time
import urllib.request

API = "https://api.meshy.ai/openapi"
HERE = os.getcwd()
STATE = os.path.join(HERE, "state.json")

PROMPT = ("Full body adult human test mannequin, gender-neutral, wearing a plain tight light grey "
          "bodysuit, standing in T-pose with arms straight out horizontally, palms facing down, "
          "five fingers clearly separated and slightly spread, bare hands, bald smooth head, "
          "neutral face, realistic human proportions, symmetrical, simple shoes")


def request(method, path, body=None):
    headers = {"Authorization": "Bearer " + os.environ["MESHY_API_KEY"].strip()}
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(API + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        sys.exit(f"HTTP {e.code} on {path}: {e.read().decode()[:500]}")


def wait(path, tid):
    while True:
        d = request("GET", f"{path}/{tid}")
        st = d.get("status")
        print(f"  {path} {tid}: {st} {d.get('progress', '')}", flush=True)
        if st == "SUCCEEDED":
            return d
        if st in ("FAILED", "CANCELED", "EXPIRED"):
            sys.exit(json.dumps(d.get("task_error"), ensure_ascii=False))
        time.sleep(5)


def download(url, name):
    with urllib.request.urlopen(url, timeout=300) as r, open(os.path.join(HERE, name), "wb") as f:
        f.write(r.read())
    print("  downloaded", name)


def load():
    return json.load(open(STATE, encoding="utf-8")) if os.path.exists(STATE) else {}


def save(e):
    json.dump(e, open(STATE, "w", encoding="utf-8"), indent=2, ensure_ascii=False)


def main():
    step = sys.argv[1] if len(sys.argv) > 1 else "all"
    e = load()
    if step in ("preview", "all") and "preview" not in e:
        p = {"mode": "preview", "prompt": PROMPT, "model_type": "smart-topology",
             "ai_model": "meshy-t2", "target_polycount": 15000, "pose_mode": "t-pose"}
        tid = request("POST", "/v2/text-to-3d", p)["result"]
        e["preview"] = {"id": tid, "parameters": p}
        save(e)
        d = wait("/v2/text-to-3d", tid)
        e["preview"]["credits"] = d.get("consumed_credits")
        save(e)
        download(d["model_urls"]["glb"], "preview.glb")
        if d.get("thumbnail_url"):
            download(d["thumbnail_url"], "preview.png")
    if step in ("refine", "all") and "refine" not in e:
        p = {"mode": "refine", "preview_task_id": e["preview"]["id"], "texture_resolution": "2k"}
        tid = request("POST", "/v2/text-to-3d", p)["result"]
        e["refine"] = {"id": tid, "parameters": p}
        save(e)
        d = wait("/v2/text-to-3d", tid)
        e["refine"]["credits"] = d.get("consumed_credits")
        save(e)
        download(d["model_urls"]["glb"], "refine.glb")
        if d.get("thumbnail_url"):
            download(d["thumbnail_url"], "refine.png")
    if step in ("rig", "all") and "rig" not in e:
        p = {"input_task_id": e["refine"]["id"], "height_meters": 1.7,
             "skeleton_template": "mixamo", "include_fingers": True}
        tid = request("POST", "/v1/rigging", p)["result"]
        e["rig"] = {"id": tid, "parameters": p}
        save(e)
        d = wait("/v1/rigging", tid)
        e["rig"]["credits"] = d.get("consumed_credits")
        save(e)
        download(d["result"]["rigged_character_glb_url"], "rigged.glb")
    print(json.dumps({k: {"id": v["id"], "credits": v.get("credits")} for k, v in e.items()}))


if __name__ == "__main__":
    main()
