# Optimised car models

`assets/cars/<id>.glb` (+ `<id>.json`) are Blender-processed copies of the procedurally generated cars
(`CarModel.build`). Each is the car's **default Works livery with its catalogue race number** (idx + 1).

## Results

Triangles count every instance (4 wheels). File sizes are the `.glb` exported straight from Godot vs. after Blender.
| Car | Tris before | Tris after | File before | File after |
|---|---:|---:|---:|---:|
| alder | 13,742 | 9,914 | 2.74 MB | 0.38 MB |
| badger | 14,216 | 10,720 | 2.83 MB | 0.45 MB |
| celeste | 13,982 | 10,218 | 2.78 MB | 0.40 MB |
| comet | 13,846 | 10,146 | 2.76 MB | 0.40 MB |
| cormorant | 15,048 | 11,292 | 2.99 MB | 0.45 MB |
| drover | 13,842 | 10,346 | 2.76 MB | 0.42 MB |
| fennec | 13,296 | 9,608 | 2.65 MB | 0.35 MB |
| gallo | 15,170 | 11,354 | 3.02 MB | 0.46 MB |
| gazelle | 13,804 | 10,060 | 2.75 MB | 0.38 MB |
| halcyon | 15,000 | 11,108 | 2.98 MB | 0.42 MB |
| lince | 14,906 | 11,138 | 2.97 MB | 0.45 MB |
| lynx | 14,872 | 10,912 | 2.96 MB | 0.41 MB |
| marmot | 14,538 | 10,786 | 2.89 MB | 0.42 MB |
| marten | 14,318 | 10,362 | 2.85 MB | 0.38 MB |
| mirage | 14,140 | 10,260 | 2.81 MB | 0.38 MB |
| mule | 14,604 | 11,160 | 2.91 MB | 0.48 MB |
| nimbus | 15,112 | 11,364 | 3.01 MB | 0.45 MB |
| otter | 14,676 | 10,992 | 2.92 MB | 0.45 MB |
| pip | 14,422 | 10,654 | 2.87 MB | 0.40 MB |
| quadra | 14,320 | 10,552 | 2.85 MB | 0.42 MB |
| rook | 14,824 | 11,076 | 2.95 MB | 0.44 MB |
| sandhopper | 10,426 | 7,030 | 2.07 MB | 0.26 MB |
| scarab | 13,050 | 9,350 | 2.60 MB | 0.35 MB |
| stiletto | 14,172 | 10,276 | 2.82 MB | 0.37 MB |
| strega | 14,250 | 10,498 | 2.84 MB | 0.40 MB |
| summit | 13,878 | 10,006 | 2.76 MB | 0.38 MB |
| tempest | 14,988 | 11,288 | 2.98 MB | 0.46 MB |
| ventura | 14,436 | 10,468 | 2.88 MB | 0.37 MB |
| verbena | 13,872 | 10,188 | 2.76 MB | 0.39 MB |
| vortex | 14,296 | 10,336 | 2.85 MB | 0.39 MB |
| wraith | 14,108 | 10,132 | 2.81 MB | 0.37 MB |
| **Total (31 cars)** | **440,154** | **323,594** | **87.6 MB** | **12.5 MB** |

Overall: triangles **-26%**, disk size **-86%**.

What changed, and what did not:
* **Disk / download size** drops ~86%: vertices are shared (the Godot export is an unindexed triangle soup), tangents and
  the constant UV2 mask are dropped, and the four wheel copies become one shared mesh.
* **Triangles** drop ~26%: zero-area faces removed (about 5% of the body) and the wheel mesh decimated to 65% (tyre lugs and
  hub spokes keep their silhouette; compare `tools/car_render.tscn` with and without `--procedural`).
* **Runtime vertex memory** of the body barely changes (~5%). The game's damage code edits body meshes as plain,
  unindexed triangle lists, so the loader re-expands the glb to that layout. The saving is on disk, not in RAM.
* The body is *not* otherwise decimated: it is 5k triangles of printed detail (stripes, numbers, grille bars) carried as
  vertex colours, and collapsing/dissolving faces would smear that paint.

## Materials

Faces are sorted by their painted colour into named PBR materials: `Paint` (rough 0.42, metal 0.1), `Trim` (0.7),
`Metal` (0.32 / 0.9), `Lamp` (emissive; vertex alpha 0 marks a lit lens), `Rubber` (0.92), `Glass` (alpha-blended).
Albedo stays in the **vertex colour** (material base colour is white), so per-car paint is unchanged. The sort is a heuristic
on hue/value, not hand-assigned.

**In the game:** the paper shader ignores glTF materials, so the loader tags every vertex with its material class in `UV2.y`
(`CarModel.MATERIAL_CLASS`: Paint 0.1, Trim 0.2, Metal 0.3, Lamp 0.4, Rubber 0.5; the generator's cars stay at 0 = unchanged) and
`shaders/paper.gdshader` fakes each class in emission, like the existing clear coat: lacquer sun glint on paint, satin trim,
polished-mirror metal (hubs, cages, grille bars), glossy lamp lenses, dead-matte rubber. `pbr_amount` (default 1) scales the effect;
it applies on the exterior car material (`rim > 0.5`) only, so cockpit, props and terrain are untouched.
Review renders: `tools/car_render.tscn -- --gloss` (adds the rim light and clear coat the stage sets for cars), with and without `--procedural`.

## Node layout (kept from the generator)

`<id>` > `Body` > `Shell` (> `Glazing`), `Det_bf|br|ml|mr` (bumpers / mirrors that tear off); `Steer_0..3` > `Spin_n` > `Wheel_n`
with pivots at the wheel centres. The sidecar `<id>.json` carries length/width/wheel radius, camera/lamp/exhaust points,
headlamp beam mounts and tail-lamp rects. `include_filter` in `export_presets.cfg` ships the json files.

## Loading in Godot

`CarModel.build()` first calls `build_from_glb()`: if `res://assets/cars/<id>.glb` and `.json` exist **and** the request matches
the baked car (same body/accent/stripe colours, paint style, gold wheels, race number) it assembles the same model dictionary
from the glb; otherwise it falls back to the generator. So other liveries, grid numbers and ghosts still use the generator.
Set `CarModel.use_glb = false` to force the generator (`tools/car_render.tscn -- --procedural`).
`tools/car_glb_check.tscn` verifies every car against the generator (structure, wheel pivots, lamps, UV2/colour layout).

## Regenerating

```bash
godot --headless --path . res://tools/export_cars_gltf.tscn -- --cars=0,1,2,...,30 --out=/tmp/cars_raw
python3 tools/blender/optimize_cars.py /tmp/cars_raw assets/cars        # needs `pip install bpy`
# or: blender -b -P tools/blender/optimize_cars.py -- /tmp/cars_raw assets/cars
godot --headless --import --path .
godot --headless --path . res://tools/car_glb_check.tscn
```
`--wheel-ratio=0.65` sets the wheel decimation. Re-run this whenever `car_model.gd`, `coachwork.gd` or the catalogue change,
otherwise the baked cars go stale (the loader will keep using them while the colours/number match).
