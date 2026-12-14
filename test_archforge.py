"""Headless Arch Forge MOSS Turbo run against a running pod.

Usage:
  python test_archforge.py --url https://POD_ID-8188.proxy.runpod.net
  optional: --image input.png --prompt "..." --seed 42

Without --image it uses the test image start.sh downloaded into the pod's
input folder (archforge-test-input.png). Posts
workflows/api/archforge_moss_turbo_api.json to ComfyUI /prompt, waits, and
downloads the result next to this script.
"""
import argparse
import json
import os
import time
import urllib.parse
import urllib.request
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))


def post_json(url, payload):
    req = urllib.request.Request(url, data=json.dumps(payload).encode(),
                                 headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read())


def upload(base, path):
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        blob = f.read()
    name = os.path.basename(path)
    head = (
        "--" + boundary + "\r\n"
        + 'Content-Disposition: form-data; name="image"; filename="' + name + '"\r\n'
        + "Content-Type: application/octet-stream\r\n\r\n"
    ).encode()
    body = head + blob + ("\r\n--" + boundary + "--\r\n").encode()
    req = urllib.request.Request(
        base + "/upload/image", data=body,
        headers={"Content-Type": "multipart/form-data; boundary=" + boundary})
    return json.loads(urllib.request.urlopen(req).read())["name"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True, help="ComfyUI base URL of the pod")
    ap.add_argument("--image", default=None,
                    help="input image to upload (default: pod's test image)")
    ap.add_argument("--prompt", default=None)
    ap.add_argument("--seed", type=int, default=None)
    args = ap.parse_args()
    base = args.url.rstrip("/")

    with open(os.path.join(HERE, "workflows", "api",
                           "archforge_moss_turbo_api.json")) as f:
        wf = json.load(f)

    if args.image:
        wf["3"]["inputs"]["image"] = upload(base, args.image)
    if args.prompt:
        wf["1"]["inputs"]["positive_prompt"] = args.prompt
    if args.seed is not None:
        wf["1"]["inputs"]["seed"] = args.seed

    prompt_id = post_json(base + "/prompt", {"prompt": wf})["prompt_id"]
    print("queued:", prompt_id)
    while True:
        time.sleep(5)
        with urllib.request.urlopen(base + "/history/" + prompt_id) as r:
            hist = json.loads(r.read())
        if prompt_id in hist:
            entry = hist[prompt_id]
            if entry.get("status", {}).get("status_str") == "error":
                raise SystemExit(f"workflow error: {entry['status']}")
            outputs = entry["outputs"]["2"]["images"]
            break
    for img in outputs:
        q = urllib.parse.urlencode(
            {"filename": img["filename"], "subfolder": img.get("subfolder", ""),
             "type": img.get("type", "output")})
        out = os.path.join(HERE, "result_" + img["filename"])
        with urllib.request.urlopen(base + "/view?" + q) as r, open(out, "wb") as f:
            f.write(r.read())
        print("saved:", out)


if __name__ == "__main__":
    main()
