# Level assets (Blender-built props)

`tools/blender/make_props.py` builds trackside props and exports them to `assets/props/<name>.glb`
(`pip install bpy`, then `python3 tools/blender/make_props.py [--only=floodlight,grandstand]`).
Author in Godot coordinates (y up, front = -z); colour is vertex colour, alpha 0 = lit lamp pane.

`PropLib` (`scripts/world/prop_lib.gd`) loads a glb as one unindexed surface and places it with the game's paper
material. It is optional: each caller keeps its paper-box builder as a fallback.

| Prop | Used by | Status |
|---|---|---|
| control_tower | `RxProps._control_tower` (adds balcony, side windows, plant room, dish) | wired |
| floodlight | `RxProps._floodlights` (X-braced lattice, 21-lens lamp bank with visors, footing) | wired |
| grandstand | `RxProps._bleachers` (6 tiers, seats, spectators, aisles, roof, bunting) | wired |
| tyre_stack_red / _white | exported, not yet wired (knockable tyres are still generated) | pending |
| farmhouse, windmill, church, chalet, cottage, adobe, silo, terrace (2 colourways each) | `Pieces.glb_building`, scenery kinds in `catalog.gd` | wired |
| truss_bay_0 / _1 | `Stage._long_bridge` (truss kind): riveted red Pratt panel per bay, stretched to the bay length | wired |
| guardrail | still the generated W-beam (it must follow the road's curve and banking, which a fixed module can't) | not converted |

Building types by location: meadow farmhouse + windmill; moor cottage + church; cliffs cottage + windmill; autumn farmhouse + church;
pinewood chalet; alpine chalet; lakes chalet + cottage; harbour terrace; canyon and gorge adobe. New kinds default to weight 0.3 in
chapters that don't name them (`Scenery._weighted_kinds`). Preview in situ: `LOC=harbour tools/scene_probe.tscn`.

Previews: `tools/prop_render.tscn -- --props=grandstand`; in situ: `tools/scene_probe.tscn`.

## Fences and walls (generated, in `stage_barriers.gd`)
These follow the road's curve and banking, so they stay generator code rather than fixed Blender pieces.
- `_stone_wall`: dry-stone with five uneven courses, stones standing proud by different amounts, shadowed joints, odd lichen
  stones, upright "cockscomb" or flat capstones (alternating by run), and a tall gate stoop with a hinge hole every ~110 m.
- `_rail_fence`: three styles picked per run: hewn split rail on mortised posts, weathered leaning pickets, woven wattle; a
  five-bar gate with diagonal brace every ~150 m.
Preview: `LOC=meadow tools/scene_probe.tscn` (writes `<loc>_fence0..2.png`, `<loc>_wall0..1.png`).

## Hay bales and fence styles (update)
- `hay_bale_0..3` (`make_props.py`): rounded bales with ~1,300 hair-like straw blades, strap or wire ties; 2 = stacked pair,
  3 = small pyramid. `Pieces.bale` picks one at random and falls back to the old box bale if the glb is missing.
- Fences now have five styles (`StageBarriers._rail_fence`): 0 split rail, 1 pickets, 2 woven wattle, 3 round-log rails (with an
  occasional loose diagonal log), 4 cartoon nailed planks (nail heads, one broken board now and then).

## Plants, hedges and extra buildings (tools/blender/make_flora.py)

Built by `make_props.py` (it imports `make_flora.py`). Plants are crossed cut-out cards like the procedural ones and are mixed in
as extra variants of the existing kinds through `Pieces.GLB_POOL` (tree: oak, willow, poplar, cypress, olive, palm in two shapes; bush: gorse;
flowers: lavender, sunflower; bulrush: reeds; fern: bracken; cactus: saguaro, barrel, agave, prickly pear; tuft: scrub; rock:
boulders). Harbour, cliffs, canyon and gorge use only the glb trees (`Pieces.GLB_ONLY`). `hedge_seg` is a 3 m hedge piece used by
the `hedge` barrier kind (`Stage._make_barriers`). New buildings (inn, watchtower, stone_barn, dutch_barn, water_tower,
lighthouse, market_stall, granary, two colourways each) are in `Pieces.BUILDINGS`; tall ones are limited like windmills.

## Parked vehicles (tools/blender/make_vehicles.py)

Tractors (vintage and modern), a tractor with tipping trailer, a vintage flatbed lorry and three vans (yellow high-roof, white panel,
rusty wreck), two colourways each, no real badges. They are scenery kinds (`tractor`, `trailer_rig`, `lorry`, `van`, `van_wreck`,
see `Pieces.VEHICLES`) listed only in the location catalogue entries where they belong: farm stages get tractors and lorries,
harbour gets vans and a lorry, canyon/gorge/cliffs get wrecks, rallycross circuits get none in the scenery (two team vans stand in
the paddock instead). Placement keeps them rare (none within 300 m of another) and parked along the road.
