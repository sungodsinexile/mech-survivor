extends RefCounted
## Race-local, immutable catalogue of simple stationary rail opportunities.
## Geometry only; no racer-specific physics or controller instructions here.
const RouteChoice := preload("res://scripts/race/pilot_route_choice.gd")
const STEP := 4.0
const MIN_PROGRESS := 24.0

static func build(course: Course, corridor: RefCounted) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if course is FreeformCourse: return out
	var world: bool = course is AuthoredCourse and course.uses_world_bounds()
	for rail in course.grind_rails:
		if not is_instance_valid(rail) or not rail.usable() or Mover.moves(rail): continue
		for direction: float in [1.0,-1.0]:
			var length := rail.length_m()
			if length<MIN_PROGRESS: continue
			var entry_s := 0.0 if direction>0.0 else length
			var entry := rail.point_at(entry_s)
			var tangent := rail.tangent_at(entry_s)*direction
			var station: float = corridor.station(entry,-1.0)
			if tangent.dot(course.forward(station))<0.90 or absf(tangent.y)>0.18: continue
			var lat: float = corridor.lateral(station,entry)
			var height: float = entry.y-corridor.point(station,lat).y
			if absf(lat)>corridor.limit(station)-0.5 or height < -0.4 or height>3.0: continue
			if not _ground_safe(course,station,lat): continue
			var approach_s := station-12.0
			if not _ground_safe(course,approach_s,lat): continue
			var samples: Array[Vector3] = [entry]
			var stations := PackedFloat32Array([station])
			var valid := true
			var crosses_hole := false
			var off_road := false
			var count := ceili(length/STEP)
			var last := station
			for i in range(1,count+1):
				var p := rail.point_at(entry_s+direction*length*i/count)
				var s: float = corridor.station(p,last)
				var d := course.delta_s(last,s)
				var local_lat: float = corridor.lateral(s,p)
				# A rail supports the racer itself. Holes underneath it are not obstacles.
				var hole := course.in_gap(s) or course.crosses_gap(last,s)
				crosses_hole=crosses_hole or hole
				var outside: bool = absf(local_lat)>corridor.limit(s)
				off_road=off_road or outside
				if d< -0.2 or d>STEP*1.8 or (outside and not world):
					valid=false
					break
				var local_height: float=p.y-corridor.point(s,local_lat).y
				var local_tangent := rail.tangent_at(entry_s+direction*length*i/count)*direction
				if (not world and not hole and (local_height< -0.45 or local_height>5.0)) or local_tangent.dot(course.forward(s))<(0.35 if world else 0.7) or absf(local_tangent.y)>0.35:
					valid=false
					break
				if (world and course.out_of_bounds(samples[-1],p)) or (not world and p.y<course.kill_y(s)):
					valid=false
					break
				if not corridor.blocker_hit(samples[-1],p,1.5).is_empty():
					valid=false
					break
				samples.append(p)
				stations.append(s)
				last=s
			if not valid: continue
			var exit: Vector3 = samples[-1]
			var exit_lat: float = corridor.lateral(last,exit)
			var exit_tangent := rail.tangent_at(entry_s+direction*length)*direction
			var exit_height: float = exit.y-corridor.point(last,exit_lat).y
			var progress := course.delta_s(station,last)
			if progress<MIN_PROGRESS or exit_height>4.0 or exit_tangent.dot(course.forward(last))<0.85: continue
			# Use an ordinary tangent release onto a road, not an airborne
			# shortcut with an untested landing or another rail transfer.
			var landing := exit+exit_tangent*12.0
			var land_s: float = corridor.station(landing,last)
			var land_lat: float=corridor.lateral(land_s,landing)
			if absf(land_lat)>corridor.limit(land_s)-0.5 or not _ground_safe(course,land_s,land_lat): continue
			if not _ground_safe(course,last,exit_lat): continue
			if absf(exit_lat)>corridor.limit(last)-0.5 or exit_height< -0.4: continue
			if world and course.out_of_bounds(exit,landing): continue
			if not corridor.floor_blocks(last,exit_lat,land_s,land_lat).is_empty(): continue
			if not _gates_clear(course,samples,stations,world): continue
			if not corridor.blocker_hit(exit,landing,1.5).is_empty(): continue
			if length>progress*1.12: continue
			var option := {"rail":rail,"entry":entry,"tangent":tangent,"station":station,"height":height,"length":length,"progress":progress,"samples":samples,"stations":stations,"direction":direction,"crosses_hole":crosses_hole,"off_road":off_road}
			option["ground_comparison"]=RouteChoice.build_ground(course,corridor,option)
			out.append(option)
	return out


static func _ground_safe(course: Course,s: float,lat: float) -> bool:
	if course.in_gap(s): return false
	if course is AuthoredCourse and course.data.in_open(s):
		return course.ground!=null and course.ground.state_at(s,lat)==LaneFloor.CLEAR
	return true

## An opportunity may cross a race gate only at its real legal opening.
static func _gates_clear(course: Course,samples: Array[Vector3],stations: PackedFloat32Array,world: bool) -> bool:
	var gates := Array(course.checkpoints)
	gates.append(course.finish_s if course.finish_s>=0.0 else course.start_s)
	var progress := course.delta_s(stations[0],stations[-1])
	for gate: float in gates:
		var ahead := course.delta_s(stations[0],gate)
		if ahead<=0.0 or ahead>progress: continue
		var valid := false
		for i in range(1,samples.size()):
			if world:
				if course.world_gate_crossed(samples[i-1],samples[i],gate): valid=true
			else:
				var ds := course.delta_s(stations[i-1],stations[i])
				var advance := course.delta_s(stations[i-1],gate)
				if ds<=0.0 or advance<=0.0 or advance>ds: continue
				var p := samples[i-1].lerp(samples[i],advance/ds)
				if course is AuthoredCourse:
					valid=course.crossed_gate(stations[i-1],stations[i],p,gate)
				else: valid=true
			if valid: break
		if not valid: return false
	return true
