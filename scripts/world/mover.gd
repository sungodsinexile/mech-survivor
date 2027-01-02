@tool
class_name Mover
extends Node3D
## Makes the object it is a child of move. Works on almost anything placed in a Track Lab track or
## a freeform world: a kit piece, a box obstacle, a group, an assembly. Delete it and the object is
## ordinary scenery again. Everything is measured from where the object stands in the editor.
## See docs/MOVING_OBJECTS.md.

enum Movement { SLIDE, SPIN }
const MOVEMENT_NAMES := ["Slide", "Spin"]
const AXIS_NAMES := ["Flat like a turntable", "Upright facing Z", "Upright facing X"]
const SETTINGS := ["movement", "from_offset", "to_offset", "speed", "pause", "ease_time", "axis", "turn_speed", "start_at"]

## Slide goes back and forth between two places. Spin turns on the spot.
@export var movement := Movement.SLIDE:
	set(v):
		movement = v
		notify_property_list_changed()
		_edited()
@export_group("Slide")
## One end of the slide, measured from where the object stands.
@export var from_offset := Vector3.ZERO:
	set(v):
		from_offset = v
		_edited()
## The other end of the slide, measured from where the object stands.
@export var to_offset := Vector3(20, 0, 0):
	set(v):
		to_offset = v
		_edited()
## How fast it slides, once it is up to speed.
@export_range(0.5, 100, 0.5, "or_greater", "suffix:m/s") var speed := 4.0:
	set(v):
		speed = maxf(0.05, v)
		_edited()
## How long it waits at each end.
@export_range(0, 30, 0.1, "or_greater", "suffix:s") var pause := 0.5:
	set(v):
		pause = maxf(0.0, v)
		_edited()
## How long it takes to get up to speed, and to slow down again. 0 starts and stops dead.
@export_range(0, 5, 0.1, "or_greater", "suffix:s") var ease_time := 1.0:
	set(v):
		ease_time = maxf(0.0, v)
		_edited()
@export_group("Spin")
## Which way it turns. The pivot is the object's own origin.
@export_enum("Flat like a turntable", "Upright facing Z", "Upright facing X") var axis := 0:
	set(v):
		axis = clampi(v, 0, 2)
		_edited()
## Negative turns the other way.
@export_range(-360, 360, 1, "or_greater", "or_less", "suffix:°/s") var turn_speed := 30.0:
	set(v):
		turn_speed = v
		_edited()
@export_group("")
## Where in its movement it is when the race starts. 0 is the first end, 0.5 the other end.
@export_range(0, 1, 0.01) var start_at := 0.0:
	set(v):
		start_at = clampf(v, 0.0, 1.0)
		_edited()
## Runs a see-through copy in the editor. Your object stays where it is.
@export_tool_button("Preview / stop", "Play") var preview_button := toggle_preview

## Set by the race, which then runs the clock. Alone in a scene, the Mover keeps its own time.
var driven := false
var rest: Transform3D
var _has_rest := false
var _time := 0.0
var _bodies: Array[StaticBody3D] = []
var _ghost: Node3D


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	if Engine.is_editor_hint() or target() == null: return
	rest = target().transform
	_has_rest = true
	for body: StaticBody3D in target().find_children("*", "StaticBody3D", true, false): _bodies.append(body)
	if target() is StaticBody3D: _bodies.append(target())
	set_physics_process(true)
	set_time(0.0)


func _physics_process(dt: float) -> void:
	if driven: return
	if Game.ui_open: return
	_time += dt
	set_time(_time)


func target() -> Node3D:
	return get_parent() as Node3D


func _edited() -> void:
	if is_inside_tree() and Engine.is_editor_hint(): update_gizmos()


func _validate_property(property: Dictionary) -> void:
	var only: Array = ["from_offset", "to_offset", "speed", "pause", "ease_time"] if movement == Movement.SPIN else ["axis", "turn_speed"]
	if property.name in only: property.usage = PROPERTY_USAGE_STORAGE


func _get_configuration_warnings() -> PackedStringArray:
	return PackedStringArray([problem_with(get_parent(), self)]) if problem_with(get_parent(), self) != "" else PackedStringArray()


## Why a node cannot be made to move, or "". `except` is a Mover already on it.
static func problem_with(node: Node, except: Mover = null) -> String:
	if not node is Node3D: return "Put the Mover on an object in the 3D view."
	if node is Mover: return "This is already a Mover. Select the object instead."
	if node is TrackPoint or node is TrackMarker or node is TrackLayout or node is TrackResetVolume: return "Road, gates and the track itself can't move. Pick an object placed on or beside the road."
	if node is FreeformTerrain or node is TerrainStamp: return "Terrain can't move. Pick an object placed on it."
	if node.owner == null and node.is_inside_tree() and Engine.is_editor_hint(): return "The whole scene can't move. Pick an object inside it."
	var other := on(node)
	if other != null and other != except: return "This already has a Mover."
	return ""


## The Mover on this node, if it has one.
static func on(node: Node) -> Mover:
	if node == null: return null
	for child in node.get_children():
		if child is Mover: return child
	return null


## True if this node, or anything it belongs to below `ancestor`, moves.
static func moves(node: Node, ancestor: Node = null) -> bool:
	while node != null and node != ancestor:
		if on(node) != null: return true
		node = node.get_parent()
	return false


static func all_under(root: Node) -> Array[Mover]:
	var out: Array[Mover] = []
	if root is Mover: out.append(root)
	for child in root.get_children(): out.append_array(all_under(child))
	return out


func settings() -> Dictionary:
	var out := {}
	for key: String in SETTINGS: out[key] = get(key)
	return out


static func from_settings(values: Dictionary) -> Mover:
	var mover := Mover.new()
	mover.name = "Mover"
	for key: String in values: mover.set(key, values[key])
	return mover


# ------------------------------------------------------------------ the movement itself

func distance() -> float:
	return from_offset.distance_to(to_offset)


func _ramp() -> float:
	return minf(ease_time, distance() / speed)


## Seconds from one end to the other.
func crossing_time() -> float:
	return distance() / speed + _ramp()


## Seconds until it is back where it began, doing the same thing. 0 if it never moves.
func cycle_time() -> float:
	if movement == Movement.SPIN: return 360.0 / absf(turn_speed) if absf(turn_speed) > 0.001 else 0.0
	return 2.0 * (crossing_time() + pause) if distance() > 0.001 else 0.0


## How far along the slide, 0 to 1, a given time into one crossing.
func _along(t: float) -> float:
	var d := distance()
	var ramp := _ramp()
	var total := crossing_time()
	if t <= 0.0: return 0.0
	if t >= total: return 1.0
	if ramp <= 0.0001: return t / total
	if t < ramp: return 0.5 * speed * t * t / ramp / d
	if t > total - ramp: return 1.0 - 0.5 * speed * (total - t) * (total - t) / ramp / d
	return (0.5 * speed * ramp + speed * (t - ramp)) / d


## Offset from where the object stands, `t` seconds after the start.
func slide_offset(t: float) -> Vector3:
	var cycle := cycle_time()
	if movement != Movement.SLIDE or cycle <= 0.0: return from_offset if movement == Movement.SLIDE else Vector3.ZERO
	var here := fposmod(t + start_at * cycle, cycle)
	var leg := crossing_time() + pause
	var k := _along(here) if here < leg else 1.0 - _along(here - leg)
	return from_offset.lerp(to_offset, k)


func _local_axis() -> Vector3:
	return [Vector3.UP, Vector3.BACK, Vector3.RIGHT][axis]


## The object's transform, relative to its parent, `t` seconds after the start.
func pose_at(t: float, resting: Transform3D) -> Transform3D:
	if movement == Movement.SLIDE: return Transform3D(resting.basis, resting.origin + slide_offset(t))
	# Turn the object before its own scale, so a stretched piece turns without shearing.
	var facing := resting.basis.orthonormalized()
	var turn := Basis(_local_axis(), deg_to_rad(turn_speed) * t + start_at * TAU)
	return Transform3D(facing * turn * (facing.inverse() * resting.basis), resting.origin)


func set_time(t: float) -> void:
	if not _has_rest or target() == null: return
	target().transform = pose_at(t, rest)
	# Tell the physics how the surface is moving, so it carries anything standing on it.
	var step := 1.0 / Engine.physics_ticks_per_second
	var around: Transform3D = target().get_parent_node_3d().global_transform if target().get_parent_node_3d() != null else Transform3D.IDENTITY
	if movement == Movement.SLIDE:
		var velocity := around.basis * (slide_offset(t + step) - slide_offset(t)) / step
		for body in _bodies: body.constant_linear_velocity = velocity
	else:
		var pivot := target().global_position
		var spin := (around.basis * rest.basis.orthonormalized() * _local_axis()).normalized() * deg_to_rad(turn_speed)
		for body in _bodies:
			body.constant_angular_velocity = spin
			body.constant_linear_velocity = spin.cross(body.global_position - pivot)


# ------------------------------------------------------------------ measuring and previewing

static func _relative(node: Node, ancestor: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while node != null and node != ancestor:
		if node is Node3D: t = (node as Node3D).transform * t
		node = node.get_parent()
	return t


## Box around the solid part of an object, in its own space. Uses what it looks like if nothing is solid.
static func solid_box(node: Node3D) -> AABB:
	if node is TrackBlocker: return AABB(Vector3(-node.size.x * 0.5, 0, -node.size.z * 0.5), node.size)
	var out := AABB()
	var found := false
	for shape: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
		if shape.shape == null or shape.disabled: continue
		var box := _relative(shape, node) * shape.shape.get_debug_mesh().get_aabb()
		out = out.merge(box) if found else box
		found = true
	if found: return out
	for mesh: MeshInstance3D in meshes_of(node):
		var box := _relative(mesh, node) * mesh.get_aabb()
		out = out.merge(box) if found else box
		found = true
	return out if found else AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))


static func meshes_of(node: Node3D) -> Array:
	var out := node.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
		if m.mesh == null: return false
		var up: Node = m
		while up != null and up != node:   # not our own ghost
			if up.has_meta("mover_ghost"): return false
			up = up.get_parent()
		return true)
	if node is MeshInstance3D and node.mesh != null: out.append(node)
	return out


func previewing() -> bool:
	return is_instance_valid(_ghost)


func toggle_preview() -> void:
	if previewing():
		stop_preview()
		return
	if target() == null or not is_inside_tree(): return
	# An unowned copy: it is never saved, and the real object never leaves its place.
	_ghost = Node3D.new()
	_ghost.name = "_MoverPreview"
	_ghost.set_meta("mover_ghost", true)
	_ghost.top_level = true
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(1.0, 0.55, 0.15, 0.6)
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for mesh: MeshInstance3D in meshes_of(target()):
		var copy := MeshInstance3D.new()
		copy.mesh = mesh.mesh
		copy.material_override = look
		_ghost.add_child(copy)
		copy.transform = _relative(mesh, target())
	if target() is TrackBlocker:
		var blocker := target() as TrackBlocker
		var copy := MeshInstance3D.new()
		copy.mesh = TrackGeometry.blocker_mesh({"shape": blocker.shape, "size": blocker.size})
		copy.material_override = look
		_ghost.add_child(copy)
		copy.position.y = blocker.size.y * 0.5
	add_child(_ghost, false, Node.INTERNAL_MODE_BACK)
	_time = 0.0
	set_process(true)
	_process(0.0)


func stop_preview() -> void:
	set_process(false)
	if is_instance_valid(_ghost):
		remove_child(_ghost)
		_ghost.queue_free()
	_ghost = null


func _process(dt: float) -> void:
	if not previewing() or target() == null: return
	_time += dt
	var around := target().get_parent_node_3d()
	_ghost.global_transform = (around.global_transform if around != null else Transform3D.IDENTITY) * pose_at(_time, target().transform)


func _exit_tree() -> void:
	stop_preview()
