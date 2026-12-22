@tool
class_name TrackPoint
extends Marker3D
## Ordered road centre control point. All dimensions are metres.
@export_range(18.0, 160.0, 1.0) var road_width := 44.0
@export_range(-15.0, 15.0, 0.5) var bank_deg := 0.0
@export_range(0.0, 40.0, 0.5) var left_wall := 2.0
@export_range(0.0, 40.0, 0.5) var right_wall := 2.0
