extends Node
## Drives every jump in the piloting laboratory with every frame, full throttle and no
## boost, and prints what happened. Add --shared-tuning to use the saved tuning.
## godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --jump-test
## Add --quick for the design speed only, --road=snap for the old floor snap.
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


## The point of road hold: same road, different frames, different flights.
func _check_road_hold(airs: Dictionary) -> void:
	for id in ["light", "medium", "heavy"]:
		check(id + " rides out a 15 cm bump", airs[id + " Bump / 15 cm"] == 0.0)
		check(id + " rides out a gentle crest", airs[id + " Crest / gentle"] == 0.0)
	for road in ["Rollers / small", "Rollers / large", "Crest / sharp"]:
		print("[jump] air on %s: light %.2f, medium %.2f, heavy %.2f s" % [road, airs["light " + road], airs["medium " + road], airs["heavy " + road]])
		check("lighter frames fly more: " + road, airs["light " + road] > airs["medium " + road] and airs["medium " + road] > airs["heavy " + road])


class ScriptedDriver:
	## Throttle, with a full stop on the brake or one hop at a chosen point.
	var brake_after := INF
	var hop_after := INF
	func drive(mech) -> Dictionary:
		var d: float = 430.0 - mech.global_position.z
		if d > brake_after:
			return {"brake": 1.0}
		if d > hop_after:
			hop_after = INF
			return {"throttle": 1.0, "jump": true}
		return {"throttle": 1.0}


func _lane(jump_name: String) -> int:
	for i in lab.jumps.JUMPS.size():
		if lab.jumps.JUMPS[i].name == jump_name:
			return lab.FIRST_JUMP + i
	return -1


func _check_hold_details() -> void:
	set_frame("light")
	# Losing speed on a climb must not be mistaken for the road falling away.
	lab.scenario = _lane("Kicker / large")
	lab.reset_trial()
	lab.countdown = 0.0
	var stop := ScriptedDriver.new()
	stop.brake_after = 100.0
	lab.player.bot = stop
	var stayed := true
	while lab.player.global_position.z > 430.0 - 140.0:   # the lip is at 148 m
		await get_tree().physics_frame
		stayed = stayed and lab.player.grounded
	check("hard braking on a climb does not launch", stayed)
	lab.scenario = _lane("Kicker / medium")
	lab.reset_trial()
	lab.countdown = 0.0
	lab.player.bot = HoldThrottle.new()
	while lab.player.global_position.z > 430.0 - 75.0:
		await get_tree().physics_frame
	lab.player.velocity *= 0.1   # a wreck, halfway up
	await frames(4)
	check("a crash on a climb does not launch", lab.player.grounded)
	# A hop still works, on the flat and going downhill.
	for spot: Array in [["Hill / smooth", 5.0, "the flat"], ["Hill / smooth", 90.0 + 21.0 + 28.0, "a downhill"]]:
		lab.scenario = _lane(spot[0])
		var hop := ScriptedDriver.new()
		hop.hop_after = spot[1]
		lab.player.bot = hop
		var flights := await drive()
		var air: float = 0.0 if flights.is_empty() else flights[0].air_time
		check("a hop leaves the ground on %s (%.2f s)" % [spot[2], air], air > 0.4 and air < 1.6)
	# Grip follows load, and the slider turns that off.
	lab.scenario = 0
	lab.reset_trial()
	await frames(2)
	var p = lab.player
	p.road_load = 0.0
	var crest: float = p._effective_grip()
	p.road_load = 1.8
	var dip: float = p._effective_grip()
	p.tuning.load_grip = 0.0
	var ignored: float = p._effective_grip()
	check("less grip on a crest, more in a dip", crest < ignored and dip > ignored)
	check("grip slider at zero ignores the road", is_equal_approx(ignored, p.tuning.grip))
	set_frame("light")
	lab.player.bot = HoldThrottle.new()


func _run() -> void:
	await frames(3)
	var wing = lab.jumps
	check("a lane for every jump", wing.lanes.size() == wing.JUMPS.size() and lab.NAMES.size() == lab.FIRST_JUMP + wing.JUMPS.size())
	lab.player.bot = HoldThrottle.new()
	var airs := {}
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
					var air := 0.0
					for flight in flights:
						air += flight.air_time
					airs["%s %s" % [id, jump.name]] = air
					var holds: bool = jump.get("holds", false)
					if jump.get("flies", true) and (Game.road_mode == "hold" or not holds):
						check("%s flies: %s" % [id, jump.name], first.get("air_time", 0.0) > 0.25)
					elif Game.road_mode == "snap":
						check("%s stays down: %s" % [id, jump.name], first.is_empty())
	if Game.road_mode == "hold":
		_check_road_hold(airs)
	Game.lab_entry = 0
	if Game.road_mode == "hold":
		await _check_hold_details()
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
