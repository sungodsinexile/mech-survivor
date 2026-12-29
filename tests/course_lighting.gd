extends Node
## godot --headless res://tests/course_lighting.tscn
const BORA := preload("res://scenes/lighting/bora.tscn")

# Exercise real world selection and style changes without building a track or racers.
class LightingRace extends Race:
	func _ready() -> void: pass

class EmptyCourse extends Course:
	func _ready() -> void: pass

var failed := false

func _ready() -> void:
	var old_style := Game.style
	var old_palette := Game.palette
	for authored_sun in [true, false]:
		for authored_world in [true, false]:
			check_lighting(authored_sun, authored_world)
	Game.style = old_style
	Game.palette = old_palette
	print("FAIL" if failed else "PASS", " course lighting")
	get_tree().quit(1 if failed else 0)

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func check_lighting(authored_sun: bool, authored_world: bool) -> void:
	var race := LightingRace.new()
	add_child(race)
	race.course = EmptyCourse.new()
	race.add_child(race.course)
	var rig := BORA.instantiate() as DirectionalLight3D
	var world := rig.get_node("WorldEnvironment") as WorldEnvironment
	var original := world.environment
	rig.rotation_degrees = Vector3(-25, 75, 0)
	rig.light_energy = 2.75
	if not authored_world:
		world.free()
	elif not authored_sun:
		world.owner = null
		world.reparent(race.course)
	if authored_sun:
		race.course.add_child(rig)
	else:
		rig.free()
	race._environment()
	var worlds := race.find_children("*", "WorldEnvironment", true, false)
	var suns := race.find_children("*", "DirectionalLight3D", true, false)
	check(worlds.size() == 1 and suns.size() == 1, "Expected one sun and one environment")
	if worlds.size() == 1 and suns.size() == 1:
		var sun := suns[0] as DirectionalLight3D
		var env := worlds[0] as WorldEnvironment
		var director := StyleDirector.new()
		race.add_child(director)
		Game.palette = 0
		for style in [Game.STYLE_HAZE_INK, Game.STYLE_PROTOTYPE]:
			Game.style = style
			director._apply_env()
			if authored_world:
				check(env.environment == original, "Style replaced course environment")
			else:
				check(env.environment.adjustment_enabled == (style == Game.STYLE_HAZE_INK), "Default environment failed to change style")
			if authored_sun:
				check(is_equal_approx(sun.light_energy, 2.75) and sun.rotation_degrees.is_equal_approx(Vector3(-25, 75, 0)), "Style replaced course sunlight")
			else:
				check(sun.rotation_degrees.is_equal_approx(Vector3(-52, 35, 0)), "Sun orientation changed")
				check(is_equal_approx(sun.light_energy, 1.45 if style == Game.STYLE_HAZE_INK else 1.0), "Default sun failed to change style")
	race.free()
