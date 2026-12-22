extends "res://scripts/race/rival_driver.gd"
## Racing inputs only: planned line, braking envelope, drift initiation, thrust
## budget and persistent passing intent. The mech still determines actual motion.
const Line := preload("res://scripts/race/racing_line.gd")
var skill := "expert"
var line: Line
var speeds := PackedFloat32Array()
var _signature := ""
var _pass_offset := 0.0
var _pass_hold := 0.0
var drift_entries := 0
var drift_ticks := 0
var boost_ticks := 0
var _last_drift := false

func configure(level: String, shared_line: Line = null) -> void:
	skill = level
	if course.gap1 <= course.gap0 and level != "classic":
		line = shared_line if shared_line != null else Line.new(course)

func _normal_limit(t: FrameStats, k: float, confidence: float) -> float:
	if k < 0.00012:
		return t.top_speed * t.sustain_speed_factor
	var radius := 1.0 / k
	var v := minf(t.top_speed * t.sustain_speed_factor, sqrt(t.grip * confidence * radius))
	for i in 24:
		var turn := lerpf(t.turn_low, t.turn_high, clampf(v / t.top_speed, 0.0, 1.0))
		if v * k <= turn * confidence or v < 10.0:
			break
		v *= 0.95
	return v

func _plan(m: RacerMech) -> void:
	var t := m.tuning
	var signature := str([skill, t.top_speed, t.grip, t.turn_low, t.turn_high, Game.handling_mode, t.steer_saturation, t.orientation_drift, t.power_slide_grip, t.drift_grip, t.drift_turn, t.drift_min_speed, t.brake, t.sustain_speed_factor, m.boost_mode])
	if signature == _signature:
		return
	_signature = signature
	speeds.resize(line.count)
	var confidence := 0.95 if skill == "expert" else 0.72
	var top := t.top_speed * (t.sustain_speed_factor if m.boost_mode == "sustained" else 1.08)
	if skill == "sport":
		top = minf(top, t.top_speed * 1.02) # voluntary pace target, not a stat change
	for i in line.count:
		var k := absf(line.curvature[i])
		var normal := _normal_limit(t, k, confidence)
		var drift_limit := normal
		if not m.orientation_drift_enabled() and k > 0.00012 and t.drift_grip > t.grip * 1.10:
			drift_limit = minf(sqrt(t.drift_grip * confidence / k), t.drift_turn * confidence / k)
			if drift_limit < t.drift_min_speed + 3.0:
				drift_limit = normal
		speeds[i] = minf(top, maxf(normal, drift_limit))
	# Backward brake envelope; two passes propagate the seam of the closed loop.
	for pass_i in 2:
		for j in range(line.count - 1, -1, -1):
			var next := (j + 1) % line.count
			speeds[j] = minf(speeds[j], sqrt(speeds[next] * speeds[next] + 2.0 * t.brake * confidence * 0.88 * line.ds[j]))

func _speed_at(s: float) -> float:
	var f := fposmod(s, course.length) / line.step
	var j := int(f)
	return lerpf(speeds[j], speeds[(j + 1) % line.count], f - j)

func _passing(m: RacerMech, dt: float) -> float:
	var s := m.progress_s
	var lat := (m.global_position - course.center(s)).dot(course.lateral_dir(s))
	var goal := line.offset_at(s + 20.0)
	var cap := course.road_width(s + 20.0) * 0.5 - 4.5
	var desired := 0.0
	var speed_cap := INF
	_pass_hold = maxf(0.0, _pass_hold - dt)
	if _pass_hold > 0.0:
		desired = _pass_offset
	for p in peers:
		if p == m or not is_instance_valid(p) or not p.is_physics_processing():
			continue
		var ahead := course.delta_s(s, p.progress_s)
		if ahead < 0.0 or ahead > maxf(24.0, m.speed() * 0.65) or absf(p.global_position.y - m.global_position.y) > 5.0:
			continue
		var plat := (p.global_position - course.center(p.progress_s)).dot(course.lateral_dir(p.progress_s))
		if absf(plat - goal - desired) < 5.0 and m.speed() >= p.speed() - 5.0:
			var left := clampf(plat - 7.0, -cap, cap)
			var right := clampf(plat + 7.0, -cap, cap)
			var pick := left if absf(left - goal) < absf(right - goal) else right
			var other := right if pick == left else left
			if absf(pick - plat) < 5.0:
				pick = other
			# Don't choose a lane occupied by a second car alongside us.
			for q in peers:
				if q == p or q == m or not is_instance_valid(q) or not q.is_physics_processing():
					continue
				if absf(course.delta_s(s, q.progress_s)) < 20.0:
					var qlat := (q.global_position - course.center(q.progress_s)).dot(course.lateral_dir(q.progress_s))
					if absf(qlat - pick) < 4.0 and absf(other - plat) >= 5.0:
						pick = other
			if absf(pick - plat) >= 5.0:
				desired = pick - goal
				_pass_hold = 0.85
			if ahead < maxf(6.0, (m.speed() - p.speed()) * 0.55 + 5.0) and absf(plat - lat) < 3.6:
				speed_cap = minf(speed_cap, p.speed() + maxf(0.0, ahead - 5.0))
	_pass_offset = move_toward(_pass_offset, desired, dt * 12.0)
	return speed_cap

func drive(m: RacerMech) -> Dictionary:
	# The original obstacle/ramp course still needs its bespoke route and jet plan.
	if line == null or skill == "classic":
		return super.drive(m)
	_plan(m)
	var t := m.tuning
	var dt := m.get_physics_process_delta_time()
	var s := m.progress_s
	var spd := m.speed()
	var pass_cap := _passing(m, dt)
	var look := clampf(spd * 0.38, 13.0, 42.0)
	var ts := s + look
	var target := line.point_at(ts)
	var allowed := course.road_width(ts) * 0.5 - 3.5
	var offset := clampf(line.offset_at(ts) + lane * 0.12 + _pass_offset, -allowed, allowed)
	if course is AuthoredCourse:
		offset = (course as AuthoredCourse).data.safe_offset(ts,offset)
	target += course.lateral_dir(ts) * (offset - line.offset_at(ts))
	var to := target - m.global_position
	to.y = 0.0
	var h := Vector3(m.heading.x, 0.0, m.heading.z).normalized()
	var v := Vector3(m.velocity.x, 0.0, m.velocity.z)
	var ang := h.signed_angle_to(to.normalized(), Vector3.UP) if to.length() > 0.5 else 0.0
	# Compensate for velocity lag without directly rotating velocity.
	var slip_ang := v.normalized().signed_angle_to(h, Vector3.UP) if spd > 8.0 else 0.0
	var steer := clampf(-ang * 2.8 - slip_ang * 0.32, -1.0, 1.0)
	var k := line.curvature_at(s + clampf(spd * 0.16, 4.0, 16.0))
	var target_speed := minf(_speed_at(s + clampf(spd * 0.10, 3.0, 12.0)), pass_cap)
	if absf(ang) > 0.55:
		target_speed = minf(target_speed, maxf(18.0, spd * 0.78))
	var normal_limit := _normal_limit(t, absf(k), 0.98)
	var drift_usable := not m.orientation_drift_enabled() and t.drift_grip > t.grip * 1.10 and spd > t.drift_min_speed + 1.0
	var wants_drift := drift_usable and absf(k) > 0.002 and spd > normal_limit * (0.78 if m.drifting else 0.95) and absf(ang) < 0.60 and m.grounded and not is_finite(pass_cap) and spd <= target_speed + (6.0 if m.drifting else 4.0)
	var throttle := 1.0
	var brake := 0.0
	if spd > target_speed + 1.2:
		throttle = 0.0
		brake = clampf((spd - target_speed) / 8.0, 0.12, 1.0)
		log_brake += 1
	elif spd > target_speed - 0.5:
		throttle = 0.2
	if wants_drift:
		if m.drifting:
			brake = 1.0
		elif m.brake_in > 0.5:
			# The real control requires a new L2 press after steering.
			brake = 0.0
		else:
			steer = -signf(k) * maxf(0.56, absf(steer)) if absf(steer) < 0.56 else steer
			brake = 1.0
		throttle = 1.0 if spd < target_speed - 1.0 else 0.2
	elif m.drifting:
		# Release immediately to restore ordinary braking when we need to slow.
		brake = 0.0
		throttle = 0.0 if spd > target_speed else throttle
	elif brake > 0.5 and not m.drifting and m.brake_in <= 0.5 and absf(steer) > 0.5:
		# Avoid accidentally invoking the low-grip legacy drift when braking.
		steer = signf(steer) * 0.49
	var boost := m.grounded and spd < target_speed - 3.0 and absf(ang) < 0.24 and (brake < 0.05 or m.drifting) and not is_finite(pass_cap) and m.fuel > t.fuel_max * (0.06 if skill == "expert" else 0.25)
	# Use acceleration to leave corners and spend on straights, not just at top speed.
	if boost:
		throttle = 1.0
		boost_ticks += 1
	if m.drifting:
		drift_ticks += 1
		if not _last_drift:
			drift_entries += 1
	_last_drift = m.drifting
	_pulse_wait = maxf(0.0, _pulse_wait - dt)
	var pulse := boost and _pulse_wait <= 0.0 and absf(steer) < 0.3
	if pulse:
		_pulse_wait = t.qb_cooldown + 0.1
	var side := _passing_shunt(m, offset, k, ang)
	if side != 0.0:
		boost = false
		pulse = false
	return {"throttle": throttle, "steer": steer, "brake": brake, "jump": false, "boost": boost, "qb": pulse, "side": side}


## An opportunistic lateral input, not a mandatory racing-line speed bonus.
## Reserve charge, predict rough stopping distance, avoid walls and occupied lanes.
func _passing_shunt(m: RacerMech, goal: float, curvature: float, angle: float) -> float:
	if Game.handling_mode != "momentum" or skill != "expert" or _pass_hold <= 0.0:
		return 0.0
	var t := m.tuning
	if not m.grounded or m.side_cd > 0.0 or m.side_remaining > 0.0 or m.fuel < t.side_cost + t.fuel_max * 0.20 or m.speed() < 35.0 or absf(curvature) > 0.003 or absf(angle) > 0.35:
		return 0.0
	var s := m.progress_s
	var right := course.lateral_dir(s)
	var lat := (m.global_position - course.center(s)).dot(right)
	var lateral_v := m.velocity.dot(right)
	var delta := goal - lat
	if absf(delta) < 5.0 or absf(lateral_v) > 3.0:
		return 0.0
	var direction := signf(delta)
	var travel := t.side_delta_v * t.side_duration * 0.5 + pow(t.side_delta_v + absf(lateral_v), 2.0) / (2.0 * maxf(t.grip, 1.0))
	var endpoint := lat + direction * travel
	if absf(endpoint) > course.road_width(s + m.speed() * 0.35) * 0.5 - 4.5 or travel > absf(delta) + 3.0:
		return 0.0
	if course is AuthoredCourse and not (course as AuthoredCourse).data.offset_clear(s+m.speed()*0.35,endpoint): return 0.0
	for peer in peers:
		if peer == m or not is_instance_valid(peer) or not peer.is_physics_processing():
			continue
		if absf(course.delta_s(s, peer.progress_s)) < 15.0 and absf(peer.global_position.y - m.global_position.y) < 5.0:
			var peer_lat := (peer.global_position - course.center(peer.progress_s)).dot(course.lateral_dir(peer.progress_s))
			if peer_lat >= minf(lat, endpoint) - 4.0 and peer_lat <= maxf(lat, endpoint) + 4.0:
				return 0.0
	return direction * signf(m.heading.cross(m.floor_n).dot(right))
