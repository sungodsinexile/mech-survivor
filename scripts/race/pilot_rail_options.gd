extends RefCounted
## Race-local, immutable catalogue of simple stationary rail opportunities.
## Geometry only; no racer-specific physics or controller instructions here.
const STEP := 8.0
const MIN_PROGRESS := 24.0

static func build(course: Course, corridor: RefCounted) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if course is FreeformCourse: return out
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
			var samples: Array[Vector3] = [entry]
			var stations := PackedFloat32Array([station])
			var valid := true
			var count := ceili(length/STEP)
			var last := station
			for i in range(1,count+1):
				var p := rail.point_at(entry_s+direction*length*i/count)
				var s: float = corridor.station(p,last)
				var d := course.delta_s(last,s)
				var local_lat: float = corridor.lateral(s,p)
				# Initial supported rails stay within the road volume; they must
				# never bypass a physical gate via a station-only shortcut.
				if d< -0.2 or d>STEP*1.8 or absf(local_lat)>corridor.limit(s) or course.in_gap(s):
					valid=false
					break
				var local_height: float=p.y-corridor.point(s,local_lat).y
				var local_tangent := rail.tangent_at(entry_s+direction*length*i/count)*direction
				if local_height< -0.45 or local_height>5.0 or local_tangent.dot(course.forward(s))<0.7 or absf(local_tangent.y)>0.35:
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
			if absf(corridor.lateral(land_s,landing))>corridor.limit(land_s)-0.5 or course.in_gap(land_s): continue
			if not corridor.blocker_hit(exit,landing,1.5).is_empty(): continue
			if length>progress*1.12: continue
			out.append({"rail":rail,"entry":entry,"tangent":tangent,"station":station,"height":height,"length":length,"progress":progress,"samples":samples,"stations":stations,"direction":direction})
	return out
