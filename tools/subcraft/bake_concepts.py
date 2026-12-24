"""Bake the two buggies (the concept cars have their own: tools/blender/concept_shading.py) using sparx1981/Subcraft's portable --bake-low renderer.
Preserves existing atlas cells; run after UV unwrap and before final palette bake.
"""
import argparse
import hashlib
import json
import os
import subprocess
import time
from pathlib import Path
import numpy as np
from PIL import Image
from bake_fleet_finish import export_batch, baked_image, hidden_window
p = argparse.ArgumentParser()
p.add_argument('subcraft', type=Path)
p.add_argument('work', type=Path)
fleet = 'scorpion,jackrabbit'.split(',')
p.add_argument('--cars', nargs='+', choices=fleet, default=fleet)
a = p.parse_args()
a.work.mkdir(parents=True, exist_ok=True)
folder = Path(__file__).resolve().parents[2] / 'assets/cars'
ids = a.cars

# Preserve existing atlas coordinates when adding new cells.
def extend(path, mode, fill):
    out = Image.new(mode, (4096, 4096), fill)
    if path.exists():
        out.paste(Image.open(path).convert(mode), (0, 0))
    return out
finish = extend(folder / 'fleet_finish.png', 'RGB', (255, 128, 128))
detail = extend(folder / 'detail_atlas.png', 'RGBA', (0, 0, 0, 0))
for start in range(0, len(ids), 4):
    batch = ids[start:start + 4]
    obj = a.work / f'batch-{start}.obj'
    export_batch([folder / (car_id + '.glb') for car_id in batch], obj)
    digest = hashlib.sha256(obj.read_bytes()).hexdigest()[:20]
    state = a.work / f'state-{digest}'
    image = baked_image(state)
    if image is None:
        proc = subprocess.Popen([str(a.subcraft.resolve()), str(obj.resolve()), '--bake-low', '--bake-size', '2048', '--disable-version-checking', '--autosave-interval', '1'], env=dict(os.environ, SUBCRAFT_DATA=str(state.resolve())), creationflags=subprocess.CREATE_NO_WINDOW, startupinfo=hidden_window())
        try:
            for t in range(180):
                time.sleep(2)
                image = baked_image(state)
                if image is not None:
                    break
                if proc.poll() is not None:
                    raise RuntimeError('Subcraft exited without baked maps')
        finally:
            proc.terminate()
            proc.wait()
    if image is None:
        raise RuntimeError('Subcraft bake timed out')
    for slot, car_id in enumerate(batch):
        cell = 36 + fleet.index(car_id)
        tile = image.crop((1024 * (slot % 2), 1024 * (slot // 2), 1024 * (slot % 2 + 1), 1024 * (slot // 2 + 1))).resize((512, 512), Image.Resampling.LANCZOS)
        tile.save(a.work / (car_id + '-subcraft-finish.png'))
        xyz = np.asarray(tile, dtype=np.float32) / 255
        ao, curv, height = (xyz[:, :, 0], xyz[:, :, 1], xyz[:, :, 2])
        rng = np.random.default_rng(cell * 73)
        grain = rng.random((512, 512)).astype(np.float32)
        wear = np.clip((curv - 0.53) * 3, 0, 1)
        dirt = np.clip((1 - height) * 0.55 + (1 - ao) * 0.5, 0, 1) * (0.55 + 0.45 * grain)
        dust = np.clip((1 - ao) * 0.7 + (1 - height) * 0.15, 0, 1)
        scratches = (grain > 0.993) * wear * 0.65
        masks = Image.fromarray(np.uint8(np.stack([wear, dirt, dust, scratches], 2).clip(0, 1) * 255), 'RGBA')
        at = (512 * (cell % 8), 512 * (cell // 8))
        finish.paste(tile, at)
        detail.paste(masks, at)
        meta_path = folder / (car_id + '.json')
        meta = json.loads(meta_path.read_text())
        meta['detail_cell'] = cell
        meta_path.write_text(json.dumps(meta, separators=(',', ':')))
        print('Subcraft baked', car_id, 'cell', cell, flush=True)
finish.save(folder / 'fleet_finish.png')
detail.save(folder / 'detail_atlas.png')
