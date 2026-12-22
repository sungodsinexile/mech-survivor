extends "res://scripts/race/course_driver.gd"
## A rival uses only ordinary player controls. It sees the course ahead and nearby
## vehicles; no teleport-to-line steering, rubber-banding, or extra acceleration.
var lane := 0.0
var peers: Array[RacerMech] = []
var reserve := 0.35
var _avoid := 0.0
var _block := false
var _pulse_wait := 0.0

func _target_lateral(s: float, m: RacerMech) -> float:
	var base := super._target_lateral(s, m)
	# The legacy obstacle/jump course needs its existing tested route.
	if course.gap1 > course.gap0:
		return base
	if course is AuthoredCourse:
		return (course as AuthoredCourse).data.safe_offset(s,lane+_avoid)
	return clampf(lane + _avoid, -course.road_width(s) * 0.5 + 4.0, course.road_width(s) * 0.5 - 4.0)

func drive(m: RacerMech) -> Dictionary:
	_avoid = 0.0
	_block = false
	var lateral := (m.global_position - course.center(m.progress_s)).dot(course.lateral_dir(m.progress_s))
	for p in peers:
		if p == m or not is_instance_valid(p) or not p.is_physics_processing():
			continue
		var ds := course.delta_s(m.progress_s, p.progress_s)
		if ds < 0.0 or ds > 33.0 or absf(p.global_position.y - m.global_position.y) > 5.0:
			continue
		var other_lat := (p.global_position - course.center(p.progress_s)).dot(course.lateral_dir(p.progress_s))
		if absf(other_lat - lateral) < 5.0 and m.speed() >= p.speed() - 4.0:
			var side := -1.0 if other_lat > lane else 1.0
			var normal_lane := lane + side * 7.0
			if absf(normal_lane) > course.road_width(m.progress_s) * 0.5 - 4.0:
				side = -side
			_avoid = side * 7.0
			_block = ds < 10.0 and absf(other_lat - lateral) < 3.5
			break
	var d := super.drive(m)
	if _block:
		d["throttle"] = 0.0
		# steer first then brake triggers drift; don't intentionally invoke it here.
		if absf(float(d["steer"])) < 0.45:
			d["brake"] = maxf(float(d["brake"]), 0.6)
	# Boost only when near aligned and with a sufficiently straight road ahead.
	# Legacy proving-ground rivals keep their energy for the chasm and mesa.
	var bend := course.forward(m.progress_s).angle_to(course.forward(m.progress_s + 110.0))
	var can_boost := course.gap1 <= course.gap0 and not _block and m.grounded and float(d["brake"]) < 0.05 and absf(float(d["steer"])) < 0.17 and absf(bend) < 0.18 and m.fuel > m.tuning.fuel_max * reserve and m.speed() > 35.0 and m.speed() < m.tuning.top_speed * 1.1
	d["boost"] = can_boost
	_pulse_wait = maxf(0.0, _pulse_wait - m.get_physics_process_delta_time())
	d["qb"] = can_boost and _pulse_wait <= 0.0
	if d["qb"]:
		_pulse_wait = m.tuning.qb_cooldown + 0.1
	return d
