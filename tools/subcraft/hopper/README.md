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
