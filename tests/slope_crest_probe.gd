extends "res://tests/jump_probe.gd"
## Playtest regression for the slope contact fix: tiny crests stay planted
## with the saved Light tune; intentional ramp and drop takeoffs still fly.
## godot --headless --fixed-fps 60 --path . res://tests/slope_crest_probe.tscn
func _run() -> void:
	lab = load("res://scenes/piloting_lab.tscn").instantiate()
	add_child(lab)
	await frames(3)
	lab.player.bot = HoldThrottle.new()
	var t := FrameStats.preset("light")
	TuningStore.apply_file(t, TuningStore.shared_path_for(t))
	lab.player.tuning = t
	for title in ["Bump / 15 cm", "Crest / gentle", "Rollers / small", "Kicker / medium", "Drop / 15 m to downhill"]:
		lab.scenario = _lane(title)
		var flights := await drive()
		var air := 0.0
		for flight in flights:
			air += flight.air_time
		var expect_flight: bool = title.begins_with("Kicker") or title.begins_with("Drop")
		check("%s — %.3f s airborne" % [title, air], air > 0.25 if expect_flight else air < 0.05)
	print("SLOPE CREST PROBE: ", failures, " failures")
	get_tree().quit(1 if failures else 0)
