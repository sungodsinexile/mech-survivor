@tool
class_name TrackBlocker
extends Marker3D
## Position is bottom centre. Rotate with the native gizmo; use Size, not Scale.
@export_enum("Box", "Cylinder") var shape := 0
## Width, height and depth in metres.
@export var size := Vector3(4, 3, 4)
