@tool
class_name TrackEdit
extends RefCounted
## The editing operations behind the Track Lab dock. Each one reads a layout and returns a
## Change: a list of what to set, add and remove. Nothing here touches the scene, so the dock can
## make every edit undoable and tests can run them without the editor.

## What one edit does. If `problem` is set the edit is not possible, and it says why.
class Change:
	var title := ""
	var problem := ""
	var values: Array = []                 # [node, property, new value]
	var added: Array[Node3D] = []
	var added_at: Array[int] = []          # child index for each added node, -1 = at the end
	var removed: Array[Node3D] = []
	var select: Array[Node] = []           # what should be selected afterwards

	func _init(change_title := "") -> void:
		title = change_title

	func set_value(node: Object, property: String, value: Variant) -> void:
		for entry in values:
			if entry[0] == node and entry[1] == property:
				entry[2] = value
				return
		values.append([node, property, value])

	func add(node: Node3D, child_index := -1) -> void:
		added.append(node)
		added_at.append(child_index)

	## Apply without undo. For tests and for building new tracks.
	func apply_to(layout: Node) -> void:
		for entry in values: entry[0].set(entry[1], entry[2])
		for node in removed: layout.remove_child(node)
		for i in added.size():
			layout.add_child(added[i], true)
			added[i].owner = layout
			if added_at[i] >= 0: layout.move_child(added[i], added_at[i])


## Sizes for the pieces below, in metres and degrees.
class PieceSize:
	var length := 150.0
	var radius := 90.0
	var angle_deg := 60.0
	var climb := 0.0          # height gained over the whole piece, negative goes down
	var hill_height := 6.0   # for Hill and Rollers
	var gap_width := 40.0
	var gap_drop := 5.0       # how much lower the landing is than the lip
	var ramp_deg := 8.0       # slope at the lip, 0 = level

const PIECES := ["Straight", "Left turn", "Right turn", "S-bend", "Hill", "Rollers", "Gap", "Open ground"]
const GAP_PIECE := 6
const OPEN_PIECE := 7
const RAMP_LENGTH := 60.0
const LANDING_LENGTH := 150.0
const MIN_POINTS_CIRCUIT := 3
const MIN_POINTS_OPEN := 2


static func fail(reason: String) -> Change:
	var change := Change.new()
	change.problem = reason
	return change


static func points_of(layout: Node) -> Array[TrackPoint]:
	var points: Array[TrackPoint] = []
	for child in layout.get_children():
		if child is TrackPoint: points.append(child)
	return points


# ------------------------------------------------------------------ directions

## Flat direction of the road as it leaves (or, at an open end, reaches) a point.
static func heading_at(points: Array[TrackPoint], i: int, closed: bool) -> Vector3:
	if closed or i < points.size() - 1: return heading_leaving(points, i, closed)
	return heading_arriving(points, i, closed)


static func heading_leaving(points: Array[TrackPoint], i: int, closed: bool) -> Vector3:
	return _direction(points, i, 0.0, closed)


static func heading_arriving(points: Array[TrackPoint], i: int, closed: bool) -> Vector3:
	return _direction(points, posmod(i - 1, points.size()), 1.0, closed)


static func _direction(points: Array[TrackPoint], segment: int, t: float, closed: bool) -> Vector3:
	var near := clampf(t, 0.001, 0.999)
	var step := TrackPathV2.horizontal(points, segment, near + 0.001, closed) - TrackPathV2.horizontal(points, segment, near - 0.001, closed)
	return step.normalized() if step.length_squared() > 1e-12 else Vector3.FORWARD


## Where an arc ends: position offset from its start. Positive angles turn left.
static func arc_offset(heading: Vector3, radius: float, angle_deg: float) -> Vector3:
	var angle := deg_to_rad(angle_deg)
	return heading.rotated(Vector3.UP, angle * 0.5) * 2.0 * radius * sin(absf(angle) * 0.5)


## Radius of the exact arc leaving a point.
static func arc_radius(from: TrackPoint, to: TrackPoint) -> float:
	var half := absf(deg_to_rad(from.arc_angle_deg)) * 0.5
	return TrackPathV2.flat(to.position - from.position).length() / maxf(0.0001, 2.0 * sin(half))


# ------------------------------------------------------------------ building ahead

## Adds a ready-made piece after a road point, lined up with the road before it. At the end of
## the road it extends it. In the middle, everything further along moves to make room.
static func add_piece(layout: TrackLayout, after: TrackPoint, piece: int, size: PieceSize) -> Change:
	if layout.closed_circuit:
		return fail("Pieces make the road longer, so they would break the loop. Use “Add a point after” instead, or set Track type to A to B, add pieces, then close the loop.")
	var points := points_of(layout)
	var i := points.find(after)
	if i < 0: return fail("Pick a road point first.")
	if piece in [1, 2, 3] and (size.angle_deg < 1.0 or size.angle_deg > 270.0 or size.radius < 2.0):
		return fail("A turn needs a radius of at least 2 m and an angle from 1° to 270°.")
	if after.segment_mode == TrackPoint.SHAPE_GAP and i < points.size() - 1: return fail("There is no road after this point, only a gap. Pick the landing point instead.")
	if piece == GAP_PIECE and size.gap_width < 2.0: return fail("Make the gap at least 2 m wide.")
	if piece in [0, 4, 5, OPEN_PIECE] and size.length < 5.0: return fail("Make the piece at least 5 m long.")
	var change := Change.new("Add " + PIECES[piece].to_lower())
	var heading := heading_at(points, i, false)
	var steps := _piece_steps(piece, size)
	var position := after.position
	var turned := 0.0
	var is_last := i == points.size() - 1
	var previous: TrackPoint = after
	var child_index := after.get_index() + 1
	for step in steps:
		var angle: float = step.angle
		var offset: Vector3 = arc_offset(heading, step.radius, angle) if angle != 0.0 else heading * step.length
		position += offset + Vector3.UP * step.climb
		heading = heading.rotated(Vector3.UP, deg_to_rad(angle))
		turned += angle
		var point := _copy_of(after)
		point.position = position
		# The new point takes over the road that used to leave the selected one.
		_set_shape(change, previous, after, TrackPoint.SHAPE_ARC if angle != 0.0 else step.get("shape", TrackPoint.SHAPE_STRAIGHT), angle)
		if step.has("slope"):
			point.custom_grade = true
			point.grade_percent = step.slope
		# A piece is road, except Open ground. The stretch it pushes along keeps what it was.
		_set_on(change, previous, after, after, "open_ground", piece == OPEN_PIECE)
		change.add(point, child_index)
		child_index += 1
		previous = point
	if not is_last: previous.open_ground = after.open_ground
	if is_last:
		previous.segment_mode = TrackPoint.SHAPE_SMOOTH
	else:
		previous.segment_mode = after.segment_mode
		previous.arc_angle_deg = after.arc_angle_deg
		previous.outgoing_handle = turn_handle(after.outgoing_handle, turned)
		_carry_rest(change, layout, points, i, after.position, position, turned)
	change.select = [previous]
	return change


static func _piece_steps(piece: int, size: PieceSize) -> Array:
	var turn := func(sign_of_turn: float, climb: float) -> Dictionary:
		return {"length": 0.0, "radius": size.radius, "angle": size.angle_deg * sign_of_turn, "climb": climb}
	var run := func(length: float, climb: float) -> Dictionary:
		return {"length": length, "radius": 0.0, "angle": 0.0, "climb": climb}
	match piece:
		1: return [turn.call(1.0, size.climb)]
		2: return [turn.call(-1.0, size.climb)]
		3: return [turn.call(1.0, size.climb * 0.5), turn.call(-1.0, size.climb * 0.5)]
		4: return [run.call(size.length * 0.5, size.climb * 0.5 + size.hill_height), run.call(size.length * 0.5, size.climb * 0.5 - size.hill_height)]
		5:
			var steps := []
			for bump in 3:
				for direction in [1.0, -1.0]:
					steps.append(run.call(size.length / 6.0, size.climb / 6.0 + size.hill_height * direction))
			return steps
		GAP_PIECE:
			# Level road curves up to the ramp angle at the lip. The landing starts out sloping down,
			# more the further you fall, and levels off again.
			var ramp := tan(deg_to_rad(size.ramp_deg))
			var landing := clampf(size.gap_drop, 0.0, 25.0) * 0.01
			return [
				{"length": RAMP_LENGTH, "radius": 0.0, "angle": 0.0, "climb": ramp * RAMP_LENGTH * 0.5, "slope": ramp * 100.0},
				{"length": size.gap_width, "radius": 0.0, "angle": 0.0, "climb": -size.gap_drop, "slope": -landing * 100.0, "shape": TrackPoint.SHAPE_GAP},
				run.call(LANDING_LENGTH, -landing * LANDING_LENGTH * 0.5)]
	return [run.call(size.length, size.climb)]


static func _set_shape(change: Change, point: TrackPoint, existing: TrackPoint, shape: int, angle: float) -> void:
	if point == existing:
		change.set_value(point, "segment_mode", shape)
		if shape == TrackPoint.SHAPE_ARC: change.set_value(point, "arc_angle_deg", angle)
	else:
		point.segment_mode = shape
		if shape == TrackPoint.SHAPE_ARC: point.arc_angle_deg = angle


static func turn_handle(handle: Vector2, angle_deg: float) -> Vector2:
	var turned := Vector3(handle.x, 0, handle.y).rotated(Vector3.UP, deg_to_rad(angle_deg))
	return Vector2(turned.x, turned.z)


## Moves and turns everything after points[i] as one block, so the road keeps its shape:
## road points, obstacles, gates and scenery that sit nearest to the road further along.
static func _carry_rest(change: Change, layout: TrackLayout, points: Array[TrackPoint], i: int, old_pivot: Vector3, new_pivot: Vector3, angle_deg: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(angle_deg))
	for k in range(i + 1, points.size()):
		var point := points[k]
		change.set_value(point, "position", new_pivot + turn * (point.position - old_pivot))
		change.set_value(point, "outgoing_handle", turn_handle(point.outgoing_handle, angle_deg))
		change.set_value(point, "incoming_handle", turn_handle(point.incoming_handle, angle_deg))
	var geometry := TrackGeometry.new()
	geometry.compile(layout)
	var first_sample := geometry.sample_at_point(i)
	if geometry.right.size() != geometry.n or first_sample < 0: return
	var pivot_s := geometry.distances[first_sample]
	for child in layout.get_children():
		if child is TrackPoint or not child is Node3D or child == layout._preview or child is FreeformTerrain: continue
		if geometry.nearest(child.position) <= pivot_s: continue
		var moved: Transform3D = Transform3D(turn, new_pivot) * Transform3D(Basis.IDENTITY, -old_pivot) * child.transform
		change.set_value(child, "transform", moved)


static func _copy_of(source: TrackPoint) -> TrackPoint:
	var point := TrackPoint.new()
	point.name = "RoadPoint"
	point.road_width = source.road_width
	point.road_surface = source.road_surface
	point.road_color = source.road_color
	point.bank_deg = source.bank_deg
	point.left_wall = source.left_wall
	point.right_wall = source.right_wall
	return point


## Keep the original end of each scatter recipe when its source interval is divided.
## Placements are still baked until the designer explicitly rebuilds the layers.
static func _extend_scatter(change: Change, layout: TrackLayout, points: Array[TrackPoint], index: int, added: int) -> void:
	for child in layout.get_children():
		if not child.has_method("build_scatter"): continue
		var recipe: Dictionary = child.recipe
		var first := points.find(layout.get_node_or_null(NodePath(recipe.point)))
		if first < 0: continue
		var delta := posmod(index-first,points.size()) if layout.closed_circuit else index-first
		var effective := mini(recipe.segments,points.size() if layout.closed_circuit else points.size()-1-first)
		if delta < 0 or delta >= effective: continue
		var revised := recipe.duplicate()
		revised.segments = effective + added
		change.set_value(child,"recipe",revised)


## Adds a point at a clicked spot. Past the end of an open road the new stretch is a true arc that
## continues the way the road was heading, so clicking along never makes a kink. Between two
## points, the road bends through the spot instead.
static func add_point_at(layout: TrackLayout, after: TrackPoint, position: Vector3, open := false) -> Change:
	var points := points_of(layout)
	var i := points.find(after)
	if i < 0: return fail("Pick a road point first.")
	var chord := TrackPathV2.flat(position - after.position)
	if chord.length() < 5.0: return fail("Click further away from the last point.")
	var change := Change.new("Draw road")
	var point := _copy_of(after)
	point.position = position
	change.add(point, after.get_index() + 1)
	change.select = [point]
	if open != after.is_open() and not (layout.closed_circuit or i < points.size() - 1): change.set_value(after, "open_ground", open)
	if layout.closed_circuit or i < points.size() - 1:
		_extend_scatter(change,layout,points,i,1)
		point.open_ground = after.open_ground
		_bend_through(change, layout, after)
		return change
	var angle := rad_to_deg(heading_at(points, i, false).signed_angle_to(chord.normalized(), Vector3.UP)) * 2.0
	if absf(angle) > 240.0: return fail("That is behind the end of the road. Click further ahead and work round in steps.")
	_set_shape(change, after, after, TrackPoint.SHAPE_STRAIGHT if absf(angle) < 1.0 else TrackPoint.SHAPE_ARC, angle)
	return change


## Runs one smooth line from a point, through the points a change adds after it, to the next one,
## meeting the road at both ends without a kink. A road made of automatic curves stays automatic.
static func _bend_through(change: Change, layout: TrackLayout, from: TrackPoint) -> void:
	var points := points_of(layout)
	var closed := layout.closed_circuit
	var i := points.find(from)
	var k := (i + 1) % points.size()
	var to := points[k]
	var before_is_automatic := (not closed and i == 0) or points[posmod(i - 1, points.size())].segment_mode == TrackPoint.SHAPE_SMOOTH
	var after_is_automatic := (not closed and k == points.size() - 1) or to.segment_mode == TrackPoint.SHAPE_SMOOTH
	if from.segment_mode == TrackPoint.SHAPE_SMOOTH and before_is_automatic and after_is_automatic:
		for node in change.added: node.set("segment_mode", TrackPoint.SHAPE_SMOOTH)
		return
	var route: Array[TrackPoint] = [from]
	for node in change.added: route.append(node)
	route.append(to)
	for index in route.size():
		var point := route[index]
		var direction: Vector3
		if index == 0: direction = heading_arriving(points, i, closed) if closed or i > 0 else heading_leaving(points, i, closed)
		elif index == route.size() - 1: direction = heading_at(points, k, closed)
		else: direction = TrackPathV2.flat(route[index + 1].position - route[index - 1].position).normalized()
		var flat_direction := Vector2(direction.x, direction.z)
		if index < route.size() - 1:
			var reach := TrackPathV2.flat(route[index + 1].position - point.position).length() / 3.0
			_set_on(change, point, from, to, "segment_mode", TrackPoint.SHAPE_HANDLES)
			_set_on(change, point, from, to, "outgoing_handle", flat_direction * reach)
		if index > 0:
			var reach := TrackPathV2.flat(route[index - 1].position - point.position).length() / 3.0
			_set_on(change, point, from, to, "incoming_handle", -flat_direction * reach)


static func _set_on(change: Change, point: TrackPoint, from: TrackPoint, to: TrackPoint, property: String, value: Variant) -> void:
	if point == from or point == to: change.set_value(point, property, value)
	else: point.set(property, value)


# ------------------------------------------------------------------ changing the road between points

## Splits the road between a point and the next at the given fractions (0 to 1), keeping its shape.
static func split(layout: TrackLayout, from: TrackPoint, fractions: Array = [0.5]) -> Change:
	var points := points_of(layout)
	var i := points.find(from)
	var closed := layout.closed_circuit
	if i < 0: return fail("Pick a road point first.")
	if not closed and i == points.size() - 1: return fail("This is the last point, so there is no road after it to split. Use “Build road” to extend it.")
	if from.segment_mode == TrackPoint.SHAPE_GAP: return fail("This stretch is a gap. Give it another shape before adding points.")
	var to := points[(i + 1) % points.size()]
	var change := Change.new("Add road point")
	_extend_scatter(change,layout,points,i,fractions.size())
	var start := TrackPathV2.flat(from.position)
	var finish := TrackPathV2.flat(to.position)
	var geometry := TrackGeometry.new()
	geometry.compile(layout)
	var controls := [start, start + Vector3(from.outgoing_handle.x, 0, from.outgoing_handle.y), finish + Vector3(to.incoming_handle.x, 0, to.incoming_handle.y), finish]
	var previous := from
	var done := 0.0
	var child_index := from.get_index() + 1
	for fraction: float in fractions:
		var point := _copy_of(from)
		var spot := TrackPathV2.horizontal(points, i, fraction, closed)
		var blend := fraction * fraction * (3.0 - 2.0 * fraction)
		point.position = Vector3(spot.x, _height_near(geometry, i, spot, lerpf(from.position.y, to.position.y, blend)), spot.z)
		for property in ["road_width", "bank_deg", "left_wall", "right_wall"]:
			point.set(property, lerpf(from.get(property), to.get(property), blend))
		point.segment_mode = from.segment_mode
		point.open_ground = from.open_ground
		if from.segment_mode == TrackPoint.SHAPE_ARC:
			_set_shape(change, previous, from, TrackPoint.SHAPE_ARC, from.arc_angle_deg * (fraction - done))
			point.arc_angle_deg = from.arc_angle_deg * (1.0 - fraction)
		elif from.segment_mode == TrackPoint.SHAPE_HANDLES:
			# De Casteljau: the two halves trace exactly the original curve.
			var t := (fraction - done) / (1.0 - done)
			var ab: Vector3 = controls[0].lerp(controls[1], t)
			var bc: Vector3 = controls[1].lerp(controls[2], t)
			var cd: Vector3 = controls[2].lerp(controls[3], t)
			var abc := ab.lerp(bc, t)
			var bcd := bc.lerp(cd, t)
			var middle := abc.lerp(bcd, t)
			var out := _flat_offset(ab, controls[0])
			if previous == from: change.set_value(from, "outgoing_handle", out)
			else: previous.outgoing_handle = out
			point.incoming_handle = _flat_offset(abc, middle)
			point.outgoing_handle = _flat_offset(bcd, middle)
			change.set_value(to, "incoming_handle", _flat_offset(cd, controls[3]))
			controls = [middle, bcd, cd, controls[3]]
		change.add(point, child_index)
		child_index += 1
		change.select.append(point)
		previous = point
		done = fraction
	return change


static func _flat_offset(p: Vector3, origin: Vector3) -> Vector2:
	return Vector2(p.x - origin.x, p.z - origin.z)


static func _height_near(geometry: TrackGeometry, segment: int, spot: Vector3, fallback: float) -> float:
	var best := INF
	var height := fallback
	for k in geometry.pos.size():
		if geometry.source_segments[k] != segment: continue
		var distance := TrackPathV2.flat(geometry.pos[k]).distance_squared_to(spot)
		if distance < best:
			best = distance
			height = geometry.pos[k].y
	return height


## A sweeper (0), chicane (1) or crest (2) between a point and the next.
static func reshape(layout: TrackLayout, from: TrackPoint, kind: int, sideways: float, crest_height: float) -> Change:
	var change := split(layout, from, [0.3, 0.7] if kind == 0 else [0.25, 0.5, 0.75])
	if not change.problem.is_empty(): return change
	change.title = "Add " + ["sweeper", "chicane", "crest"][kind]
	if kind == 2:
		change.added[1].position.y += crest_height
		return change
	var points := points_of(layout)
	var to := points[(points.find(from) + 1) % points.size()]
	var right := TrackPathV2.flat(to.position - from.position).normalized().cross(Vector3.UP)
	var offsets := [sideways, sideways] if kind == 0 else [sideways, 0.0, -sideways]
	for k in change.added.size(): change.added[k].position += right * float(offsets[k])
	# Bending the road means giving up an exact straight or arc here.
	change.values = change.values.filter(func(entry): return entry[1] == "recipe")
	_bend_through(change, layout, from)
	return change


## Changes the shape of the road after a point without moving any points. The new shape starts out
## following the road on either side, so switching never kinks the road by itself.
static func set_shape(layout: TrackLayout, from: TrackPoint, shape: int) -> Change:
	var points := points_of(layout)
	var closed := layout.closed_circuit
	var i := points.find(from)
	var change := Change.new("Change road shape")
	change.select = [from]
	change.set_value(from, "segment_mode", shape)
	if i < 0 or (not closed and i == points.size() - 1): return change
	var k := (i + 1) % points.size()
	var to := points[k]
	var chord := TrackPathV2.flat(to.position - from.position)
	var heading := heading_arriving(points, i, closed) if closed or i > 0 else heading_leaving(points, i, closed)
	if shape == TrackPoint.SHAPE_ARC:
		var angle := rad_to_deg(heading.signed_angle_to(chord.normalized(), Vector3.UP)) * 2.0
		if absf(angle) < 1.0: angle = 1.0
		change.set_value(from, "arc_angle_deg", clampf(angle, -270.0, 270.0))
	elif shape == TrackPoint.SHAPE_HANDLES:
		var leaving := heading_at(points, k, closed)
		change.set_value(from, "outgoing_handle", Vector2(heading.x, heading.z) * chord.length() / 3.0)
		change.set_value(to, "incoming_handle", -Vector2(leaving.x, leaving.z) * chord.length() / 3.0)
	return change


## Makes the road after a point an exact arc by moving the next point. With carry_rest, everything
## beyond moves along, so only this turn changes.
static func set_arc(layout: TrackLayout, from: TrackPoint, radius: float, angle_deg: float, carry_rest: bool) -> Change:
	var points := points_of(layout)
	var i := points.find(from)
	var closed := layout.closed_circuit
	if i < 0 or (not closed and i == points.size() - 1): return fail("Pick a road point that has road after it.")
	if absf(angle_deg) < 1.0 or absf(angle_deg) > 270.0: return fail("The turn angle must be between 1° and 270°.")
	if radius < 2.0: return fail("The radius must be at least 2 m.")
	var to := points[(i + 1) % points.size()]
	# Line the arc up with the road arriving here; the first point of an open road has none.
	var heading := heading_arriving(points, i, closed) if closed or i > 0 else heading_leaving(points, i, closed)
	var target := from.position + arc_offset(heading, radius, angle_deg)
	target.y = to.position.y
	var old_exit := heading_arriving(points, i + 1, closed) if closed or i + 1 < points.size() else heading
	var change := Change.new("Set exact arc")
	change.set_value(from, "segment_mode", TrackPoint.SHAPE_ARC)
	change.set_value(from, "arc_angle_deg", angle_deg)
	if carry_rest and not closed and i + 1 < points.size() - 1:
		var turned := rad_to_deg(old_exit.signed_angle_to(heading.rotated(Vector3.UP, deg_to_rad(angle_deg)), Vector3.UP))
		_carry_rest(change, layout, points, i + 1, to.position, target, turned)
		change.set_value(to, "outgoing_handle", turn_handle(to.outgoing_handle, turned))
	change.set_value(to, "position", target)
	change.select = [from]
	return change


## Width and drop of the gap after a point, moving the landing. With carry_rest, everything beyond
## the landing moves along.
static func set_gap(layout: TrackLayout, lip: TrackPoint, width: float, drop: float, carry_rest: bool) -> Change:
	var points := points_of(layout)
	var i := points.find(lip)
	if i < 0 or lip.segment_mode != TrackPoint.SHAPE_GAP or (not layout.closed_circuit and i == points.size() - 1): return fail("Pick the point at the lip of a gap.")
	if width < 2.0: return fail("Make the gap at least 2 m wide.")
	var landing := points[(i + 1) % points.size()]
	var target := lip.position + TrackPathV2.flat(landing.position - lip.position).normalized() * width
	target.y = lip.position.y - drop
	var change := Change.new("Change gap")
	if carry_rest and not layout.closed_circuit and i + 1 < points.size() - 1: _carry_rest(change, layout, points, i + 1, landing.position, target, 0.0)
	change.set_value(landing, "position", target)
	change.select = [lip]
	return change


## Path of a machine's body after leaving a lip at `speed`, until it lands or falls well below.
static func flight_path(g: TrackGeometry, gap: Dictionary, speed: float) -> PackedVector3Array:
	var path := PackedVector3Array()
	var lip := g.idx(gap.s0 - 0.5)
	var forward := TrackPathV2.flat(g.tangents[lip]).normalized()
	var slope: float = gap.slope
	var level_speed := speed / sqrt(1.0 + slope * slope)
	var start := Vector3(g.pos[lip].x, gap.lip_y, g.pos[lip].z)
	var width: float = gap.s1 - gap.s0
	for step in 200:
		var t := step * 0.05
		var p := start + forward * level_speed * t + Vector3.UP * (level_speed * slope * t - 0.5 * TrackGeometry.JUMP_GRAVITY * t * t)
		path.append(p)
		if level_speed * t < width:
			if p.y < minf(gap.lip_y, gap.landing_y) - 20.0: break
			continue
		# Past the far edge: stop at the road, measured where the flight is above it.
		if p.y <= g.pos[g.idx(gap.s0 + level_speed * t)].y: break
	return path


static func delete_points(layout: TrackLayout, doomed: Array[TrackPoint]) -> Change:
	var points := points_of(layout)
	var minimum := MIN_POINTS_CIRCUIT if layout.closed_circuit else MIN_POINTS_OPEN
	if doomed.is_empty(): return fail("Pick a road point first.")
	if points.size() - doomed.size() < minimum:
		return fail("%s needs at least %d road points." % ["A circuit" if layout.closed_circuit else "An open road", minimum])
	var change := Change.new("Delete road point" + ("s" if doomed.size() > 1 else ""))
	for i in points.size():
		var point := points[i]
		if doomed.has(point): continue
		var angle := point.arc_angle_deg
		var same_shape := true
		var k := (i + 1) % points.size()
		var removed_after := false
		while doomed.has(points[k]):
			removed_after = true
			same_shape = same_shape and points[k].segment_mode == point.segment_mode and points[k].segment_mode in [TrackPoint.SHAPE_STRAIGHT, TrackPoint.SHAPE_ARC, TrackPoint.SHAPE_SMOOTH]
			angle += points[k].arc_angle_deg
			k = (k + 1) % points.size()
		if not removed_after: continue
		# Two arcs with a removed point between them join into one; anything mixed turns smooth.
		if same_shape and point.segment_mode == TrackPoint.SHAPE_ARC and absf(angle) <= 270.0:
			change.set_value(point, "arc_angle_deg", angle)
		elif not same_shape or point.segment_mode == TrackPoint.SHAPE_ARC:
			change.set_value(point, "segment_mode", TrackPoint.SHAPE_SMOOTH)
	change.removed.assign(doomed)
	var before := points[maxi(0, points.find(doomed[0]) - 1)]
	if not doomed.has(before): change.select = [before]
	return change


# ------------------------------------------------------------------ whole track

## Joins the end of an open road back to its start with one smooth curve, making it a circuit.
static func close_loop(layout: TrackLayout) -> Change:
	var points := points_of(layout)
	if layout.closed_circuit: return fail("This track is already a circuit.")
	if points.size() < MIN_POINTS_CIRCUIT: return fail("Closing the loop needs at least 3 road points.")
	var last := points[-1]
	var first := points[0]
	var gap := TrackPathV2.flat(first.position - last.position)
	if gap.length() < 10.0: return fail("The two ends are less than 10 m apart. Delete the last point first, then close the loop.")
	var leaving := heading_arriving(points, points.size() - 1, false)
	var arriving := heading_leaving(points, 0, false)
	# Take the shortest join with a comfortable radius, or failing that the gentlest one.
	var needed := maxf(last.road_width, first.road_width) * 0.5 + 4.0
	var comfortable := maxf(80.0, needed * 1.5)
	var reach := 0.0
	var gentlest := 0.0
	for step in range(3, 25):
		var candidate := gap.length() * step * 0.1
		var radius := _tightest_radius(last.position, leaving * candidate, first.position, -arriving * candidate)
		if radius > gentlest * 1.05:
			gentlest = radius
			reach = candidate
		if gentlest >= comfortable: break
	if gentlest < needed:
		return fail("The join would be too tight: %.0f m radius on a %.0f m wide road. Leave more room between the two ends, or turn the end round so it points towards the start." % [gentlest, needed * 2.0 - 8.0])
	var change := Change.new("Close the loop")
	change.set_value(layout, "closed_circuit", true)
	change.set_value(layout, "race_to_finish", false)
	change.set_value(last, "segment_mode", TrackPoint.SHAPE_HANDLES)
	change.set_value(last, "outgoing_handle", Vector2(leaving.x, leaving.z) * reach)
	change.set_value(first, "incoming_handle", Vector2(-arriving.x, -arriving.z) * reach)
	change.select = [last]
	return change


static func _tightest_radius(a: Vector3, out: Vector3, b: Vector3, into: Vector3) -> float:
	var start := TrackPathV2.flat(a)
	var finish := TrackPathV2.flat(b)
	var tightest := INF
	var previous := start
	var previous_step := out.normalized() * 0.001
	for j in range(1, 65):
		var p := start.bezier_interpolate(start + out, finish + into, finish, j / 64.0)
		var step := p - previous
		if j > 1: tightest = minf(tightest, (step.length() + previous_step.length()) * 0.5 / maxf(0.00001, step.angle_to(previous_step)))
		previous = p
		previous_step = step
	return tightest


enum TrackType { CIRCUIT, A_TO_B, TEST_ROAD }
const TRACK_TYPE_NAMES := ["Closed circuit", "A to B race", "Test road"]
const TRACK_TYPE_HELP := [
	"The road loops back to its start. Races run in laps.",
	"The road has two ends. One run from start to finish, solo or against rivals.",
	"An open strip for trying one feature. Solo only, no finish and no records."]

static func type_of(layout: TrackLayout) -> TrackType:
	if layout.closed_circuit or layout.geometry_version == 1: return TrackType.CIRCUIT
	return TrackType.A_TO_B if layout.race_to_finish else TrackType.TEST_ROAD


## Switches type. The road stays where it is: turning a circuit into an open road just removes
## the stretch from the last point to the first.
static func set_type(layout: TrackLayout, type: TrackType) -> Change:
	if type == TrackType.CIRCUIT: return close_loop(layout)
	var change := Change.new("Change track type")
	change.set_value(layout, "closed_circuit", false)
	change.set_value(layout, "race_to_finish", type == TrackType.A_TO_B)
	return change


## A small, valid starting track of each type.
static func new_layout(type: TrackType, title: String) -> TrackLayout:
	var layout := TrackLayout.new()
	layout.name = "Track"
	layout.display_name = title
	layout.geometry_version = 2
	layout.closed_circuit = false
	layout.round_sharp_joins = true
	layout.race_to_finish = type == TrackType.A_TO_B
	layout.section_on_f6 = type == TrackType.TEST_ROAD
	var first := TrackPoint.new()
	first.name = "RoadPoint"
	first.road_width = 60.0 if type == TrackType.TEST_ROAD else 36.0
	first.left_wall = 0.0 if type == TrackType.TEST_ROAD else 2.0
	first.right_wall = first.left_wall
	first.position.y = 60.0 if type == TrackType.A_TO_B else 0.0
	layout.add_child(first)
	first.owner = layout
	# [piece, length, radius, angle, climb]
	var recipe := [[0, 300.0, 0.0, 0.0, 0.0]]
	if type == TrackType.CIRCUIT:
		recipe = [[0, 300.0, 0.0, 0.0, 0.0], [2, 0.0, 110.0, 180.0, 0.0], [0, 300.0, 0.0, 0.0, 0.0]]
	elif type == TrackType.A_TO_B:
		recipe = [[0, 200.0, 0.0, 0.0, -5.0], [2, 0.0, 160.0, 60.0, -15.0], [0, 180.0, 0.0, 0.0, -20.0], [1, 0.0, 130.0, 80.0, -15.0], [0, 350.0, 0.0, 0.0, -5.0]]
	for row in recipe:
		var size := PieceSize.new()
		size.length = row[1]
		size.radius = row[2]
		size.angle_deg = row[3]
		size.climb = row[4]
		add_piece(layout, points_of(layout)[-1], row[0], size).apply_to(layout)
	if type == TrackType.CIRCUIT:
		var points := points_of(layout)
		points[-1].segment_mode = TrackPoint.SHAPE_ARC
		points[-1].arc_angle_deg = -180.0
		layout.closed_circuit = true
	return layout


# ------------------------------------------------------------------ obstacles and gates

enum Item { BOX, CYLINDER, SLALOM, CHICAGO_BOX, START, FINISH, CHECKPOINT, SECTION_START, SECTION_END }
const ITEM_NAMES := ["Box", "Cylinder", "Slalom (3 cylinders)", "Chicago box (5 boxes)", "Start line", "Finish line", "Checkpoint", "Test section start", "Test section end"]
const ITEM_HELP := [
	"A solid box. Rivals steer round it.",
	"A solid cylinder. Rivals steer round it.",
	"Three cylinders 40 m apart, alternating sides of the spot you pick.",
	"An entry gate, an island and an exit gate over 80 m. Drivers must cross the road and come back.",
	"Where the race begins. On a circuit it is also the finish. Moves the existing one.",
	"Where an A to B race ends. Leave about 160 m of road after it. Moves the existing one.",
	"A gate drivers must pass, and where they restart after a fall. Turn on Hybrid checkpoints to keep automatic gates too.",
	"Where “Drive test section” begins. Moves the existing one.",
	"Where “Drive test section” ends. Moves the existing one."]
const GATE_KINDS := {Item.START: 0, Item.CHECKPOINT: 1, Item.SECTION_START: 2, Item.SECTION_END: 3, Item.FINISH: 4}
const GATE_NODE_NAMES := {Item.START: "Start", Item.CHECKPOINT: "Checkpoint", Item.SECTION_START: "SectionStart", Item.SECTION_END: "SectionEnd", Item.FINISH: "Finish"}

static func items_for(type: TrackType) -> Array:
	match type:
		TrackType.CIRCUIT: return [Item.BOX, Item.CYLINDER, Item.SLALOM, Item.CHICAGO_BOX, Item.START, Item.CHECKPOINT, Item.SECTION_START, Item.SECTION_END]
		TrackType.A_TO_B: return [Item.BOX, Item.CYLINDER, Item.SLALOM, Item.CHICAGO_BOX, Item.START, Item.FINISH, Item.CHECKPOINT, Item.SECTION_START, Item.SECTION_END]
	return [Item.BOX, Item.CYLINDER, Item.SLALOM, Item.CHICAGO_BOX, Item.SECTION_START, Item.SECTION_END]


## Puts an item on the road at `s` metres along it, `sideways` metres right of the centre.
static func place_item(layout: TrackLayout, item: Item, s: float, sideways: float, width: float) -> Change:
	var geometry := layout.geometry
	if geometry == null or geometry.right.size() != geometry.n or geometry.n == 0:
		return fail("Fix the road first; items are placed on its surface.")
	var change := Change.new("Add " + ITEM_NAMES[item].to_lower())
	if GATE_KINDS.has(item):
		var spot := geometry.pos[geometry.idx(s)]
		if item != Item.CHECKPOINT:
			for child in layout.get_children():
				if child is TrackMarker and child.kind == GATE_KINDS[item]:
					change.title = "Move " + ITEM_NAMES[item].to_lower()
					change.set_value(child, "position", spot)
					change.select = [child]
					return change
		var gate := TrackMarker.new()
		gate.name = GATE_NODE_NAMES[item]
		gate.kind = GATE_KINDS[item]
		gate.position = spot
		change.add(gate)
		change.select = [gate]
		return change
	# [metres further along, metres to the right, size]
	var cube := Vector3(width, 3.0, width)
	if geometry.in_gap(s): return fail("There is no road here, only a gap.")
	var parts := [[0.0, sideways, cube]]
	if item == Item.SLALOM: parts = [[0.0, sideways, cube], [40.0, -sideways, cube], [80.0, sideways, cube]]
	if item == Item.CHICAGO_BOX:
		parts = [[0.0, sideways - 9.0, cube], [0.0, sideways + 9.0, cube], [40.0, 0.0, Vector3(width * 2.0, 3.0, width * 3.0)], [80.0, -sideways - 9.0, cube], [80.0, -sideways + 9.0, cube]]
	for part in parts:
		var k := geometry.idx(s + float(part[0]))
		if geometry.is_gap_sample(k): return fail("Part of this would hang over a gap. Pick a spot further from it.")
		var forward := TrackPathV2.flat(geometry.tangents[k])
		var blocker := TrackBlocker.new()
		blocker.shape = 1 if item in [Item.CYLINDER, Item.SLALOM] else 0
		blocker.name = "Cylinder" if blocker.shape == 1 else "Box"
		blocker.size = part[2]
		blocker.position = geometry.pos[k] + geometry.right[k] * float(part[1])
		if forward.length_squared() > 0.0001: blocker.basis = Basis.looking_at(forward.normalized(), Vector3.UP)
		change.add(blocker)
		change.select.append(blocker)
	return change


## Where a ray from the camera hits the road: {s, sideways, position}, or empty if it misses.
static func road_under_ray(geometry: TrackGeometry, origin: Vector3, direction: Vector3) -> Dictionary:
	if geometry == null or geometry.right.size() != geometry.n: return {}
	var spacing := geometry.length / maxf(1.0, geometry.n)
	var nearest := INF
	var hit := {}
	for i in geometry.n:
		if geometry.is_gap_sample(i): continue
		var facing := direction.dot(geometry.up[i])
		if absf(facing) < 0.0001: continue
		var t := (geometry.pos[i] - origin).dot(geometry.up[i]) / facing
		if t <= 0.0 or t >= nearest: continue
		var offset := origin + direction * t - geometry.pos[i]
		if absf(offset.dot(geometry.tangents[i])) > spacing: continue
		var sideways := offset.dot(geometry.right[i])
		if absf(sideways) > geometry.widths[i] * 0.5: continue
		nearest = t
		hit = {"s": geometry.distances[i], "sideways": sideways, "position": origin + direction * t}
	return hit


# ------------------------------------------------------------------ open ground

## Height of whatever stands under a spot: the first solid thing on the way down from `above` metres
## over it, or NAN. Works in the editor, where placed pieces already have their collision.
static func floor_below(layout: Node3D, spot: Vector3, above := 60.0, below := 200.0) -> float:
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * above, spot + Vector3.DOWN * below, Game.LAYER_WORLD)
	var hit := layout.get_world_3d().direct_space_state.intersect_ray(ray)
	return NAN if hit.is_empty() or hit.normal.y < 0.5 else float(hit.position.y)


## Sets points in open stretches to the height of the floor under them. Points where road begins or
## ends stay put, so the road never moves by itself.
static func set_on_floor(layout: TrackLayout, chosen: Array[TrackPoint]) -> Change:
	var points := points_of(layout)
	var change := Change.new("Set lane on the floor")
	var fixed := 0
	var missed := 0
	for point in chosen:
		var i := points.find(point)
		var arrives := (i > 0 or layout.closed_circuit) and points[posmod(i - 1, points.size())].is_open()
		if not arrives or not point.is_open():
			fixed += 1
			continue
		# Search from just above the lane first, so a roof or crane overhead is not taken for the floor.
		var y := floor_below(layout, point.position, LaneFloor.ABOVE, 200.0)
		if is_nan(y): y = floor_below(layout, point.position)
		if is_nan(y): missed += 1
		elif absf(y - point.position.y) > 0.01: change.set_value(point, "position", Vector3(point.position.x, y, point.position.z))
	if change.values.is_empty():
		if missed > 0: return fail("There is no floor under the lane point%s here yet. Place something to drive on first." % ("s" if missed > 1 else ""))
		if fixed == chosen.size(): return fail("Only points inside open ground can be set on the floor. This one is where the road begins or ends.")
		return fail("Already on the floor.")
	return change


## What Track Lab says about the open ground leaving a point, from a fresh LaneFloor scan.
static func describe_open(ground: LaneFloor, s: float) -> String:
	var index := -1
	for i in ground.stretches.size():
		if s >= ground.stretches[i].s0 - 1.0 and s <= ground.stretches[i].s1 + 1.0: index = i
	if index < 0: return ""
	var grid := ground.stretches[index]
	var found := ground.report(index)
	var total: float = grid.s1 - grid.s0
	var lines := PackedStringArray(["%d m of open ground, floor under %d m of it." % [roundi(total), roundi(found.floor)]])
	lines.append("Keep points on the deck. Scan reaches %.0f m above and %.0f m below. Cyan tiles show the clearest route, not a guaranteed AI line." % [LaneFloor.ABOVE,LaneFloor.BELOW])
	if grid.step>LaneFloor.SPACING*1.1:
		lines.append("Coarse scan (%.1f m). Narrow the guide to the usable corridor to improve resolution." % grid.step)
	if ground.geometry.hybrid_checkpoints and ground.geometry.world_boundaries and ground.geometry.finish_s>=0.0:
		var distances := PackedStringArray()
		for station in ground.open_checkpoints():
			if station>grid.s0 and station<grid.s1:
				distances.append(str(roundi(station-grid.s0)))
		lines.append("Automatic gates, metres into this stretch: " + (", ".join(distances) if not distances.is_empty() else "none"))
	for station in ground.geometry.checkpoints:
		if station<=grid.s0 or station>=grid.s1: continue
		var opening: Dictionary = ground.geometry.custom_gates.get(ground.geometry.idx(station),{})
		var spot := ground.restart_near(station,opening.get("side",0.0))
		if spot.is_empty():
			lines.append("No clear reset floor at %.0f m in. Move the checkpoint onto the landing." % (station-grid.s0))
		else:
			lines.append("Fallback at %.0f m in, %+.1f m right of guide." % [spot.s-grid.s0,spot.sideways])
	if found.floor < 1.0:
		lines.append("There is nothing to drive on here. Check guide height and deck collision. Use Gap for an airborne crossing.")
		return "\n".join(lines)
	if is_finite(found.narrowest): lines.append("Tightest way through is about %d m, %d m in." % [roundi(found.narrowest), roundi(found.narrowest_s - grid.s0)])
	if found.shut_s >= 0.0: lines.append("Something blocks the whole lane %d m in." % roundi(found.shut_s - grid.s0))
	for gap in found.holes:
		var where := "Hole of %d m, %d m in" % [roundi(gap.s1 - gap.s0), roundi(gap.s0 - grid.s0)]
		if not ground.geometry.source_segments.is_empty():
			where += " near " + ground.geometry.location(ground.geometry.idx(gap.s0))
		if gap.s1 - gap.s0 < 3.0: lines.append(where + ": a seam to close up.")
		elif gap.speed > TrackGeometry.JUMP_TOP_SPEED: lines.append(where + ": too far to jump without a ramp or a lower landing. A rail or something moving can still cross it.")
		else: lines.append(where + ": needs %d km/h to jump." % roundi(gap.speed * 3.6))
	return "\n".join(lines)


# ------------------------------------------------------------------ things that move

const MACHINE_HEIGHT := 4.2
const MACHINE_WIDTH := 2.6

## A slide that takes an object across the road at its nearest point, from edge to edge.
## {from, to} as offsets from where it stands, or {problem}.
static func across_road(g: TrackGeometry, layout: Node3D, mover: Mover) -> Dictionary:
	var target := mover.target()
	if g == null or g.n == 0 or g.right.size() != g.n: return {"problem": "The track needs a road first."}
	var box := Mover.solid_box(target)
	var pose := Mover._relative(target, layout)
	var middle := pose * box.get_center()
	var i := g.idx(g.nearest(middle))
	var side := TrackPathV2.flat(g.right[i]).normalized()
	var low := INF
	var high := -INF
	for k in 8:
		var sideways := (pose * box.get_endpoint(k) - g.pos[i]).dot(side)
		low = minf(low, sideways)
		high = maxf(high, sideways)
	var half := g.widths[i] * 0.5
	if high - low >= g.widths[i]: return {"problem": "This is wider than the road, so it would always block it."}
	var into_parent := (pose * target.transform.affine_inverse()).basis.inverse()
	return {"from": (into_parent * side * (-half - low)).snappedf(0.5), "to": (into_parent * side * (half - high)).snappedf(0.5)}


## What a moving object leaves open on the road: {over, clear, narrowest, widest, shut_for}.
## `over` is false if it never reaches the road. `clear` is the lowest gap underneath it, in metres.
static func mover_report(g: TrackGeometry, layout: Node3D, mover: Mover) -> Dictionary:
	var out := {"over": false, "clear": INF, "narrowest": INF, "widest": 0.0, "shut_for": 0.0}
	var target := mover.target()
	var cycle := mover.cycle_time()
	if target == null or g == null or g.n == 0 or g.right.size() != g.n: return out
	var box := Mover.solid_box(target)
	var around := Mover._relative(target.get_parent(), layout)
	var steps := 32
	for step in steps:
		var pose := around * mover.pose_at(cycle * step / steps, target.transform)
		var i := g.idx(g.nearest(pose * box.get_center()))
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for k in 8:
			var from_road := pose * box.get_endpoint(k) - g.pos[i]
			var at := Vector2(from_road.dot(g.right[i]), from_road.dot(g.up[i]))
			low = low.min(at)
			high = high.max(at)
		var half := g.widths[i] * 0.5
		if high.x < -half or low.x > half or high.y < 0.2: continue
		out.over = true
		out.clear = minf(out.clear, low.y)
		if low.y >= MACHINE_HEIGHT: continue
		var open := maxf(maxf(low.x + half, half - high.x), 0.0)
		out.narrowest = minf(out.narrowest, open)
		out.widest = maxf(out.widest, open)
		if open < MACHINE_WIDTH: out.shut_for += cycle / steps
	return out


## The same thing in a sentence or two.
static func describe_mover(g: TrackGeometry, layout: Node3D, mover: Mover) -> String:
	var text := ""
	if mover.movement == Mover.Movement.SLIDE:
		if mover.distance() < 0.05: return "Both ends are in the same place, so it stands still. Drag a handle, or press Across the road."
		text = "Slides %.0f m in %.1f s. There and back takes %.1f s." % [mover.distance(), mover.crossing_time(), mover.cycle_time()]
	else:
		if mover.cycle_time() <= 0.0: return "It stands still. Give it a turning speed."
		text = "One full turn takes %.1f s." % mover.cycle_time()
	var report := mover_report(g, layout, mover)
	if not report.over: return text + "\nIt never reaches the road."
	if report.clear >= MACHINE_HEIGHT: return text + "\nIt passes %.1f m above the road. Machines are %.1f m tall, so they always fit underneath. Lower it to make it an obstacle." % [report.clear, MACHINE_HEIGHT]
	text += "\nThe wider side of the road is open by %.0f to %.0f m." % [report.narrowest, report.widest]
	if report.shut_for > 0.0: text += " It shuts the whole road for %.1f s each time round." % report.shut_for
	return text


## Inclusive, in scene order. Only explicitly chosen scenery roots travel with the road.
static func move_section(layout: TrackLayout, first: TrackPoint, last: TrackPoint,
		offset: Vector3, degrees: float, extras: Array = []) -> Change:
	var points := points_of(layout)
	var start := points.find(first)
	var end := points.find(last)
	if start < 0 or end < start: return fail("Choose the start and end in road order.")
	if offset.is_zero_approx() and is_zero_approx(degrees): return fail("Enter a distance or turn first.")
	var change := Change.new("Move road section")
	var turn := Basis(Vector3.UP, deg_to_rad(degrees))
	var pivot := first.position
	var motion := Transform3D(turn, pivot + offset - turn * pivot)
	for i in range(start, end + 1):
		var p := points[i]
		change.set_value(p, "position", motion * p.position)
		for key in ["incoming_handle", "outgoing_handle"]:
			change.set_value(p, key, turn_handle(p.get(key), degrees))
	for node in extras:
		if node is TrackPoint: continue
		if not node is Node3D or node.get_parent() != layout or node == layout._preview:
			return fail("Select scenery groups directly under the track root, not their children.")
		change.set_value(node, "transform", motion * node.transform)
	return change
