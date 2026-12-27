extends "res://scripts/race/rival_driver.gd"
const FramePerformance := preload("res://scripts/racer/frame_performance.gd")
## Grounded receding-horizon pilot. Predicts ordinary inputs; never changes the mech.
## Original jump course retains the tested bespoke driver as a compatibility mode.
const Line := preload("res://scripts/race/racing_line.gd")
var line: Line
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Settings := preload("res://scripts/race/pilot_settings.gd")
const SIM_DT := 0.10
const STEP_ESCAPE := 18.0
var settings: Settings = Game.pilot_settings
var corridor: Corridor
var selected := {}
var predicted := PackedVector3Array()
var rejected := PackedVector3Array()
var reason := ""
var plans := 0
var unsafe_plans := 0
var shunt_plans := 0
var drift_plans := 0
var drift_seconds := 0.0
var vector_boost_seconds := 0.0
var competitive := true # probe-only ablation; no alternative player physics
var allow_propulsion := true # probe-only: ordinary throttle/steering/drift
var throttle_reason := ""
var grounded_input_seconds := 0.0
var full_throttle_seconds := 0.0
var throttle_limit_seconds := {}
var target_speed := 0.0
var _timer := 0.0
var _side_request := 0.0
var _bias := 0.0
var phase_offset := 0.0
var _overlay: MeshInstance3D
var _debug_label: Label3D
var last_plan_ms := 0.0
var total_plan_usec := 0
var peak_plan_usec := 0
var simulations := 0
var routine_plans := 0
var launch_ticks := 0
var boost_seconds := 0.0
var braking_seconds := 0.0
var brake_reason := ""
var _launch_remaining := 0.0
var _launch_path := {}
var _near_peers: Array[RacerMech] = []
var _traffic_near := false
var _plan_wait := 0.0
var deferred_ticks := 0
var completed_laps := 0
var preview_updates := 0
var familiar_previews := 0
var landing_plans := 0
var landing_hint := {}
var _preview_timer := 0.0
var _landing_timer := 0.0
var _was_airborne := false
var _stall_t := 0.0
var _escape_remaining := 0.0
var _escape_target := {}
var _escape_query_t := 0.0
var escape_attempts := 0
var escape_state := ""
var retry_checkpoint := -INF
var retry_lanes: Array[float] = []
var last_retry_lane := 0.0

# A launch holds the grid lane briefly rather than racing everyone to the apex.
# The phase offset staggers the first full plans too, not just later replans.
func begin_launch() -> void:
	reset_plan()
	_launch_remaining = 0.65 + phase_offset
	_launch_path = {}


func configure(shared_line: Line = null) -> void:
	if course.gap1 <= course.gap0:
		line = shared_line if shared_line != null else Line.new(course)
		corridor = Corridor.new(course,line)
		corridor.margin = settings.margin

func _normal_limit(t: FrameStats, k: float, confidence: float, top: float) -> float:
	if k < 0.00012:
		return top
	var radius := 1.0 / k
	var v := minf(top, sqrt(t.grip * confidence * radius))
	for i in 24:
		var turn := lerpf(t.turn_low, t.turn_high, clampf(v / t.top_speed, 0.0, 1.0))
		if v * k <= turn * confidence or v < 10.0:
			break
		v *= 0.95
	return v



func reset_plan() -> void:
	selected.clear()
	_timer = 0.0
	_side_request = 0.0
	_bias = 0.0
	_launch_remaining = 0.0
	_launch_path.clear()
	_plan_wait=0.0
	_preview_timer=0.0
	_landing_timer=0.0
	_was_airborne=false
	landing_hint.clear()
	_stall_t=0.0
	_escape_remaining=0.0
	_escape_target.clear()
	_escape_query_t=0.0
	escape_state=""
	if corridor!=null: corridor.preview_hint.clear()

func _relative(s: float, origin: float) -> float:
	return origin+course.delta_s(origin,s)

## Speed limits belong to each candidate path, not the old reference line.
func _envelope(path: Dictionary, m: RacerMech, advanced := false) -> PackedFloat32Array:
	var t := m.tuning
	var pts: PackedVector3Array = path.points
	var speeds := PackedFloat32Array()
	var labels := PackedStringArray()
	# The actual road-hold mode applies gravity plus road_hold. Budget only
	# a fraction of that extra acceleration in the advanced candidate.
	var crest_accel := t.gravity
	if advanced and Game.road_mode=="hold":
		crest_accel+=t.road_hold*settings.crest_hold_fraction
	for i in pts.size():
		var station := float(path.start)+i*Corridor.STEP
		var n := course.lateral_dir(station).cross(course.forward(station)).normalized()
		if course is FreeformCourse: n=course.surface_sample(pts[i]).get("normal",n)
		if n.y < 0.0: n = -n
		var travel := pts[mini(i+1, pts.size()-1)]-pts[maxi(i-1, 0)]
		var top := t.boost_speed_ceiling(travel, n)
		var cap := top
		var limiter := "speed ceiling"
		if i > 0 and i < pts.size()-1:
			var a := pts[i]-pts[i-1]
			var b := pts[i+1]-pts[i]
			var af := Vector3(a.x,0,a.z)
			var bf := Vector3(b.x,0,b.z)
			var k := af.angle_to(bf)/maxf(1.0,(af.length()+bf.length())*0.5)
			var confidence := lerpf(settings.confidence, 1.0, 0.8) if advanced else settings.confidence
			cap = minf(cap,_normal_limit(t,k,confidence,top))
			# A thrust-assisted candidate may attempt a faster entry. The rollout,
			# not this heuristic, must prove it can remain within the corridor.
			if advanced and _budget(m,m.fuel,m.armor_charge) > t.fuel_max * settings.reserve and k > 0.00012:
				cap = minf(top, maxf(cap, sqrt((t.grip + (t.hybrid_sustain_accel if Game.boost_input_mode=="hybrid" else t.sustain_accel) * 0.25) / k)))
			if cap<top: limiter="corner"
			# Conservative crest speed, not an assumption of glued ground contact.
			var vertical := (asin(clampf(a.normalized().y,-1,1))-asin(clampf(b.normalized().y,-1,1)))/maxf(1.0,(a.length()+b.length())*0.5)
			# Samples step to the far side's level at an authored hole.
			# Treat that discontinuity as a jump, not a road crest that can
			# be traversed safely at walking speed.
			var gap_lip: bool = course.crosses_gap(station-Corridor.STEP,station+Corridor.STEP)
			if vertical > 0.002 and not gap_lip:
				var crest_cap := sqrt(crest_accel*0.65/vertical)
				if crest_cap<cap:
					cap=crest_cap
					limiter="crest"
			# Local convex crest protection: absolute uphill/downhill grade
			# is not dangerous on its own.
			if course is AuthoredCourse and course.data.version==2 and not gap_lip:
				var s := float(path.start)+i*Corridor.STEP
				var crest := 0.0
				for offset in [-4.0,0.0,4.0]:
					crest=maxf(crest,-course.vertical_curvature(s+offset))
				if crest>0.002:
					var crest_cap := sqrt(crest_accel*0.6/crest)
					if crest_cap<cap:
						cap=crest_cap
						limiter="crest"
		speeds.append(cap)
		labels.append(limiter)
	if not path.complete:
		speeds[-1] = 0.0
		labels[-1]="blocked corridor"
	for i in range(speeds.size()-2,-1,-1):
		var d := pts[i].distance_to(pts[i+1])
		# Downhill gravity eats into the braking budget. Keep the uphill
		# case conservative rather than spending its bonus in the envelope.
		var descent_accel := maxf(0.0, -t.gravity * t.slope_gravity_scale * (pts[i+1]-pts[i]).normalized().y)
		var braking := maxf(1.0, t.brake*(0.90 if advanced else 0.72)-descent_accel)
		var cap := sqrt(speeds[i+1]*speeds[i+1]+2.0*braking*d)
		if cap<speeds[i]:
			speeds[i]=cap
			labels[i]=labels[i+1]
	path["limit_labels"]=labels
	return speeds

func _pace(path: Dictionary, s: float) -> float:
	var speeds: PackedFloat32Array = path.speeds
	var f := clampf((s-float(path.start))/Corridor.STEP,0.0,speeds.size()-1.0)
	var i := int(f)
	return lerpf(speeds[i],speeds[mini(i+1,speeds.size()-1)],f-i)*float(path.pace)

# Pilot policy only: the physics still charges both pools and kills at zero.
# Keep a configurable armor reserve, plus a small buffer for a prepaid ignition.
func _budget(m: RacerMech, fuel: float, armor: float, simulated_commitment: int = -1) -> float:
	var committed := m.propulsion_committed if simulated_commitment < 0 else simulated_commitment == 1
	if not committed:
		var buffer: float = settings.boost_start_buffer if Game.boost_input_mode == "hybrid" else 0.0
		if Game.armor_active_only or buffer > 0.0:
			var threshold := m.propulsion_threshold()
			if fuel < maxf(threshold, minf(m.tuning.fuel_max, threshold + buffer)):
				return 0.0
	if Game.boost_input_mode!="hybrid": return fuel
	var floor := m.tuning.armor_max*settings.armor_reserve
	return fuel+maxf(0.0,armor-floor)




# Held forward/diagonal sectors are evaluated in both live control and rollout.
# The side candidate represents a short deliberate correction, not an automatic kick.
func _sector(cmd: Dictionary, path: Dictionary, m: RacerMech, p: Vector3, v: Vector3, h: Vector3, s: float, budget: float, side: float) -> Vector2:
	if Game.boost_input_mode!="hybrid" or not allow_propulsion or budget<=maxf(m.tuning.fuel_max*0.025,m.tuning.hybrid_ignition_cost+0.05) or bool(path.get("emergency",false)):
		return Vector2.ZERO
	if side!=0.0 and budget>m.tuning.hybrid_ignition_cost+0.1:
		return Vector2(signf(side),-1.0).normalized()
	if float(cmd.brake)>0.05 and not bool(cmd.boost): return Vector2.ZERO
	if str(path.get("mode",""))=="vector" and float(cmd.throttle)>0.5:
		var future := corridor.path_at(path,s+clampf(v.length()*0.55,18.0,60.0))
		var forward := Vector3(h.x,0,h.z).normalized()
		var right := forward.cross(Vector3.UP)
		var error := (future-p-v*0.55).dot(right)
		if absf(error)>3.0 and budget>m.tuning.hybrid_ignition_cost+0.15:
			return Vector2(signf(error),-1.0).normalized()
	return Vector2.UP if bool(cmd.boost) else Vector2.ZERO


func _update_preview(m: RacerMech, dt: float) -> void:
	_preview_timer-=dt
	if _preview_timer>0.0: return
	_preview_timer=0.45
	# Lap one sight-reading still has a short, ordinary preview. Familiarity
	# affects this pilot only, never its position relative to the human.
	var familiar := settings.familiarity and completed_laps>0
	var reach := clampf(m.speed()*(5.0 if familiar else 1.8),100.0,620.0 if familiar else 190.0)
	corridor.margin=settings.margin
	var station := corridor.racer_station(m)
	var fresh := corridor.preview(station,corridor.lateral(m.progress_s,m.global_position),reach)
	corridor.preview_hint=corridor.committed_preview(station,fresh,corridor.preview_hint)
	preview_updates+=1
	if familiar and not corridor.preview_hint.is_empty(): familiar_previews+=1


# Bounded, ordinary-control recovery before asking RacePack to reset. Use
# the committed passing lane, turn while stopped, then crawl along a swept
# waypoint. Re-evaluate only at walking speed, not every physics tick.
func _escape_control(m: RacerMech, dt: float) -> Dictionary:
	if not settings.active_escape:
		_escape_remaining=0.0
		_stall_t=0.0
		escape_state=""
		return {}
	var blocked := not corridor.preview_hint.is_empty() or (not selected.is_empty() and (not bool(selected.complete) or bool(selected.get("emergency",false))))
	if _escape_remaining<=0.0:
		escape_state=""
		if not blocked or m.speed()>5.0:
			_stall_t=0.0
			return {}
		_stall_t+=dt
		if _stall_t<0.9: return {}
		_escape_remaining=4.0
		_escape_query_t=0.0
		_escape_target.clear()
		escape_attempts+=1
	_escape_remaining-=dt
	if _escape_remaining<=0.0:
		_stall_t=-3.0 # allow normal planning before another attempt/reset
		_escape_target.clear()
		_timer=0.0
		escape_state=""
		return {}
	var s := corridor.racer_station(m)
	var lat := corridor.lateral(s,m.global_position)
	var desired := float(corridor.preview_hint.get("lane",line.offset_at(s+24.0)))
	_escape_query_t-=dt
	if not _escape_target.is_empty() and (m.global_position.distance_to(_escape_target.point)<3.5):
		_escape_target.clear()
		_escape_query_t=0.0
	# Once the lateral approach is recovered, hand control back to the
	# ordinary collision-checked planner instead of crawling unnecessarily.
	if m.speed()<15.0 and absf(lat-desired)<2.5 and corridor.link_clear(s,lat,desired,STEP_ESCAPE):
		_escape_remaining=0.0
		_stall_t=0.0
		_timer=0.0
		escape_state="rejoined"
		return {}
	if _escape_query_t<=0.0:
		_escape_query_t=0.30
		if _escape_target.is_empty() or not corridor.blocker_hit(m.global_position,_escape_target.point,Corridor.BODY_RADIUS+0.25).is_empty():
			_escape_target=corridor.escape_waypoint(s,lat,desired,m.global_position)
	var command := {"throttle":0.0,"steer":0.0,"brake":0.0,"boost":false,"vector":Vector2.ZERO,"side":0.0,"goal":10.0,"limit_reason":"escape"}
	if _escape_target.is_empty():
		escape_state="no clear waypoint"
		command.brake=1.0 if m.speed()>1.0 else 0.0
		return command
	var to: Vector3 = _escape_target.point-m.global_position
	to.y=0.0
	var heading := Vector3(m.heading.x,0,m.heading.z).normalized()
	var angle := heading.signed_angle_to(to.normalized(),Vector3.UP)
	var speed := m.speed()
	command.steer=clampf(-angle*2.5,-1.0,1.0)
	# Wait for traffic rather than deliberately drive through a stopped racer.
	for peer in peers:
		if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
		if peer.global_position.distance_squared_to(m.global_position)>400.0: continue
		if Geometry3D.get_closest_point_to_segment(peer.global_position,m.global_position,_escape_target.point).distance_to(peer.global_position)<3.0:
			escape_state="waiting for traffic"
			command.brake=1.0 if speed>1.0 else 0.0
			return command
	if absf(angle)>0.35:
		escape_state="turning"
		# A short paid lateral flick is useful when aligned across a clear
		# escape lane. Do not fire a kick without room for its deceleration.
		if Game.boost_input_mode=="hybrid" and allow_propulsion and speed<2.0 and to.length()>9.0 and absf(angle)>0.8 and absf(angle)<2.2 and m.hybrid_ignition_ready() and _budget(m,m.fuel,m.armor_charge)>m.tuning.hybrid_ignition_cost+0.1:
			var right := heading.cross(Vector3.UP)
			var direction := right*signf(to.dot(right))
			var end := m.global_position+direction*9.0
			var end_s := corridor.project_step(end,s)
			if absf(corridor.lateral(end_s,end))<corridor.limit(end_s) and corridor.blocker_hit(m.global_position,end,Corridor.BODY_RADIUS+settings.margin).is_empty():
				command.vector=Vector2(signf(to.dot(right)),0.0)
				command.boost=true
				escape_state="lateral flick"
		command.brake=1.0 if speed>2.0 else 0.0
	else:
		escape_state="crawling"
		command.throttle=0.30 if speed<minf(10.0,to.length()*1.5) else 0.0
		command.brake=0.45 if speed>minf(12.0,to.length()*2.0) else 0.0
	# Turn/brake at speeds below drift entry, using real steering and throttle.
	return command


# Approximate the touchdown station from real velocity/gravity; no teleport,
# velocity override or extra air authority. If no crossing is predicted, use
# a short ahead point, retaining the selected corridor's lateral target.
func _air_control(m: RacerMech, dt: float) -> Dictionary:
	var flat_v := Vector3(m.velocity.x,0,m.velocity.z)
	var flat_h := Vector3(m.heading.x,0,m.heading.z).normalized()
	var s := m.progress_s
	_landing_timer-=dt
	if not _was_airborne or _landing_timer<=0.0:
		_landing_timer=0.20
		var along := maxf(5.0,flat_v.dot(Vector3(course.forward(s).x,0,course.forward(s).z).normalized()))
		var touchdown := s+clampf(along*0.7,18.0,120.0)
		var airborne_above := false
		for i in range(1,19):
			var t := float(i)*0.15
			var test_s := s+along*t
			if not corridor.closed: test_s=minf(test_s,course.length)
			var y := m.global_position.y+m.velocity.y*t-0.5*m.tuning.gravity*t*t
			var road_y := corridor.point(test_s).y
			if course.in_gap(test_s): continue
			if y>road_y+1.5: airborne_above=true
			elif airborne_above or (i>=2 and m.velocity.y<0.0):
				touchdown=test_s
				break
		var lat := corridor.lateral(s,m.global_position)
		var target_lat := lat
		if not selected.is_empty():
			var relative := _relative(touchdown,float(selected.start))
			if relative>=float(selected.start) and relative<=float(selected.start)+Corridor.STEP*(selected.points.size()-1):
				var chosen := corridor.path_at(selected,relative)
				target_lat=corridor.lateral(touchdown,chosen)
		var hazard := corridor.preview(s,lat,clampf(along*2.7,100.0,370.0))
		if _was_airborne and not str(landing_hint.get("hazard", "")).is_empty() and (hazard.is_empty() or hazard.name==landing_hint.hazard):
			landing_hint.station=touchdown
		elif not hazard.is_empty() and absf(course.delta_s(touchdown,float(hazard.station)))<100.0:
			target_lat=float(hazard.lane)
			landing_hint={"station":touchdown,"lane":target_lat,"hazard":hazard.name}
		elif not corridor.preview_hint.is_empty() and absf(course.delta_s(touchdown,float(corridor.preview_hint.station)))<100.0:
			target_lat=float(corridor.preview_hint.lane)
			landing_hint={"station":touchdown,"lane":target_lat,"hazard":corridor.preview_hint.name}
		else:
			landing_hint={"station":touchdown,"lane":target_lat,"hazard":""}
		landing_hint.lane=clampf(float(landing_hint.lane),-maxf(0.0,corridor.limit(touchdown)),maxf(0.0,corridor.limit(touchdown)))
		landing_plans+=1
	_was_airborne=true
	var target := corridor.point(float(landing_hint.station),float(landing_hint.lane))
	if course is FreeformCourse and not course.link_blocked(target,target,Corridor.BODY_RADIUS+settings.margin).is_empty():
		return {"throttle":0.0,"steer":0.0,"brake":0.0,"boost":false,"vector":Vector2.ZERO,"limit_reason":"unsupported / blocked landing"}
	var to := target-m.global_position
	to.y=0.0
	var desired := flat_v.normalized()
	if to.length()>1.0 and desired.dot(to.normalized())>0.10:
		desired=desired.lerp(to.normalized(),0.70).normalized()
	var steer := clampf(-flat_h.signed_angle_to(desired,Vector3.UP)*2.8,-1.0,1.0)
	var vector := Vector2.ZERO
	# Correct lateral velocity using the normal, paid hybrid thrust only when
	# a landing hazard is identified and the desired trajectory is still ahead.
	if Game.boost_input_mode=="hybrid" and allow_propulsion and not str(landing_hint.hazard).is_empty() and to.length()>12.0 and desired.dot(flat_v.normalized())>0.4:
		var right := flat_h.cross(Vector3.UP)
		var remaining := clampf(to.dot(flat_v.normalized())/maxf(flat_v.length(),10.0),0.2,2.5)
		var error := (to-flat_v*remaining).dot(right)
		if absf(error)>4.0 and _budget(m,m.fuel,m.armor_charge)>m.tuning.hybrid_ignition_cost+0.15:
			vector=Vector2(signf(error),0.0)
	return {"throttle":0.0,"steer":steer,"brake":0.0,"boost":vector!=Vector2.ZERO,"vector":vector,"limit_reason":"landing "+str(landing_hint.hazard) if not str(landing_hint.hazard).is_empty() else "airborne"}


## Pure control law used by both the predictor and the live controller.
func _controls(path: Dictionary, m: RacerMech, p: Vector3, v: Vector3, h: Vector3, s: float, fuel: float, braking: bool, drifting: bool, holding: bool = false, road_n: Vector3 = Vector3.UP) -> Dictionary:
	var speed := v.length()
	var look := clampf(speed*0.40,10.0,36.0)
	var to := corridor.path_at(path,s+look)-p
	var flat := Vector3(to.x,0,to.z)
	var heading := Vector3(h.x,0,h.z).normalized()
	var flat_v := Vector3(v.x,0,v.z)
	var angle := heading.signed_angle_to(flat.normalized(),Vector3.UP) if flat.length()>0.5 else 0.0
	var slip := flat_v.normalized().signed_angle_to(heading,Vector3.UP) if flat_v.length()>4.0 else 0.0
	var steer := clampf(-angle*2.65-slip*0.35,-1.0,1.0)
	var pace_s := s+clampf(speed*0.12,3,12)
	var goal := _pace(path,pace_s)
	var limit_reason := "speed envelope" if path.complete else "blocked corridor"
	# Labels are control inputs, not just debug text. A crest must remain a
	# limit even for the acceleration-first rollout. Inspect both endpoints
	# of the interpolated envelope so a crest cannot disappear between nodes.
	var hard_crest := false
	if path.has("limit_labels"):
		var labels: PackedStringArray = path.limit_labels
		var f := clampf((pace_s-float(path.start))/Corridor.STEP,0.0,labels.size()-1.0)
		var i := int(f)
		var j := mini(i+1,labels.size()-1)
		hard_crest = labels[i]=="crest" or labels[j]=="crest"
		limit_reason = "crest" if hard_crest else labels[roundi(f)]
		if float(path.pace)<0.99: limit_reason = "reduced pace / "+limit_reason
	var emergency := bool(path.get("emergency",false))
	var racing: bool = bool(path.get("acceleration_first",false)) and path.complete and not emergency
	var recovering := absf(angle)>(0.95 if racing else 0.55)
	if recovering:
		goal = minf(goal,maxf(9.0,speed*0.72))
		limit_reason = "heading recovery"
	if emergency:
		goal = 0.0
		limit_reason = "emergency"
	var mode := str(path.get("mode", "grip"))
	if mode == "vector" and not emergency:
		# Rotate with ordinary drift even on an empty energy bar. Lift during
		# the larger rotation; use throttle again once the heading is useful.
		var travel := flat_v.normalized() if flat_v.length() > 4.0 else heading
		var demand := travel.signed_angle_to(flat.normalized(), Vector3.UP) if flat.length()>0.5 else 0.0
		var lead := clampf(demand * 0.70, -0.40, 0.40)
		var steer_vector := clampf(-(angle + lead)*2.65, -1.0, 1.0)
		var enough_charge := allow_propulsion and fuel > m.tuning.fuel_max * settings.reserve
		var begin := not braking and speed > m.tuning.drift_min_speed + 2.0 and absf(steer_vector)>0.58 and absf(demand)>0.15 and speed<goal*1.15
		var hold := drifting and absf(steer_vector)>0.32 and absf(demand)>0.075 and absf(slip)<0.85 and speed<goal*1.18
		if begin or hold:
			var lift := absf(angle+lead)>0.40 or speed>goal*1.05
			var vector_boost := enough_charge and not lift and absf(demand)>0.10
			return {"throttle":0.0 if lift else 1.0,"steer":steer_vector,"brake":1.0,"jump":false,"boost":vector_boost,"side":0.0,"goal":goal,"limit_reason":"drift rotation"}
		# Release drift for the powered exit, rather than coasting by default.
	var top := m.tuning.boost_speed_ceiling(v if not v.is_zero_approx() else h, road_n)
	# The chassis already limits its own thrust at top speed. A clear road's
	# speed ceiling is NOT a reason to lift or brake, even in the fallback.
	var unrestricted: bool = not emergency and path.complete and not hard_crest and not recovering and float(path.pace)>=0.99 and (racing or goal>=top*0.999)
	var throttle := 1.0
	var brake := 0.0
	if not unrestricted:
		# Coast only once there is meaningful excess speed. Do not pulse
		# 20% throttle around an arbitrary speed target.
		var excess := speed-goal
		throttle = 0.0 if excess>0.5 or emergency else 1.0
		brake = clampf(excess/7.0,0.0,1.0)
		if brake>0.05: throttle=0.0
	if course is FreeformCourse and not path.complete and goal<1.0:
		throttle=0.0
		brake=1.0 if speed>0.5 else 0.0
	if brake > 0.5 and not braking and absf(steer)>0.5:
		steer = signf(steer)*0.49 # begin ordinary braking before hard steering
	if drifting:
		brake = 0.0 # release drift before applying a normal brake
	# Boost still respects the envelope and charge reserve; ordinary throttle
	# may exceed the heuristic corner cap only in a swept, validated rollout.
	var open_pace := goal>top*0.96 and _pace(path,s+maxf(36.0,speed*0.7))>top*0.93
	var reserve := settings.reserve*(0.25 if open_pace else 1.0)
	var gap := 1.0 if open_pace else 5.0
	var room_ahead := _pace(path,s+maxf(18.0,speed*0.35))>speed+2.0 or open_pace
	var boost: bool = allow_propulsion and brake<0.05 and throttle>0.99 and absf(angle)<(0.26 if bool(path.get("recoverable_pace",false)) else 0.18) and speed<goal-gap and room_ahead and fuel>m.tuning.fuel_max*reserve and path.complete and not drifting
	# On a validated open road, holding through the speed ceiling costs only
	# delivered acceleration; the chassis already caps thrust. Releasing at
	# goal-gap then re-igniting after drag wastes the prepaid impulse.
	if settings.efficient_propulsion and Game.boost_input_mode=="hybrid" and open_pace and goal>=top*0.999 and _pace(path,s+maxf(36.0,speed*0.7))>=top*0.999 and not hard_crest and not emergency and path.complete and not drifting and not recovering and brake<0.05 and throttle>0.99 and absf(angle)<0.18:
		var enough := fuel > maxf(m.tuning.fuel_max*reserve, FramePerformance.open_road_budget(m.tuning, holding))
		boost = allow_propulsion and enough and (holding or speed < goal-gap)
	return {"throttle":throttle,"steer":steer,"brake":brake,"jump":false,"boost":boost,"side":0.0,"goal":goal,"limit_reason":limit_reason}

## Lightweight simulation of the grounded control law. Real collision/ground contact
## remain solely in RacerMech. Use actual tuning for the ground forces; safety
## belongs in the speed envelope and swept clearance, not imaginary weaker physics.
func _simulate(path: Dictionary, m: RacerMech, side: float) -> Dictionary:
	simulations += 1
	var t := m.tuning
	var p := m.global_position
	var h := m.heading
	var v := m.velocity
	var s := float(path.start)
	var fuel := m.fuel
	var armor := m.armor_charge
	var hybrid := Game.boost_input_mode=="hybrid"
	var kick_left := m.hybrid_kick_remaining
	var kick_dir := m.hybrid_kick_direction
	var held := m._hybrid_held
	var neutral := m._hybrid_neutral_time
	var cooldown := m.side_cd
	var yaw := m.yaw_applied
	var side_left := m.side_remaining
	var thrust_dir := m.side_direction
	var side_accel := m.side_accel
	if side != 0.0 and not hybrid:
		side_left = t.side_duration
		thrust_dir = h.cross(m.floor_n).normalized()*side
		side_accel = t.side_delta_v/t.side_duration
		fuel -= t.side_cost
	var points := PackedVector3Array([p])
	var risk := ""
	var brake := m.brake_in > 0.5
	var drifting := m.drifting
	var drift_release := m.drift_release_t
	var disruption := m.disruption_remaining
	var recharge_delay := m.impact_recharge_delay
	var overboost := m.armor_overboost
	var committed := m.propulsion_committed
	var drift_ticks := 0
	var vector_ticks := 0
	var full_ticks := 0
	var max_steer := 0.0
	var min_clearance := INF
	var soft_contacts := {}
	var contact_cost := 0.0
	var end_time := settings.horizon
	for i in ceili(settings.horizon/SIM_DT):
		var n := course.lateral_dir(s).cross(course.forward(s)).normalized()
		if course is FreeformCourse: n=course.surface_sample(p).get("normal",n)
		if i==0: n=m.floor_n
		if n.y<0: n = -n
		var budget := _budget(m,fuel,armor,int(committed))
		var cmd := _controls(path,m,p,v,h,s,budget,brake,drifting,held,n)
		var sector := _sector(cmd,path,m,p,v,h,s,budget,side if i==0 else 0.0)
		if float(cmd.throttle)>=0.99: full_ticks+=1
		max_steer=maxf(max_steer,absf(float(cmd.steer)))
		var brake_now := float(cmd.brake)>0.5
		if brake_now and not brake and absf(float(cmd.steer))>0.5 and v.slide(n).length()>t.drift_min_speed and not drifting:
			drifting = true
			drift_release = 0.0
		elif drifting:
			if not brake_now or v.slide(n).length()<t.drift_min_speed*0.6:
				drifting = false
			elif absf(float(cmd.steer))<0.3:
				drift_release += SIM_DT
				if drift_release>0.25: drifting = false
			else:
				drift_release = 0.0
		brake = brake_now
		if drifting: drift_ticks += 1
		if i==0 and side!=0.0: cmd["boost"] = false
		h = h.slide(n).normalized()
		v = v.slide(n)
		var speed := v.length()
		var f := v.dot(h)
		var turn := lerpf(t.turn_low,t.turn_high,clampf(absf(f)/t.top_speed,0,1))
		if drifting: turn = t.drift_turn
		var grip := t.grip
		if drifting: grip *= t.power_slide_grip
		if side_left>0.0 or (hybrid and (absf(sector.x)>0.1 or (kick_left>0.0 and absf(kick_dir.dot(h.cross(n)))>0.1))): grip *= t.side_grip_factor
		disruption = maxf(0.0,disruption-SIM_DT)
		if disruption>0.0: grip *= lerpf(1.0,m.disruption_floor,disruption/maxf(m.disruption_duration,0.001))
		var wanted := -float(cmd.steer)*turn
		if not drifting and speed>1.0:
			var error := h.signed_angle_to(v.normalized(),n)
			if wanted*error<=0.0 or absf(error)<0.01:
				wanted -= signf(wanted)*maxf(0.0,absf(wanted)-grip/speed)*t.steer_saturation
		yaw = move_toward(yaw,wanted,t.yaw_accel*SIM_DT) if t.yaw_accel>0.0 else wanted
		h = h.rotated(n,yaw*SIM_DT).normalized()
		if float(cmd.throttle)>0.01 and f<t.top_speed:
			v += h*t.accel*maxf(0.0,1.0-pow(maxf(f,0.0)/t.top_speed,t.accel_falloff))*float(cmd.throttle)*SIM_DT
		var forward_paid := false
		if speed>t.top_speed and Game.boost_speed_mode != "resource": v = v.move_toward(v.normalized()*t.top_speed,t.ground_overspeed_drag(v,n)*SIM_DT)
		if float(cmd.throttle)<0.05: v = v.move_toward(Vector3.ZERO,t.coast_drag*SIM_DT)
		if not drifting and float(cmd.brake)>0.05: v = v.move_toward(Vector3.ZERO,t.brake*float(cmd.brake)*SIM_DT)
		v += t.slope_acceleration(n)*SIM_DT
		speed = v.length()
		if speed>0.5:
			var dir := v/speed
			var want := h if dir.dot(h)>-0.2 else -h
			var angle := dir.angle_to(want)
			var axis := dir.cross(want)
			if axis.length_squared()>0.000001:
				dir = dir.rotated(axis.normalized(),minf(angle,grip/speed*SIM_DT))
			var scrub := t.slide_scrub*speed*sin(minf(dir.angle_to(want),PI*0.5))*SIM_DT*(t.power_slide_scrub if drifting else 1.0)
			v = dir*maxf(0,speed-scrub)
		if hybrid:
			cooldown=maxf(0.0,cooldown-SIM_DT)
			if sector==Vector2.ZERO:
				committed=false
				held=false
				neutral+=SIM_DT
			else:
				var direction := (h.cross(n).normalized()*sector.x-h*sector.y).normalized()
				if not held and neutral>=t.hybrid_rearm_time and cooldown<=0.0 and kick_left<=0.0 and budget>=t.hybrid_ignition_cost and (not Game.armor_active_only or fuel>=t.hybrid_ignition_cost) and t.hybrid_speed_room(v,direction,n)>0.0001:
					var pay := minf(fuel,t.hybrid_ignition_cost)
					fuel-=pay
					committed=true
					armor-=t.hybrid_ignition_cost-pay
					if pay<t.hybrid_ignition_cost: overboost=true
					kick_left=t.hybrid_falloff
					kick_dir=direction
					cooldown=maxf(t.hybrid_ignition_cooldown,t.hybrid_falloff)
				held=true
				neutral=0.0
			if kick_left>0.0 and t.hybrid_falloff>0.0:
				var burn := minf(SIM_DT,kick_left)
				var end := kick_left-burn
				var direction := kick_dir.slide(n).normalized()
				var dv := t.hybrid_kick_accel*burn*(kick_left+end)/(2.0*t.hybrid_falloff)
				var delivered := minf(dv,t.hybrid_speed_room(v,direction,n))
				v+=direction*delivered
				forward_paid = delivered > 0.0 and direction.dot(h) > 0.25
				kick_left=end
			if sector!=Vector2.ZERO and t.hybrid_sustain_accel>0.0 and t.hybrid_sustain_burn>0.0:
				var direction := (h.cross(n).normalized()*sector.x-h*sector.y).normalized()
				var burn := minf(SIM_DT,t.hybrid_speed_room(v,direction,n)/t.hybrid_sustain_accel)
				var cost := minf(_budget(m,fuel,armor,int(committed)),burn*t.hybrid_sustain_burn)
				if cost>0.0: committed=true
				var paid := minf(fuel,cost)
				fuel-=paid
				armor-=cost-paid
				if paid<cost: overboost=true
				v+=direction*t.hybrid_sustain_accel*cost/t.hybrid_sustain_burn
				forward_paid = forward_paid or (cost > 0.0 and direction.dot(h) > 0.25)
				if drifting and cost>0.0: vector_ticks+=1
		elif bool(cmd.boost):
			var room := t.hybrid_speed_room(v,h,n) if Game.boost_speed_mode == "resource" else maxf(0.0,t.boost_speed_ceiling(v if not v.is_zero_approx() else h,n)-v.dot(h))
			var burn := minf(SIM_DT,minf(fuel/maxf(t.sustain_burn,0.001),room/maxf(t.sustain_accel,0.001)))
			v+=h*t.sustain_accel*burn
			fuel-=t.sustain_burn*burn
			if burn>0.0: committed=true
			forward_paid = burn > 0.0
			if drifting and burn>0.0: vector_ticks += 1
		if side_left>0.0:
			var burn := minf(SIM_DT,side_left)
			v+=thrust_dir*side_accel*burn
			side_left-=burn
		if Game.boost_speed_mode == "resource" and not forward_paid and v.length() > t.top_speed:
			v=v.move_toward(v.normalized()*t.top_speed,t.ground_overspeed_drag(v,n)*SIM_DT)
		recharge_delay=maxf(0.0,recharge_delay-SIM_DT)
		if sector==Vector2.ZERO and hybrid: overboost=false
		if not hybrid and not bool(cmd.boost): committed=false
		if recharge_delay<=0.0 and not overboost:
			if not hybrid or sector==Vector2.ZERO or fuel>0.0 or (Game.armor_active_only and not committed):
				var active := (committed and (sector!=Vector2.ZERO if hybrid else bool(cmd.boost))) or kick_left>0.0 or side_left>0.0
				var scale := Game.boost_recharge_scale if active else 1.0
				fuel=minf(t.fuel_max,fuel+minf(t.energy_recharge_rate,0.9)*SIM_DT*scale)
			armor=minf(t.armor_max,armor+minf(t.armor_recharge_rate,0.9)*SIM_DT)
		var next := p+v*SIM_DT
		var ns := corridor.project_step(next,s)
		var lat := corridor.lateral(ns,next)
		# Ground prediction follows the surface, not a ballistic tangent plane.
		# Actual launch/landing remains outside this approximate rollout.
		next.y = corridor.point(ns,lat).y + 0.15
		var clearance := corridor.limit(ns)-absf(lat)
		min_clearance = minf(min_clearance,clearance)
		risk = corridor.blocker_hit(p,next,Corridor.BODY_RADIUS+settings.margin)
		if risk.is_empty() and clearance<0.0 and (i>1 or absf(lat)>=absf(corridor.lateral(s,p))):
			risk = "road edge"
		# Constant-velocity peer prediction, no private input data. Conservative
		# radius only for actual body overlap, not mandatory wide exclusion zones.
		if risk.is_empty():
			for peer in _near_peers:
				var pa := peer.global_position+peer.velocity*(float(i)*SIM_DT)
				var pb := pa+peer.velocity*SIM_DT
				var ra := p-pa
				var rb := next-pb
				var a2 := Vector2(ra.x,ra.z)
				var b2 := Vector2(rb.x,rb.z)
				if minf(absf(ra.y),absf(rb.y))<4.0 and Geometry2D.get_closest_point_to_segment(Vector2.ZERO,a2,b2).length_squared()<3.1*3.1:
					var relative := (b2-a2)/SIM_DT
					# Only comparable-speed, co-directional contact is a soft cost.
					# A closing collision with a slow racer remains a hard hazard.
					var along := absf(ra.dot(v.normalized()))
					if competitive and relative.length()<4.0 and v.dot(peer.velocity)>0.0 and along<2.5:
						var id := peer.get_instance_id()
						if not soft_contacts.has(id):
							soft_contacts[id] = true
							contact_cost += 16.0 + relative.length()*2.0
					else:
						risk = "traffic"
						break
		points.append(next)
		s = ns
		p = next
		if not risk.is_empty():
			end_time = (i+1)*SIM_DT
			break
	var progress := s-float(path.start)
	var utility := progress+v.dot(course.forward(s))*0.35-(m.fuel-fuel)*(3.0 if bool(path.get("direct",false)) else 6.0)-maxf(0.0,m.armor_charge-armor)*6.0-absf(float(path.bias)-_bias)*4.0-contact_cost
	if not risk.is_empty():
		utility = -10000.0+end_time*100.0-v.length()*0.3
	return {"score":utility,"risk":risk,"points":points,"side":side,"path":path,"clearance":min_clearance,"drift_ticks":drift_ticks,"vector_ticks":vector_ticks,"full_ticks":full_ticks,"max_steer":max_steer}

func _replan(m: RacerMech) -> void:
	var tick := Time.get_ticks_usec()
	corridor.margin = settings.margin
	var s := corridor.racer_station(m)
	var lat := corridor.lateral(s,m.global_position)
	var speed := m.speed()
	var slope := clampf(m.velocity.dot(course.lateral_dir(s))/maxf(10.0,speed),-0.8,0.8)
	var distance := clampf(maxf(speed*settings.horizon+60.0,speed*speed/(2.0*maxf(5.0,m.tuning.brake)*0.7)+80.0),120.0,420.0)
	var best := {"score":-INF}
	var bad := {"score":-INF}
	var biases := [0.0]
	_near_peers.clear()
	_traffic_near = false
	var pass_opportunity := false
	for peer in peers:
		if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
		var separation := peer.global_position.distance_to(m.global_position)
		# Conservative reach bound; peers beyond both machines' reachable
		# displacement cannot intersect the short rollout.
		if separation <= (speed+peer.velocity.length())*settings.horizon + (m.tuning.accel+m.tuning.sustain_accel)*settings.horizon*settings.horizon*0.5 + 12.0:
			_near_peers.append(peer)
		var ahead := course.delta_s(s,peer.progress_s)
		if separation<maxf(65.0,speed*1.6) and ahead>-25.0 and ahead<distance:
			_traffic_near=true
			if ahead>0.0 and (speed>peer.speed()+2.0 or ahead<20.0):
				var peer_lat := corridor.lateral(peer.progress_s,peer.global_position)
				if absf(peer_lat-lat)<7.0: pass_opportunity=true
	var base_path := corridor.plan(s,lat,slope,distance,0.0)
	if pass_opportunity:
		biases=[0.0,-0.85,0.85]
	var bias_i := 0
	while bias_i<biases.size():
		var bias: float = biases[bias_i]
		bias_i+=1
		var path := base_path if bias==0.0 else corridor.plan(s,lat,slope,distance,bias)
		var fast_speeds := PackedFloat32Array()
		var fast_labels := PackedStringArray()
		path["speeds"] = _envelope(path,m)
		var attack_safe := false
		var attack_full := false
		var attack_steer := 1.0
		if path.complete:
			var attack := path.duplicate()
			attack["pace"] = 1.0
			attack["acceleration_first"] = true
			attack["mode"] = "race"
			var sim := _simulate(attack,m,0.0)
			if float(sim.score)>float(best.score): best=sim
			attack_safe = str(sim.risk).is_empty()
			attack_full = attack_safe and int(sim.full_ticks)==ceili(settings.horizon/SIM_DT)
			attack_steer = float(sim.max_steer)
			if not attack_safe and float(sim.score)>float(bad.score): bad=sim
		if not attack_safe:
			for pace in [1.0,0.78,0.5]:
				var candidate := path.duplicate()
				candidate["pace"] = pace
				var sim := _simulate(candidate,m,0.0)
				if float(sim.score)>float(best.score): best=sim
				if not str(sim.risk).is_empty() and float(sim.score)>float(bad.score): bad=sim
				if str(sim.risk).is_empty(): break
		# Full-speed, validated routine path. No hypothetical drift/shunt is
		# needed when the ordinary control law is already at the speed ceiling.
		var routine: bool = biases.size()==1 and bool(path.get("direct",false)) and path.complete and not _traffic_near and str(best.risk).is_empty() and float(best.path.pace)==1.0
		if routine:
			var top := m.tuning.top_speed*m.tuning.sustain_speed_factor
			for cap in path.speeds:
				if cap<top*0.97:
					routine=false
					break
		if routine:
			routine_plans += 1
			best.path["routine"]=true
			break
		if competitive and path.complete:
			var fast := path.duplicate()
			fast_speeds = _envelope(fast,m,true)
			fast["speeds"] = fast_speeds
			fast_labels = fast.limit_labels
			fast["pace"] = 1.0
			fast["mode"] = "fast grip"
			# If ordinary acceleration-first was already demonstrably safe, use
			# this candidate to retain that throttle while challenging the
			# crest cap and allowing slightly more heading error under thrust.
			# Otherwise preserve the braking grip fallback.
			if attack_safe and not attack_full and settings.crest_hold_fraction>0.0 and Game.road_mode=="hold":
				fast["acceleration_first"]=true
				fast["recoverable_pace"]=true
				fast["mode"]="race hold"
			# A safe full-throttle rollout already establishes grip pace.
			# Do not spend another rollout on the lower-speed grip policy.
			if not attack_full:
				var fast_sim := _simulate(fast,m,0.0)
				if float(fast_sim.score)>float(best.score): best=fast_sim
			# Ordinary drift needs no energy. Skip only below its entry speed.
			if speed>m.tuning.drift_min_speed+2.0 and (not attack_safe or attack_steer>0.25):
				var vector := fast.duplicate()
				vector["mode"] = "vector"
				var vector_sim := _simulate(vector,m,0.0)
				if float(vector_sim.score)>float(best.score): best=vector_sim
		if allow_propulsion and m.grounded and m.side_cd<=0.0 and m.side_remaining<=0.0 and _budget(m,m.fuel,m.armor_charge)>=(m.tuning.hybrid_ignition_cost if Game.boost_input_mode=="hybrid" else m.tuning.side_cost)+m.tuning.fuel_max*settings.reserve and speed>25.0:
			var target := corridor.path_at(path,s+maxf(18.0,speed*0.5))
			var shift := (target-corridor.point(s+maxf(18.0,speed*0.5),lat)).dot(course.lateral_dir(s))
			if absf(shift)>(2.0 if competitive else 3.5):
				var side := signf(shift)*signf(m.heading.cross(m.floor_n).dot(course.lateral_dir(s)))
				var candidate := path.duplicate()
				candidate["pace"] = 0.9
				var sim := _simulate(candidate,m,side)
				if float(sim.score)>float(best.score): best=sim
				if competitive and path.complete:
					var assisted := candidate.duplicate()
					assisted["speeds"] = fast_speeds
					assisted["limit_labels"] = fast_labels
					assisted["pace"] = 1.0
					assisted["mode"] = "vector"
					var assist_sim := _simulate(assisted,m,side)
					if float(assist_sim.score)>float(best.score): best=assist_sim
		# A checked, full-pace route is sufficient unless we need to pass.
		# Only branch into lateral alternatives when the primary plan had to
		# slow down, stop, or predict a collision.
		if bias==0.0 and biases.size()==1 and (not str(best.risk).is_empty() or float(best.path.pace)<0.99 or not bool(best.path.complete)):
			biases.append_array([-0.85,0.85])
	# The cheap geometric path can be clear yet dynamically undriveable.
	# Recover the full lattice if no tested option was safe.
	if not str(best.risk).is_empty() and bool(best.path.get("direct",false)):
		var fallback := corridor.plan(s,lat,slope,distance,float(best.path.bias),true)
		fallback["speeds"] = _envelope(fallback,m,true)
		fallback["pace"] = 1.0
		fallback["mode"] = "fast grip"
		for pace in [1.0,0.78,0.5]:
			var candidate := fallback.duplicate()
			candidate["pace"] = pace
			var sim := _simulate(candidate,m,0.0)
			if float(sim.score)>float(best.score): best=sim
			if str(sim.risk).is_empty(): break
	# Always evaluate a braking escape, rather than selecting an inevitable crash by default.
	if not str(best.risk).is_empty():
		var emergency: Dictionary = (best.path as Dictionary).duplicate()
		emergency["emergency"] = true
		emergency["mode"] = "grip"
		var stop := _simulate(emergency,m,0.0)
		if float(stop.score)>float(best.score): best=stop
	selected = best.path
	_bias = float(selected.bias)
	predicted = best.points
	rejected = bad.get("points",PackedVector3Array())
	reason = str(best.risk)
	_side_request = float(best.side) if reason.is_empty() else 0.0
	plans += 1
	if not reason.is_empty(): unsafe_plans += 1
	if _side_request!=0.0: shunt_plans += 1
	if int(best.get("drift_ticks",0))>0: drift_plans += 1
	_timer = settings.replan * (1.6 if bool(selected.get("routine",false)) else 1.0) + (phase_offset if plans == 1 else 0.0)
	var elapsed := Time.get_ticks_usec()-tick
	last_plan_ms = elapsed/1000.0
	total_plan_usec += elapsed
	peak_plan_usec = maxi(peak_plan_usec,elapsed)
	if Game.ai_profile: Game.race_profile.add("planning",elapsed)
	if Game.ai_debug:
		_draw(m)

func _launch(m: RacerMech, dt: float) -> Dictionary:
	_launch_remaining -= dt
	var s := corridor.racer_station(m)
	if _launch_path.is_empty():
		var lat := corridor.lateral(s,m.global_position)
		_launch_path = corridor.direct_plan(s,lat,0.0,72.0,0.0,true)
		if _launch_path.is_empty():
			_launch_remaining=0.0
			return {}
		_launch_path["speeds"] = _envelope(_launch_path,m)
		_launch_path["pace"] = 1.0
	var cmd := _controls(_launch_path,m,m.global_position,m.velocity,m.heading,_relative(s,float(_launch_path.start)),_budget(m,m.fuel,m.armor_charge),m.brake_in>0.5,m.drifting,m._hybrid_held,m.floor_n if m.grounded else Vector3.UP)
	# A stationary grid is not a stationary obstacle field. React to measured
	# closing speed instead of pre-emptively braking for all other starters.
	for peer in peers:
		if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
		var ahead := course.delta_s(s,peer.progress_s)
		if ahead<=0.0 or ahead>24.0: continue
		if absf(corridor.lateral(peer.progress_s,peer.global_position)-corridor.lateral(s,m.global_position))>3.4: continue
		var closing := m.speed()-peer.speed()
		if closing>3.0 and ahead<6.0+closing*0.55:
			cmd["boost"]=false
			cmd["throttle"]=0.0
			cmd["limit_reason"]="launch traffic"
			if ahead<4.5+closing*0.25:
				cmd["brake"]=maxf(float(cmd.brake),0.4)
	if Game.boost_input_mode=="hybrid":
		cmd["vector"]=_sector(cmd,_launch_path,m,m.global_position,m.velocity,m.heading,s,_budget(m,m.fuel,m.armor_charge),0.0)
		cmd["boost"]=cmd.vector!=Vector2.ZERO
	launch_ticks+=1
	target_speed = float(cmd.goal)
	return cmd

# Record issued commands once per live physics tick, never for rollouts.
func _record_command(cmd: Dictionary, dt: float, grounded: bool) -> void:
	throttle_reason = "" if float(cmd.throttle)>=0.99 else str(cmd.get("limit_reason","lift"))
	brake_reason = str(cmd.get("limit_reason","drift")) if float(cmd.brake)>0.05 else ""
	var category := throttle_reason
	if not reason.is_empty() and throttle_reason!="": throttle_reason += " / "+reason
	if not grounded: return
	grounded_input_seconds += dt
	if float(cmd.throttle)>=0.99:
		full_throttle_seconds += dt
	else:
		throttle_limit_seconds[category] = float(throttle_limit_seconds.get(category,0.0))+dt

func drive(m: RacerMech) -> Dictionary:
	if course.gap1>course.gap0 or corridor==null:
		return super.drive(m)
	if m.locked or m.spin_t>0.0:
		reset_plan()
		brake_reason=""
		throttle_reason="locked / recovery"
		return {"throttle":0.0,"steer":0.0,"brake":0.0}
	var dt := m.get_physics_process_delta_time()
	if m.boosting: boost_seconds += dt
	if m.brake_in>0.05 and not m.drifting: braking_seconds += dt
	if m.drifting:
		drift_seconds += dt
		if m.boosting: vector_boost_seconds += dt
	_timer -= dt
	_update_preview(m,dt)
	if not m.grounded:
		_timer=0.0
		var air_cmd := _air_control(m,dt)
		_record_command(air_cmd,dt,false)
		return air_cmd
	if _was_airborne:
		_was_airborne=false
		_landing_timer=0.0
		landing_hint.clear()
		_timer=0.0
	if _launch_remaining>0.0 and m.grounded:
		var cmd := _launch(m,dt)
		if not cmd.is_empty():
			_record_command(cmd,dt,true)
			return cmd
	# Recover before the six-second checkpoint reset; no physics changes.
	var escape := _escape_control(m,dt)
	if not escape.is_empty():
		target_speed=float(escape.goal)
		_record_command(escape,dt,true)
		return escape
	# Wake the tactical planner early if a new nearby racer enters the
	# routine plan's immediate path. No camera-dependent AI behavior.
	if bool(selected.get("routine",false)):
		for peer in peers:
			if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
			var ahead := course.delta_s(m.progress_s,peer.progress_s)
			if ahead>-25.0 and ahead<maxf(22.0,m.speed()*0.65) and peer.global_position.distance_squared_to(m.global_position)<pow(maxf(22.0,m.speed()*0.65),2):
				_timer=0.0
				break
	if selected.is_empty() or _timer<=0.0:
		var urgent := selected.is_empty() or not reason.is_empty() or _plan_wait>=0.10
		if not selected.is_empty():
			var remaining: float = float(selected.start)+Corridor.STEP*(selected.points.size()-1)-_relative(corridor.racer_station(m),float(selected.start))
			urgent = urgent or remaining<maxf(36.0,m.speed()*0.5)
		if line.claim_plan(urgent):
			_plan_wait=0.0
			_replan(m)
		else:
			_plan_wait+=dt
			deferred_ticks+=1
	var s := _relative(corridor.racer_station(m),float(selected.start))
	var cmd := _controls(selected,m,m.global_position,m.velocity,m.heading,s,_budget(m,m.fuel,m.armor_charge),m.brake_in>0.5,m.drifting,m._hybrid_held,m.floor_n if m.grounded else Vector3.UP)
	target_speed = float(cmd.goal)
	_record_command(cmd,dt,true)
	cmd["side"] = _side_request
	_side_request=0.0
	if Game.boost_input_mode=="hybrid":
		cmd["vector"]=_sector(cmd,selected,m,m.global_position,m.velocity,m.heading,s,_budget(m,m.fuel,m.armor_charge),float(cmd.side))
		cmd["boost"]=cmd.vector!=Vector2.ZERO
		cmd["side"]=0.0
	elif cmd.side!=0.0: cmd["boost"]=false
	if not Game.ai_debug and is_instance_valid(_overlay):
		_overlay.visible=false
		_debug_label.visible=false
	return cmd

func _draw(m: RacerMech) -> void:
	if not is_instance_valid(_overlay):
		_overlay=MeshInstance3D.new()
		_overlay.top_level=true
		m.add_child(_overlay)
		_overlay.global_transform=Transform3D.IDENTITY
		_overlay.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_debug_label=Label3D.new()
		_debug_label.position=Vector3(0,9,0)
		_debug_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		_debug_label.font_size=36
		_debug_label.pixel_size=0.026
		m.add_child(_debug_label)
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	if selected.points.size()<2 and rejected.size()<2 and predicted.size()<2: return
	mesh.surface_begin(Mesh.PRIMITIVE_LINES,mat)
	for entry in [[selected.points,Color.CYAN],[rejected,Color.INDIAN_RED],[predicted,Color.LIME_GREEN]]:
		var pts: PackedVector3Array = entry[0]
		mesh.surface_set_color(entry[1])
		for i in range(pts.size()-1):
			mesh.surface_add_vertex(pts[i]+Vector3.UP*1.5)
			mesh.surface_add_vertex(pts[i+1]+Vector3.UP*1.5)
	mesh.surface_end()
	_overlay.mesh=mesh
	_overlay.visible=true
	_debug_label.text="%s | %.0f km/h | %.1f ms" % [reason if not reason.is_empty() else (throttle_reason if not throttle_reason.is_empty() else str(selected.get("mode","grip")).to_upper()), _pace(selected,float(selected.start))*3.6,last_plan_ms]
	_debug_label.visible=true


func safe_reset_lane(s: float, m: RacerMech, retry := false) -> float:
	var cap := maxf(0.0,corridor.limit(s))
	var best := clampf(lane,-cap,cap)
	var best_cost := INF
	var desired := lane
	var hazard := {}
	if retry:
		if not is_finite(retry_checkpoint) or absf(course.delta_s(retry_checkpoint,s))>5.0:
			retry_checkpoint=s
			retry_lanes.clear()
		hazard=corridor.preview(s,lane,160.0)
		if not hazard.is_empty(): desired=float(hazard.lane)
		elif not corridor.preview_hint.is_empty() and absf(course.delta_s(s,float(corridor.preview_hint.station)))<200.0:
			desired=float(corridor.preview_hint.lane)
		else:
			desired=-lane if retry_lanes.is_empty() else -retry_lanes[-1]
	for i in range(-8,9):
		var x := cap*float(i)/8.0
		var p := corridor.point(s,x)
		if not corridor.blocker_hit(p,p,Corridor.BODY_RADIUS+settings.margin).is_empty(): continue
		var occupied := false
		for peer in peers:
			if peer!=m and is_instance_valid(peer) and peer.is_physics_processing() and peer.global_position.distance_to(p)<4.5:
				occupied=true
		if occupied: continue
		var cost := absf(x-desired)
		if retry:
			# Choose an actual clear approach from this valid checkpoint, not
			# merely an empty spawn point. Bounded, reset-only forward sweeps.
			var reach := 72.0
			if not hazard.is_empty(): reach=clampf(course.delta_s(s,float(hazard.station))+float(hazard.span),36.0,156.0)
			for j in ceili(reach/Corridor.STEP):
				var at := s+j*Corridor.STEP
				if not corridor.closed and at+Corridor.STEP>course.length: break
				if not corridor.link_clear(at,x,x,Corridor.STEP):
					cost+=100.0
					break
			for used in retry_lanes:
				if absf(x-used)<maxf(1.0,cap/8.0): cost+=35.0
		if cost<best_cost:
			best=x
			best_cost=cost
	if not is_finite(best_cost):
		print("[predictive reset] no clear lateral slot at checkpoint ",s)
	if retry:
		if retry_lanes.size()>=8: retry_lanes.pop_front()
		retry_lanes.append(best)
		last_retry_lane=best
	return best
