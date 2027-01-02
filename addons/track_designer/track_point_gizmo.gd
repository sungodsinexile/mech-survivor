@tool
extends EditorNode3DGizmoPlugin
## Handles on the selected road point: drag either edge to set the road width, and on a curve with
## handles, drag the two ends that pull the road.

const LEFT_EDGE := 0
const RIGHT_EDGE := 1
const HANDLE_OUT := 2
const HANDLE_IN := 3

var plugin: EditorPlugin


func _init() -> void:
	create_material("line", Color(1.0, 0.85, 0.25), false, true)
	create_handle_material("handle")


func _get_gizmo_name() -> String:
	return "Track Lab road point"


func _get_priority() -> int:
	return 1


func _has_gizmo(node: Node3D) -> bool:
	return node is TrackPoint


func _layout(gizmo: EditorNode3DGizmo) -> TrackLayout:
	return gizmo.get_node_3d().get_parent() as TrackLayout


## Direction across the road at a point, to the right.
func _across(point: TrackPoint, layout: TrackLayout) -> Vector3:
	var g := layout.geometry
	if g == null or g.right.size() != g.n: return Vector3.RIGHT
	var sample := g.sample_at_point(TrackEdit.points_of(layout).find(point))
	return g.right[sample] if sample >= 0 else Vector3.RIGHT


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var point := gizmo.get_node_3d() as TrackPoint
	var layout := _layout(gizmo)
	if layout == null or not EditorInterface.get_selection().get_selected_nodes().has(point): return
	var to_local := point.transform.affine_inverse()
	var half := _across(point, layout) * point.road_width * 0.5
	var spots := PackedVector3Array([to_local * (point.position - half), to_local * (point.position + half)])
	var ids := PackedInt32Array([LEFT_EDGE, RIGHT_EDGE])
	var lines := PackedVector3Array([spots[0], spots[1]])
	var points := TrackEdit.points_of(layout)
	var i := points.find(point)
	if point.segment_mode == TrackPoint.SHAPE_HANDLES and (layout.closed_circuit or i < points.size() - 1):
		spots.append(to_local * (point.position + _lift(point.outgoing_handle)))
		ids.append(HANDLE_OUT)
		lines.append_array([Vector3.ZERO, spots[-1]])
	if points.size() > 1 and (layout.closed_circuit or i > 0) and points[posmod(i - 1, points.size())].segment_mode == TrackPoint.SHAPE_HANDLES:
		spots.append(to_local * (point.position + _lift(point.incoming_handle)))
		ids.append(HANDLE_IN)
		lines.append_array([Vector3.ZERO, spots[-1]])
	gizmo.add_lines(lines, get_material("line", gizmo))
	gizmo.add_handles(spots, get_material("handle", gizmo), ids)


func _lift(handle: Vector2) -> Vector3:
	return Vector3(handle.x, 0, handle.y)


func _property(id: int) -> String:
	return ["road_width", "road_width", "outgoing_handle", "incoming_handle"][id]


func _get_handle_name(_gizmo: EditorNode3DGizmo, id: int, _secondary: bool) -> String:
	return ["Road width", "Road width", "Pull on the road leaving", "Pull on the road arriving"][id]


func _get_handle_value(gizmo: EditorNode3DGizmo, id: int, _secondary: bool) -> Variant:
	return gizmo.get_node_3d().get(_property(id))


func _set_handle(gizmo: EditorNode3DGizmo, id: int, _secondary: bool, camera: Camera3D, screen: Vector2) -> void:
	var point := gizmo.get_node_3d() as TrackPoint
	var hit: Variant = Plane(Vector3.UP, point.position).intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))
	if hit == null: return
	var offset: Vector3 = hit - point.position
	if id <= RIGHT_EDGE:
		var across := TrackPathV2.flat(_across(point, _layout(gizmo))).normalized()
		point.road_width = clampf(snappedf(absf(offset.dot(across)) * 2.0, 0.5), 2.0, TrackPoint.MAX_WIDTH)
	else:
		point.set(_property(id), Vector2(offset.x, offset.z).snappedf(0.5))
	point.update_gizmos()


func _commit_handle(gizmo: EditorNode3DGizmo, id: int, _secondary: bool, restore: Variant, cancel: bool) -> void:
	var point := gizmo.get_node_3d()
	if cancel:
		point.set(_property(id), restore)
		return
	var undo := plugin.get_undo_redo()
	undo.create_action("Change " + _get_handle_name(gizmo, id, false).to_lower(), UndoRedo.MERGE_DISABLE, point)
	undo.add_do_property(point, _property(id), point.get(_property(id)))
	undo.add_undo_property(point, _property(id), restore)
	undo.commit_action()
