@tool
extends EditorNode3DGizmoPlugin
## Shows where a Mover takes its object, and gives the slide two ends to drag. The square handles
## move an end level with the ground; the ones above them raise or lower it.

const FROM := 0
const TO := 1
const FROM_HEIGHT := 2
const TO_HEIGHT := 3

var plugin: EditorPlugin


func _init() -> void:
	create_material("path", Color(1.0, 0.55, 0.15), false, true)
	create_material("copy", Color(1.0, 0.55, 0.15, 0.16))
	create_handle_material("handle")


func _get_gizmo_name() -> String:
	return "Mover"


func _get_priority() -> int:
	return 1


func _has_gizmo(node: Node3D) -> bool:
	return node is Mover


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var mover := gizmo.get_node_3d() as Mover
	var target := mover.target()
	if target == null or not mover.is_inside_tree(): return
	var around := _around(target)
	var local := mover.global_transform.affine_inverse()
	var box := Mover.solid_box(target)
	var lines := PackedVector3Array()
	var chosen := EditorInterface.get_selection().get_selected_nodes().has(mover)
	if mover.movement == Mover.Movement.SPIN:
		_circle(lines, mover, target, box, local, around)
		gizmo.add_lines(lines, get_material("path", gizmo))
		return
	var spots := PackedVector3Array()
	for id in [FROM, TO]:
		var pose := around * Transform3D(target.transform.basis, target.transform.origin + _offset(mover, id))
		_box_lines(lines, box, local * pose)
		if chosen:
			for mesh: MeshInstance3D in Mover.meshes_of(target): gizmo.add_mesh(mesh.mesh, get_material("copy", gizmo), local * pose * Mover._relative(mesh, target))
		spots.append(local * _spot(mover, target, box, id))
	lines.append_array([spots[0], spots[1]])
	if chosen:
		for id in [FROM_HEIGHT, TO_HEIGHT]:
			spots.append(local * _spot(mover, target, box, id))
			lines.append_array([spots[id - 2], spots[id]])
		gizmo.add_handles(spots, get_material("handle", gizmo), PackedInt32Array([FROM, TO, FROM_HEIGHT, TO_HEIGHT]))
	gizmo.add_lines(lines, get_material("path", gizmo))


func _around(target: Node3D) -> Transform3D:
	var parent := target.get_parent_node_3d()
	return parent.global_transform if parent != null else Transform3D.IDENTITY


func _offset(mover: Mover, id: int) -> Vector3:
	return mover.from_offset if id % 2 == 0 else mover.to_offset


## Where a handle sits in the world: the middle of the solid part, or above it.
func _spot(mover: Mover, target: Node3D, box: AABB, id: int) -> Vector3:
	var middle := _around(target) * (target.transform * box.get_center() + _offset(mover, id))
	if id < FROM_HEIGHT: return middle
	var size := (target.global_transform * box).size
	return middle + Vector3.UP * (size.y * 0.5 + maxf(3.0, size.length() * 0.25))


func _box_lines(lines: PackedVector3Array, box: AABB, to: Transform3D) -> void:
	for i in 8:
		for bit in [1, 2, 4]:
			if i & bit == 0: lines.append_array([to * box.get_endpoint(i), to * box.get_endpoint(i | bit)])


func _circle(lines: PackedVector3Array, mover: Mover, target: Node3D, box: AABB, local: Transform3D, around: Transform3D) -> void:
	var facing := (around.basis * target.transform.basis).orthonormalized()
	var axis := (facing * mover._local_axis()).normalized()
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var pivot := target.global_position
	var reach := 1.0
	var level := 0.0
	for i in 8:
		var arm := target.global_transform * box.get_endpoint(i) - pivot
		reach = maxf(reach, arm.slide(axis).length())
		level += arm.dot(axis) / 8.0
	for i in 48:
		for k in [i, i + 1]: lines.append(local * (pivot + axis * level + side.rotated(axis, TAU * k / 48.0) * reach))
	lines.append_array([local * (pivot + axis * (level - reach * 0.3)), local * (pivot + axis * (level + reach * 0.3))])


func _get_handle_name(_gizmo: EditorNode3DGizmo, id: int, _secondary: bool) -> String:
	return ["One end", "Other end", "Height of one end", "Height of the other end"][id]


func _property(id: int) -> String:
	return "from_offset" if id % 2 == 0 else "to_offset"


func _get_handle_value(gizmo: EditorNode3DGizmo, id: int, _secondary: bool) -> Variant:
	return gizmo.get_node_3d().get(_property(id))


func _set_handle(gizmo: EditorNode3DGizmo, id: int, _secondary: bool, camera: Camera3D, screen: Vector2) -> void:
	var mover := gizmo.get_node_3d() as Mover
	var target := mover.target()
	var box := Mover.solid_box(target)
	var spot := _spot(mover, target, box, id)
	var origin := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
	var dragged := spot
	if id < FROM_HEIGHT:
		var hit: Variant = Plane(Vector3.UP, spot).intersects_ray(origin, ray)
		if hit == null: return
		dragged = hit
	else:
		dragged = Geometry3D.get_closest_points_between_segments(spot + Vector3.UP * 4000.0, spot + Vector3.DOWN * 4000.0, origin, origin + ray * 20000.0)[0]
	var moved := _offset(mover, id) + _around(target).basis.inverse() * (dragged - spot)
	mover.set(_property(id), moved.snappedf(0.5))


func _commit_handle(gizmo: EditorNode3DGizmo, id: int, _secondary: bool, restore: Variant, cancel: bool) -> void:
	var mover := gizmo.get_node_3d()
	if cancel:
		mover.set(_property(id), restore)
		return
	var undo := plugin.get_undo_redo()
	undo.create_action("Move " + _get_handle_name(gizmo, id, false).to_lower(), UndoRedo.MERGE_DISABLE, mover)
	undo.add_do_property(mover, _property(id), mover.get(_property(id)))
	undo.add_undo_property(mover, _property(id), restore)
	undo.commit_action()
