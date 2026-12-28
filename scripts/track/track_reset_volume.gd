@tool
class_name TrackResetVolume
extends Marker3D
## Non-solid, oriented box. Crossing it resets a racer, including while airborne or grinding.
@export var size := Vector3(40.0, 10.0, 40.0)
