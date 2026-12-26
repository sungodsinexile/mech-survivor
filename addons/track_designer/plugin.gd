@tool
extends EditorPlugin
## Registers the Track Lab dock and handles clicks in the 3D view: picking road points from any
## distance, drawing road and placing obstacles. The dock is track_lab_dock.gd; what each edit does
## to the track is scripts/track/track_edit.gd.

const TrackLabDock := preload("res://addons/track_designer/track_lab_dock.gd")
const TrackPointGizmo := preload("res://addons/track_designer/track_point_gizmo.gd")
const PICK_RADIUS := 14.0

var dock: TrackLabDock
var editor_dock: Control
var toolbar_button: Button
var gizmo: TrackPointGizmo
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
	gizmo = TrackPointGizmo.new()
	gizmo.plugin = self
	add_node_3d_gizmo_plugin(gizmo)
	set_input_event_forwarding_always_enabled()
	set_force_draw_over_forwarding_enabled()


func _exit_tree() -> void:
	remove_node_3d_gizmo_plugin(gizmo)
	remove_tool_menu_item("Open FRAMECROSS Track Lab")
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, toolbar_button)
	toolbar_button.queue_free()
	if is_instance_valid(editor_dock):
		call("remove_dock", editor_dock)
		editor_dock.queue_free()
	else:
		remove_control_from_docks(dock)
		dock.queue_free()


func _show_dock() -> void:
	if is_instance_valid(editor_dock):
		editor_dock.call("make_visible")
	else:
		var parent := dock.get_parent()
		if parent is TabContainer: parent.current_tab = parent.get_tab_idx_from_control(dock)
	dock.look_for_track()


func _process(_dt: float) -> void:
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
	var nearest := PICK_RADIUS * EditorInterface.get_editor_scale()
	for child in dock.track.get_children():
		if not (child is TrackPoint or child is TrackBlocker or child is TrackMarker) or camera.is_position_behind(child.position): continue
		var distance := camera.unproject_position(child.position).distance_to(at)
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
