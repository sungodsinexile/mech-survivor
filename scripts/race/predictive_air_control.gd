extends RefCounted
## Airborne steering and landing commitment, owned by a single pilot.
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Settings := preload("res://scripts/race/pilot_settings.gd")
const GroundControl := preload("res://scripts/race/predictive_ground_control.gd")
var landing_plans := 0
var landing_hint := {}
var _landing_timer := 0.0
var was_airborne := false

func reset() -> void:
	_landing_timer=0.0
	was_airborne=false
	landing_hint.clear()

# Approximate the touchdown station from real velocity/gravity; no teleport,
# velocity override or extra air authority. If no crossing is predicted, use
# a short ahead point, retaining the selected corridor's lateral target.
func controls(m: RacerMech, dt: float, course: Course, corridor: Corridor, selected: Dictionary, settings: Settings, allow_propulsion: bool, ground_control: GroundControl) -> Dictionary:
	var flat_v := Vector3(m.velocity.x,0,m.velocity.z)
	var flat_h := Vector3(m.heading.x,0,m.heading.z).normalized()
	var s := m.progress_s
	_landing_timer-=dt
	if not was_airborne or _landing_timer<=0.0:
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
			var relative := float(selected.start)+course.delta_s(float(selected.start),touchdown)
			if relative>=float(selected.start) and relative<=float(selected.start)+Corridor.STEP*(selected.points.size()-1):
				var chosen := corridor.path_at(selected,relative)
				target_lat=corridor.lateral(touchdown,chosen)
		var hazard := corridor.preview(s,lat,clampf(along*2.7,100.0,370.0))
		if was_airborne and not str(landing_hint.get("hazard", "")).is_empty() and (hazard.is_empty() or hazard.name==landing_hint.hazard):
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
	was_airborne=true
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
		if absf(error)>4.0 and ground_control.budget(settings,m,m.fuel,m.armor_charge)>m.tuning.hybrid_ignition_cost+0.15:
			vector=Vector2(signf(error),0.0)
	return {"throttle":0.0,"steer":steer,"brake":0.0,"boost":vector!=Vector2.ZERO,"vector":vector,"limit_reason":"landing "+str(landing_hint.hazard) if not str(landing_hint.hazard).is_empty() else "airborne"}
