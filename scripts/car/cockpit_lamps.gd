class_name CockpitLamps
extends RefCounted
## The player's own lamps as seen from the driver's seat. The phone works each light out for every dot of every piece it
## touches, and a piece of road is 120 m long, so lamps that cannot be told apart, or cannot be seen, still cost a great deal.
## From the seat the car therefore has one headlight beam in place of its two to eight lamps. Its other lamps (cabin, tail,
## under-car, brake, reverse, discs) light the car and leave out the road. The ones behind are not switched off: the
## dashboard faces them, and it would go dark without them.

const ALL_LAYERS := 0xFFFFF
const NEAR_WEIGHT := 0.9   # the short shadow-casting lamp reaches only the near road: count less of its light in a long beam

var beam: SpotLight3D


## Sorts the car's meshes, so a lamp can be told to light the car or to leave the inside of it out. The bonnet (`nose`) stays
## on both layers: the beam still shines on it, as the lamps mounted above it did.
static func sort_layers(body: Node3D, cockpit: Node3D, nose: Node) -> void:
	for g: Node in body.find_children("*", "GeometryInstance3D", true, false):
		var mesh := g as GeometryInstance3D
		if mesh != nose and cockpit.is_ancestor_of(mesh):
			mesh.layers = RenderLayers.CABIN_LAYER
		else:
			mesh.layers |= RenderLayers.CABIN_LAYER
	for l: Node in cockpit.find_children("*", "Light3D", true, false):
		(l as Light3D).light_cull_mask = RenderLayers.CABIN_LAYER


static func inside_only(lamp: Variant, seated: bool) -> void:
	if lamp is OmniLight3D:
		(lamp as OmniLight3D).light_cull_mask = RenderLayers.CABIN_LAYER if seated else ALL_LAYERS


## Adds up the headlamps that have just been lit into one beam from the middle of where their light comes from, and puts
## them out. Call it straight after their own levels have been set.
func gather(lamps: Array, parent: Node3D) -> void:
	var energy := 0.0
	var from := Vector3.ZERO
	var angle := 0.0
	var longest: SpotLight3D
	for node: Variant in lamps:
		var lamp := node as Light3D
		var spot := lamp as SpotLight3D
		if spot == null:
			inside_only(lamp, true)
			continue
		if spot.visible:
			var share := spot.light_energy * (NEAR_WEIGHT if spot.has_meta("near_lamp") else 1.0)
			energy += share
			from += spot.position * share
			angle = maxf(angle, spot.spot_angle)
			if longest == null or spot.spot_range > longest.spot_range:
				longest = spot
		lamp.visible = false
	if energy <= 0.0:
		off()
		return
	if beam == null:
		beam = SpotLight3D.new()
		beam.rotation = Vector3(-0.085, PI, 0.0)
		beam.light_cull_mask = ALL_LAYERS & ~RenderLayers.CABIN_LAYER
		parent.add_child(beam)
	beam.visible = true
	beam.light_color = longest.light_color
	beam.light_energy = energy
	beam.position = from / energy
	beam.spot_range = longest.spot_range
	beam.spot_angle = angle
	beam.spot_angle_attenuation = longest.spot_angle_attenuation
	beam.spot_attenuation = longest.spot_attenuation


func off() -> void:
	if beam != null:
		beam.visible = false
