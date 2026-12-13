# Sandhopper surface sources

Run in the Rally root on Windows with Blender 5.2, SubCraft portable 0.8.1,
Python 3.12 with numpy, pillow and scipy, and Godot 4.4.1. Save hand edits
under a different name before rebuilding. The finish script replaces all four
generated projects and runtime images. Keep GLBs and textures together, as
each tier has a unique UV layout.

~~~powershell
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' -b --python-exit-code 1 -P tools/blender/sandhopper.py
py -3.12 tools/subcraft/hopper_bake.py ../SubCraftPortable/SubCraft-0.8.1-windows-x64/SubCraft.exe
py -3.12 tools/subcraft/hopper_finish.py
& ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --headless --editor --path . --import
& ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --rendering-method gl_compatibility --fixed-fps 30 --resolution 1600x900 --path . res://tools/pilot_baseline.tscn -- --shot=../previews/pilot.png --stage=115 --car=18 --camera=4 --at=68 --preset=ultra --weather=0 --tod=0
~~~

Blender writes a named OBJ and triangle data for each two-mesh runtime GLB.
SubCraft bakes its own OBJ mesh maps in a private data directory. Its saved
project supplies the object order and source maps. The finish tool uses the
SubCraft project schema to write five object-scoped paint layers with linear
base colour, roughness, metal and tangent normal rasters. The original mesh
maps stay embedded. Open the .subcraft files in SubCraft to paint further.
Wear and dust are baked into the paint. Change their procedural strengths in
hopper_finish.py. The script generates runtime textures from the same arrays
and does not read back manual painting.

Low and Medium have 1024 source maps. High and Ultra have 2048 source maps.
Inspect base, roughness, normal, parts, wear and dust PNGs in each tier folder.
The paper shader uses colour RGB in sRGB and linear roughness A. Low uses 512,
others 1024. High and Ultra add a 1024 linear map with normal XY in RG, metal
mask B and AO A. Normal depth is 0.55 and 0.90 respectively. Metal controls
a grazing highlight in the paper lighting model. Curvature and vertical position
are source-only. All runtime textures have filled gutters and mipmaps. Keep
the import sidecars so alpha remains data. The .gdignore excludes this
directory from the game.

## Shared fleet cockpit parts

The Sandhopper retains its own kit. The other cars select components from
hopper_fleet_{tier}.glb by dashboard, steering wheel profile and cabin style.
Static parts are combined at assembly. The steering mesh stays on the animated
pivot. Rebuild all tiers together. Back up manual project edits first.

~~~powershell
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' -b --python-exit-code 1 -P tools/blender/sandhopper.py -- --fleet
py -3.12 tools/subcraft/hopper_bake.py ../SubCraftPortable/SubCraft-0.8.1-windows-x64/SubCraft.exe --fleet
py -3.12 tools/subcraft/hopper_finish.py --fleet
& ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --headless --editor --path . --import
$env:FLEET_OUT=(Resolve-Path ..).Path+'/fleet_checks'
$env:FLEET_QUICK='0'
$env:FLEET_TALL='0'
& ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --rendering-method gl_compatibility --fixed-fps 30 --resolution 1280x720 --path . res://tools/fleet_cockpits.tscn -- --shot=../previews/fleet.png --car=18 --camera=4 --weather=0 --preset=ultra --view=race --time=0.4 --stage=115 --at=68 --tod=0
~~~

Use a new output folder per lighting condition. For night use --tod=2.
For the stadium tunnel use --stage=114 --at=83. FLEET_QUICK=1 selects
Ultra straight only. FLEET_TALL=1 selects Badger, Mule and Drover.
Pose 0 is 70 degrees. Poses -1, 1 and 2 are left, right and straight
at 58 degrees on Ultra. CHECK rows give car, tier, visible cockpit
triangles, mesh surfaces and distinct materials. These are geometry counts,
not measured draw calls. The frozen race HUD belongs to the host car.
Use live races for telemetry, shifting, transitions and performance checks.

Runtime colour and roughness share RGBA at 512 square on Low and 1024
otherwise. High and Ultra also use a 1024 detail texture containing tangent
normal XY, metallic and ambient occlusion. Editable projects are fleet_*.subcraft.

## Sandhopper exterior

From Rally root, rebuild geometry first and keep each tier with its own UVs.
Save changes to generated projects under another name before running this.

~~~powershell
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' -b --python-exit-code 1 -P tools/blender/sandhopper.py -- --exterior
py -3.12 tools/subcraft/hopper_bake.py ../SubCraftPortable/SubCraft-0.8.1-windows-x64/SubCraft.exe --exterior
py -3.12 tools/subcraft/hopper_finish.py --exterior
& ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --headless --editor --path . --import
$env:OUT=(Resolve-Path ..).Path+'/sand_review'
& ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --rendering-method gl_compatibility --path . res://tools/car_render.tscn -- --cars=sandhopper --yaw=145 --detail --gloss --grime=1 --number=1 --tier=ultra
~~~

The existing shell keeps its atlas. Chassis and WheelTrim use a shared
exterior texture set per tier. The disconnected wheel trim sits 3 m higher
in painter space to prevent mutual occlusion. SubCraft supplies the baked
mesh maps. Python builds object-scoped paint layers and padded exports.
Wear, dust and scratches are baked into the surface layers. Mud responds
to runtime grime and soil. Inspect generated masks under exterior_<tier>/.

Colour RGBA stores sRGB colour and linear roughness. Detail RGBA stores
normal XY, mud coverage and AO for High and Ultra. UV2.y encodes material
class in tenths. The paper shader uses this for simulated metallic highlights
and livery colour. Low and Medium use simpler dirt shading. Runtime sizes
are 512, 1024, 1024 and 2048 from Low to Ultra.

### Exterior validation

Use the Godot 4.4.1 compatibility renderer. Run from the project root.
The checks use the test driver at the Race of Champions Stadium, then move
to fixed tunnel and gravel stations. The two frozen lamp states and heavy
mud value are deliberately injected. The earlier gravel dust is simulated.
Only the new chassis and wheel trim are toggled in the COST lines. The
underlying car and lettering stay visible. Each line measures wall-clock
milliseconds per rendered frame over 60 frames after 12 warmup frames
and reports the final frame draw count. This is a desktop comparison,
not an Android frame-time estimate.

~~~powershell
$env:HOPPER_OUT=(Resolve-Path ..).Path+'/exterior_validation'
foreach ($tod in 0,2) {
    foreach ($tier in 'low','medium','high','ultra') {
        $env:HOPPER_TIER=$tier
        & ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --rendering-method gl_compatibility --resolution 1280x720 --path . res://tools/hopper_checks.tscn -- --shot=../previews/check.png --stage=114 --car=18 --at=20 --camera=4 --weather=0 --tod=$tod
        if ($LASTEXITCODE -ne 0) { throw "Failed $tier $tod" }
    }
}
~~~

## Fleet exterior follow-up

The 37 remaining body shells reuse their original liveries and moving pivots.
FleetChassis combines body fittings into a static batch and instances wheel
trim under the four spin pivots. The Sandhopper uses its separate pilot kit.
Keep the fleet exterior and cockpit (--fleet) builds separate.

Run from the game root with the local tool layout below.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' -b --python-exit-code 1 -P tools/blender/sandhopper.py -- --fleet-exterior
py -3.12 tools/subcraft/hopper_bake.py ../SubCraftPortable/SubCraft-0.8.1-windows-x64/SubCraft.exe --fleet-exterior
py -3.12 tools/subcraft/hopper_finish.py --fleet-exterior
& ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --headless --editor --path . --import
New-Item -ItemType Directory -Force ../previews
$env:FLEET_OUT=(Resolve-Path ../previews).Path+'/fleet_exterior'
foreach ($tier in @('ultra','low','medium','high')){
$env:FLEET_TIER=$tier
& ../godot-bin/Godot_v4.4.1-stable_win64_console.exe --rendering-method gl_compatibility --resolution 1280x720 --path . res://tools/fleet_exterior_checks.tscn -- --shot=../previews/check.png --stage=114 --car=18 --at=20 --camera=1 --weather=0 --tod=0 *> "../previews/fext_$tier.log"
}
```

The fixture freezes the race and substitutes each catalog car. It checks
kit and wheel visibility, material selection, brake lamps, dirt and applicable
fan animation. FLEET rows count added kit triangles only. Look for FAILURES 0
in each log. For live runs use FLEET_CAR with hopper_checks.tscn.
Colour and roughness share one atlas at 512, 1024, 1024 and 2048 pixels
respectively. High and Ultra also sample normal XY, mud and AO in RGBA.
