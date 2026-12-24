# SubCraft car detail

`build_car_detail.py` adds baked wear, mud, dust and scratch detail to one of the glb cars in `assets/cars/`.
It uses [SubCraft](https://github.com/Aalzard/subcraft) headless (`subcraft-mcp --script`), which is a free,
open-source (MIT / Apache-2.0) texture painter. It is a build-time tool only: nothing from SubCraft ships in the game.

```bash
pip install numpy pillow xatlas
cargo build --release -p subcraft-mcp        # in a SubCraft checkout
python3 tools/subcraft/build_car_detail.py alder --cell 0 --subcraft /path/to/subcraft/target/release/subcraft-mcp
```

* `--cell N` is the car's slot (0..31) in the shared 8x4 atlas `assets/cars/detail_atlas.png`. Use one slot per car.
* The script rewrites `assets/cars/<id>.glb` (adds TEXCOORD_0 to the body, detachable parts, flaps and the shared wheel mesh;
  node names, pivots and materials are untouched), adds `detail_cell` to `<id>.json` and fills the atlas cell.
* Atlas channels: **R** corner wear, **G** mud and splash (heaviest at the rear), **B** crease dust, **A** scratches.
* `CarModel._flat_mesh` keeps the UVs and tags vertices `UV2.x = 2 + cell`; `paper.gdshader` samples the atlas
  (`has_detail`). Low turns it off, Medium reads one mip down. Cars without a `detail_cell` keep the procedural grime.
* Compare with `tools/car_render.gd`: `--pbr` (the game's current look) against `--detail`, e.g.
  `--cars=alder --yaw=180 --dist=7.8 --pitch=10 --fov=62 --gloss --detail` for the Low chase camera.
* Run `python3 tools/subcraft/fix_wing_wear.py` after a bake: Corner Wear also covers a spoiler from edge to edge.
* The atlas holds data, not a see-through picture. Keep `process/fix_alpha_border=false` in `detail_atlas.png.import`, or Godot paints
  over the other three channels wherever there are no scratches (alpha 0).
* SubCraft's Edge Wear, Edge Chips, Chipped Edges, Top Dust and Ground Dirt masks saturate to almost all white on these
  card-built cars, so they are not used (see `MASKS` in the script).
