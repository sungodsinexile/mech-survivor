extends RefCounted
## Predictive driver's grounded input law. Both live driving and hypothetical rollouts
## use this component. No mutable pilot state or physics/resource writes.
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Settings := preload("res://scripts/race/pilot_settings.gd")
const FramePerformance := preload("res://scripts/racer/frame_performance.gd")

func pace(path: Dictionary, s: float) -> float:
	var speeds: PackedFloat32Array = path.speeds
	var f := clampf((s-float(path.start))/Corridor.STEP,0.0,speeds.size()-1.0)
	var i := int(f)
	return lerpf(speeds[i],speeds[mini(i+1,speeds.size()-1)],f-i)*float(path.pace)


func budget(settings: Settings, m: RacerMech, fuel: float, armor: float, simulated_commitment: int = -1) -> float:
	var committed := m.propulsion_committed if simulated_commitment < 0 else simulated_commitment == 1
	if not committed:
		var buffer: float = settings.boost_start_buffer if Game.boost_input_mode == "hybrid" else 0.0
		if Game.armor_active_only or buffer > 0.0:
			var threshold := m.propulsion_threshold()
			if fuel < maxf(threshold, minf(m.tuning.fuel_max, threshold + buffer)):
				return 0.0
	if Game.boost_input_mode!="hybrid": return fuel
	var armor_floor := m.tuning.armor_max*settings.armor_reserve
	return fuel+maxf(0.0,armor-armor_floor)


func sector(corridor: Corridor, allow_propulsion: bool, cmd: Dictionary, path: Dictionary, m: RacerMech, p: Vector3, v: Vector3, h: Vector3, s: float, available_budget: float, side: float) -> Vector2:
	if Game.boost_input_mode!="hybrid" or not allow_propulsion or available_budget<=maxf(m.tuning.fuel_max*0.025,m.tuning.hybrid_ignition_cost+0.05) or bool(path.get("emergency",false)):
		return Vector2.ZERO
	if side!=0.0 and available_budget>m.tuning.hybrid_ignition_cost+0.1:
		return Vector2(signf(side),-1.0).normalized()
	if float(cmd.brake)>0.05 and not bool(cmd.boost): return Vector2.ZERO
	if str(path.get("mode",""))=="vector" and float(cmd.throttle)>0.5:
		var future := corridor.path_at(path,s+clampf(v.length()*0.55,18.0,60.0))
		var forward := Vector3(h.x,0,h.z).normalized()
		var right := forward.cross(Vector3.UP)
		var error := (future-p-v*0.55).dot(right)
		if absf(error)>3.0 and available_budget>m.tuning.hybrid_ignition_cost+0.15:
			return Vector2(signf(error),-1.0).normalized()
	return Vector2.UP if bool(cmd.boost) else Vector2.ZERO


func controls(corridor: Corridor, course: Course, settings: Settings, allow_propulsion: bool, path: Dictionary, m: RacerMech, p: Vector3, v: Vector3, h: Vector3, s: float, fuel: float, braking: bool, drifting: bool, holding: bool = false, road_n: Vector3 = Vector3.UP) -> Dictionary:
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
	var goal := pace(path,pace_s)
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
	var open_pace := goal>top*0.96 and pace(path,s+maxf(36.0,speed*0.7))>top*0.93
	var reserve := settings.reserve*(0.25 if open_pace else 1.0)
	var gap := 1.0 if open_pace else 5.0
	var room_ahead := pace(path,s+maxf(18.0,speed*0.35))>speed+2.0 or open_pace
	var boost: bool = allow_propulsion and brake<0.05 and throttle>0.99 and absf(angle)<(0.26 if bool(path.get("recoverable_pace",false)) else 0.18) and speed<goal-gap and room_ahead and fuel>m.tuning.fuel_max*reserve and path.complete and not drifting
	# On a validated open road, holding through the speed ceiling costs only
	# delivered acceleration; the chassis already caps thrust. Releasing at
	# goal-gap then re-igniting after drag wastes the prepaid impulse.
	if settings.efficient_propulsion and Game.boost_input_mode=="hybrid" and open_pace and goal>=top*0.999 and pace(path,s+maxf(36.0,speed*0.7))>=top*0.999 and not hard_crest and not emergency and path.complete and not drifting and not recovering and brake<0.05 and throttle>0.99 and absf(angle)<0.18:
		var enough := fuel > maxf(m.tuning.fuel_max*reserve, FramePerformance.open_road_budget(m.tuning, holding))
		boost = allow_propulsion and enough and (holding or speed < goal-gap)
	return {"throttle":throttle,"steer":steer,"brake":brake,"jump":false,"boost":boost,"side":0.0,"goal":goal,"limit_reason":limit_reason}
