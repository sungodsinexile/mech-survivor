extends "res://scripts/race/course_driver.gd"
## Original proving-ground route fallback for Predictive pilots. The jump and
## mesa require the bespoke jet plan until the predictive planner supports flight.
## Only ordinary player inputs are produced.
var lane := 0.0
var peers: Array[RacerMech] = []


func drive(m: RacerMech) -> Dictionary:
	var blocked := false
	var lateral := (m.global_position - course.center(m.progress_s)).dot(course.lateral_dir(m.progress_s))
	for p in peers:
		if p == m or not is_instance_valid(p) or not p.is_physics_processing():
			continue
		var ds := course.delta_s(m.progress_s, p.progress_s)
		if ds < 0.0 or ds > 33.0 or absf(p.global_position.y - m.global_position.y) > 5.0:
			continue
		var other_lat := (p.global_position - course.center(p.progress_s)).dot(course.lateral_dir(p.progress_s))
		if absf(other_lat - lateral) < 5.0 and m.speed() >= p.speed() - 4.0:
			blocked = ds < 10.0 and absf(other_lat - lateral) < 3.5
			break
	var d := super.drive(m)
	if blocked:
		d["throttle"] = 0.0
		if absf(float(d["steer"])) < 0.45:
			d["brake"] = maxf(float(d["brake"]), 0.6)
	# Preserve energy for the chasm and mesa rather than forward boost.
	d["boost"] = false
	return d
