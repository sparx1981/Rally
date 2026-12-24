class_name RenderLayers
extends RefCounted
## Render layer bits the world uses to sort things for cameras (see CLAUDE.md, phone performance rules). Ordinary cameras see bits 1 to 20.

const CABIN_LAYER := 1 << 15   # the player's car, so a lamp can light it or leave out the inside of it (CockpitLamps)
const SMALL_LAYER := 1 << 17   # small props, weather particles and pools
const SUN_LAYER := 1 << 18     # the shadow-casting sun
