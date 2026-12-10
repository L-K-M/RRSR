class_name RaceProjection
extends RefCounted
## Tilt of the ground plane for the faux-3D race view: ground is foreshortened
## vertically, and height above the ground projects along the view direction.

const TILT := deg_to_rad(32.0)
const GROUND_SCALE := Vector2(1.0, cos(TILT))
const HEIGHT_SCALE := sin(TILT)


## Change in canvas position from height, before Camera2D foreshortens the world.
static func height_offset(height: float) -> Vector2:
	return Vector2.UP * height * HEIGHT_SCALE / GROUND_SCALE.y
