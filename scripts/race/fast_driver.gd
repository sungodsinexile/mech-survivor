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
var _dynamic_cap := INF
const DynamicTactics := preload("res://scripts/race/pilot_dynamic_tactics.gd")
var dynamic_tactics := DynamicTactics.new()
var _decision_timer := 0.0
var _launch_remaining := 0.0
var _blocked := false
var _retry_checkpoint := -INF
var _retry_count := 0
const MovementControl := preload("res://scripts/race/fast_movement_control.gd")
var movement_control := MovementControl.new()
const RailControl := preload("res://scripts/race/pilot_rail_control.gd")
var rail_control := RailControl.new()
var _rail_active := false
# Actual prior command after dynamic overrides; RacerMech clears vector_in before drive().
var _previous_vector := Vector2.ZERO

func configure(shared: Route, stats: FrameStats) -> void:
	policy_route=shared
	if shared==null:
		driver_kind="legacy_jump"
		return
	if not shared.corridor.environment.rails().is_empty(): shared.corridor.environment.rail_options(shared.corridor)
	profile=shared.speed_profile(stats)
	_profile_key=shared.profile_key(stats)

func reset_plan() -> void:
	_lane_extra=0.0
	_lane_goal=0.0
	_traffic_cap=INF
	_dynamic_cap=INF
	_decision_timer=0.0
	_launch_remaining=0.0
	_blocked=false
	movement_control.reset()
	rail_control.reset()
	_rail_active=false
	_previous_vector=Vector2.ZERO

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
		if not policy_route.corridor.environment.dynamic.hit(p,p,Corridor.BODY_RADIUS+1.0,policy_route.corridor.environment.race_time(),policy_route.corridor.environment.race_time()).is_empty(): continue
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
	_dynamic_cap=INF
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
	if m.grounded:
		var dynamic := dynamic_tactics.decide(policy_route,s,lateral,chosen,speed,m.tuning.brake,front==null and not _blocked)
		chosen=float(dynamic.lane)
		_dynamic_cap=float(dynamic.cap)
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
	var s := policy_route.corridor.racer_station(m)
	var lateral := policy_route.corridor.lateral(s,m.global_position)
	var rail_cmd := rail_control.controls(m,policy_route.corridor,peers,dt,pilot_profile.rail_interest,pilot_profile.traversal_caution)
	if not rail_cmd.is_empty():
		_rail_active=true
		_previous_vector=Vector2.ZERO
		_launch_remaining=0.0
		selected["mode"]=rail_cmd.mode
		target_speed=m.tuning.top_speed
		throttle_reason=str(rail_cmd.mode) if float(rail_cmd.throttle)<0.99 else ""
		brake_reason=str(rail_cmd.mode) if float(rail_cmd.brake)>0.05 else ""
		if m.grounded:
			grounded_input_seconds+=dt
			if float(rail_cmd.throttle)>=0.99: full_throttle_seconds+=dt
		return rail_cmd
	if _rail_active:
		_rail_active=false
		_decision_timer=0.0
		_lane_extra=lateral-policy_route.offset_at(s)
		movement_control.reset()
	var v := _flat(m.velocity)
	var speed := v.length()
	var h := _flat(m.heading).normalized()
	_launch_remaining=maxf(0.0,_launch_remaining-dt)
	_decision_timer-=dt
	if _decision_timer<=0.0:
		_decision_timer=0.18+phase_offset
		_decide(m,s,lateral,speed)
	_lane_extra=move_toward(_lane_extra,_lane_goal,18.0*dt)
	var cmd := movement_control.controls(m,course,policy_route,profile,driver_kind in ["momentum","momentum_preview","momentum_economy"],allow_propulsion,s,lateral,v,speed,h,_lane_extra,_traffic_cap,_blocked,driver_kind in ["momentum_preview","momentum_economy"],driver_kind=="momentum_economy",_previous_vector)
	target_speed=movement_control.target_speed
	var mode := movement_control.last_mode
	if m.grounded and is_finite(_dynamic_cap):
		target_speed=minf(target_speed,_dynamic_cap)
		if speed>=_dynamic_cap-2.0:
			cmd.throttle=0.0
			cmd.boost=false
			cmd.vector=Vector2.ZERO
			cmd.jump=false
			cmd.brake=0.0 if m.drifting else clampf((speed-_dynamic_cap+3.0)/8.0,0.0,1.0)
			if absf(cmd.steer)>0.49: cmd.steer=signf(cmd.steer)*0.49
			mode="moving obstacle"
	_previous_vector=cmd.vector
	selected["mode"]=mode
	throttle_reason=mode if float(cmd.throttle)<0.99 else ""
	brake_reason=mode if float(cmd.brake)>0.05 else ""
	if m.grounded:
		grounded_input_seconds+=dt
		if float(cmd.throttle)>=0.99: full_throttle_seconds+=dt
	return cmd
