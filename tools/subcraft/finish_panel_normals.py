"""Blend shallow facet normals across adjoining body panels and wheel shoulders.

Run with an input directory of baked GLBs and a separate output directory. Only
NORMAL accessor bytes change. UV seams, paint slots, pivots and topology survive.
"""
import argparse
from collections import defaultdict
from pathlib import Path
import struct

import numpy as np
from bake_car_palettes import array, load_glb


def finish(source, target):
    doc, binary = load_glb(source)
    handled = set()
    changed = 0
    for node in doc["nodes"]:
        name = node.get("name", "")
        if not (name == "Shell" or name.startswith(("Det_", "Wheel_"))):
            continue
        mesh = node.get("mesh")
        if mesh is None or mesh in handled:
            continue
        handled.add(mesh)
        for prim in doc["meshes"][mesh]["primitives"]:
            material = doc["materials"][prim["material"]]["name"]
            if material not in {"Paint", "Metal", "Rubber"}:
                continue
            attrs = prim["attributes"]
            positions = array(doc, binary, attrs["POSITION"])
            normals = array(doc, binary, attrs["NORMAL"])
            faces = array(doc, binary, prim["indices"]).reshape(-1, 3)
            # UV chart boundaries duplicate corners. Join only along shared geometric edges.
            keys = np.unique(np.rint(positions * 100000).astype(int), axis=0, return_inverse=True)[1].ravel()
            adjacent = defaultdict(set)
            for a, b, c in faces:
                for left, right in ((a,b), (b,c), (c,a)):
                    adjacent[keys[left], keys[right]].add(left)
                    adjacent[keys[right], keys[left]].add(right)
            neighbours = defaultdict(set)
            for group in adjacent.values():
                if len(group) > 1:
                    for vertex in group:
                        neighbours[vertex].update(group)
            out = normals.copy()
            for vertex, candidates in neighbours.items():
                seam = normals[list(candidates)]
                aligned = seam[seam @ normals[vertex] > 0.866]
                if len(aligned) > 1:
                    average = np.unique(aligned.round(5), axis=0).mean(axis=0)
                    out[vertex] = average / np.linalg.norm(average)
            changed += int(np.sum(np.linalg.norm(out - normals, axis=1) > 0.01))
            acc = doc["accessors"][attrs["NORMAL"]]
            view = doc["bufferViews"][acc["bufferView"]]
            dest = np.ndarray(out.shape, dtype="<f4", buffer=binary,
                              offset=view.get("byteOffset",0)+acc.get("byteOffset",0),
                              strides=(view.get("byteStride",12),4))
            dest[:] = out
    data = bytearray(source.read_bytes())
    offset = 28 + struct.unpack_from("<I", data, 12)[0]
    data[offset:] = binary
    target.write_bytes(data)
    return changed


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.input.resolve() == args.output.resolve():
        parser.error("Choose a separate output directory")
    args.output.mkdir(parents=True, exist_ok=True)
    for source in sorted(args.input.glob("*.glb")):
        print(source.stem, finish(source, args.output / source.name), flush=True)
