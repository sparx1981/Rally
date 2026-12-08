# Optimised car models

`assets/cars/<id>.glb` (+ `<id>.json`) are Blender-processed copies of the procedurally generated cars
(`CarModel.build`). Each is the car's **default Works livery with its catalogue race number** (idx + 1).

## Results

Triangles count every instance (4 wheels). File sizes are the `.glb` exported straight from Godot vs. after Blender.
| Car | Tris before | Tris after | File before | File after (incl. LOD) |
|---|---:|---:|---:|---:|
| alder | 13,838 | 10,010 | 2.75 MB | 0.56 MB |
| badger | 14,312 | 10,816 | 2.85 MB | 0.68 MB |
| celeste | 14,078 | 10,314 | 2.80 MB | 0.59 MB |
| comet | 13,942 | 10,242 | 2.78 MB | 0.59 MB |
| cormorant | 15,144 | 11,388 | 3.01 MB | 0.68 MB |
| drover | 13,938 | 10,442 | 2.78 MB | 0.64 MB |
| fennec | 13,392 | 9,704 | 2.67 MB | 0.52 MB |
| gallo | 15,266 | 11,450 | 3.04 MB | 0.69 MB |
| gazelle | 13,900 | 10,156 | 2.77 MB | 0.57 MB |
| halcyon | 15,096 | 11,204 | 3.00 MB | 0.63 MB |
| lince | 15,002 | 11,234 | 2.99 MB | 0.67 MB |
| lynx | 14,968 | 11,008 | 2.98 MB | 0.61 MB |
| marmot | 14,634 | 10,882 | 2.91 MB | 0.63 MB |
| marten | 14,414 | 10,458 | 2.87 MB | 0.57 MB |
| mirage | 14,236 | 10,356 | 2.83 MB | 0.57 MB |
| mule | 14,700 | 11,256 | 2.93 MB | 0.72 MB |
| nimbus | 15,208 | 11,460 | 3.03 MB | 0.67 MB |
| otter | 14,772 | 11,088 | 2.94 MB | 0.66 MB |
| pip | 14,518 | 10,750 | 2.89 MB | 0.59 MB |
| quadra | 14,416 | 10,648 | 2.87 MB | 0.62 MB |
| rook | 14,920 | 11,172 | 2.97 MB | 0.66 MB |
| sandhopper | 10,426 | 7,030 | 2.07 MB | 0.39 MB |
| scarab | 13,146 | 9,446 | 2.62 MB | 0.52 MB |
| stiletto | 14,268 | 10,372 | 2.84 MB | 0.56 MB |
| strega | 14,346 | 10,594 | 2.86 MB | 0.61 MB |
| summit | 13,974 | 10,102 | 2.78 MB | 0.57 MB |
| tempest | 15,084 | 11,384 | 3.00 MB | 0.69 MB |
| ventura | 14,532 | 10,564 | 2.90 MB | 0.55 MB |
| verbena | 13,968 | 10,284 | 2.78 MB | 0.59 MB |
| vortex | 14,392 | 10,432 | 2.86 MB | 0.58 MB |
| wraith | 14,204 | 10,228 | 2.83 MB | 0.56 MB |
| **Total (31 cars)** | **443,034** | **326,474** | **88.2 MB** | **18.8 MB** |

Overall: triangles **-26%**, disk size **-79%** (the 'before' glb already includes the generator additions below; the original, un-enhanced export was 440,154 tris / 87.6 MB).

What changed, and what did not:
* **Disk / download size** drops ~79%: vertices are shared (the Godot export is an unindexed triangle soup), tangents and
  the constant UV2 mask are dropped, and the four wheel copies become one shared mesh.
* **Triangles** drop ~26%: zero-area faces removed (about 5% of the body) and the wheel mesh decimated to 65% (tyre lugs and
  hub spokes keep their silhouette; compare `tools/car_render.tscn` with and without `--procedural`).
* **Runtime vertex memory** of the body barely changes (~5%). The game's damage code edits body meshes as plain,
  unindexed triangle lists, so the loader re-expands the glb to that layout. The saving is on disk, not in RAM.
* The body is *not* otherwise decimated: it is 5k triangles of printed detail (stripes, numbers, grille bars) carried as
  vertex colours, and collapsing/dissolving faces would smear that paint.

## Generator additions

`CarModel.build` now also adds an exhaust tailpipe, orange tow loops front and rear, and a short roof aerial to every non-buggy car.
Wheel-arch lips and a fuel cap were tried and dropped: the box arches hide them.
`shaders/paper.gdshader` has a new `car_grime` uniform (default 0.5): road dust and mud sprayed up from the sills, thicker towards the rear,
skipping dark tyres and trim. It applies to every car, baked or generated. Set `car_grime` to 0 for clean cars.

## Level of detail

Each baked glb also carries `Shell_LOD1` (body decimated to 40%) and `Wheel_LOD1_n` (wheels at 30%). `CarModel.build_from_glb` hides the
full meshes and shows these beyond `CarModel.LOD_DISTANCE` (40 m) using Godot's visibility ranges. The damage code only edits the full
body, which is fine because dents are not visible at that range. The file-size figure above includes these LODs; the triangle counts do not.
Only baked cars get LODs; cars built by the generator (other liveries, grid numbers) are always full detail. Preview with
`tools/car_render.tscn -- --dist=60`.

## Materials

Faces are sorted by their painted colour into named PBR materials: `Paint` (rough 0.42, metal 0.1), `Trim` (0.7),
`Metal` (0.32 / 0.9; neutral or cool greys on the body, any grey on wheels, so cream roll cages and trim stay painted), `Lamp` (emissive; vertex alpha 0 marks a lit lens), `Rubber` (0.92), `Glass` (alpha-blended).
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
