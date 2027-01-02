@tool
class_name GrindRail
extends Path3D
## Authored centerline for the root of a grinding racer. Geometry remains separate.
## Static, unit-scale paths; the curve is baked once, not queried from world meshes.
## Optional generated visual beam follows the editable Curve3D in editor and runtime.
@export_range(0.1, 3.0, 0.05) var capture_radius := 1.0
@export_range(0.0, 1.0, 0.05) var min_alignment := 0.45
@export_range(0.0, 30.0, 0.5) var min_entry_speed := 5.0
@export_group("Curve shape")
## Off: use the authored Curve3D, including its manual Bezier handles.
## On: generate a separate smooth spline through the original control points.
@export var auto_smooth := false:
	set(value):
		auto_smooth = value
		_queue_rebuild()
## Handle length relative to the neighboring chord lengths. Lower values
## round the corner in less space; higher values make broader transitions.
@export_range(0.1, 1.0, 0.05) var smooth_strength := 1.0:
	set(value):
		smooth_strength = value
		_queue_rebuild()
@export_group("Beam preview")
@export var generate_beam := false:
	set(value):
		generate_beam = value
		_queue_rebuild()
@export_range(0.25, 3.0, 0.05) var beam_width := 0.85:
	set(value):
		beam_width = value
		_queue_rebuild()
@export_range(0.15, 3.0, 0.05) var beam_depth := 0.55:
	set(value):
		beam_depth = value
		_queue_rebuild()
@export var beam_color := Color(0.92, 0.40, 0.10):
	set(value):
		beam_color = value
		_queue_rebuild()
var _beam: MeshInstance3D
var _rebuild_pending := false
var _travel_curve: Curve3D
var _points := PackedVector3Array()
var _stations := PackedFloat32Array()
var _bounds := AABB()

func _ready() -> void:
	curve_changed.connect(_queue_rebuild)
	rebuild()

func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_pending:
		return
	_rebuild_pending = true
	rebuild.call_deferred()

func rebuild() -> void:
	_rebuild_pending = false
	_points.clear()
	_stations.clear()
	_bounds = AABB()
	_travel_curve = _smoothed_curve(curve) if auto_smooth and curve != null else curve
	if _travel_curve == null:
		_rebuild_beam()
		update_configuration_warnings()
		return
	_points = _travel_curve.get_baked_points()
	var station := 0.0
	for i in _points.size():
		if i == 0:
			_bounds = AABB(_points[i], Vector3.ZERO)
		else:
			station += _points[i].distance_to(_points[i-1])
			_bounds = _bounds.expand(_points[i])
		_stations.append(station)
	_rebuild_beam()
	update_configuration_warnings()

## Build C1-direction-continuous Bezier handles at the authored knots.
## Preserve the original curve, points and manual handles for editing/undo
## and shared instances. Clamp the handle lengths to the tighter adjoining
## chord so uneven spacing cannot create very large overshoots.
func _smoothed_curve(source: Curve3D) -> Curve3D:
	var result := Curve3D.new()
	result.bake_interval = minf(source.bake_interval, 0.5)
	var knots := PackedVector3Array()
	for i in source.point_count:
		var p := source.get_point_position(i)
		if knots.is_empty() or knots[-1].distance_squared_to(p) > 0.000001:
			knots.append(p)
	for i in knots.size():
		var p := knots[i]
		var before := p - knots[i-1] if i > 0 else Vector3.ZERO
		var after := knots[i+1] - p if i < knots.size()-1 else Vector3.ZERO
		var a := before.length()
		var b := after.length()
		var tangent := after.normalized() if a <= 0.0 else before.normalized()
		if a > 0.0 and b > 0.0:
			# Chord-direction weighted bisector: shorter chords have more
			# influence, avoiding large overshoots at irregularly spaced knots.
			tangent = (before.normalized()*sqrt(b) + after.normalized()*sqrt(a)).normalized()
		var handle := (minf(a,b) if a > 0.0 and b > 0.0 else maxf(a,b)) * smooth_strength / 3.0
		# Coincident points are ignored in the generated path only.
		# A true hairpin/reversal has no useful through-tangent.
		if a > 0.0 and b > 0.0 and before.normalized().dot(after.normalized()) < -0.98:
			handle = 0.0
		result.add_point(p, -tangent*handle if a > 0.0 else Vector3.ZERO, tangent*handle if b > 0.0 else Vector3.ZERO)
	return result

## Scale changes arc distance and the capture radius, so fail visibly instead of
## letting a scaled instance appear driveable with incorrect physics.
func usable() -> bool:
	if not is_inside_tree() or length_m() <= 0.1:
		return false
	var b := global_basis
	if not b.is_equal_approx(b.orthonormalized()) or b.determinant() <= 0.0:
		return false
	for i in _points.size() - 1:
		var tangent := (b * (_points[i + 1] - _points[i])).normalized()
		if absf(tangent.y) > 0.98:
			return false
	return true

func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if curve == null or curve.point_count < 2:
		warnings.append("Add a Curve3D with at least two distinct points.")
	elif is_inside_tree() and not usable():
		warnings.append("Rail must have a nonzero length, unit scale and nonvertical travel. Edit curve points instead of scaling.")
	return warnings

## No owner: preview geometry is regenerated from the saved Curve3D, never
## serialized as extra child nodes. Like the lab, the beam is visual support;
## separately authored obstacles and supports remain solid.
func _rebuild_beam() -> void:
	if is_instance_valid(_beam):
		remove_child(_beam)
		_beam.queue_free()
		_beam = null
	if not generate_beam or length_m() <= 0.1:
		return
	var step_count := clampi(ceili(length_m() / (0.75 if auto_smooth else 1.5)), 1, 4096)
	var sections: Array[PackedVector3Array] = []
	# Build three strips (top flange, web, bottom flange) along the actual curve.
	var profiles := [
		Vector4(beam_width * 0.5, -0.06, -0.06 - beam_depth * 0.20, 0),
		Vector4(beam_width * 0.19, -0.06 - beam_depth * 0.20, -0.06 - beam_depth * 0.80, 0),
		Vector4(beam_width * 0.5, -0.06 - beam_depth * 0.80, -0.06 - beam_depth, 0)
	]
	var mesh := ArrayMesh.new()
	for j in profiles.size():
		sections.clear()
		var profile: Vector4 = profiles[j]
		for i in range(step_count + 1):
			var s := length_m() * float(i) / step_count
			var at := _travel_curve.sample_baked(s)
			var tangent := (_travel_curve.sample_baked(minf(s + 0.35, length_m())) - _travel_curve.sample_baked(maxf(s - 0.35, 0.0))).normalized()
			var side := tangent.cross(Vector3.UP).normalized()
			if side.is_zero_approx(): side = Vector3.RIGHT
			var up := side.cross(tangent).normalized()
			sections.append(PackedVector3Array([
				at - side * profile.x + up * profile.y,
				at + side * profile.x + up * profile.y,
				at + side * profile.x + up * profile.z,
				at - side * profile.x + up * profile.z
			]))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		for i in step_count:
			for edge in 4:
				var other := (edge + 1) % 4
				_quad(st, sections[i][edge], sections[i+1][edge], sections[i+1][other], sections[i][other])
		_quad(st, sections[0][0], sections[0][1], sections[0][2], sections[0][3])
		_quad(st, sections[-1][3], sections[-1][2], sections[-1][1], sections[-1][0])
		st.generate_normals()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = beam_color if j == 0 else Color(0.30, 0.32, 0.35)
		mat.metallic = 0.4
		mat.roughness = 0.65
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(mat)
		st.commit(mesh)
	_beam = MeshInstance3D.new()
	_beam.name = "_GeneratedBeam"
	_beam.mesh = mesh
	add_child(_beam)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)

func length_m() -> float:
	return _stations[-1] if _stations.size() > 1 else 0.0

func point_at(s: float) -> Vector3:
	return to_global(_travel_curve.sample_baked(clampf(s, 0.0, length_m())))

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
		if error > best or to_global(pair[0]).y < to_global(pair[1]).y - 0.45:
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
