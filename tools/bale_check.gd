extends Node
## Builds a handful of Pieces.bale results and prints which are the Blender meshes.
func _ready() -> void:
	var pal := {}
	for i in 8:
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + i
		var o := Pieces.bale(pal, rng)
		print("BALE ", i, " tris=", (o["mesh"] as Mesh).get_faces().size() / 3, " h=", o["h"])
	get_tree().quit()
