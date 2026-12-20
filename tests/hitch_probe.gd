extends "res://tests/probe.gd"
## Frame-time spikes at the big moments (the second breakthrough used to hitch).
##   godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/hitch_probe.gd

var _last := 0
var worst := 0.0
var worst_at := ""


func _measure(label: String, frames: int) -> void:
	worst = 0.0
	_last = Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - _last) / 1000.0
		_last = now
		if ms > worst:
			worst = ms
			worst_at = "%s frame %d" % [label, i]


func _run() -> void:
	await _frames(20)
	var cm := main.get_node("CutterMission")
	var c: Cutter = cm.cutter
	for e in cm.defenders:
		if is_instance_valid(e):
			e.queue_free()
	await _secs(Cutter.HEAD_FRONT * 0.0 + CutterMission.MIN_DRILL + 4.0)
	await _measure("wall 1 breakthrough", 30)
	var w1 := worst
	# run it to the second wall, then clear its guard
	c.s_head = CanyonPath.DRILL_WALLS[1] - Cutter.HEAD_FRONT - 5.0
	player.place_at(Transform3D(Basis.IDENTITY, Cutter.spine(c.s_head - 300.0) + Vector3.UP * 40.0))
	while not c.drilling:
		await get_tree().physics_frame
	await _secs(1.0)
	for i in 3:
		await _secs(2.5)
		for e in cm.defenders:
			if is_instance_valid(e):
				e.queue_free()
	await _secs(CutterMission.MIN_DRILL)
	for e in cm.defenders:
		if is_instance_valid(e):
			e.queue_free()
	while c.stage < 3:
		await get_tree().process_frame
	await _measure("wall 2 breakthrough + gauntlet", 90)
	print("    worst frame: wall 1 %.1f ms; wall 2 %.1f ms (%s)" % [w1, worst, worst_at])
	check("no hitch at the second breakthrough (worst frame under 50 ms headless)", worst < 50.0, "%.1f ms at %s" % [worst, worst_at])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
