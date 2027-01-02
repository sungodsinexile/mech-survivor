@tool
extends EditorPlugin
## Registers the Track Lab dock and handles clicks in the 3D view: picking road points from any
## distance, drawing road and placing obstacles. The dock is track_lab_dock.gd; what each edit does
## to the track is scripts/track/track_edit.gd.

const TrackLabDock := preload("res://addons/track_designer/track_lab_dock.gd")
const TrackPointGizmo := preload("res://addons/track_designer/track_point_gizmo.gd")
const MoverGizmo := preload("res://addons/track_designer/mover_gizmo.gd")
const PICK_RADIUS := 14.0
const POINT_RADIUS := 6.0

var speed_preview := preload("res://addons/track_designer/speed_preview.gd").new()
var dock: TrackLabDock
var editor_dock: Control
var toolbar_button: Button
var move_button: Button
var gizmo: TrackPointGizmo
var mover_gizmo: MoverGizmo
var _probe: RefCounted   # kept, or the test would be freed at its first await


func _enter_tree() -> void:
	dock = TrackLabDock.new()
	dock.plugin = self
	dock.name = "Track Lab"
	# Use the native dock API where available; older Godot releases can
	# still use the original dock registration.
	if ClassDB.class_exists("EditorDock") and has_method("add_dock"):
		editor_dock = ClassDB.instantiate("EditorDock") as Control
		editor_dock.name = "FRAMECROSSTrackLab"
		editor_dock.set("title", "Track Lab")
		editor_dock.set("layout_key", "framecross_track_lab")
		editor_dock.set("default_slot", DOCK_SLOT_RIGHT_UL)
		editor_dock.add_child(dock)
		dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		call("add_dock", editor_dock)
	else:
		add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	add_tool_menu_item("Open FRAMECROSS Track Lab", _show_dock)
	toolbar_button = Button.new()
	toolbar_button.text = "Track Lab"
	toolbar_button.tooltip_text = "Open FRAMECROSS Track Lab"
	toolbar_button.pressed.connect(_show_dock)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, toolbar_button)
	move_button = Button.new()
	move_button.text = "Make it move"
	move_button.tooltip_text = "Makes the selected object slide or spin during the race. Works in tracks and freeform worlds."
	move_button.pressed.connect(func() -> void: make_it_move(_chosen()))
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, move_button)
	EditorInterface.get_selection().selection_changed.connect(_update_move_button)
	_update_move_button()
	gizmo = TrackPointGizmo.new()
	gizmo.plugin = self
	add_node_3d_gizmo_plugin(gizmo)
	mover_gizmo = MoverGizmo.new()
	mover_gizmo.plugin = self
	add_node_3d_gizmo_plugin(mover_gizmo)
	set_input_event_forwarding_always_enabled()
	set_force_draw_over_forwarding_enabled()


func add_timing_controls(box: VBoxContainer) -> void:
	speed_preview.attach(box)


func _exit_tree() -> void:
	speed_preview.clear()
	remove_node_3d_gizmo_plugin(gizmo)
	remove_node_3d_gizmo_plugin(mover_gizmo)
	EditorInterface.get_selection().selection_changed.disconnect(_update_move_button)
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, move_button)
	move_button.queue_free()
	remove_tool_menu_item("Open FRAMECROSS Track Lab")
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, toolbar_button)
	toolbar_button.queue_free()
	if is_instance_valid(editor_dock):
		call("remove_dock", editor_dock)
		editor_dock.queue_free()
	else:
		remove_control_from_docks(dock)
		dock.queue_free()


# ------------------------------------------------------------------ things that move

func _chosen() -> Node:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	return nodes[0] if nodes.size() == 1 else null


func _update_move_button() -> void:
	var node := _chosen()
	move_button.disabled = node == null or Mover.problem_with(node) != ""
	# Outlines and handles depend on what is selected.
	var root := EditorInterface.get_edited_scene_root()
	if root != null:
		for mover in Mover.all_under(root): mover.update_gizmos()


## Adds a Mover to an object as one undo step and selects it, so its handles show.
func make_it_move(node: Node) -> Mover:
	if node == null or Mover.problem_with(node) != "":
		dock.tell(Mover.problem_with(node) if node != null else "Select one object first.", dock.CAUTION)
		return null
	var mover := Mover.new()
	mover.name = "Mover"
	var undo := get_undo_redo()
	undo.create_action("Make %s move" % node.name, UndoRedo.MERGE_DISABLE, node)
	undo.add_do_method(node, "add_child", mover, true)
	undo.add_do_method(mover, "set_owner", EditorInterface.get_edited_scene_root())
	undo.add_do_reference(mover)
	undo.add_undo_method(node, "remove_child", mover)
	undo.commit_action()
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(mover)
	return mover


func set_mover(mover: Mover, values: Dictionary, title: String) -> void:
	var undo := get_undo_redo()
	undo.create_action(title, UndoRedo.MERGE_ENDS, mover)
	for key: String in values:
		undo.add_do_property(mover, key, values[key])
		undo.add_undo_property(mover, key, mover.get(key))
	undo.commit_action()


func stop_moving(mover: Mover) -> void:
	var object := mover.target()
	mover.stop_preview()
	var undo := get_undo_redo()
	undo.create_action("Stop %s moving" % object.name, UndoRedo.MERGE_DISABLE, object)
	undo.add_do_method(object, "remove_child", mover)
	undo.add_undo_method(object, "add_child", mover, true)
	undo.add_undo_method(mover, "set_owner", mover.owner)
	undo.add_undo_reference(mover)
	EditorInterface.get_selection().clear()
	undo.commit_action()
	EditorInterface.get_selection().add_node(object)


func _show_dock() -> void:
	if is_instance_valid(editor_dock):
		editor_dock.call("make_visible")
	else:
		var parent := dock.get_parent()
		if parent is TabContainer: parent.current_tab = parent.get_tab_idx_from_control(dock)
	dock.look_for_track()


func _process(_dt: float) -> void:
	speed_preview.update(dock.track,dock.selected_points)
	if _probe == null and "--moment-view-probe" in OS.get_cmdline_user_args() and is_instance_valid(dock.track) and dock.track.geometry:
		_probe = load("res://tests/moment_view_probe.gd").new()
		_probe.call("run",self,dock.track)
	if _probe != null or not "--track-editor-probe" in OS.get_cmdline_user_args(): return
	var track := dock.track
	if is_instance_valid(track) and track.scene_file_path.get_file().begins_with("_editor_probe_") and track.geometry != null:
		_probe = load("res://tests/track_editor_probe.gd").new()
		_probe.call("run", self, track)


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not is_instance_valid(dock.track): return AFTER_GUI_INPUT_PASS
	if dock.tool != dock.Tool.NONE and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		dock.use_tool(dock.Tool.NONE)
		return AFTER_GUI_INPUT_STOP
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or event.alt_pressed:
		return AFTER_GUI_INPUT_PASS
	var from := camera.project_ray_origin(event.position)
	var direction := camera.project_ray_normal(event.position)
	if dock.tool == dock.Tool.DRAW_ROAD:
		dock.draw_road_to(from, direction)
		return AFTER_GUI_INPUT_STOP
	if dock.tool == dock.Tool.PLACE_ITEM:
		dock.place_item_under(from, direction)
		return AFTER_GUI_INPUT_STOP
	var node := _marker_near(camera, event.position)
	if node == null or EditorInterface.get_selection().get_selected_nodes().has(node): return AFTER_GUI_INPUT_PASS
	dock.pick(node, event.shift_pressed)
	return AFTER_GUI_INPUT_STOP


## Road points, obstacles and gates can be clicked by their dot at any distance.
func _marker_near(camera: Camera3D, at: Vector2) -> Node3D:
	var best: Node3D
	var scale := EditorInterface.get_editor_scale()
	var nearest := PICK_RADIUS * scale
	for child in dock.track.get_children():
		if not (child is TrackPoint or child is TrackBlocker or child is TrackMarker): continue
		if child is TrackPoint and not dock.track.point_marks_visible: continue
		if camera.is_position_behind(child.position): continue
		var distance := camera.unproject_position(child.position).distance_to(at)
		if child is TrackPoint and distance > POINT_RADIUS * scale: continue
		if distance < nearest:
			nearest = distance
			best = child
	return best


func _forward_3d_force_draw_over_viewport(overlay: Control) -> void:
	if not is_instance_valid(dock.track) or dock.tool == dock.Tool.NONE: return
	var text := "Click to add road · Esc to stop" if dock.tool == dock.Tool.DRAW_ROAD else "Click the road to place: %s · Esc to stop" % dock.item_name()
	var font := overlay.get_theme_default_font()
	var font_size := overlay.get_theme_default_font_size()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var box := Rect2((overlay.size.x - width) * 0.5 - 14, 14, width + 28, font_size + 18)
	overlay.draw_rect(box, Color(0.08, 0.10, 0.13, 0.9))
	overlay.draw_string(font, Vector2(box.position.x + 14, box.position.y + font_size + 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 0.85, 0.25))
