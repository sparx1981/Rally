"""Move the baked car graphics into their runtime slots without changing the SubCraft UVs.

Run car_palette_probe.gd with CAR_PALETTE_OUT pointing to a scratch directory, then pass
that directory, the existing baked cars directory, and a separate output directory here.
"""

import argparse
from collections import defaultdict
from itertools import product
from pathlib import Path
import json
import struct

import numpy as np


DTYPES = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
NEIGHBOURS = list(product((-1, 0, 1), repeat=3))
PARTS = ["Shell", "Det_bf", "Det_br", "Det_ml", "Det_mr"]


def load_glb(path):
    raw = path.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    return json.loads(raw[20:20 + size]), bytearray(raw[28 + size:])


def array(doc, binary, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    dt = np.dtype(DTYPES[acc["componentType"]])
    width = COMPONENTS[acc["type"]]
    return np.ndarray((acc["count"], width), dtype=dt, buffer=binary,
                      offset=view.get("byteOffset", 0) + acc.get("byteOffset", 0),
                      strides=(view.get("byteStride", width * dt.itemsize), dt.itemsize)).copy()


def append(doc, binary, data, kind, component=5126, target=34962):
    payload = np.ascontiguousarray(data, dtype=DTYPES[component]).tobytes()
    binary.extend(bytes((-len(binary)) % 4))
    views = doc["bufferViews"]
    acc = doc["accessors"]
    index = len(acc)
    acc.append({"bufferView": len(views), "componentType": component, "count": len(data), "type": kind})
    views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(payload), "target": target})
    binary.extend(payload)
    return index


def save_glb(path, doc, binary):
    binary.extend(bytes((-len(binary)) % 4))
    doc["buffers"][0]["byteLength"] = len(binary)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * ((-len(header)) % 4)
    glb_header = struct.pack("<4sII", b"glTF", 2, 28 + len(header) + len(binary))
    with path.open("wb") as output:
        output.write(glb_header + struct.pack("<I4s", len(header), b"JSON") + header)
        output.write(struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def load_probe(path):
    data = path.read_bytes()
    shifts = np.frombuffer(data, "<f4", count=9).reshape(3, 3)
    offset = 36

    def count():
        nonlocal offset
        n = struct.unpack_from("<I", data, offset)[0]
        offset += 4
        return n

    def read_part():
        nonlocal offset
        n = count()
        result = np.frombuffer(data, "<f4", count=n * 6, offset=offset).reshape(n, 6)
        offset += n * 24
        return result

    prints = read_part()
    palettes = []
    for _ in range(4):
        parts = {name: read_part() for name in PARTS}
        for i in range(count()):
            parts[f"Flap_{i}"] = read_part()
        palettes.append(parts)
    assert offset == len(data)
    return shifts, prints, palettes


def vertex_key(p):
    return tuple(round(float(x) * 4000) for x in p)


def triangle_key(triangle):
    return tuple(sorted(vertex_key(point) for point in triangle))


def roles_for_part(palettes, shifts, part):
    base = palettes[0][part]
    samples = [p[part] for p in palettes[1:]]
    if any(len(v) != len(base) or not np.allclose(v[:, :3], base[:, :3], atol=0.0001) for v in samples):
        # Contrast roofs deliberately change colour family. Their stock finish is preserved when ambiguous.
        raise ValueError(f"geometry changed during the palette probe: {part}")
    change = np.stack([p[:, 3:] - base[:, 3:] for p in samples], axis=1)
    scales = (change * shifts).sum(axis=2) / (shifts * shifts).sum(axis=1)
    errors = np.linalg.norm(change - scales[:, :, None] * shifts, axis=2)
    scales[errors > 0.105] = 0
    best = scales.argmax(axis=1)
    strength = scales[np.arange(len(base)), best]
    result = defaultdict(list)
    for row, role, amount in zip(base, best, strength):
        if amount > 0.025:
            result[vertex_key(row[:3])].append((row, role + 1, np.clip(amount, 0, 1)))
    return result


def match_role(roles, pos, rgb):
    key = vertex_key(pos)
    choices = roles.get(key)
    if not choices:
        for x, y, z in NEIGHBOURS:
            choices = roles.get((key[0] + x, key[1] + y, key[2] + z))
            if choices:
                break
    if choices:
        raw, role, amount = min(choices, key=lambda q: np.max(np.abs(q[0][3:] - rgb)))
        if np.max(np.abs(raw[3:] - rgb)) < 0.065:
            return role, amount
    return 0, 0


def prepare_car(path, probe, output):
    doc, binary = load_glb(path)
    shifts, prints, palettes = load_probe(probe)
    print_tris = {
        triangle_key(tri) for tri in prints[:, :3].reshape(-1, 3, 3)
        if np.linalg.norm(np.cross(tri[1] - tri[0], tri[2] - tri[0])) > 2e-9
    }
    removed = recoloured = 0
    for node in doc["nodes"]:
        part = node.get("name", "")
        if "mesh" not in node or part not in palettes[0]:
            continue
        roles = roles_for_part(palettes, shifts, part)
        for primitive in doc["meshes"][node["mesh"]]["primitives"]:
            attrs = primitive["attributes"]
            xyz = array(doc, binary, attrs["POSITION"])
            colors = array(doc, binary, attrs["COLOR_0"])
            if colors.dtype.kind != "f":
                colors = colors.astype("f4") / np.iinfo(colors.dtype).max
            mask = np.array([match_role(roles, pos, rgb[:3]) for pos, rgb in zip(xyz, colors)], dtype="f4")
            recoloured += np.count_nonzero(mask[:, 0])
            attrs["TEXCOORD_1"] = append(doc, binary, mask, "VEC2")
            if part == "Shell" and print_tris:
                accessor = doc["accessors"][primitive["indices"]]
                faces = array(doc, binary, primitive["indices"]).reshape(-1, 3)
                kept = np.array([triangle_key(xyz[face]) not in print_tris for face in faces])
                if not kept.all():
                    removed += int((~kept).sum())
                    kept_indices = faces[kept].reshape(-1)
                    primitive["indices"] = append(doc, binary, kept_indices, "SCALAR",
                                                   accessor["componentType"], 34963)
        # A material used by the graphics alone is empty now, and Godot refuses a mesh with an empty part.
        mesh = doc["meshes"][node["mesh"]]
        mesh["primitives"] = [p for p in mesh["primitives"] if doc["accessors"][p["indices"]]["count"] > 0]
    if len(print_tris) and removed < len(print_tris) * 0.88:
        raise ValueError(f"{path.stem}: only {removed} of {len(print_tris)} print triangles matched")
    if recoloured < 50:
        raise ValueError(f"{path.stem}: too few paint vertices matched")
    save_glb(output / path.name, doc, binary)
    meta = json.loads(path.with_suffix(".json").read_text())
    meta["separate_livery"] = True
    (output / path.with_suffix(".json").name).write_text(json.dumps(meta, separators=(",", ":"), sort_keys=True))
    print(f"{path.stem}: {removed}/{len(print_tris)} graphics triangles, {recoloured} palette vertices")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("probe_dir", type=Path)
    cli.add_argument("baked_dir", type=Path)
    cli.add_argument("out_dir", type=Path)
    args = cli.parse_args()
    if args.baked_dir.resolve() == args.out_dir.resolve():
        cli.error("write to a separate output directory")
    args.out_dir.mkdir(parents=True, exist_ok=True)
    for glb in sorted(args.baked_dir.glob("*.glb")):
        prepare_car(glb, args.probe_dir / (glb.stem + ".bin"), args.out_dir)


if __name__ == "__main__":
    main()
