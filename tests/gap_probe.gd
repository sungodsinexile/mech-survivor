extends "res://tests/probe_base.gd"
## Does the speed Track Lab prints for a gap match real flights? Build the course first:
##   godot --headless --path . -- --test=res://tests/a_to_b_probe.gd --build --gaps
##   godot --headless --fixed-fps 60 --path . -- --course=custom__track_probe_ab --shared-tuning --test=res://tests/gap_probe.gd
## Each frame leaves every lip a little above the printed speed, which must clear it, and well
## below, which must not.

func _run() -> void:
	await _frames(4)
	var c := race.course as AuthoredCourse
	check("course has gaps", c != null and c.data.gaps.size() == 3)
	for frame_id in ["light", "medium", "heavy"]:
		_set_frame(frame_id)
		for gap in c.data.gaps:
			for factor: float in [1.1, 0.7]:
				var before := player.falls
				var speed: float = gap.speed * factor
				await _place(gap.s0 - 57.0, speed)
				var takeoff := 0.0
				var landed := false
				for i in 60 * 9:
					# Hold the speed up the ramp; only the flight is being tested.
					if player.progress_s < gap.s0 - 2.0: player.velocity = player.velocity.normalized() * speed
					if player.global_position.y < minf(gap.lip_y, gap.landing_y) - 10.0 and player.progress_s < gap.s1 or player.falls > before: break
					if player.progress_s > gap.s0 and takeoff == 0.0: takeoff = player.speed()
					if player.grounded and player.progress_s > gap.s1 + 1.0:
						landed = true
						break
					await _frames(1)
				check("%s, %d m gap, %d m drop: %s" % [frame_id, roundi(gap.s1 - gap.s0), roundi(gap.lip_y - gap.landing_y), "clears it above the printed speed" if factor > 1.0 else "falls short well below it"], takeoff > 1.0 and landed == (factor > 1.0), "printed %d, left at %d km/h" % [roundi(gap.speed * 3.6), roundi(takeoff * 3.6)])
	# From a standstill at the last checkpoint before each gap, driven by the rivals' pilot.
	for frame_id in ["light", "medium", "heavy"]:
		_set_frame(frame_id)
		for gap in c.data.gaps:
			var restart := c.start_s
			for s in c.checkpoints:
				if s < gap.s0: restart = s
			var before := player.falls
			await _place(restart, 0.0)
			var driver: RefCounted = RacePack.Predictive.new(c)
			driver.configure(RacePack.Line.new(c))
			var peers: Array[RacerMech] = [player]
			driver.peers = peers
			player.bot = driver
			for i in 60 * 25:
				if player.falls > before or player.progress_s > gap.s1 + 40.0 and player.grounded: break
				await _frames(1)
			player.bot = null
			check("%s restarts %d m before the %d m gap and clears it" % [frame_id, roundi(gap.s0 - restart), roundi(gap.s1 - gap.s0)], player.falls == before and player.progress_s > gap.s1)
	print("=== GAP DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
