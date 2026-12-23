extends "res://scripts/race/rival_driver.gd"
## Grounded receding-horizon pilot. Predicts ordinary inputs; never changes the mech.
## Original jump course retains the tested bespoke driver as a compatibility mode.
const Line := preload("res://scripts/race/racing_line.gd")
var line: Line
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Settings := preload("res://scripts/race/pilot_settings.gd")
const SIM_DT := 0.10
var settings: Settings = Game.pilot_settings
var corridor: Corridor
var selected := {}
var predicted := PackedVector3Array()
var rejected := PackedVector3Array()
var reason := ""
var plans := 0
var unsafe_plans := 0
var shunt_plans := 0
var target_speed := 0.0
var _timer := 0.0
var _side_request := 0.0
var _bias := 0.0
var phase_offset := 0.0
var _overlay: MeshInstance3D
var _debug_label: Label3D
var last_plan_ms := 0.0

func configure(shared_line: Line = null) -> void:
	if course.gap1 <= course.gap0:
		line = shared_line if shared_line != null else Line.new(course)
		corridor = Corridor.new(course,line)
		corridor.margin = settings.margin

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



func reset_plan() -> void:
	selected.clear()
	_timer = 0.0
	_side_request = 0.0
	_bias = 0.0

func _relative(s: float, origin: float) -> float:
	return origin+course.delta_s(origin,s)

## Speed limits belong to each candidate path, not the old reference line.
func _envelope(path: Dictionary, m: RacerMech) -> PackedFloat32Array:
	var t := m.tuning
	var pts: PackedVector3Array = path.points
	var speeds := PackedFloat32Array()
	var top := t.top_speed * t.sustain_speed_factor
	for i in pts.size():
		var cap := top
		if i > 0 and i < pts.size()-1:
			var a := pts[i]-pts[i-1]
			var b := pts[i+1]-pts[i]
			var af := Vector3(a.x,0,a.z)
			var bf := Vector3(b.x,0,b.z)
			var k := af.angle_to(bf)/maxf(1.0,(af.length()+bf.length())*0.5)
			cap = minf(cap,_normal_limit(t,k,settings.confidence))
			# Conservative crest speed, not an assumption of glued ground contact.
			var vertical := (asin(clampf(a.normalized().y,-1,1))-asin(clampf(b.normalized().y,-1,1)))/maxf(1.0,(a.length()+b.length())*0.5)
			if vertical > 0.002:
				cap = minf(cap,sqrt(t.gravity*0.65/vertical))
			# Sharp descent/bank transitions are contact-risk zones until the
			# skating suspension experiment is complete.
			if course is AuthoredCourse and course.data.version==2:
				var s := float(path.start)+i*Corridor.STEP
				var grade := absf(course.forward(s).y)
				var crest := 0.0
				for offset in [-4.0,0.0,4.0]:
					crest=maxf(crest,-course.vertical_curvature(s+offset))
				if crest>0.002: cap=minf(cap,sqrt(t.gravity*0.6/crest))
				if grade>0.24: cap=minf(cap,lerpf(top,38.0,clampf((grade-0.24)/0.30,0,1)))
		speeds.append(cap)
	if not path.complete:
		speeds[-1] = 0.0
	for i in range(speeds.size()-2,-1,-1):
		var d := pts[i].distance_to(pts[i+1])
		speeds[i] = minf(speeds[i],sqrt(speeds[i+1]*speeds[i+1]+2.0*t.brake*0.72*d))
	return speeds

func _pace(path: Dictionary, s: float) -> float:
	var speeds: PackedFloat32Array = path.speeds
	var f := clampf((s-float(path.start))/Corridor.STEP,0.0,speeds.size()-1.0)
	var i := int(f)
	return lerpf(speeds[i],speeds[mini(i+1,speeds.size()-1)],f-i)*float(path.pace)

## Pure control law used by both the predictor and the live controller.
func _controls(path: Dictionary, m: RacerMech, p: Vector3, v: Vector3, h: Vector3, s: float, fuel: float, braking: bool, drifting: bool) -> Dictionary:
	var speed := v.length()
	var look := clampf(speed*0.40,10.0,36.0)
	var to := corridor.path_at(path,s+look)-p
	var flat := Vector3(to.x,0,to.z)
	var heading := Vector3(h.x,0,h.z).normalized()
	var flat_v := Vector3(v.x,0,v.z)
	var angle := heading.signed_angle_to(flat.normalized(),Vector3.UP) if flat.length()>0.5 else 0.0
	var slip := flat_v.normalized().signed_angle_to(heading,Vector3.UP) if flat_v.length()>4.0 else 0.0
	var steer := clampf(-angle*2.65-slip*0.35,-1.0,1.0)
	var goal := _pace(path,s+clampf(speed*0.12,3,12))
	if absf(angle)>0.55:
		goal = minf(goal,maxf(9.0,speed*0.72))
	if bool(path.get("emergency",false)):
		goal = 0.0
	var throttle := 1.0 if speed < goal-1.0 else (0.2 if speed < goal+0.5 else 0.0)
	var brake := clampf((speed-goal)/7.0,0.0,1.0)
	if brake > 0.5 and not braking and absf(steer)>0.5:
		steer = signf(steer)*0.49 # begin ordinary braking before hard steering
	if drifting:
		brake = 0.0 # release drift before applying a normal brake
		throttle = 0.0
	var boost: bool = brake<0.05 and absf(angle)<0.15 and speed<goal-5.0 and fuel>m.tuning.fuel_max*settings.reserve and path.complete and not drifting
	return {"throttle":throttle,"steer":steer,"brake":brake,"jump":false,"boost":boost,"side":0.0,"goal":goal}

## Lightweight simulation of the grounded control law. Real collision/ground contact
## remain solely in RacerMech. Prediction is intentionally pessimistic about grip.
func _simulate(path: Dictionary, m: RacerMech, side: float) -> Dictionary:
	var t := m.tuning
	var p := m.global_position
	var h := m.heading
	var v := m.velocity
	var s := float(path.start)
	var fuel := m.fuel
	var yaw := m.yaw_applied
	var side_left := m.side_remaining
	var thrust_dir := m.side_direction
	var side_accel := m.side_accel
	if side != 0.0:
		side_left = t.side_duration
		thrust_dir = h.cross(m.floor_n).normalized()*side
		side_accel = t.side_delta_v/t.side_duration
		fuel -= t.side_cost
	var points := PackedVector3Array([p])
	var risk := ""
	var brake := m.brake_in > 0.5
	var drifting := m.drifting
	var min_clearance := INF
	var end_time := settings.horizon
	for i in ceili(settings.horizon/SIM_DT):
		var n := course.lateral_dir(s).cross(course.forward(s)).normalized()
		if i==0: n=m.floor_n
		if n.y<0: n = -n
		var cmd := _controls(path,m,p,v,h,s,fuel,brake,drifting)
		brake = float(cmd.brake)>0.5
		drifting = false
		h = h.slide(n).normalized()
		v = v.slide(n)
		var speed := v.length()
		var f := v.dot(h)
		var turn := lerpf(t.turn_low,t.turn_high,clampf(absf(f)/t.top_speed,0,1))
		var grip := t.grip*settings.confidence
		if side_left>0.0: grip *= t.side_grip_factor
		var wanted := -float(cmd.steer)*turn
		if speed>1.0:
			var error := h.signed_angle_to(v.normalized(),n)
			if wanted*error<=0.0 or absf(error)<0.01:
				wanted -= signf(wanted)*maxf(0.0,absf(wanted)-grip/speed)*t.steer_saturation
		yaw = move_toward(yaw,wanted,t.yaw_accel*SIM_DT) if t.yaw_accel>0.0 else wanted
		h = h.rotated(n,yaw*SIM_DT).normalized()
		if float(cmd.throttle)>0.01 and f<t.top_speed:
			v += h*t.accel*maxf(0.0,1.0-pow(maxf(f,0.0)/t.top_speed,t.accel_falloff))*float(cmd.throttle)*SIM_DT
		if speed>t.top_speed: v = v.move_toward(v.normalized()*t.top_speed,t.overspeed_drag*SIM_DT)
		if float(cmd.throttle)<0.05: v = v.move_toward(Vector3.ZERO,t.coast_drag*SIM_DT)
		v = v.move_toward(Vector3.ZERO,t.brake*float(cmd.brake)*SIM_DT)
		speed = v.length()
		if speed>0.5:
			var dir := v/speed
			var want := h if dir.dot(h)>-0.2 else -h
			var angle := dir.angle_to(want)
			var axis := dir.cross(want)
			if axis.length_squared()>0.000001:
				dir = dir.rotated(axis.normalized(),minf(angle,grip/speed*SIM_DT))
			var scrub := t.slide_scrub*speed*sin(minf(dir.angle_to(want),PI*0.5))*SIM_DT
			v = dir*maxf(0,speed-scrub)
		if bool(cmd.boost):
			var burn := minf(SIM_DT,minf(fuel/maxf(t.sustain_burn,0.001),maxf(0.0,t.top_speed*t.sustain_speed_factor-v.dot(h))/maxf(t.sustain_accel,0.001)))
			v+=h*t.sustain_accel*burn
			fuel-=t.sustain_burn*burn
		if side_left>0.0:
			var burn := minf(SIM_DT,side_left)
			v+=thrust_dir*side_accel*burn
			side_left-=burn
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
			for peer in peers:
				if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
				var pa := peer.global_position+peer.velocity*(float(i)*SIM_DT)
				var pb := pa+peer.velocity*SIM_DT
				var ra := p-pa
				var rb := next-pb
				var a2 := Vector2(ra.x,ra.z)
				var b2 := Vector2(rb.x,rb.z)
				if minf(absf(ra.y),absf(rb.y))<4.0 and Geometry2D.get_closest_point_to_segment(Vector2.ZERO,a2,b2).length()<3.1:
					risk = "traffic"
					break
		points.append(next)
		s = ns
		p = next
		if not risk.is_empty():
			end_time = (i+1)*SIM_DT
			break
	var progress := s-float(path.start)
	var utility := progress+v.length()*0.35-(m.fuel-fuel)*8.0-absf(float(path.bias)-_bias)*4.0
	if not risk.is_empty():
		utility = -10000.0+end_time*100.0-v.length()*0.3
	return {"score":utility,"risk":risk,"points":points,"side":side,"path":path,"clearance":min_clearance}

func _replan(m: RacerMech) -> void:
	var tick := Time.get_ticks_usec()
	corridor.margin = settings.margin
	var s := corridor.station(m.global_position,m.progress_s)
	var lat := corridor.lateral(s,m.global_position)
	var speed := m.speed()
	var slope := clampf(m.velocity.dot(course.lateral_dir(s))/maxf(10.0,speed),-0.8,0.8)
	var distance := clampf(maxf(speed*settings.horizon+60.0,speed*speed/(2.0*maxf(5.0,m.tuning.brake)*0.7)+80.0),120.0,420.0)
	var best := {"score":-INF}
	var bad := {"score":-INF}
	var biases := [0.0]
	for o in corridor.obstacles:
		var ahead := course.delta_s(s,float(o.s))
		if ahead>=-12.0 and ahead<distance:
			biases=[0.0,-0.85,0.85]
			break
	for peer in peers:
		if peer!=m and is_instance_valid(peer) and peer.is_physics_processing() and peer.global_position.distance_to(m.global_position)<maxf(65.0,speed*1.6):
			biases=[0.0,-0.85,0.85]
			break
	for bias in biases:
		var path := corridor.plan(s,lat,slope,distance,bias)
		path["speeds"] = _envelope(path,m)
		for pace in [1.0,0.78,0.5]:
			var candidate := path.duplicate()
			candidate["pace"] = pace
			var sim := _simulate(candidate,m,0.0)
			if float(sim.score)>float(best.score): best=sim
			if not str(sim.risk).is_empty() and float(sim.score)>float(bad.score): bad=sim
			if str(sim.risk).is_empty(): break
		if m.grounded and m.side_cd<=0.0 and m.side_remaining<=0.0 and m.fuel>=m.tuning.side_cost+m.tuning.fuel_max*settings.reserve and speed>25.0:
			var target := corridor.path_at(path,s+maxf(18.0,speed*0.5))
			var shift := (target-corridor.point(s+maxf(18.0,speed*0.5),lat)).dot(course.lateral_dir(s))
			if absf(shift)>3.5:
				var side := signf(shift)*signf(m.heading.cross(m.floor_n).dot(course.lateral_dir(s)))
				var candidate := path.duplicate()
				candidate["pace"] = 0.9
				var sim := _simulate(candidate,m,side)
				if float(sim.score)>float(best.score): best=sim
	# Always evaluate a braking escape, rather than selecting an inevitable crash by default.
	if not str(best.risk).is_empty():
		var emergency: Dictionary = (best.path as Dictionary).duplicate()
		emergency["emergency"] = true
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
	_timer = settings.replan + (phase_offset if plans == 1 else 0.0)
	last_plan_ms = (Time.get_ticks_usec()-tick)/1000.0
	if Game.ai_debug:
		_draw(m)

func drive(m: RacerMech) -> Dictionary:
	if course.gap1>course.gap0 or corridor==null:
		return super.drive(m)
	if m.locked or m.spin_t>0.0:
		reset_plan()
		return {"throttle":0.0,"steer":0.0,"brake":0.0}
	var dt := m.get_physics_process_delta_time()
	_timer -= dt
	if not m.grounded:
		_timer=0.0
		# Air authority is limited; prioritize landing aligned with travel.
		var flat_v := Vector3(m.velocity.x,0,m.velocity.z)
		var flat_h := Vector3(m.heading.x,0,m.heading.z).normalized()
		var desired := flat_v.normalized()
		var s := m.progress_s
		var target := corridor.point(s+clampf(flat_v.length()*0.7,12.0,65.0))
		var to := target-m.global_position
		to.y=0.0
		if to.length()>1.0 and desired.dot(to.normalized())>0.3:
			desired=desired.lerp(to.normalized(),0.45).normalized()
		var steer := clampf(-flat_h.signed_angle_to(desired,Vector3.UP)*2.8,-1.0,1.0)
		return {"throttle":0.0,"steer":steer,"brake":0.0}
	if selected.is_empty() or _timer<=0.0:
		_replan(m)
	var s := _relative(corridor.station(m.global_position,m.progress_s),float(selected.start))
	var cmd := _controls(selected,m,m.global_position,m.velocity,m.heading,s,m.fuel,m.brake_in>0.5,m.drifting)
	target_speed = float(cmd.goal)
	cmd["side"] = _side_request
	_side_request=0.0
	if cmd.side!=0.0: cmd["boost"]=false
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
	_debug_label.text="%s | %.0f km/h | %.1f ms" % [reason if not reason.is_empty() else ("BRAKE" if selected.get("emergency",false) else "CLEAR"), _pace(selected,float(selected.start))*3.6,last_plan_ms]
	_debug_label.visible=true


func safe_reset_lane(s: float, m: RacerMech) -> float:
	var cap := maxf(0.0,corridor.limit(s))
	var best := clampf(lane,-cap,cap)
	var best_cost := INF
	for i in range(-8,9):
		var x := cap*float(i)/8.0
		var p := corridor.point(s,x)
		if not corridor.blocker_hit(p,p,Corridor.BODY_RADIUS+settings.margin).is_empty(): continue
		var occupied := false
		for peer in peers:
			if peer!=m and is_instance_valid(peer) and peer.is_physics_processing() and peer.global_position.distance_to(p)<4.5:
				occupied=true
		if occupied: continue
		var cost := absf(x-lane)
		if cost<best_cost:
			best=x
			best_cost=cost
	if not is_finite(best_cost):
		print("[predictive reset] no clear lateral slot at checkpoint ",s)
	return best
