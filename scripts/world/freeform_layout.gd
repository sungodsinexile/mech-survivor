@tool
class_name FreeformLayout
extends Node3D
## A race layout, separate from the reusable world PackedScene.
## Save under res://layouts/; F6 and Session menu launch it.
@export var display_name := "Freeform race"
@export var world: PackedScene
@export var playable_bounds := AABB(Vector3(-400,-100,-1800),Vector3(800,400,2200))
@export var guide_width := 180.0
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
