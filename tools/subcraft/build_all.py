#!/usr/bin/env python3
"""Run build_car_detail.py for every baked car, using the car's catalogue index as its atlas slot.

    python3 tools/subcraft/build_all.py --subcraft /path/to/subcraft-mcp [--cars alder,pip]

Run it after regenerating glbs (tools/export_cars_gltf.tscn, then tools/blender/optimize_cars.py): the optimise step produces a glb
without UVs or detail_cell, and this puts them back. It is idempotent, so running it again on already processed cars is safe.
"""
import argparse, os, re, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--subcraft", default=os.environ.get("SUBCRAFT_MCP", "subcraft-mcp"))
    ap.add_argument("--cars", default="", help="comma separated ids (default: every car with a glb)")
    ap.add_argument("--work", default=None)
    a = ap.parse_args()
    catalog = open(os.path.join(ROOT, "scripts", "data", "catalog.gd")).read()
    ids = re.findall(r'C\.call\("(\w+)"', catalog)
    want = set(a.cars.split(",")) if a.cars else None
    for cell, cid in enumerate(ids):
        if (want and cid not in want) or not os.path.exists(os.path.join(ROOT, "assets", "cars", cid + ".glb")):
            continue
        cmd = [sys.executable, os.path.join(ROOT, "tools", "subcraft", "build_car_detail.py"), cid, "--cell", str(cell), "--subcraft", a.subcraft]
        if a.work:
            cmd += ["--work", os.path.join(a.work, cid)]
        print("==", cid, "cell", cell, flush=True)
        r = subprocess.run(cmd, capture_output=True, text=True)
        print(r.stdout.strip().splitlines()[-1] if r.stdout.strip() else "", flush=True)
        if r.returncode != 0:
            print("FAILED:", cid, (r.stderr or r.stdout)[-600:], flush=True)


if __name__ == "__main__":
    main()
