extends "res://scripts/race/rival_driver.gd"
## Reactive arcade policy. Only produces the same controller inputs as P1.
## No trajectory rollout, vertical speed cap, grip changes or catch-up speed.
const Route = preload("res://scripts/race/fast_route.gd")
const Corridor = preload("res://scripts/race/pilot_corridor.gd")
var policy_route: Route
var driver_kind := "fast"
var profile := PackedFloat32Array()
var _profile_key := ""
var target_speed := 0.0
var throttle_reason := ""
var brake_reason := ""
var grounded_input_seconds := 0.0
var full_throttle_seconds := 0.0
var selected := {}
var plans := 0
var simulations := 0
var routine_plans := 0
var last_plan_ms := 0.0
var total_plan_usec := 0
var peak_plan_usec := 0
var completed_laps := 0
var phase_offset := 0.0
var allow_propulsion := true
var _lane_extra := 0.0
var _lane_goal := 0.0
var _traffic_cap := INF
var _decision_timer := 0.0
var _launch_remaining := 0.0
var _blocked := false
var _retry_checkpoint := -INF
var _retry_count := 0
var _gap_hop := false

func configure(shared: Route, stats: FrameStats) -> void:
	policy_route=shared
	if shared==null:
		driver_kind="legacy_jump"
		return
	profile=shared.speed_profile(stats)
	_profile_key=shared.profile_key(stats)

func reset_plan() -> void:
	_lane_extra=0.0
	_lane_goal=0.0
	_traffic_cap=INF
	_decision_timer=0.0
	_launch_remaining=0.0
	_blocked=false
	_gap_hop=false

func begin_launch() -> void:
	reset_plan()
	_launch_remaining=0.65+phase_offset

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)

func safe_reset_lane(s: float,m: RacerMech,retry: bool) -> float:
	if policy_route==null: return lane
	if not is_finite(_retry_checkpoint) or absf(course.delta_s(_retry_checkpoint,s))>1.0:
		_retry_count=0
	_retry_checkpoint=s
	if retry: _retry_count+=1
	var base := policy_route.offset_at(s)
	var limit := maxf(0.0,policy_route.corridor.limit(s))
	var choices := [base,base-6.0,base+6.0,base-12.0,base+12.0,0.0]
	for i in choices.size():
		var x := clampf(choices[(i+_retry_count)%choices.size()],-limit,limit)
		var p := policy_route.corridor.point(s,x)
		if not policy_route.corridor.blocker_hit(p,p,Corridor.BODY_RADIUS+1.0).is_empty(): continue
		if peers.any(func(peer): return peer!=m and is_instance_valid(peer) and peer.is_physics_processing() and peer.global_position.distance_squared_to(p)<36.0): continue
		return x
	return clampf(base,-limit,limit)

# One bounded geometric clearance check, not a hypothetical physics simulation.
func _clear(s: float,lateral: float,extra: float,speed: float) -> bool:
	var corridor := policy_route.corridor
	var prev := corridor.point(s,lateral)
	var reach := clampf(speed*0.75,30.0,90.0)
	for i in range(1,5):
		var d := reach*float(i)/4.0
		var station := s+d
		var x := clampf(policy_route.offset_at(station)+extra,-maxf(0.0,corridor.limit(station)),maxf(0.0,corridor.limit(station)))
		var p := corridor.point(station,lerpf(lateral,x,smoothstep(0.0,maxf(12.0,reach*0.6),d)))
		if not corridor.blocker_hit(prev,p,Corridor.BODY_RADIUS+0.8).is_empty(): return false
		prev=p
	return true

func _decide(m: RacerMech,s: float,lateral: float,speed: float) -> void:
	var start := Time.get_ticks_usec()
	var key := policy_route.profile_key(m.tuning)
	if key!=_profile_key:
		profile=policy_route.speed_profile(m.tuning)
		_profile_key=key
	_traffic_cap=INF
	_blocked=false
	var corridor := policy_route.corridor
	var chosen := 0.0
	var front: RacerMech
	var front_d := INF
	for peer in peers:
		if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
		var d := course.delta_s(s,peer.progress_s)
		if d<=0.0 or d>clampf(speed*0.8,20.0,90.0) or d>=front_d: continue
		if absf(peer.global_position.y-m.global_position.y)>7.0: continue
		var px := corridor.lateral(peer.progress_s,peer.global_position)
		if absf(px-(policy_route.offset_at(peer.progress_s)+_lane_extra))<4.5 and m.speed()>peer.speed()-3.0:
			front=peer
			front_d=d
	if _launch_remaining>0.0:
		chosen=lane-policy_route.offset_at(s)
	else:
		var choices := [0.0,-6.0,6.0,-12.0,12.0]
		if front!=null:
			var side := signf(lateral-corridor.lateral(front.progress_s,front.global_position))
			if side==0.0: side=signf(lane) if lane!=0.0 else 1.0
			choices=[side*6.0,-side*6.0,side*12.0,-side*12.0,0.0]
		var found := false
		for x in choices:
			if front!=null and absf(policy_route.offset_at(front.progress_s)+x-corridor.lateral(front.progress_s,front.global_position))<5.0: continue
			if not _clear(s,lateral,x,speed): continue
			chosen=x
			found=true
			break
		if not found:
			if _clear(s,lateral,0.0,speed):
				chosen=0.0
				if front!=null: _traffic_cap=maxf(8.0,front.speed()+maxf(0.0,front_d-7.0)*0.4)
			else:
				_blocked=true
				chosen=_lane_goal
	# Brake only for genuinely imminent traffic if a lane move has not yet cleared it.
	if front!=null and front_d<8.0+maxf(0.0,speed-front.speed())*0.22:
		_traffic_cap=minf(_traffic_cap,maxf(8.0,front.speed()-2.0))
	_lane_goal=chosen
	plans+=1
	var elapsed := Time.get_ticks_usec()-start
	last_plan_ms=elapsed/1000.0
	total_plan_usec+=elapsed
	peak_plan_usec=maxi(peak_plan_usec,elapsed)
	if Game.ai_profile: Game.race_profile.add("planning",elapsed)

func drive(m: RacerMech) -> Dictionary:
	if policy_route==null: return super.drive(m)
	if m.locked or m.spin_t>0.0:
		reset_plan()
		return {"throttle":0.0,"steer":0.0,"brake":0.0}
	var dt := m.get_physics_process_delta_time()
	var t := m.tuning
	var s := policy_route.corridor.racer_station(m)
	var lateral := policy_route.corridor.lateral(s,m.global_position)
	var v := _flat(m.velocity)
	var speed := v.length()
	var h := _flat(m.heading).normalized()
	_launch_remaining=maxf(0.0,_launch_remaining-dt)
	_decision_timer-=dt
	if _decision_timer<=0.0:
		_decision_timer=0.18+phase_offset
		_decide(m,s,lateral,speed)
	_lane_extra=move_toward(_lane_extra,_lane_goal,18.0*dt)
	var momentum := driver_kind == "momentum"
	var look := clampf(speed*0.48,12.0,50.0)
	var gap := {}
	if course is AuthoredCourse:
		for g in course.data.gaps:
			var ahead := course.delta_s(s,float(g.s0))
			if ahead<maxf(45.0,speed*0.65) and ahead>-(float(g.s1)-float(g.s0)+18.0):
				gap=g
				break
	if gap.is_empty(): _gap_hop=false
	# A declared hole is a jump, not a pair of ground corners. Aim at
	# the prepared clear landing, not at the fictitious road inside it.
	var gap_active := not gap.is_empty()
	var to := _flat(policy_route.point(float(gap.s1)+14.0 if gap_active else s+look,_lane_extra)-m.global_position)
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
	var goal := minf(corner,_traffic_cap)
	if _blocked: goal=minf(goal,20.0)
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
		var outward_speed := signf(lateral)*v.dot(_flat(course.lateral_dir(s)).normalized())
		var edge_risk := outward_speed > 6.0 and limit-absf(lateral) < maxf(2.0,outward_speed*0.22)
		var bad_heading := absf(demand)>1.05 and speed>t.drift_min_speed
		var traffic_risk := is_finite(_traffic_cap) and speed>_traffic_cap+5.0
		var lead := clampf(demand*0.55,-0.30,0.30)
		var turn_steer := clampf(-(angle+lead)*2.8,-1.0,1.0)
		var enter := not m.drifting and m.brake_in<0.5 and absf(turn_steer)>0.56 and absf(demand)>0.12
		var keep := m.drifting and absf(turn_steer)>0.30 and absf(demand)>0.06
		var uphill := m.floor_n.y < 0.998 and m.velocity.y > 1.0
		var advisory := corner*1.14
		var turning := absf(demand)>0.10 or absf(angle)>0.18
		if _blocked or traffic_risk or edge_risk or bad_heading:
			# Genuine recovery/obstacle/traffic emergency, not a table-speed error.
			mode="blocked" if _blocked else ("traffic" if traffic_risk else "recovery brake")
			throttle=0.0
			brake=clampf((speed-_traffic_cap)/12.0,0.0,1.0) if traffic_risk and not _blocked and not edge_risk and not bad_heading else 0.85
			if m.drifting: brake=0.0
			elif absf(steer)>0.49: steer=signf(steer)*0.49
		elif speed>t.drift_min_speed+2.0 and (enter or keep):
			# Drift is a technique for carrying excess speed through a corner.
			steer=turn_steer
			brake=1.0
			mode="drift"
		elif speed>advisory and turning and not uphill:
			throttle=0.0
			mode="coast"
		if not _blocked and not traffic_risk and charged:
			var correct := absf(demand)>0.15 and (mode=="drift" or edge_risk or bad_heading or absf(lateral-policy_route.offset_at(s)-_lane_extra)>4.0)
			if correct and Game.boost_input_mode=="hybrid" and desired.dot(travel)>0.1:
				var right := h.cross(Vector3.UP)
				var sign_x := signf(desired.dot(right)-travel.dot(right))
				vector=Vector2(sign_x,-1.0 if speed<advisory and absf(angle)<0.5 and not edge_risk else 0.0)
			elif not edge_risk and not bad_heading and mode!="coast" and absf(angle)<0.22 and absf(demand)<0.17 and speed<minf(top-1.0,advisory):
				vector=Vector2.UP
		goal=minf(top,advisory)
	else:
		var edge := absf(lateral)>maxf(2.0,policy_route.corridor.limit(s)-3.0)
		var recover := absf(angle)>0.85 or edge
		if recover: goal=minf(goal,maxf(18.0,speed*0.78))
		var excess := speed-goal
		# Hard braking ahead of genuine horizontal corners/traffic only.
		if excess>3.0 or _blocked:
			brake=clampf(maxf(excess,0.0)/12.0,0.0,1.0)
			throttle=0.0 if brake>0.05 else 1.0
			if not m.drifting and absf(steer)>0.49: steer=signf(steer)*0.49
			mode="blocked" if _blocked else ("traffic" if _traffic_cap<corner else "corner brake")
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
			var correct := absf(demand)>0.15 and (recover or mode=="drift" or absf(lateral-policy_route.offset_at(s)-_lane_extra)>4.0)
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
	selected["mode"]=mode
	throttle_reason=mode if throttle<0.99 else ""
	brake_reason=mode if brake>0.05 else ""
	if m.grounded:
		grounded_input_seconds+=dt
		if throttle>=0.99: full_throttle_seconds+=dt
	return {"throttle":throttle,"steer":steer,"brake":brake,"boost":vector==Vector2.UP,"vector":vector,"jump":jump}
