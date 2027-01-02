@tool
extends Control
## The track drawn flat in the Track Lab dock. PLAN looks down from above, HEIGHT shows the climb and
## drop along the road. Click a point to select it, drag it to move it.

enum View { PLAN, HEIGHT }

signal point_picked(point: TrackPoint, add_to_selection: bool)
signal point_moved(point: TrackPoint, from: Vector3, to: Vector3)

const ROAD := Color(0.62, 0.68, 0.74)
const POINT := Color(0.2, 0.85, 1.0)
const PICKED := Color(1.0, 0.85, 0.25)
const OBSTACLE := Color(1.0, 0.55, 0.2)
const START := Color(0.25, 1.0, 0.48)
const FINISH := Color(1.0, 0.4, 0.4)
const CHECKPOINT := Color(0.35, 0.8, 1.0, 0.8)
const PICK_RADIUS := 11.0

var view := View.PLAN
var layout: TrackLayout
var selected: Array[TrackPoint] = []
var _area := Rect2()              # metres shown: plan is X/Z, height is distance/height
var _dragged: TrackPoint
var _drag_from := Vector3.ZERO
var _drag_mouse := Vector2.ZERO
var _moved := false


func show_track(track: TrackLayout, picked: Array[TrackPoint]) -> void:
	layout = track
	selected = picked
	if _dragged == null: _fit()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: queue_redraw()


func _points() -> Array[TrackPoint]:
	var none: Array[TrackPoint] = []
	return TrackEdit.points_of(layout) if is_instance_valid(layout) else none


## Metres of a road point in this view. X is across, Y is down the screen.
func _spot(points: Array[TrackPoint], i: int) -> Vector2:
	var p := points[i].position
	if view == View.PLAN: return Vector2(p.x, p.z)
	var g := layout.geometry
	var sample := g.sample_at_point(i) if g != null and g.right.size() == g.n else -1
	return Vector2(g.distances[sample] if sample >= 0 else float(i) * 100.0, -p.y)


func _fit() -> void:
	var points := _points()
	if points.is_empty(): return
	var area := Rect2(_spot(points, 0), Vector2.ZERO)
	for i in points.size(): area = area.expand(_spot(points, i))
	var g := layout.geometry
	if g != null and g.right.size() == g.n:
		for i in range(0, g.n, 8):
			area = area.expand(Vector2(g.pos[i].x, g.pos[i].z) if view == View.PLAN else Vector2(g.distances[i], -g.pos[i].y))
		if view == View.HEIGHT: area = area.expand(Vector2(g.length, area.position.y))
	if view == View.HEIGHT and area.size.y < 30.0:
		area = area.grow_individual(0, (30.0 - area.size.y) * 0.5, 0, (30.0 - area.size.y) * 0.5)
	_area = area


func _scale() -> Vector2:
	var room := (size - Vector2(34, 40)).max(Vector2(10, 10))
	var per_metre := room / _area.size.max(Vector2(1, 1))
	return Vector2.ONE * minf(per_metre.x, per_metre.y) if view == View.PLAN else per_metre


func _to_screen(metres: Vector2) -> Vector2:
	return (metres - _area.get_center()) * _scale() + size * 0.5


func _draw() -> void:
	draw_style_box(get_theme_stylebox("panel", "Tree"), Rect2(Vector2.ZERO, size))
	var font := get_theme_default_font()
	var small := maxi(10, get_theme_default_font_size() - 3)
	if not is_instance_valid(layout): return
	var points := _points()
	var g := layout.geometry
	var has_road := g != null and g.n > 1 and g.right.size() == g.n
	if has_road:
		var line := PackedVector2Array()
		var step := maxi(1, g.n / 500)
		for i in range(0, g.n, step): line.append(_road_spot(g, i))
		line.append(_road_spot(g, 0 if g.closed and view == View.PLAN else g.n - 1))
		if view == View.HEIGHT:
			var fill := line.duplicate()
			fill.append(Vector2(line[-1].x, size.y - 1))
			fill.append(Vector2(line[0].x, size.y - 1))
			if not Geometry2D.triangulate_polygon(fill).is_empty(): draw_colored_polygon(fill, Color(ROAD, 0.13))
		if g.gaps.is_empty() and g.open_stretches.is_empty(): draw_polyline(line, ROAD, 3.0, true)
		else:
			# Open ground shows as dashes: the lane goes on, but no road is laid there.
			for open in g.open_stretches:
				var s: float = open.s0
				while s < open.s1:
					draw_line(_road_spot(g, g.idx(s)), _road_spot(g, g.idx(minf(s + 12.0, open.s1 - 1.0))), Color(0.3, 0.95, 0.8), 2.0, true)
					s += 24.0
			for run in g.road_runs():
				var stretch := PackedVector2Array()
				for i in range(run.x, run.y, maxi(1, g.n / 500)):
					# The height view is not a loop, so it breaks where the lap restarts.
					if view == View.HEIGHT and i == g.n and stretch.size() > 1:
						draw_polyline(stretch, ROAD, 3.0, true)
						stretch.clear()
					stretch.append(_road_spot(g, i % g.n))
				stretch.append(_road_spot(g, run.y % g.n))
				if stretch.size() > 1: draw_polyline(stretch, ROAD, 3.0, true)
		for s in g.checkpoints: draw_circle(_road_spot(g, g.idx(s)), 2.5, CHECKPOINT)
		for blocker in g.blockers: draw_circle(_road_spot(g, g.idx(blocker.s)), 3.0, OBSTACLE)
		if not g.is_test_road(): _flag(g, g.start_s, START)
		if g.finish_s >= 0.0: _flag(g, g.finish_s, FINISH)
	else:
		for i in points.size() - 1: draw_line(_to_screen(_spot(points, i)), _to_screen(_spot(points, i + 1)), Color(FINISH, 0.6), 2.0, true)
	for i in points.size():
		var at := _to_screen(_spot(points, i))
		var is_picked := selected.has(points[i])
		draw_circle(at, 6.5 if is_picked else 4.5, Color(0.05, 0.07, 0.1))
		draw_circle(at, 5.0 if is_picked else 3.2, PICKED if is_picked else POINT)
		if not points[i].cue_label().is_empty():
			draw_arc(at,8,0,TAU,20,points[i].cue_color(),2.0,true)
		if is_picked or points.size() <= 24:
			draw_string(font, at + Vector2(7, -5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, small, PICKED if is_picked else Color(1, 1, 1, 0.75))
	var caption := "From above" if view == View.PLAN else "Height along the road"
	draw_string(font, Vector2(8, small + 5), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.5))
	if view == View.HEIGHT:
		var range_text := "%d to %d m" % [roundi(-_area.end.y), roundi(-_area.position.y)]
		draw_string(font, Vector2(0, small + 5), range_text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 8, small, Color(1, 1, 1, 0.5))
	if _dragged != null and _moved:
		var p := _dragged.position
		var text := "%.0f, %.0f m" % [p.x, p.z] if view == View.PLAN else "height %.1f m" % p.y
		draw_string(font, Vector2(8, size.y - 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, small, PICKED)


func _road_spot(g: TrackGeometry, i: int) -> Vector2:
	return _to_screen(Vector2(g.pos[i].x, g.pos[i].z) if view == View.PLAN else Vector2(g.distances[i], -g.pos[i].y))


func _flag(g: TrackGeometry, s: float, color: Color) -> void:
	var at := _road_spot(g, g.idx(s))
	draw_line(at, at - Vector2(0, 15), color, 2.0, true)
	draw_colored_polygon(PackedVector2Array([at - Vector2(0, 15), at - Vector2(-9, 11), at - Vector2(0, 7)]), color)


func _gui_input(event: InputEvent) -> void:
	if not is_instance_valid(layout): return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var point := point_near(event.position)
			if point == null: return
			point_picked.emit(point, event.shift_pressed or event.is_command_or_control_pressed())
			_dragged = point
			_drag_from = point.position
			_drag_mouse = event.position
			_moved = false
		elif _dragged != null:
			var point := _dragged
			_dragged = null
			if _moved and is_instance_valid(point): point_moved.emit(point, _drag_from, point.position)
			_fit()
			queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion:
		if _dragged == null:
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if point_near(event.position) != null else CURSOR_ARROW
			return
		var travel: Vector2 = event.position - _drag_mouse
		if not _moved and travel.length() < 4.0: return
		_moved = true
		var metres := travel / _scale()
		_dragged.position = _drag_from + (Vector3(metres.x, 0, metres.y) if view == View.PLAN else Vector3(0, -metres.y, 0))
		queue_redraw()
		accept_event()


func point_near(at: Vector2) -> TrackPoint:
	var points := _points()
	var best: TrackPoint
	var nearest := PICK_RADIUS
	for i in points.size():
		var distance := _to_screen(_spot(points, i)).distance_to(at)
		if distance < nearest:
			nearest = distance
			best = points[i]
	return best
