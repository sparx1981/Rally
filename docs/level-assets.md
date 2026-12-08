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
| guardrail, truss bridge, building types | | pending |

Previews: `tools/prop_render.tscn -- --props=grandstand`; in situ: `tools/scene_probe.tscn`.
