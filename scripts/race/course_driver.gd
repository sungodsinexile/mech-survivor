extends RefCounted
## Shared course-following driver: drives the proving ground the way a decent player would.
## Aims at a point down the centreline (weaving round the slalom columns and the
## channel rocks), brakes for corners it can't hold (from the frame's grip), and jets
## across the chasm and up to the mesa. Not perfect on purpose: it's the floor of what
## the course should allow, not the ceiling.

var course: Course
var route := "high"         # the split: "high" (mesa), "left" or "right" channel
var use_jets := true
const PilotProfile := preload("res://scripts/race/pilot_profile.gd")
var pilot_profile := PilotProfile.new()
var aggression: float:
	get: return pilot_profile.legacy_aggression
	set(value): pilot_profile.legacy_aggression = value
var drift := false          # drift the hairpin
var jump_at := -1.0         # s to hop at (the mesa lip)
var _jets := false
var log_brake := 0
var slalom_speed := 72.0
var debug := false


func _init(c: Course) -> void:
	course = c


func _target_lateral(s: float, m: RacerMech) -> float:
	var c := course
	var ps := m.progress_s
	# Split section.
	if c.mesa1 > c.mesa0 and s > c.mesa0 - c.RAMP_GAP - c.RAMP_LEN - 120.0 and s < c.mesa1 + 20.0:
		var hw := c.MESA_W * 0.5
		var on_top := m.global_position.y > c.center(ps).y + c.MESA_H - 3.0
		var past_lip := c.delta_s(c.ramp_lip_s(), ps) > -2.0 and c.delta_s(ps, c.mesa1) > 0.0
		if route == "high" and (on_top or not past_lip or not m.grounded):
			return 0.0
		var sd := 1.0 if route == "right" else -1.0
		return sd * (hw + 20.0)
	# Slalom: the next column ahead of *you* decides which side.
	for p in c.slalom:
		var ds := c.delta_s(ps, p["s"])
		if ds > -3.0 and ds < 95.0:
			return -signf(float(p["lateral"])) * 3.0
	return 0.0


func drive(m: RacerMech) -> Dictionary:
	var c := course
	var s := m.progress_s
	var spd := m.speed()
	var t := m.tuning
	var look := clampf(spd * 0.55, 16.0, 55.0)
	var ts := s + look
	var lat := _target_lateral(ts, m)
	var target := c.center(ts) + c.lateral_dir(ts) * lat
	var to := target - m.global_position
	to.y = 0.0
	var h := Vector3(m.heading.x, 0, m.heading.z).normalized()
	var ang := h.signed_angle_to(to.normalized(), Vector3.UP) if to.length() > 0.5 else 0.0
	var steer := clampf(-ang * 2.4, -1.0, 1.0)
	# Speed for the tightest bend ahead.
	var vmax := t.top_speed * 1.2
	var d := 10.0
	while d < 160.0:
		var f0 := c.forward(s + d - 10.0)
		var f1 := c.forward(s + d + 10.0)
		var a := Vector2(f0.x, f0.z).angle_to(Vector2(f1.x, f1.z))
		if absf(a) > 0.01:
			var r := 20.0 / absf(a)
			var v := sqrt(t.grip * aggression * r)
			# ...and no faster than the frame can turn (radius = v / turn rate).
			while v > 20.0 and v / lerpf(t.turn_low, t.turn_high, clampf(v / t.top_speed, 0.0, 1.0)) > r * 0.85:
				v -= 2.0
			# can we brake down to it in d metres?
			var allowed := sqrt(v * v + 2.0 * t.brake * 0.8 * maxf(d - 10.0, 0.0))
			vmax = minf(vmax, allowed)
		d += 8.0
	# The slalom: a 3 m weave holds at ~270 km/h (a 1 m thread is faster, and riskier).
	for p in c.slalom:
		var ds := c.delta_s(s, p["s"])
		if ds > -10.0 and ds < 140.0:
			vmax = minf(vmax, slalom_speed)
			break
	var throttle := 1.0
	var brake := 0.0
	if spd > vmax + 3.0:
		throttle = 0.0
		brake = clampf((spd - vmax) / 10.0, 0.3, 1.0)
		log_brake += 1
	elif spd > vmax:
		throttle = 0.2
	if debug:
		print("    bot s %.0f v %.1f vmax %.1f lat %.1f steer %.2f" % [s, spd, vmax, lat, steer])
	# Jets: across the chasm, and up onto the mesa.
	var jump := false
	if use_jets and c.gap1 > c.gap0 and not m.grounded:
		var in_gap_zone := s > c.gap0 - 15.0 and s < c.gap1 + 10.0
		var lip_y := c.center(c.gap0).y
		var in_mesa_zone := route == "high" and s > c.ramp_lip_s() - 5.0 and s < c.mesa0 + 10.0
		if in_gap_zone and m.global_position.y < lip_y + 4.0:
			jump = true
		elif in_mesa_zone and m.global_position.y < c.center(c.mesa0).y + c.MESA_H + 3.0:
			jump = true
	if jump_at >= 0.0 and m.grounded and absf(c.delta_s(jump_at, s)) < 4.0:
		jump = true
	# Hold the jets once started (the mechanic needs a held button).
	return {"throttle": throttle, "steer": steer, "brake": brake, "jump": jump}
