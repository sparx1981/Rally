# Optimised car models

`assets/cars/<id>.glb` (+ `<id>.json`) are Blender-processed copies of the procedurally generated cars
(`CarModel.build`). They store shared coachwork and a palette mask. Godot applies the selected livery and race number at spawn.

## Results

Triangles count every instance (4 wheels). File sizes are the `.glb` exported straight from Godot vs. after Blender.
| Car | Tris before | Tris after | File before | File after (incl. LOD) |
|---|---:|---:|---:|---:|
| alder | 15,266 | 11,182 | 3.04 MB | 0.67 MB |
| badger | 15,908 | 12,156 | 3.17 MB | 0.80 MB |
| celeste | 15,530 | 11,510 | 3.09 MB | 0.71 MB |
| comet | 15,538 | 11,582 | 3.09 MB | 0.72 MB |
| cormorant | 16,596 | 12,584 | 3.30 MB | 0.80 MB |
| drover | 15,534 | 11,782 | 3.09 MB | 0.77 MB |
| fennec | 15,508 | 11,212 | 3.09 MB | 0.66 MB |
| gallo | 16,718 | 12,646 | 3.33 MB | 0.81 MB |
| gazelle | 15,352 | 11,352 | 3.06 MB | 0.69 MB |
| halcyon | 16,524 | 12,376 | 3.29 MB | 0.74 MB |
| lince | 16,454 | 12,430 | 3.27 MB | 0.79 MB |
| lynx | 16,420 | 12,204 | 3.27 MB | 0.72 MB |
| marmot | 16,278 | 12,270 | 3.24 MB | 0.76 MB |
| marten | 16,530 | 11,966 | 3.29 MB | 0.72 MB |
| mirage | 15,664 | 11,528 | 3.12 MB | 0.69 MB |
| mule | 16,104 | 12,404 | 3.21 MB | 0.83 MB |
| nimbus | 16,660 | 12,656 | 3.32 MB | 0.78 MB |
| otter | 16,176 | 12,236 | 3.22 MB | 0.78 MB |
| pip | 15,898 | 11,874 | 3.17 MB | 0.70 MB |
| quadra | 15,844 | 11,820 | 3.15 MB | 0.74 MB |
| rook | 16,372 | 12,368 | 3.26 MB | 0.78 MB |
| sandhopper | 10,426 | 7,030 | 2.07 MB | 0.39 MB |
| scarab | 14,790 | 10,834 | 2.95 MB | 0.65 MB |
| stiletto | 15,696 | 11,544 | 3.12 MB | 0.66 MB |
| strega | 15,798 | 11,790 | 3.14 MB | 0.73 MB |
| summit | 15,402 | 11,274 | 3.07 MB | 0.68 MB |
| tempest | 16,536 | 12,580 | 3.29 MB | 0.80 MB |
| ventura | 16,128 | 11,904 | 3.21 MB | 0.67 MB |
| verbena | 15,564 | 11,624 | 3.10 MB | 0.71 MB |
| vortex | 16,556 | 11,988 | 3.30 MB | 0.73 MB |
| wraith | 16,320 | 11,736 | 3.25 MB | 0.70 MB |
| **Total (31 cars)** | **490,090** | **364,442** | **97.6 MB** | **22.4 MB** |

Overall: triangles **-26%**, disk size **-77%** (the 'before' glb already includes the generator additions below; the original, un-enhanced export was 440,154 tris / 87.6 MB).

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

`CarModel.build` / `Coachwork` now also add (non-buggy cars):
* an exhaust tailpipe, orange tow loops front and rear (centred under the lamps, clear of them) and a short roof aerial;
* **lamps:** black bezels, projector cups and a lit daytime strip on blade/taper/split headlamps, a chrome ring on round ones, an amber
  indicator in its own seat at each front corner; tail lamps get a bezel, a white reversing lamp, an LED row and a round fog lamp;
* **interior** (what shows through the windows): door cards with pulls and speaker slots, a raised centre tunnel with gear lever and
  handbrake, ribbed floor mats, pedals, an instrument hood, a fire extinguisher and a parcel shelf, so the cabin no longer reads as one flat slab;
* **wing flaps:** every rear wing, roof spoiler and boot spoiler (22 of the 31 cars) is a fixed main plane plus a separate rear flap behind
  a real slot, joined by hinge brackets. Each flap is its own mesh (`Flap_n`, pivot on the hinge line, listed in the model's `"flaps"`). `Car`
  tips them up to ~31 degrees under braking and lets them lie slightly flat at speed. Baked glbs carry the flaps too (the json has a `flaps` count).
  Preview with `tools/car_render.tscn -- --brake`.

Wheel-arch lips and a fuel cap were tried and dropped: the box arches hide them.
`shaders/paper.gdshader` has a new `car_grime` uniform (default 0.5): road dust and mud sprayed up from the sills, thicker towards the rear,
skipping dark tyres and trim. It applies to every car, baked or generated. Set `car_grime` to 0 for clean cars.

## Level of detail

The player keeps the full-detail shell and wheels at all chase-camera distances. Rivals switch to lighter meshes beyond
`CarModel.LOD_DISTANCE` (40 m). The runtime builds the distant shell from the fitted livery and retains the silhouette and lit lamp faces.
Rivals use the baked wheel LODs. Disable with `CarModel.lod_enabled = false`.
Preview with `tools/car_render.tscn -- --dist=60` (add `--nolod` to compare).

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

`CarModel.build()` uses the baked geometry for every livery and grid number when the sidecar declares `separate_livery`.
The GLB's TEXCOORD_1 stores the paint slot and its response to a palette change. The loader recolours those vertices and adds the
door, bonnet, roof and rear number graphics from `CarModel.livery_mesh()`. TEXCOORD_0 retains the SubCraft texture coordinates.
Legacy GLBs still use the original matching rules. The generator handles missing assets.
Set `CarModel.use_glb = false` to force the generator (`tools/car_render.tscn -- --procedural`).
`tools/car_glb_check.tscn` verifies every car against the generator (structure, wheel pivots, lamps, UV2/colour layout).

## Regenerating

```bash
godot --headless --path . res://tools/export_cars_gltf.tscn -- --cars="$(seq -s, 0 30)" --out=/tmp/cars_raw
python3 tools/blender/optimize_cars.py /tmp/cars_raw assets/cars        # needs `pip install bpy`
# or: blender -b -P tools/blender/optimize_cars.py -- /tmp/cars_raw assets/cars
# Restore the SubCraft UVs and atlas as described below, then prepare the paint slots in a staging directory.
CAR_PALETTE_OUT=/tmp/car_palette_probes godot --headless --path . --script res://tools/subcraft/car_palette_probe.gd
python3 tools/subcraft/bake_car_palettes.py /tmp/car_palette_probes assets/cars /tmp/cars_palette
cp /tmp/cars_palette/*.glb /tmp/cars_palette/*.json assets/cars/
godot --headless --import --path .
godot --headless --path . res://tools/car_glb_check.tscn
```
`--wheel-ratio=0.65` sets wheel decimation. Re-run the bake when the source coachwork geometry changes.


## Rear end for the chase camera

The chase cameras see the back of the car far more than any other view, so `Coachwork.rear_pack` gives it more to look at. Styles listed in
`CarModel.REAR_VARIANT` get a **detachable rear bumper** (dark bar, a pale lip in the car's accent colour, red reflector strips; "touring" is a
full bar with buffer ends, "wide" a shallower valance for the low, wide-bodied cars), a dark under-tray and a badge above the plate. The
bumper goes in the `br` detachable mesh, so it tears off in a crash like the others. Cars that already have a chrome bumper (classic, mini,
escort, suv, truck, beetle, patrol) and the buggy are left alone.

## SubCraft detail (wear, mud, dust, scratches)

`tools/subcraft/` bakes per-car masks with [SubCraft](https://github.com/Aalzard/subcraft) and packs them into one shared atlas,
`assets/cars/detail_atlas.png` (8 x 4 cells of 512 px, one per catalogue index; R corner wear, G mud and splash heaviest at the rear, B crease dust,
A scratches). See `tools/subcraft/README.md`. Cars whose json has a `detail_cell` get UVs (TEXCOORD_0) on the body, detachable parts, flaps and the
shared wheel mesh; `paper.gdshader` applies the masks over the vertex-colour paint (off on Low, one mip down on Medium).
The masks also affect roughness and reflection on supported presets. Marten adds dedicated ambient occlusion, curvature and vertical-position
maps in `marten_finish.png`. Re-bake them if Marten's UVs change. Wet roads and clay sectors use the packed normal, cavity and height
channels in `assets/textures/subcraft_clay.png`.

**After regenerating a glb** (export, then `optimize_cars.py`), run `python3 tools/subcraft/build_all.py --subcraft <subcraft-mcp>` (or
`build_car_detail.py <id> --cell <n>`): the optimise step drops UVs and `detail_cell`, and this puts them back. Then run
`tools/subcraft/fix_wing_wear.py`, which keeps the wear on spoilers to their edges. `tools/blender/flip_slabs.py --check` tells whether any
wing was baked with its bare card side up. `optimize_cars.py` also runs with
`pip install bpy` (tested with 5.3.1).

## The five concept cars

`scripts/car/concept_bodies.gd` builds each one separately (Apex, Halo, Aurelia, Relay, Wedge); its `LAYOUT` table says where the exhaust, lamps,
plate, number and breakable wing sit, and the rest of the game reads them from there. Paper Racers uses the same file. After changing one:

```bash
godot --headless --path . res://tools/export_cars_gltf.tscn -- --cars=31,32,33,34,35 --out=/tmp/raw
python3 tools/blender/optimize_cars.py /tmp/raw /tmp/opt
python3 tools/blender/concept_shading.py /tmp/opt /tmp/shaded     # corner shade and mud height (a ramp in the atlases, not a picture)
CAR_PALETTE_OUT=/tmp/probe godot --headless --path . --script res://tools/subcraft/car_palette_probe.gd
python3 tools/subcraft/bake_car_palettes.py /tmp/probe /tmp/shaded /tmp/done && cp /tmp/done/*.glb /tmp/done/*.json assets/cars/
```
`tools/subcraft/bake_concepts.py` is now only for the two buggies.

Their paint is in `scripts/car/concept_liveries.gd`, three designs per car (`Catalog.livery_name` gives the names). A design is a list of
straight-edged shapes pushed through the car from above or from the side. `CarModel._flat_mesh` cuts the body-coloured triangles along them, so
the baked shading, wear and dirt stay as they are and changing a design needs no new bake. The copy for beyond 40 m is made from the uncut body, or
the slivers along the edges would go missing, and small panels there take one colour. Paper Racers has the same file.

## Glass

`shaders/vehicle_glass.gdshader` is shared by every car: a deeper tint, a sun glint streak that keeps panes readable at chase-camera size, and printed
demister lines on rear-facing panes (`demister` uniform, 0 hides them).

## Lamps and windows close to

Photo mode and the car choice page put real lenses over the lamps and paper-cut reflections in the windows (`scripts/car/showcase.gd`,
`shaders/lamp_glass.gdshader`, `shaders/showcase_glass.gdshader`). A race never loads them. Where each lamp is comes from `assets/cars/lenses.json`,
written by `tools/blender/find_lamps.py`: run it again after baking a car whose lamps have moved. Lamps that have been hit keep the plain look, and
the glow round each lamp draws in so that it does not hide the glass.
