extends RefCounted
## Fast/Momentum-first movement controller. Lane/traffic decisions remain in the driver.
const Route := preload("res://scripts/race/fast_route.gd")
const PropulsionIntent := preload("res://scripts/race/momentum_propulsion_intent.gd")
var _gap_hop := false
var target_speed := 0.0
var last_mode := ""

func reset() -> void:
	_gap_hop=false

func flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)

func controls(m: RacerMech, course: Course, policy_route: Route, profile: PackedFloat32Array, momentum: bool, allow_propulsion: bool, s: float, lateral: float, v: Vector3, speed: float, h: Vector3, lane_extra: float, traffic_cap: float, blocked: bool, preview: bool = false, economy: bool = false, previous_vector: Vector2 = Vector2.ZERO) -> Dictionary:
	var t := m.tuning
	var look := clampf(speed*0.48,12.0,50.0)
	if preview and m.grounded: look=clampf(speed*0.65,15.0,85.0)
	var gap := {}
	if course is AuthoredCourse:
		var openings: Array = course.data.gaps
		if course.ground!=null: openings = openings + course.ground.holes
		for g in openings:
			var ahead := course.delta_s(s,float(g.s0))
			if ahead<maxf(45.0,speed*0.65) and ahead>-(float(g.s1)-float(g.s0)+18.0):
				gap=g
				break
	if gap.is_empty(): _gap_hop=false
	# A declared hole is a jump, not a pair of ground corners. Aim at
	# the prepared clear landing, not at the fictitious road inside it.
	var gap_active := not gap.is_empty()
	var to := flat(policy_route.point(float(gap.s1)+14.0 if gap_active else s+look,lane_extra)-m.global_position)
	var desired := to.normalized() if to.length()>0.5 else h
	var travel := v.normalized() if speed>4.0 else h
	var angle := h.signed_angle_to(desired,Vector3.UP)
	var demand := travel.signed_angle_to(desired,Vector3.UP)
	var steer := clampf(-angle*2.8,-1.0,1.0)
	var vector := Vector2.ZERO
	var reserve := t.armor_max*0.32
	var budget := m.fuel+maxf(0.0,m.armor_charge-reserve)
	var holding := m.propulsion_committed or m._hybrid_held
	var charged := allow_propulsion and budget>(0.12 if holding else t.hybrid_ignition_cost+0.12) and (holding or m.can_begin_propulsion())
	var mode := "attack"
	var brake := 0.0
	var throttle := 1.0
	var top := t.boost_speed_ceiling(m.velocity if speed>1.0 else m.heading,m.floor_n if m.grounded else Vector3.UP)
	var corner := policy_route.target_speed(profile,s+clampf(speed*0.10,1.0,10.0))
	var goal := minf(corner,traffic_cap)
	if blocked: goal=minf(goal,20.0)
	var jump := false
	if not m.grounded:
		# Let the crest launch happen. Steer toward the route and correct
		# actual lateral error; no jet spam or prediction of contact loss.
		mode="air"
		steer=clampf(-angle*3.5,-1.0,1.0)
		if charged and Game.boost_input_mode=="hybrid" and absf(demand)>0.12 and desired.dot(travel)>0.35:
			var right := h.cross(Vector3.UP)
			vector=Vector2(signf(desired.dot(right)-travel.dot(right)),0.0)
		elif charged and absf(angle)<0.18 and absf(demand)<0.14 and speed<minf(top-2.0,top if momentum else goal):
			vector=Vector2.UP
	elif momentum:
		# Advisory speed, not a hard limiter: actual trajectory and available
		# road decide the response. An ordinary uphill/downhill never brakes by itself.
		var limit := maxf(0.0,policy_route.corridor.limit(s))
		var outward_speed := signf(lateral)*v.dot(flat(course.lateral_dir(s)).normalized())
		var edge_risk := outward_speed > 6.0 and limit-absf(lateral) < maxf(2.0,outward_speed*0.22)
		var bad_heading := absf(demand)>1.05 and speed>t.drift_min_speed
		var traffic_risk := is_finite(traffic_cap) and speed>traffic_cap+5.0
		var lead := clampf(demand*0.55,-0.30,0.30)
		var turn_steer := clampf(-(angle+lead)*2.8,-1.0,1.0)
		var enter := not m.drifting and m.brake_in<0.5 and absf(turn_steer)>0.56 and absf(demand)>0.12
		var keep := m.drifting and absf(turn_steer)>0.30 and absf(demand)>0.06
		var uphill := m.floor_n.y < 0.998 and m.velocity.y > 1.0
		var advisory := corner*1.14
		if preview and not gap_active:
			# The cached envelope already back-propagates braking distance.
			# Read ahead in time instead of waiting until turn-in, and retain
			# the original allowance for imperfect curvature estimates.
			advisory=minf(advisory,policy_route.target_speed(profile,s+clampf(speed*0.30,10.0,45.0))*1.14)
			enter=enter and absf(demand)>0.28
			keep=keep and absf(demand)>0.12
		var turning := absf(demand)>0.10 or absf(angle)>0.18
		if blocked or traffic_risk or edge_risk or bad_heading:
			# Genuine recovery/obstacle/traffic emergency, not a table-speed error.
			mode="blocked" if blocked else ("traffic" if traffic_risk else "recovery brake")
			throttle=0.0
			brake=clampf((speed-traffic_cap)/12.0,0.0,1.0) if traffic_risk and not blocked and not edge_risk and not bad_heading else 0.85
			if m.drifting: brake=0.0
			elif absf(steer)>0.49: steer=signf(steer)*0.49
		elif preview and not gap_active and speed>advisory+8.0 and absf(turn_steer)<0.48 and not m.drifting:
			# Early, modest straight-line braking avoids a brake-triggered
			# drift on turn-in. Never reduce speed for slope alone.
			mode="preview brake"
			throttle=0.0
			brake=clampf((speed-advisory-4.0)/24.0,0.0,0.72)
		elif speed>t.drift_min_speed+2.0 and (enter or keep):
			# Drift is a technique for carrying excess speed through a corner.
			steer=turn_steer
			brake=1.0
			mode="drift"
		elif speed>advisory and (turning or preview) and (not uphill or preview):
			throttle=0.0
			mode="coast"
		if not blocked and not traffic_risk and charged:
			var correct := absf(demand)>0.15 and (mode=="drift" or edge_risk or bad_heading or absf(lateral-policy_route.offset_at(s)-lane_extra)>4.0)
			if correct and Game.boost_input_mode=="hybrid" and desired.dot(travel)>0.1:
				var right := h.cross(Vector3.UP)
				var sign_x := signf(desired.dot(right)-travel.dot(right))
				vector=Vector2(sign_x,-1.0 if speed<advisory and absf(angle)<0.5 and not edge_risk else 0.0)
			elif not edge_risk and not bad_heading and mode not in ["coast","preview brake"] and absf(angle)<0.22 and absf(demand)<0.17 and speed<minf(top-1.0,advisory):
				vector=Vector2.UP
		goal=minf(top,advisory)
		if economy and not gap_active and Game.boost_input_mode=="hybrid":
			vector=PropulsionIntent.forward_intent(vector, m._hybrid_held, previous_vector, charged, mode, speed, goal, top, angle, demand, t.hybrid_kick_accel*t.hybrid_falloff*0.5)
	else:
		var edge := absf(lateral)>maxf(2.0,policy_route.corridor.limit(s)-3.0)
		var recover := absf(angle)>0.85 or edge
		if recover: goal=minf(goal,maxf(18.0,speed*0.78))
		var excess := speed-goal
		# Hard braking ahead of genuine horizontal corners/traffic only.
		if excess>3.0 or blocked:
			brake=clampf(maxf(excess,0.0)/12.0,0.0,1.0)
			throttle=0.0 if brake>0.05 else 1.0
			if not m.drifting and absf(steer)>0.49: steer=signf(steer)*0.49
			mode="blocked" if blocked else ("traffic" if traffic_cap<corner else "corner brake")
			if m.drifting: brake=0.0
		else:
			var lead := clampf(demand*0.55,-0.30,0.30)
			var turn_steer := clampf(-(angle+lead)*2.8,-1.0,1.0)
			var enter := not m.drifting and m.brake_in<0.5 and absf(turn_steer)>0.56 and absf(demand)>0.12
			var keep := m.drifting and absf(turn_steer)>0.30 and absf(demand)>0.06
			if speed>t.drift_min_speed+2.0 and (enter or keep):
				steer=turn_steer
				brake=1.0
				mode="drift"
			var correct := absf(demand)>0.15 and (recover or mode=="drift" or absf(lateral-policy_route.offset_at(s)-lane_extra)>4.0)
			if charged and correct and Game.boost_input_mode=="hybrid" and desired.dot(travel)>0.1:
				var right := h.cross(Vector3.UP)
				var sign_x := signf(desired.dot(right)-travel.dot(right))
				vector=Vector2(sign_x,-1.0 if excess<0.0 and absf(angle)<0.5 else 0.0)
			elif charged and absf(angle)<0.22 and absf(demand)<0.17 and speed<minf(top-1.0,goal-3.0):
				vector=Vector2.UP
			# A clear straight holds useful thrust through the limit; no re-ignition spam.
			elif charged and holding and absf(angle)<0.18 and absf(demand)<0.14 and goal>=top:
				vector=Vector2.UP
	if gap_active:
		var lip_distance := course.delta_s(s,float(gap.s0))
		if lip_distance>=-1.0 or not m.grounded:
			# Only an actual authored gap overrides the ordinary horizontal
			# corner policy; no false speed limit at the ramp/landing kink.
			mode="gap launch" if m.grounded else "gap flight"
			throttle=1.0
			brake=0.0
			goal=top
			steer=clampf(-angle*3.2,-1.0,1.0)
			if m.grounded and not _gap_hop and lip_distance>=-1.0 and lip_distance<clampf(speed*0.045,1.5,5.0):
				jump=true
				_gap_hop=true
			elif not m.grounded:
				jump=true # real paid jets if reserve permits; never free lift
			if charged and absf(angle)<0.32 and speed<top-1.0:
				vector=Vector2.UP
	target_speed=minf(top,goal)
	last_mode=mode
	return {"throttle":throttle,"steer":steer,"brake":brake,"boost":vector==Vector2.UP,"vector":vector,"jump":jump}
