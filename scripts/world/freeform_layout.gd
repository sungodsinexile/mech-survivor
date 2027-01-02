@tool
class_name FreeformLayout
extends Node3D
## A race layout, separate from the reusable world PackedScene.
## Save under res://layouts/; F6 and Session menu launch it.
@export var display_name := "Freeform race"
@export var world: PackedScene
@export var playable_bounds := AABB(Vector3(-400,-100,-1800),Vector3(800,400,2200))
@export var guide_width := 180.0
const LAUNCH_FILE := "user://freeform_launch.cfg"
const REPORT_FILE := "user://freeform_clearance_report.cfg"

@export_group("Playtest")
@export_tool_button("Drive Track", "Play") var drive_track := _drive.bind(false)
@export_tool_button("Drive Pack", "Play") var drive_pack := _drive.bind(true)
@export_tool_button("Select Next Blocked Marker", "Search") var select_blocked := _select_blocked
var _report_index := 0
var _last_report := ""

var _preview: Node3D
var _last_world: PackedScene

func _ready() -> void:
	if Engine.is_editor_hint():
		_preview_world()
	else:
		_launch.call_deferred()

func _process(_dt: float) -> void:
	if Engine.is_editor_hint() and _last_world != world: _preview_world()

func _preview_world() -> void:
	_last_world = world
	if is_instance_valid(_preview):
		remove_child(_preview)
		_preview.queue_free()
	if world != null:
		_preview = world.instantiate() as Node3D
		if _preview != null:
			_preview.name = "_WorldPreview"
			add_child(_preview)

func _drive(with_rivals: bool) -> void:
	if not Engine.is_editor_hint(): return
	if EditorInterface.get_edited_scene_root()!=self or FreeformCatalog.id_for(scene_file_path).is_empty():
		push_warning("Open this layout as its own saved scene under res://layouts/ first.")
		return
	var problems := issues()
	if not problems.is_empty():
		push_warning("Cannot drive: "+"; ".join(problems))
		return
	# World and layout can both have unsaved changes in different scene tabs.
	EditorInterface.save_all_scenes()
	var cfg := ConfigFile.new()
	cfg.set_value("launch","course",FreeformCatalog.id_for(scene_file_path))
	cfg.set_value("launch","rivals",with_rivals)
	var error := cfg.save(LAUNCH_FILE)
	if error!=OK:
		push_error("Cannot drive: "+error_string(error))
		return
	EditorInterface.play_current_scene()

static func save_clearance_report(id: String, diagnostics: Array[Dictionary]) -> void:
	var cfg := ConfigFile.new()
	cfg.load(REPORT_FILE)
	cfg.set_value(id,"diagnostics",diagnostics)
	var error := cfg.save(REPORT_FILE)
	if error!=OK: push_warning("Could not save clearance report: "+error_string(error))

func _select_blocked() -> void:
	if not Engine.is_editor_hint(): return
	var cfg := ConfigFile.new()
	var id := FreeformCatalog.id_for(scene_file_path)
	if cfg.load(REPORT_FILE)!=OK or not cfg.has_section_key(id,"diagnostics"):
		print("No clearance report for this layout yet. Drive it first.")
		return
	var diagnostics: Array = cfg.get_value(id,"diagnostics",[])
	if diagnostics.is_empty():
		print("Last validation passed for "+display_name+".")
		return
	var signature := str(diagnostics)
	if signature!=_last_report:
		_last_report=signature
		_report_index=0
	var diagnostic: Dictionary = diagnostics[_report_index%diagnostics.size()]
	_report_index+=1
	var marker := get_node_or_null(NodePath(diagnostic.marker))
	print("[last playtest] "+str(diagnostic.message))
	if marker!=null:
		var selection := EditorInterface.get_selection()
		selection.clear()
		selection.add_node(marker)
		EditorInterface.edit_node(marker)
		print("Selected "+str(diagnostic.marker)+". Press F in the 3D viewport to frame it.")
	else:
		print("Marker no longer exists. Launch again to refresh the report.")

func _launch() -> void:
	# The adapter uses a detached instance for source data and moves it into
	# the race with activation disabled, so only a direct F6 launches here.
	if get_parent()!=get_tree().root: return
	var id := FreeformCatalog.id_for(scene_file_path)
	if id.is_empty():
		push_error("Save this race layout under res://layouts/ before F6.")
		get_tree().quit(1)
		return
	Game.course_id = id
	Game.section_test = false
	Game.race_mode = "trial"
	var cfg := ConfigFile.new()
	if cfg.load(LAUNCH_FILE)==OK:
		if cfg.get_value("launch","course","")==id and cfg.get_value("launch","rivals",false):
			Game.race_mode="pack"
			Game.ai_skill="predictive"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LAUNCH_FILE))
	get_tree().change_scene_to_file("res://scenes/race.tscn")

func issues() -> PackedStringArray:
	var errors := PackedStringArray()
	if world == null: errors.append("Assign a world scene.")
	if not transform.is_equal_approx(Transform3D.IDENTITY): errors.append("Layout root must have identity transform.")
	if not get_node_or_null("Start") is Marker3D: errors.append("Add Start (Marker3D).")
	if not get_node_or_null("Finish") is FreeformGate: errors.append("Add Finish (FreeformGate).")
	var guide := get_node_or_null("Guidance")
	if guide == null or guide.get_child_count()<2: errors.append("Guidance needs at least two ordered Marker3D children.")
	else:
		for child in guide.get_children():
			if not child is Marker3D: errors.append("Guidance children must be Marker3D.")
	var grid := get_node_or_null("Grid")
	if grid != null:
		for slot in grid.get_children():
			if not slot is Marker3D: errors.append("Grid children must be Marker3D.")
	var gates := get_node_or_null("Checkpoints")
	if gates != null:
		for gate in gates.get_children():
			if not gate is FreeformGate or not gate.get_node_or_null("Reset") is Marker3D:
				errors.append("Each checkpoint needs a FreeformGate with a Reset Marker3D.")
	if not playable_bounds.has_volume(): errors.append("Playable bounds need positive size.")
	return errors

func _get_configuration_warnings() -> PackedStringArray:
	return issues()
