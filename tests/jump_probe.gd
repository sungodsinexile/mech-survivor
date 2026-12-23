extends Node
## Drives every jump in the piloting laboratory with every frame, full throttle and no
## boost, and prints what happened. Add --shared-tuning to use the saved tuning.
## godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --jump-test
## Add --quick for the design speed only.
var lab: Node
var failures := 0


class HoldThrottle:
	func drive(_mech) -> Dictionary:
		return {"throttle": 1.0}


func _ready() -> void:
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	print("[jump test] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func set_frame(id: String) -> void:
	Game.frame_id = id
	lab.player.tuning = TuningStore.runtime_preset(id)


## One run down the current lane. shift moves the start, to vary where the ticks fall.
func drive(shift := 0.0) -> Array:
	lab.reset_trial()
	lab.countdown = 0.0
	lab.player.global_position.z += shift
	lab.player.reset_physics_interpolation()
	for tick in 900:
		await get_tree().physics_frame
		if lab.player.global_position.z < -440.0 or (lab.player.crashes > 0 and not lab.jumps.flights.is_empty()):
			break
	await frames(3)
	return lab.jumps.flights.duplicate(true)


func _run() -> void:
	await frames(3)
	var wing = lab.jumps
	check("a lane for every jump", wing.lanes.size() == wing.JUMPS.size() and lab.NAMES.size() == lab.FIRST_JUMP + wing.JUMPS.size())
	lab.player.bot = HoldThrottle.new()
	for id in ["light", "medium", "heavy"]:
		set_frame(id)
		for entry in ([0] if "--quick" in OS.get_cmdline_user_args() else [0, 1, 2]):
			Game.lab_entry = entry
			for i in wing.JUMPS.size():
				lab.scenario = lab.FIRST_JUMP + i
				var jump: Dictionary = wing.JUMPS[i]
				var flights := await drive()
				var line := "[jump] %-6s %-15s %-32s" % [id, lab.ENTRY_NAMES[entry], jump.name]
				var first: Dictionary = flights[0] if not flights.is_empty() else {}
				if first.is_empty():
					print(line, "stayed down")
				else:
					print(line, "v %3.0f  ang %+3.0f  air %.2f  dist %3.0f  peak %4.1f  past lip %3.0f  impact %2.0f  dv %+3.0f  %s  (%d flights, x %+.0f)" % [first.takeoff_speed, first.takeoff_angle, first.air_time, first.distance, first.peak, first.past_lip, first.impact, first.speed_change, first.result, flights.size(), lab.player.global_position.x - lab.STARTS[lab.scenario].x])
				if entry == 0:
					if jump.get("flies", true):
						check("%s flies: %s" % [id, jump.name], first.get("air_time", 0.0) > 0.25)
					else:
						check("%s stays down: %s" % [id, jump.name], first.is_empty())
	Game.lab_entry = 0
	# The takeoff bug: about 1 run in 25 left the lip with little or no lift, depending
	# only on where the last physics tick fell.
	set_frame("light")
	lab.scenario = lab.FIRST_JUMP + 1
	var low := INF
	var high := -INF
	for i in 80:
		var flights := await drive(i * 0.019)
		var angle: float = flights[0].takeoff_angle if not flights.is_empty() else 0.0
		low = minf(low, angle)
		high = maxf(high, angle)
	print("[jump] same jump, 80 starting points: takeoff angle %.2f to %.2f deg" % [low, high])
	check("every run at a ramp takes off the same", high - low < 0.3 and low > 8.0)
	print("[jump test] %d failures" % failures)
	get_tree().quit(1 if failures else 0)
