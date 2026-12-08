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

## Fences and walls (generated, in `stage.gd`)
These follow the road's curve and banking, so they stay generator code rather than fixed Blender pieces.
- `_stone_wall`: dry-stone with five uneven courses, stones standing proud by different amounts, shadowed joints, odd lichen
  stones, upright "cockscomb" or flat capstones (alternating by run), and a tall gate stoop with a hinge hole every ~110 m.
- `_rail_fence`: three styles picked per run: hewn split rail on mortised posts, weathered leaning pickets, woven wattle; a
  five-bar gate with diagonal brace every ~150 m.
Preview: `LOC=meadow tools/scene_probe.tscn` (writes `<loc>_fence0..2.png`, `<loc>_wall0..1.png`).
