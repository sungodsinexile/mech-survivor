@tool
class_name TrackGeometry
extends RefCounted
## Pure authoring compiler: identical samples, mesh and blocker transforms for editor and race.
const STEP := 4.0
const VERSION := 1 # V1 ghost namespace, never change for V2 edits
const V2_COMPILER_REVISION := 2
## Metres a machine needs to roll to a stop from top speed after the finish (Race brakes it at 32 m/s²).
const STOPPING_DISTANCE := 160.0
## For judging jumps: the strongest gravity and lowest top speed of the frames (FrameStats), and a
## cautious average acceleration from a standstill.
const JUMP_GRAVITY := 34.0
const JUMP_TOP_SPEED := 94.0
const JUMP_ACCELERATION := 10.0
const LANDING_ROOM := 60.0
const OPEN_RUN_UP := 60.0
var version := 1
var closed := true
## Kinked joins between stretches are rounded off instead of folding the road.
var round_sharp_joins := false
var wall_brace := false
var opening_moment: RaceMoment
var moment_stations := {}
var cutaways := {}
var pursuit_moments := {}
var assaults := {}
var ram_stations: Array[float] = []
var pursuits: Array[Vector2] = []
var world_boundaries := false
var world_reset_y := -100.0
var gate_extra_width := 20.0
var gate_below := 80.0
var gate_above := 80.0
var reset_volumes: Array[Dictionary] = []
var section_speed := 0.0
var section_charge := 1.0
var solo_errors: Array[String] = []
var pack_errors: Array[String] = []
var section_errors: Array[String] = []
var pos := PackedVector3Array()
var tangents := PackedVector3Array()
var right := PackedVector3Array()
var up := PackedVector3Array()
var widths := PackedFloat32Array()
var left_walls := PackedFloat32Array()
var right_walls := PackedFloat32Array()
var distances := PackedFloat32Array()
var length := 0.0
var n := 0
var start_s := 0.0
var checkpoints := PackedFloat32Array()
var hybrid_checkpoints := false
var checkpoint_interval := 120.0
## Explicit world openings indexed by their guide sample. Default checkpoints have no entry.
var custom_gates: Dictionary = {}
## A to B races only: where the run ends, in metres along the road. -1 on every other track.
var finish_s := -1.0
var section_start := -1.0
var section_end := -1.0
var blockers: Array[Dictionary] = []
var errors: Array[String] = []
var warnings: Array[String] = []
var fingerprint := ""
## Look of the road leaving each road point. Null is the standard road.
var surfaces: Array[ShaderMaterial] = []
## Its picked color, transparent for none, and the depth of the slab under it.
var colors: Array[Color] = []
var thickness := 0.0
## Course this was compiled from; AuthoredCourse reloads its scenery from here.
var source_id := ""
var kit_blocks: Array[Dictionary] = []
## Holes in the road, in driving order: {point, s0, s1, lip_y, landing_y, slope, speed, run_up}.
## `speed` is what a machine needs at the lip (m/s, INF if it cannot be cleared); `run_up` is the
## road it needs to get there from a standstill.
var gaps: Array[Dictionary] = []
var over_gap := PackedByteArray()   # 1 for each sample over a hole; empty without gaps
## Stretches with no road, where machines drive on whatever is placed there: {s0, s1}, in driving
## order. Neighbouring ones are joined. What is really there is LaneFloor's job.
var open_stretches: Array[Dictionary] = []
var over_open := PackedByteArray()  # 1 for each sample on open ground; empty without any
## Diagnostics identify authored nodes, not just anonymous resampled metres.
var diagnostic_nodes := {}
var source_names: Array[String] = []
var source_segments := PackedInt32Array()

func report(message: String, fatal: bool, nodes: Array = []) -> void:
	if fatal:
		errors.append(message)
	else:
		warnings.append(message)
	if not nodes.is_empty():
		diagnostic_nodes[message] = nodes.duplicate()

func segment_nodes(sample: int) -> Array:
	if source_segments.is_empty(): return []
	var i := source_segments[posmod(sample,source_segments.size())]
	return [source_names[i],source_names[(i+1)%source_names.size()]]

func location(sample: int) -> String:
	var names := segment_nodes(sample)
	return "%s → %s (%.0f m)" % [names[0],names[1],distances[sample]]


static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	# Centripetal Catmull-Rom, including the closing segment.
	var t1 := maxf(sqrt(a.distance_to(b)), 0.001)
	var t2 := t1 + maxf(sqrt(b.distance_to(c)), 0.001)
	var t3 := t2 + maxf(sqrt(c.distance_to(d)), 0.001)
	var u := lerpf(t1, t2, t)
	var a1 := a.lerp(b, u / t1)
	var a2 := b.lerp(c, (u-t1)/(t2-t1))
	var a3 := c.lerp(d, (u-t2)/(t3-t2))
	return a1.lerp(a2, u/t2).lerp(a2.lerp(a3,(u-t1)/(t3-t1)),t)

func compile(layout: Node) -> void:
	var points: Array[TrackPoint] = []
	var marks: Array[TrackMarker] = []
	var bs: Array[TrackBlocker] = []
	version = int(layout.get("geometry_version"))
	closed = version==1 or bool(layout.get("closed_circuit"))
	var is_race_to_finish := not closed and bool(layout.get("race_to_finish"))
	round_sharp_joins = version==2 and bool(layout.get("round_sharp_joins"))
	section_speed = float(layout.get("section_speed_kmh"))/3.6
	section_charge = float(layout.get("section_charge_fraction"))
	if version==2 and (not is_finite(section_speed) or section_speed<0.0 or not is_finite(section_charge) or section_charge<0 or section_charge>1):
		section_errors.append("Invalid section entry speed or charge.")
	var source := [VERSION, layout.get("checkpoint_spacing")]
	hybrid_checkpoints = layout is TrackLayout and layout.hybrid_checkpoints
	if hybrid_checkpoints: source.append("hybrid_checkpoints")
	if version==2: source.append([V2_COMPILER_REVISION,closed,section_speed,section_charge])
	# Only added for A to B races, so every older track keeps its fingerprint and its ghosts.
	wall_brace = version==2 and bool(layout.get("wall_brace"))
	if wall_brace: source.append("wall_brace")
	if is_race_to_finish: source.append("race_to_finish")
	if round_sharp_joins: source.append("round_sharp_joins")
	world_boundaries=version==2 and bool(layout.get("world_boundaries"))
	if world_boundaries:
		world_reset_y=float(layout.get("world_reset_y"))
		gate_extra_width=float(layout.get("gate_extra_width"))
		gate_below=float(layout.get("gate_below"))
		gate_above=float(layout.get("gate_above"))
		if not is_finite(world_reset_y) or not is_finite(gate_extra_width) or not is_finite(gate_below) or not is_finite(gate_above) or minf(gate_extra_width,gate_below)<0.0 or gate_above<=0.0:
			errors.append("Invalid world boundary or gate dimensions.")
		source.append(["world_boundaries",world_reset_y,gate_extra_width,gate_below,gate_above])
	# Looks only, so surfaces stay out of `source` and never start new ghosts.
	var whole: ShaderMaterial = layout.get("road_surface") if version==2 else null
	var whole_color := Color(0,0,0,0)
	if version==2 and layout is TrackLayout:
		whole_color=layout.road_color
		thickness=maxf(layout.road_thickness,0.0)
	for child in layout.get_children():
		if child is TrackPoint:
			points.append(child)
			colors.append(child.road_color if child.road_color.a>0.0 and version==2 else whole_color)
			surfaces.append(child.road_surface if child.road_surface!=null and version==2 else whole)
			source_names.append(str(child.name))
			source.append([child.position, child.road_width, child.bank_deg, child.left_wall, child.right_wall])
			if version==2: source.append(child.v2_properties())
		elif child is TrackBlocker:
			bs.append(child)
			source.append([child.transform, child.shape, child.size])
			if Mover.on(child)!=null: source.append(Mover.on(child).settings())
		elif child is TrackMarker:
			marks.append(child)
			source.append([child.position, child.kind])
			if world_boundaries and not child.gate_settings().is_empty(): source.append(child.gate_settings())
		elif child is TrackResetVolume:
			if world_boundaries:
				if not child.size.is_finite() or minf(child.size.x,minf(child.size.y,child.size.z))<=0.0 or not child.transform.is_finite() or absf(child.basis.determinant())<0.0001:
					errors.append("Invalid reset volume: "+str(child.name))
				else:
					reset_volumes.append({"transform":child.transform,"inverse":child.transform.affine_inverse(),"size":child.size})
					source.append(["reset",child.transform,child.size])
			else: warnings.append(str(child.name)+": enable World boundaries to use this reset volume.")
		else:
			if child.has_method("build_scatter"): child.build_scatter()
			# Kit pieces marked as obstacles, at any depth. Other scenery is ignored here.
			for piece in KitPiece.all_under(child):
				# Rivals remember one place for each obstacle, so a moving piece is left out for now.
				if piece.obstacle and not Mover.moves(piece,layout):
					var block := piece.block_in(layout)
					block["name"]=str(piece.name)
					kit_blocks.append(block)
					source.append([block.position,block.basis,block.size])
	# Only added when something moves, so every other track keeps its fingerprint and its ghosts.
	for child in layout.get_children():
		if child is TrackPoint or child is TrackMarker or child is TrackBlocker: continue
		for mover in Mover.all_under(child): source.append([mover.target().transform if mover.target()!=null else Transform3D.IDENTITY,mover.settings()])
	# What stands on open ground is part of the track there, so moving it starts new ghosts.
	if version==2 and points.any(func(p: TrackPoint) -> bool: return p.is_open()): _note_scenery(layout,layout,source)
	fingerprint = var_to_str(source).sha256_text().substr(0, 20)
	if points.size() < (4 if version==1 else (3 if closed else 2)) or points.size() > (160 if version==1 else 512):
		errors.append("Insufficient control points or compiler control-point budget exceeded.")
		return
	for i in points.size():
		var p := points[i]
		var next := points[(i+1)%points.size()]
		if version==2 and p.segment_mode==TrackPoint.SHAPE_HANDLES and (closed or i<points.size()-1):
			var chord := Vector2(next.position.x-p.position.x,next.position.z-p.position.z).normalized()
			if p.outgoing_handle.normalized().dot(chord)<-0.9 or next.incoming_handle.normalized().dot(chord)>0.9:
				report("%s → %s: a handle points backwards. Check for a loop in the guide." % [p.name,next.name],false,[str(p.name),str(next.name)])
		if not p.position.is_finite():
			report("%s: non-finite position." % p.name,true,[str(p.name)])
		elif (closed or i<points.size()-1) and p.position.distance_to(next.position) < (12.0 if version==1 else 0.05):
			report("%s → %s: adjacent points are too close for this compiler." % [p.name,next.name],true,[str(p.name),str(next.name)])
		if not is_finite(p.road_width) or p.road_width < (18.0 if version==1 else 0.1) or p.road_width > (160.0 if version==1 else TrackPoint.MAX_WIDTH) or not is_finite(p.bank_deg) or absf(p.bank_deg) > (15.0 if version==1 else 89.9) or not is_finite(p.left_wall) or not is_finite(p.right_wall) or minf(p.left_wall,p.right_wall) < 0.0 or maxf(p.left_wall,p.right_wall) > (40.0 if version==1 else 1000.0):
			report("Invalid width/bank/wall at %s." % p.name,true,[str(p.name)])
		if version==2 and (not p.outgoing_handle.is_finite() or not p.incoming_handle.is_finite() or not is_finite(p.grade_percent) or not is_finite(p.arc_angle_deg) or absf(p.arc_angle_deg)>=359.0 or p.segment_mode not in [0,1,2,3,4]):
			report("Invalid V2 segment profile at %s." % p.name,true,[str(p.name)])
	if not errors.is_empty():
		return
	if version==2:
		TrackPathV2.compile(points,self)
	else:
		_sample_v1(points)
	if not errors.is_empty(): return
	_judge_gaps()
	_judge_folds()
	if not errors.is_empty(): return
	_validate_road()
	if not errors.is_empty(): return
	if version==2 and not TrackRoadMesh.within_budget(self):
		errors.append("Road mesh exceeds vertex budget; split the experiment.")
		return
	_compile_features(layout,marks,bs,is_race_to_finish)
	if version==2:
		opening_moment = layout.opening_moment
		for i in points.size():
			var sample := sample_at_point(i)
			if sample < 0: continue
			var s := distances[sample]
			moment_stations[str(points[i].name)] = s
			if points[i].moment != null:
				match points[i].race_cue:
					0: cutaways[s] = points[i].moment
					1: pursuit_moments[s] = points[i].moment
					_: report("Assign a moment to an entry or standalone point, not Escape.",false,[str(points[i].name)])
		_compile_pursuits(points)

func _compile_pursuits(points: Array[TrackPoint]) -> void:
	var entry := -1
	for i in points.size():
		var cue := points[i].race_cue
		if cue == 0: continue
		var names := [str(points[i].name)]
		if closed:
			report("Pursuits require an open road.",false,names)
			return
		var sample := sample_at_point(i)
		if sample < 0:
			report("Race cue has no road sample.",false,names)
			continue
		if cue == 3:
			if entry < 0: report("Ram needs an earlier Interloper enters cue.",false,names)
			else:
				ram_stations.append(distances[sample])
				if points[i].assault: assaults[distances[sample]] = points[i].assault
			continue
		if cue == 1:
			if entry >= 0: report("Duplicate pursuit start. Place Escape first.",false,names)
			else: entry = i
		elif entry < 0:
			report("Escape needs an earlier Interloper enters cue.",false,names)
		else:
			var start := distances[sample_at_point(entry)]
			if distances[sample] > start: pursuits.append(Vector2(start,distances[sample]))
			entry = -1
	if entry >= 0: report("Add an Escape cue farther down the road to enable pursuit.",false,[str(points[entry].name)])

func _note_scenery(node: Node, layout: Node, source: Array) -> void:
	for child in node.get_children():
		if child.owner!=layout or child is TrackPoint or child is TrackMarker or child is TrackBlocker or child is Mover: continue
		if child is Node3D: source.append([child.scene_file_path,child.transform])
		_note_scenery(child,layout,source)

func _sample_v1(points: Array[TrackPoint]) -> void:
	var dense := PackedVector3Array()
	var props: Array[Vector4] = []
	var dense_segments := PackedInt32Array()
	var acc := PackedFloat32Array([0.0])
	var m := points.size()
	for i in m:
		var p := points[i]
		var q := points[(i+1)%m]
		var steps := clampi(ceili(p.position.distance_to(q.position)/2.0), 12, 2000)
		for j in steps:
			var t := float(j)/steps
			dense.append(_curve(points[posmod(i-1,m)].position,p.position,q.position,points[(i+2)%m].position,t))
			dense_segments.append(i)
			props.append(Vector4(p.road_width,p.bank_deg,p.left_wall,p.right_wall).lerp(Vector4(q.road_width,q.bank_deg,q.left_wall,q.right_wall),t))
	for i in dense.size():
		acc.append(acc[-1]+dense[i].distance_to(dense[(i+1)%dense.size()]))
	length = acc[-1]
	if length < 300.0 or length > 12000.0:
		errors.append("Loop length must be 300–12000 m.")
		return
	n = ceili(length/STEP)
	var j := 0
	var banks := PackedFloat32Array()
	for i in n:
		var s := float(i)*length/n
		while j < dense.size()-1 and acc[j+1] < s:
			j += 1
		var f := (s-acc[j])/maxf(0.001,acc[j+1]-acc[j])
		var v := props[j].lerp(props[(j+1)%dense.size()],f)
		pos.append(dense[j].lerp(dense[(j+1)%dense.size()],f))
		distances.append(s)
		source_segments.append(dense_segments[j])
		widths.append(v.x)
		banks.append(v.y)
		left_walls.append(v.z)
		right_walls.append(v.w)
	for i in n:
		var f := (pos[(i+1)%n]-pos[posmod(i-1,n)]).normalized()
		var r := f.cross(Vector3.UP).normalized().rotated(f,deg_to_rad(banks[i]))
		tangents.append(f)
		right.append(r)
		up.append(r.cross(f).normalized())

func _compile_opening(mark: TrackMarker, i: int) -> void:
	var front := TrackPathV2.flat(tangents[i]).normalized()
	if not mark.position.is_finite() or front.is_zero_approx() or not mark.gate_settings().all(func(value: float) -> bool: return is_finite(value)) or mark.gate_width<=0.0 or mark.gate_above<=0.0 or mark.gate_below<0.0 or absf(mark.gate_yaw)>=90.0:
		session_issue("Invalid world checkpoint dimensions or direction at "+str(mark.name),solo_errors,[str(mark.name)])
		return
	var basis := Basis.looking_at(front).rotated(Vector3.UP,deg_to_rad(mark.gate_yaw))
	custom_gates[i]={"origin":mark.position,"basis":basis,"half":mark.gate_width*0.5,"above":mark.gate_above,"below":mark.gate_below,"side":mark.restart_side}
	if absf((pos[i]-mark.position).dot(basis.x))>mark.gate_width*0.5:
		report("%s misses the guide centre. Check the rival route." % mark.name,false,[str(mark.name)])
	if mark.restart_side!=0.0 and (not is_open_sample(i) or absf(mark.restart_side)>widths[i]*0.5):
		report("%s restart preference falls outside open ground." % mark.name,false,[str(mark.name)])


func _compile_features(layout: Node, marks: Array[TrackMarker], bs: Array[TrackBlocker], is_race_to_finish := false) -> void:
	# Single start marker; otherwise start at the first point. Explicit checkpoints
	# replace automatic spacing, and are ordered by forward distance from start.
	var starts := 0
	var finishes := 0
	for mark in marks:
		var s := nearest(mark.position)
		if world_boundaries and mark.kind==1 and mark.custom_gate:
			_compile_opening(mark,idx(s))
		elif mark.position.distance_to(pos[idx(s)]) > widths[idx(s)]*0.5+5.0 or absf((mark.position-pos[idx(s)]).dot(up[idx(s)]))>8.0:
			session_issue("%s is not on/near the road; closest %s." % [mark.name,location(idx(s))],solo_errors if mark.kind in [0,1,4] else section_errors,[str(mark.name)]+segment_nodes(idx(s)))
		match mark.kind:
			0:
				start_s = s
				starts += 1
			1: checkpoints.append(s)
			2:
				if section_start >= 0.0: session_issue("Use one section start.",section_errors,[str(mark.name)])
				section_start = s
			3:
				if section_end >= 0.0: session_issue("Use one section end.",section_errors,[str(mark.name)])
				section_end = s
			4:
				finishes += 1
				if is_race_to_finish: finish_s = s
				else: report("%s is ignored: only an A to B race has a separate finish." % mark.name,false,[str(mark.name)])
	if is_race_to_finish: _place_race_ends(starts>0,finishes>0)
	if finishes > 1: session_issue("Use only one finish.",solo_errors,[])
	if starts > 1: session_issue("Use only one start/finish marker.",solo_errors,[])
	var is_race := finish_s>=0.0
	var race_length := finish_s-start_s if is_race else length
	if is_race and race_length<80.0:
		session_issue("The finish must be at least 80 m after the start.",solo_errors,[])
		return
	var manual := checkpoints.duplicate()
	var automatic := (hybrid_checkpoints or manual.is_empty()) and (closed or is_race)
	if automatic:
		var spacing := float(layout.get("checkpoint_spacing"))
		if not is_finite(spacing) or spacing < 60.0 or spacing > 250.0:
			errors.append("Checkpoint spacing must be 60–250 m.")
			return
		checkpoint_interval = spacing
		checkpoints.clear()
		var count := maxi(2, ceili(race_length/spacing))
		for i in range(1,count):
			checkpoints.append(distances[idx(start_s+race_length*i/count)])
	else:
		var ordered := Array(checkpoints)
		ordered.sort_custom(func(a,b): return distance_from_start(a)<distance_from_start(b))
		checkpoints = PackedFloat32Array(ordered)
	var prev := 0.0
	var prev_s := start_s
	if automatic and not (gaps.is_empty() and open_stretches.is_empty()):
		# Move a checkpoint back to where a restart can still make the jump, or drop it. On open ground
		# hybrid gates wait for LaneFloor to read the actual collision.
		var kept := PackedFloat32Array()
		var last_kept := 0.0
		for s in checkpoints:
			var d := distance_from_start(s)
			while d>last_kept+40.0 and (near_gap(start_s+d) or near_open(start_s+d)): d-=4.0
			if d<last_kept+40.0 or near_gap(start_s+d) or near_open(start_s+d): continue
			kept.append(distances[idx(start_s+d)])
			last_kept=d
		checkpoints=kept
	if automatic and not manual.is_empty():
		var merged := Array(manual)
		for s in checkpoints:
			var room := true
			for pinned in manual:
				if absf(distance_from_start(s)-distance_from_start(pinned))<42.0:
					room=false
					break
			if room: merged.append(s)
		merged.sort_custom(func(a,b): return distance_from_start(a)<distance_from_start(b))
		checkpoints=PackedFloat32Array(merged)
	if not gaps.is_empty():
		for s in manual:
			if near_gap(s): report("Checkpoint at %s is too close to a gap. A restart there may not reach the far side." % location(idx(s)),false,segment_nodes(idx(s)))
	if not gaps.is_empty() and near_gap(start_s): report("The start is too close to a gap for a standing start to clear it.",false,segment_nodes(idx(start_s)))
	if in_open(start_s): session_issue("The start is on open ground. The grid needs road under it.",solo_errors,segment_nodes(idx(start_s)))
	var scan_note := " before open-ground scan" if hybrid_checkpoints and world_boundaries and is_race and not open_stretches.is_empty() else ""
	for s in checkpoints:
		var d := distance_from_start(s)
		if d-prev < 40.0 or race_length-d < 40.0:
			session_issue("Checkpoints must be ≥40 m apart and away from start: %s / %s." % [location(idx(prev_s)),location(idx(s))],solo_errors,segment_nodes(idx(prev_s))+segment_nodes(idx(s)))
			break
		if d-prev > 300.0:
			report("Checkpoint gap exceeds 300 m%s: %s / %s." % [scan_note,location(idx(prev_s)),location(idx(s))],false,segment_nodes(idx(prev_s))+segment_nodes(idx(s)))
		prev = d
		prev_s = s
	var last_gate := finish_s if is_race else start_s
	if (closed or is_race) and race_length-prev > 300.0:
		report("Final checkpoint gap exceeds 300 m%s: %s / %s." % [scan_note,location(idx(prev_s)),location(idx(last_gate))],false,segment_nodes(idx(prev_s))+segment_nodes(idx(last_gate)))
	if not closed and not is_race:
		if section_start<0: section_start=minf(6.0,length*0.1)
		if section_end<0: section_end=length-minf(6.0,length*0.1)
		solo_errors.append("Test road: it has no lap or finish, so it only runs as a section.")
		pack_errors.append("Test road: rivals need a circuit or an A to B race.")
	if section_start >= 0.0 and section_end < 0.0: section_end = fposmod(section_start+minf(250.0,length*0.5),length)
	if section_start < 0.0 and section_end >= 0.0: session_issue("Section end needs a section start.",section_errors,[])
	if section_start >= 0.0 and (fposmod(section_end-section_start,length) if closed else section_end-section_start)<(40.0 if version==1 else 2.0): session_issue("Section length/order is invalid.",section_errors,[])
	for b in bs:
		if not b.position.is_finite() or not b.size.is_finite() or b.size.x < 1.0 or b.size.y < 1.0 or b.size.z < 1.0 or b.size.length() > 80.0 or not b.scale.is_equal_approx(Vector3.ONE) or absf(b.rotation.x)>0.001 or absf(b.rotation.z)>0.001 or b.shape not in [0,1]:
			report("%s: use finite positive Size (1–80 m overall), yaw only, no scale." % b.name,true,[str(b.name)])
			continue
		var s := nearest(b.position)
		var q := idx(s)
		var lateral := (b.position-pos[q]).dot(right[q])
		var radius := maxf(b.size.x,b.size.z)*0.5 if b.shape == 1 else Vector2(b.size.x,b.size.z).length()*0.5
		if not is_open_sample(q) and (absf(lateral) > widths[q]*0.5+radius or absf((b.position-pos[q]).dot(up[q])) > 4.0):
			report("%s: bottom centre must be near road surface (%s)." % [b.name,location(q)],true,[str(b.name)]+segment_nodes(q))
		blockers.append({"name":str(b.name),"ram":b.is_in_group("ram_target"),"position":b.position,"basis":b.basis,"size":b.size,"shape":b.shape,"s":s,"lat":lateral,"r":radius})
		if Mover.on(b)!=null: blockers[-1]["mover"]=Mover.on(b).settings()
		if widths[q]*0.5+absf(lateral)-radius < 9.0:
			report("%s leaves no conservative 9 m passing lane at %s." % [b.name,location(q)],false,[str(b.name)]+segment_nodes(q))
	for b in kit_blocks:
		# Pieces off the road or up on a deck are scenery, not an error.
		var s := nearest(b.position)
		var q := idx(s)
		# On open ground this may be the floor itself. LaneFloor finds what is really in the way.
		if is_open_sample(q): continue
		var lateral: float = (b.position-pos[q]).dot(right[q])
		var radius := Vector2(b.size.x,b.size.z).length()*0.5
		if absf(lateral)<=widths[q]*0.5+radius and absf((b.position-pos[q]).dot(up[q]))<=4.0:
			blockers.append({"name":b.name,"position":b.position,"basis":b.basis,"size":b.size,"shape":0,"s":s,"lat":lateral,"r":radius,"kit":true})
	if automatic:
		# Automatic suggestions move away from blockers/too-narrow reset sites.
		# Explicit checkpoint markers never move silently.
		# Each entry is [road width, clear space either side] a restart needs, best first. Tracks from
		# the newer Track Lab look for room for a whole pack before settling for a solo restart, so one
		# obstacle near a checkpoint does not rule out rivals. Older tracks keep their checkpoints.
		var clearances := [[24.0,10.0]] if version==1 else [[4.0,2.0]]
		if is_race or round_sharp_joins: clearances.push_front([24.0,10.0])
		for i in checkpoints.size():
			var nominal := checkpoints[i]
			if manual.has(nominal): continue
			var before := start_s if i==0 else checkpoints[i-1]
			var after := last_gate if i==checkpoints.size()-1 else checkpoints[i+1]
			var found := false
			for room in clearances:
				for d in range(0,41,4):
					for sign_i in [1.0,-1.0]:
						var candidate := distances[idx(nominal+d*sign_i)]
						if near_gap(candidate) or near_open(candidate): continue
						if fposmod(candidate-before,length)<40.0 or fposmod(after-candidate,length)<40.0 or absf(delta(nominal,candidate))>44.0: continue
						if widths[idx(candidate)]>=room[0] and clear_spawn(candidate,room[1]):
							checkpoints[i]=candidate
							found=true
							break
					if found: break
				if found: break
	for b in blockers:
		var s: float=b.s
		if not offset_clear(s,safe_offset(s,0.0)):
			report("Blockers obstruct all conservative AI lanes at %s." % location(idx(s)),false,[b.name]+segment_nodes(idx(s)))
	if not closed or version==2:
		if closed or is_race:
			for s in [start_s+6.0]+Array(checkpoints)+[start_s]:
				if widths[idx(s)]<4.0 or not clear_spawn(s,2.0):
					session_issue("Solo reset/start lacks clearance at "+location(idx(s)),solo_errors,segment_nodes(idx(s)))
		if section_start>=0 and (widths[idx(section_start)]<4.0 or not clear_spawn(section_start,2.0)):
			session_issue("Section spawn lacks clearance at "+location(idx(section_start)),section_errors,segment_nodes(idx(section_start)))
		if not closed and not is_race: return
	# Validate standard full grid + every reset lane (rivals reset at +/-6 m).
	for s in [start_s+6.0,start_s+16.0,start_s+26.0]+Array(checkpoints)+[start_s]:
		if widths[idx(s)] < 24.0:
			session_issue("Pack grid/reset needs 24 m width: %s." % location(idx(s)),pack_errors,segment_nodes(idx(s)))
			break
		if not clear_spawn(s, 10.0):
			session_issue("Blocker too close to pack grid/reset at %s." % location(idx(s)),pack_errors,segment_nodes(idx(s)))
			break
	# Grid rows are staggered +/-6 m at 6,16,26 m. Tight bends or crests
	# can put rows into each other despite a locally sufficient width.
	var grid: Array[Vector3]=[]
	for placement in [[6.0,-6.0],[6.0,6.0],[16.0,0.0],[26.0,-6.0],[26.0,6.0]]:
		var q := idx(start_s+float(placement[0]))
		grid.append(pos[q]+right[q]*float(placement[1]))
	for i in grid.size():
		for other in range(i+1,grid.size()):
			if grid[i].distance_to(grid[other])<7.0:
				session_issue("Pack grid rows overlap near %s." % location(idx(start_s)),pack_errors,segment_nodes(idx(start_s)))
				break
	if version==1 and section_start >= 0.0 and not clear_spawn(section_start,4.0):
		report("Section start intersects a blocker at %s." % location(idx(section_start)),true,segment_nodes(idx(section_start)))

## Start and finish of an A to B race. Without markers, both sit a little way in from the ends:
## room for the grid's rear rows before the start, room to stop after the finish.
func _place_race_ends(has_start: bool, has_finish: bool) -> void:
	if not has_start: start_s = minf(40.0,length*0.1)
	if not has_finish:
		finish_s = length-minf(STOPPING_DISTANCE,length*0.2)
		# Never over a hole or where machines come down.
		for gap in gaps:
			if finish_s>gap.s0-10.0 and finish_s<gap.s1+LANDING_ROOM: finish_s=minf(gap.s1+LANDING_ROOM,length-5.0)
	for end: Array in [["start",start_s],["finish",finish_s]]:
		if in_gap(end[1]): session_issue("The %s is over a gap." % end[0],solo_errors,segment_nodes(idx(end[1])))
	if length-finish_s < STOPPING_DISTANCE-1.0:
		report("Only %.0f m of road after the finish. A machine at top speed needs about %.0f m to stop." % [length-finish_s,STOPPING_DISTANCE],false,segment_nodes(idx(finish_s)))

## "Drive from here": a section from any spot to the end of the course, whatever the markers say.
func begin_section_at(s: float, entry_speed: float) -> void:
	section_errors.clear()
	section_start = s
	section_speed = entry_speed
	section_charge = 1.0
	if closed: section_end = fposmod(s-minf(30.0,length*0.1),length)
	elif finish_s>s+2.0: section_end = finish_s
	else: section_end = length-minf(6.0,length*0.1)
	if not closed and section_end-s<2.0:
		section_errors.append("There is no road left to drive after this point.")
	elif widths[idx(s)]<4.0 or not clear_spawn(s,2.0):
		section_errors.append("There is no clear space to start at this point.")

func is_gap_sample(i: int) -> bool:
	return not over_gap.is_empty() and over_gap[i]==1

func is_open_sample(i: int) -> bool:
	return not over_open.is_empty() and over_open[i]==1

func in_open(s: float) -> bool:
	return n>0 and is_open_sample(idx(s))

## No road surface here, whether it is a jump or open ground.
func surface_of(i: int) -> ShaderMaterial:
	if surfaces.is_empty() or i<0 or i>=source_segments.size(): return null
	return surfaces[clampi(source_segments[i],0,surfaces.size()-1)]

## [surface, color] here. Stretches that match are drawn together.
func look_of(i: int) -> Array:
	var surface := surface_of(i)
	if surface==null: return [null,Color(0,0,0,0)]
	return [surface,colors[clampi(source_segments[i],0,colors.size()-1)]]

func has_no_road(i: int) -> bool:
	return is_gap_sample(i) or is_open_sample(i)

## On open ground, or too close before it for a machine restarting from a standstill to get going.
func near_open(s: float) -> bool:
	for open in open_stretches:
		var ahead := delta(s,open.s0)
		if (ahead>=0.0 and ahead<OPEN_RUN_UP) or in_open(s): return true
	return false

func in_gap(s: float) -> bool:
	return n>0 and is_gap_sample(idx(s))

## Does the stretch from one distance to a later one touch a hole?
func crosses_gap(from: float, to: float) -> bool:
	for gap in gaps:
		# Around the lap seam, compare with the nearest copy of the hole.
		var start: float = from+delta(from,gap.s0)
		if from<start+gap.s1-gap.s0 and to>=start: return true
	return false

## Too close to a hole to restart from a standstill: in its run-up, over it, or where others land.
func near_gap(s: float) -> bool:
	for gap in gaps:
		var ahead := delta(s,gap.s0)
		if ahead<gap.run_up and ahead>-(gap.s1-gap.s0+LANDING_ROOM): return true
	return false

## Unbroken stretches of road as [first sample, last sample]. The last can pass n on a circuit.
func road_runs() -> Array[Vector2i]:
	var runs: Array[Vector2i] = []
	if gaps.is_empty() and open_stretches.is_empty():
		runs.append(Vector2i(0,n if closed else n-1))
		return runs
	var first := 0
	if closed:
		while first<n and not has_no_road(first): first+=1
	var i := first
	var end := first+n if closed else n
	while i<end:
		while i<end and has_no_road(i%n): i+=1
		var start := i
		while i<end and not has_no_road(i%n): i+=1
		if i-1>start: runs.append(Vector2i(start,i-1))
	return runs

## Speed at the lip that just reaches the far edge, from the ramp's slope and the height lost.
static func jump_speed(width: float, drop: float, slope: float) -> float:
	var height_to_spare := width*slope+drop
	if height_to_spare<=0.01: return INF
	return sqrt(JUMP_GRAVITY*width*width*(1.0+slope*slope)/(2.0*height_to_spare))

## A lane that turns back on itself within a machine's length or two sends rivals in circles. It is
## nearly always a curve handle pointing the wrong way, and is hard to see on a wide deck.
func _judge_folds() -> void:
	if n<4: return
	var reach := maxi(1,roundi(24.0/maxf(0.1,length/n)))
	var quiet := 0
	for i in (n if closed else n-reach):
		quiet-=1
		var a := Vector2(tangents[i].x,tangents[i].z)
		var b := Vector2(tangents[(i+reach)%n].x,tangents[(i+reach)%n].z)
		if quiet>0 or minf(a.length(),b.length())<0.2 or absf(a.angle_to(b))<2.1: continue
		quiet=reach*4
		report("The lane doubles back on itself at %s. A curve handle there may point the wrong way, and rivals will drive in circles." % location(i),false,segment_nodes(i))

func _judge_gaps() -> void:
	for gap in gaps:
		var names := [source_names[gap.point],source_names[(gap.point+1)%source_names.size()]]
		gap["speed"]=jump_speed(gap.s1-gap.s0,gap.lip_y-gap.landing_y,gap.slope)
		var speed := minf(gap.speed,JUMP_TOP_SPEED)
		gap["run_up"]=maxf(40.0,speed*speed/(2.0*JUMP_ACCELERATION))
		var where := "%s → %s" % names
		if gap.speed>JUMP_TOP_SPEED*0.95:
			report("Gap %s can't be cleared. Make it narrower, raise the ramp at the lip or lower the landing." % where,true,names)
		elif gap.speed>JUMP_TOP_SPEED*0.75:
			report("Gap %s needs %d km/h at the lip, close to top speed. A small mistake before it means a fall." % [where,roundi(gap.speed*3.6)],false,names)
		if not closed and gap.s1>length-20.0: report("Gap %s has nowhere to land. Add road after it." % where,true,names)
		if not closed and gap.s0<10.0: report("Gap %s is right at the start of the road. Add road before it." % where,true,names)

func is_test_road() -> bool:
	return not closed and finish_s<0.0

## Metres driven since the start line. Circuits count round the lap.
func distance_from_start(s: float) -> float:
	return s-start_s if finish_s>=0.0 else fposmod(s-start_s,length)

## First sample of the road leaving an authored point, or -1. The last point of an open road
## has no road leaving it, so it answers with the final sample.
func sample_at_point(point_index: int) -> int:
	if n==0 or point_index<0 or point_index>=source_names.size(): return -1
	if not closed and point_index==source_names.size()-1: return n-1
	return source_segments.find(point_index)

func session_issue(message: String, target: Array[String], nodes: Array) -> void:
	if version==1: report(message,true,nodes)
	else:
		target.append(message)
		diagnostic_nodes[message]=nodes

func session_errors(section: bool, pack: bool) -> Array[String]:
	if section: return section_errors if section_start>=0 else ["Add a section start marker."]
	return solo_errors+pack_errors if pack else solo_errors

func _validate_road() -> void:
	# A steep slope is a playtest concern, not invalid geometry. Report
	# the steepest sample per authored segment, rather than flooding the dock.
	var steepest := {}
	var tilted := {}
	for i in n:
		if has_no_road(i): continue
		if not tangents[i].is_finite() or not right[i].is_finite() or right[i].length_squared()<0.9:
			report("Road frame is undefined at %s (vertical or degenerate tangent)." % location(i),true,segment_nodes(i))
			return
		if version==2 and up[i].dot(Vector3.UP)<cos(deg_to_rad(48.0)):
			var segment:=source_segments[i]
			if not tilted.has(segment) or up[i].y<up[tilted[segment]].y: tilted[segment]=i
		if absf(tangents[i].y)>0.36:
			var segment := source_segments[i]
			if not steepest.has(segment) or absf(tangents[i].y)>absf(tangents[steepest[segment]].y):
				steepest[segment]=i
	for sample in steepest.values():
		var i: int = sample
		var angle := rad_to_deg(asin(clampf(absf(tangents[i].y),0.0,1.0)))
		var grade := absf(tangents[i].y)/maxf(Vector2(tangents[i].x,tangents[i].z).length(),0.0001)*100.0
		report("Steep %s at %s: %.0f%% grade (%.1f°). Playtest traction and landing." % ["uphill" if tangents[i].y>0 else "downhill",location(i),grade,angle],false,segment_nodes(i))
	for sample in tilted.values():
		var i:int=sample
		report("Surface tilt %.1f° at %s exceeds current floor angle. Test contact; geometry is allowed." % [rad_to_deg(acos(clampf(up[i].y,-1,1))),location(i)],false,segment_nodes(i))
	if version==2: _narrow_folds()
	var buckets := {}
	var overlap_reported := false
	for i in (n if closed else n-1):
		var q := (i+1)%n
		if has_no_road(i) or has_no_road(q): continue
		for side in [-1.0,1.0]:
			if (edge(q,side)-edge(i,side)).dot(tangents[i]) <= 0.05:
				report("Road folds at %s: widen turn radius or narrow road." % location(i),true,segment_nodes(i))
				return
		if version==2 and (i%8!=0 or overlap_reported): continue
		var key := Vector2i(floori(pos[i].x/64.0),floori(pos[i].z/64.0))
		for x in range(-3,4):
			for y in range(-3,4):
				for k in buckets.get(key+Vector2i(x,y),[]):
					var ds := absf(delta(distances[k],distances[i]))
					var margin := (widths[k]+widths[i])*0.5
					if ds > margin*1.7+16.0 and Vector2(pos[k].x-pos[i].x,pos[k].z-pos[i].z).length() < margin+3.0:
						report("Road approaches/overlaps itself: %s / %s. Route projection may be ambiguous." % [location(k),location(i)],version==1,segment_nodes(k)+segment_nodes(i))
						if version==1: return
						overlap_reported=true
						break
		if not buckets.has(key): buckets[key]=[]
		buckets[key].append(i)

const NARROWEST := 12.0       # a tight corner may squeeze the road to this, never less
const TAPER := 0.35           # metres of width gained per metre of road either side of a squeeze

## True where the road's inside edge would run backwards between this sample and the next.
func _folds(i: int) -> bool:
	var q := (i+1)%n
	if has_no_road(i) or has_no_road(q): return false
	return (edge(q,-1.0)-edge(i,-1.0)).dot(tangents[i])<=0.05 or (edge(q,1.0)-edge(i,1.0)).dot(tangents[i])<=0.05

## A corner tighter than half the road's width used to reject the whole track. Squeeze the road
## there instead and say so. Roads that never fold are returned exactly as they were.
func _narrow_folds() -> void:
	var asked := widths.duplicate()
	var last := n if closed else n-1
	var worst := {}
	for attempt in 40:
		var folded := PackedInt32Array()
		for i in last:
			if _folds(i): folded.append(i)
		if folded.is_empty(): break
		var target := {}
		for i in folded:
			for k in range(-2,4):
				var j := posmod(i+k,n) if closed else clampi(i+k,0,n-1)
				target[j]=maxf(minf(NARROWEST,asked[j]),widths[j]*0.88)
		var changed := false
		for j: int in target:
			if target[j]<widths[j]-0.001:
				widths[j]=target[j]
				changed=true
		if not changed: break
		# Ease the width back out, both ways round, so a squeeze reads as a funnel and not a step.
		var ds := length/last*TAPER
		for lap in (2 if closed else 1):
			for i in last: widths[(i+1)%n]=minf(widths[(i+1)%n],widths[i]+ds)
			for i in range(last-1,-1,-1): widths[i]=minf(widths[i],widths[(i+1)%n]+ds)
	for i in n:
		if widths[i]<asked[i]-0.5:
			var segment := source_segments[i]
			if not worst.has(segment) or widths[i]<widths[worst[segment]]: worst[segment]=i
	for i: int in worst.values():
		report("Road narrowed to %.0f m (you asked for %.0f) at %s: the corner is too tight for the full width." % [widths[i],asked[i],location(i)],false,segment_nodes(i))

func idx(s: float) -> int:
	return posmod(roundi(fposmod(s,length)/length*n),n) if closed else clampi(roundi(s/length*(n-1)),0,n-1)

func nearest(p: Vector3) -> float:
	var q := 0
	var best := INF
	for i in n:
		var d := p.distance_squared_to(pos[i])
		if d < best:
			best = d
			q = i
	return distances[q]

func delta(a: float,b: float) -> float:
	return fposmod(b-a+length*0.5,length)-length*0.5 if closed else b-a

func edge(i: int, side: float) -> Vector3:
	return pos[i]+right[i]*widths[i]*0.5*side

func clear_spawn(s: float, lateral_margin: float) -> bool:
	for b in blockers:
		if absf(delta(s,b.s)) < b.r+9.0 and absf(b.lat)<b.r+lateral_margin:
			return false
	return true

func safe_offset(s: float, desired: float, margin := 4.0, include_movers := true) -> float:
	var cap := maxf(0.0,widths[idx(s)]*0.5-margin)
	var best := clampf(desired,-cap,cap)
	var best_cost := INF
	if offset_clear(s,best,margin,include_movers): return best
	# Search the whole width; common obstacle data for all drivers.
	for k in range(ceili(2*cap/1.0)+1):
		var x := clampf(-cap+k,-cap,cap)
		if offset_clear(s,x,margin,include_movers):
			var cost := absf(x-desired)
			if cost < best_cost:
				best=x
				best_cost=cost
	return best

func offset_clear(s: float, lateral: float, margin := 4.0, include_movers := true) -> bool:
	for b in blockers:
		if not include_movers and b.has("mover"): continue
		if absf(delta(s,b.s)) < b.r+8.0 and absf(lateral-b.lat)<b.r+margin:
			return false
	return true

func mesh_chunks() -> Array:
	if version==2: return TrackRoadMesh.build(self)
	var result := []
	for c in range(0,n,50):
		var road := KitMesh.new()
		var walls := KitMesh.new()
		var strip := KitMesh.new()
		for i in range(c,mini(c+50,n)):
			var j := (i+1)%n
			var a := edge(i,-1)
			var b := edge(i,1)
			var d := edge(j,-1)
			var e := edge(j,1)
			road.quad(a,d,e,b,pos[i]-up[i]*10)
			for side in [-1.0,1.0]:
				var ei := edge(i,side)
				var ej := edge(j,side)
				var hi := left_walls[i] if side<0 else right_walls[i]
				var hj := left_walls[j] if side<0 else right_walls[j]
				if hi>0.01 or hj>0.01:
					walls.quad(ei,ej,ej+Vector3.UP*hj,ei+Vector3.UP*hi,pos[i]-right[i]*side*10)
					walls.quad(ei,ej,ej+Vector3.UP*hj,ei+Vector3.UP*hi,pos[i]+right[i]*side*100)
				var ri: Vector3 = right[i]*side
				var rj: Vector3 = right[j]*side
				strip.quad(ei-ri*0.5+up[i]*0.06,ej-rj*0.5+up[j]*0.06,ej-rj*1.1+up[j]*0.06,ei-ri*1.1+up[i]*0.06,pos[i]-up[i]*5)
		result.append([road.commit(),walls.commit(),strip.commit()])
	return result

static func blocker_mesh(b: Dictionary) -> PrimitiveMesh:
	if b.shape == 1:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius=maxf(b.size.x,b.size.z)*0.5
		cylinder.bottom_radius=cylinder.top_radius
		cylinder.height=b.size.y
		return cylinder
	var m := BoxMesh.new()
	m.size=b.size
	return m

static func blocker_shape(b: Dictionary) -> Shape3D:
	if b.shape == 1:
		var cylinder := CylinderShape3D.new()
		cylinder.radius=maxf(b.size.x,b.size.z)*0.5
		cylinder.height=b.size.y
		return cylinder
	var s := BoxShape3D.new()
	s.size=b.size
	return s
