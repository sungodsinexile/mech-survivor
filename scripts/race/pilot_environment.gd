extends RefCounted
## Shared race-local environment, caches and planning gate. Dynamic geometry is separate.
const BlockerIndex := preload("res://scripts/race/pilot_blocker_index.gd")
const DynamicHazards := preload("res://scripts/race/pilot_dynamic_hazards.gd")
var dynamic: DynamicHazards
const RailOptions := preload("res://scripts/race/pilot_rail_options.gd")
var _rail_options: Array[Dictionary] = []
var _rail_options_built := false
var course: Course
var blocker_index: BlockerIndex
var hazard_cache := {}
var _plan_frame := -1
var _plan_claims := 0

func _init(c: Course) -> void:
	course=c
	dynamic=DynamicHazards.new(c.movers if not c is FreeformCourse else [])

func static_index(blockers: Array[Dictionary]) -> BlockerIndex:
	if blocker_index==null:
		blocker_index=BlockerIndex.new(blockers)
	return blocker_index

func claim_plan(urgent: bool) -> bool:
	var frame := Engine.get_physics_frames()
	if frame!=_plan_frame:
		_plan_frame=frame
		_plan_claims=0
	if _plan_claims>0 and not urgent: return false
	_plan_claims+=1
	return true

func movers() -> Array[Mover]:
	return course.movers

func rails() -> Array[GrindRail]:
	return course.grind_rails

func race_time() -> float:
	return course.movement_time

## Call once open ground has been read: rails were judged against the bare lane until then.
func ground_was_read() -> void:
	_rail_options_built=false
	hazard_cache.clear()

func rail_options(corridor: RefCounted) -> Array[Dictionary]:
	if not _rail_options_built:
		_rail_options_built=true
		_rail_options=RailOptions.build(course,corridor)
	return _rail_options
