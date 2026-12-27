class_name GrindRail
extends Path3D
## Authored centerline for the root of a grinding racer. Geometry remains separate.
## Static, unit-scale paths; the curve is baked once, not queried from world meshes.
@export_range(0.1, 3.0, 0.05) var capture_radius := 1.0
@export_range(0.0, 1.0, 0.05) var min_alignment := 0.45
@export_range(0.0, 30.0, 0.5) var min_entry_speed := 5.0
var _points := PackedVector3Array()
var _stations := PackedFloat32Array()
var _bounds := AABB()

func _ready() -> void:
	rebuild()

func rebuild() -> void:
	_points.clear()
	_stations.clear()
	if curve == null:
		return
	_points = curve.get_baked_points()
	var station := 0.0
	for i in _points.size():
		if i == 0:
			_bounds = AABB(_points[i], Vector3.ZERO)
		else:
			station += _points[i].distance_to(_points[i-1])
			_bounds = _bounds.expand(_points[i])
		_stations.append(station)

func length_m() -> float:
	return _stations[-1] if _stations.size() > 1 else 0.0

func point_at(s: float) -> Vector3:
	return to_global(curve.sample_baked(clampf(s, 0.0, length_m())))

func tangent_at(s: float) -> Vector3:
	return (point_at(s + 0.35) - point_at(s - 0.35)).normalized()

func normal_at(s: float) -> Vector3:
	return Vector3.UP.slide(tangent_at(s)).normalized()

## Swept root/skate contact: catches fast approaches even between physics ticks.
## Returns the best local contact, with legal longitudinal travel in either direction.
func capture(from: Vector3, to: Vector3, travel: Vector3) -> Dictionary:
	if length_m() <= 0.1 or travel.length() < min_entry_speed:
		return {}
	var a := to_local(from)
	var b := to_local(to)
	var box := _bounds.grow(capture_radius)
	if not box.has_point(a) and not box.has_point(b) and box.intersects_segment(a, b) == null:
		return {}
	var best := capture_radius * capture_radius
	var result := {}
	for i in _points.size() - 1:
		var p := _points[i]
		var q := _points[i+1]
		var seg := q - p
		if seg.length_squared() < 0.000001:
			continue
		var pair := Geometry3D.get_closest_points_between_segments(a, b, p, q)
		var error := pair[0].distance_squared_to(pair[1])
		# Do not attach a machine flying underneath an overhead rail.
		if error > best or pair[0].y < pair[1].y - 0.45:
			continue
		var s := _stations[i] + p.distance_to(pair[1])
		var tangent := tangent_at(s)
		var along := travel.dot(tangent)
		if absf(along) < min_entry_speed or absf(along) / travel.length() < min_alignment:
			continue
		var direction := signf(along)
		# Advance to the end of this tick, rather than rewinding to contact.
		s = clampf(s + (to - to_global(pair[0])).dot(tangent), 0.0, length_m())
		if (direction > 0.0 and s >= length_m() - 0.01) or (direction < 0.0 and s <= 0.01):
			continue
		# Reject a correction that would move farther than the capture allowance.
		if to.distance_to(point_at(s)) > capture_radius + 0.05:
			continue
		best = error
		result = {"station": s, "direction": direction, "error": error}
	return result
