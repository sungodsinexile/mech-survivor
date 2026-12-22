@tool
class_name TrackPoint
extends Marker3D
## Ordered road control point. V1 reads position and cross-section only.
## V2 uses XZ for alignment, Y for the independent vertical profile.
@export_group("Cross-section")
@export_range(2.0, 200.0, 1.0, "or_greater") var road_width := 44.0
@export_range(-85.0, 85.0, 0.5) var bank_deg := 0.0
@export_range(0.0, 40.0, 0.5, "or_greater") var left_wall := 2.0
@export_range(0.0, 40.0, 0.5, "or_greater") var right_wall := 2.0

@export_group("V2 — outgoing horizontal segment")
## Segment to the next point. Arc angle is signed: positive rotates about +Y.
@export_enum("Auto spline", "Straight", "Circular arc", "Bezier") var segment_mode := 0
@export_range(-270.0, 270.0, 1.0) var arc_angle_deg := 90.0
## Bezier offsets from this point, in layout XZ metres (Vector2.y = world Z).
@export var outgoing_handle := Vector2(0, -30)
@export var incoming_handle := Vector2(0, 30)

@export_group("V2 — elevation")
## Automatic grade uses a monotone smooth vertical profile; custom grade is percent.
@export var custom_grade := false
@export_range(-200.0, 200.0, 1.0, "or_less", "or_greater") var grade_percent := 0.0

func v2_properties() -> Array:
	return [segment_mode, arc_angle_deg, outgoing_handle, incoming_handle, custom_grade, grade_percent]
