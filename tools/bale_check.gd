extends Node
## Prints triangle counts of building meshes and their trimmed far forms.
func _ready() -> void:
	var pal: Dictionary = Catalog.stages()[0]["pal"]
	for k in ["house", "barn", "cabin", "farmhouse", "windmill", "church", "chalet", "cottage", "silo", "terrace"]:
		var o := Pieces.make(k, pal, 123, 0, "meadow")
		var far: Mesh = Pieces.far_mesh(k, pal, o)
		print("LOD ", k, " near=", (o["mesh"] as Mesh).get_faces().size() / 3, " far=", far.get_faces().size() / 3)
	get_tree().quit()
