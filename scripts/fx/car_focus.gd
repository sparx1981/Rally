class_name CarFocus
extends RefCounted
## Finds the part of the screen the player's car fills, so the miniature-lens blur can leave the car alone.


## Centre (x, y) and half size (z, w) as fractions of the screen; zero size when there is no car to keep sharp.
static func window(cam: Camera3D, car: Car, screen: Vector2) -> Vector4:
	if cam == null or car == null or screen.x <= 0.0 or screen.y <= 0.0 or cam.is_position_behind(car.global_position):
		return Vector4.ZERO
	var half := Vector3(car.half_wid, 0.0, car.half_len)
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for k in 8:
		var corner := Vector3(half.x if k & 1 else -half.x, 1.45 if k & 2 else 0.0, half.z if k & 4 else -half.z)
		var spot := car.global_transform * corner
		if cam.is_position_behind(spot):
			return Vector4.ZERO
		var at := cam.unproject_position(spot) / screen
		low = low.min(at)
		high = high.max(at)
	var middle := (low + high) * 0.5
	var size := (high - low) * 0.5
	return Vector4(middle.x, middle.y, size.x, size.y)
