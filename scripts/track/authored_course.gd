class_name AuthoredCourse
extends Course
## Adapter from the authoring compiler to the existing physics/race/AI interface.
var data: TrackGeometry
## Consumed during _ready. Direct geometry-only callers can still load by ID.
var source_layout: TrackLayout
## What is really under the open-ground lanes. Null until read_ground(), and on tracks without any.
var ground: LaneFloor

func _sample() -> void:
	pos=data.pos
	tangents=data.tangents
	right=data.right
	upv=data.up
	width=data.widths
	s_of=data.distances
	top_l=data.left_walls
	top_r=data.right_walls
	length=data.length
	n=data.n

func _features() -> void:
	start_s=data.start_s
	checkpoints=data.checkpoints
	finish_s=data.finish_s

func _overpass() -> void: pass
func _build_walls() -> void: pass

func _build_road() -> void:
	var i := 0
	for chunk in data.mesh_chunks():
		_chunk_body([[chunk[0],mat_road,true],[chunk[1],mat_steel,true],[chunk[2],mat_strip,false],[chunk[4] if chunk.size()>4 else null,mat_steel,false]],"AuthoredRoad%d"%i)
		if chunk.size()>3: TrackRoadMesh.dress(get_node("AuthoredRoad%d"%i).get_child(0),chunk[3],mat_road)
		i+=1

func _build_extras() -> void:
	var mat := Game.standard_mat(Color(0.95,0.36,0.06),0.1,0.65)
	_adopt_scenery()
	for b in data.blockers:
		if b.has("kit"): continue   # the piece brings its own mesh and collision
		var body := StaticBody3D.new()
		if b.get("ram",false): body.add_to_group("ram_target")
		body.collision_layer=Game.LAYER_WORLD
		body.collision_mask=0
		add_child(body)
		body.transform=Transform3D(b.basis,b.position+Vector3.UP*b.size.y*0.5)
		var mi := MeshInstance3D.new()
		mi.mesh=TrackGeometry.blocker_mesh(b)
		mi.material_override=mat
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		cs.shape=TrackGeometry.blocker_shape(b)
		body.add_child(cs)
		if b.has("mover"): body.add_child(Mover.from_settings(b.mover))
	for s in checkpoints: _paint_gate(s,mat_paint)
	if not data.gaps.is_empty(): _build_gap_signs()
	if Game.section_test and data.section_start >= 0.0:
		var section_mat := Game.glow_mat(Color(0.85,0.25,1.0),1.0)
		_paint_gate(data.section_start,section_mat)
		_paint_gate(data.section_end,section_mat)
		var label := Label3D.new()
		label.text = "SECTION END"
		label.font_size = 72
		label.pixel_size = 0.08
		label.modulate = Color(1.0,0.5,1.0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(label)
		label.position = center(data.section_end) + Vector3.UP * 9.0

## Everything in the course scene that is not a road point, blocker or marker: kit pieces,
## assemblies, lights, anything. Moved over as is.
func _adopt_scenery() -> void:
	var layout := source_layout if source_layout != null else TrackCatalog.layout(data.source_id)
	source_layout = null
	if layout==null: return
	for child in layout.get_children():
		if child is TrackPoint or child is TrackBlocker or child is TrackMarker or child is TrackResetVolume: continue
		layout.remove_child(child)
		child.owner=null
		add_child(child)
	layout.free()

## Reads the floor of every open stretch from collision. Needs one physics step after the course is
## built, so Race calls it on its first tick. Moving things are left out: rivals track those apart.
func read_ground() -> void:
	if data.open_stretches.is_empty(): return
	var began := Time.get_ticks_msec()
	var moving: Array[RID] = []
	for mover in movers:
		for body in mover.target().find_children("*","CollisionObject3D",true,false): moving.append(body.get_rid())
		if mover.target() is CollisionObject3D: moving.append((mover.target() as CollisionObject3D).get_rid())
	ground=LaneFloor.new(data)
	ground.scan(get_world_3d().direct_space_state,moving)
	if data.hybrid_checkpoints and not data.closed:
		checkpoints=data.checkpoints.duplicate()
		checkpoints.append_array(ground.open_checkpoints())
		checkpoints.sort()
	print("[open ground] %d stretches, %d holes, read in %d ms" % [ground.stretches.size(),ground.holes.size(),Time.get_ticks_msec()-began])

func _floor_y(s: float, sideways: float) -> float:
	return ground.height(s,sideways) if ground!=null else NAN

func _build_start_gate() -> void:
	_paint_gate(start_s,mat_strip)
	if finish_s>=0.0: _paint_gate(finish_s,mat_strip)

func _paint_gate(s: float,material: Material) -> void:
	var i := idx(s)
	var m := KitMesh.new()
	if data.custom_gates.has(i):
		var gate: Dictionary = data.custom_gates[i]
		var facing: Basis = gate.basis
		var base: Vector3 = gate.origin
		for sign_: float in [-1.0,1.0]:
			m.box(base+facing.x*sign_*float(gate.half)+Vector3.UP*(gate.above-gate.below)*0.5,Vector3(0.8,gate.above+gate.below,0.8),facing)
		m.box(base+Vector3.UP*float(gate.above),Vector3(gate.half*2.0,0.8,0.8),facing)
		_chunk_body([[m.commit(),material,false]],"Gate")
		return
	if data.is_open_sample(i):
		# No road to paint a line on, so a frame you drive through marks it instead.
		var facing := Basis.looking_at(Vector3(tangents[i].x,0,tangents[i].z).normalized())
		for side: float in [-1.0,1.0]: m.box(data.edge(i,side)+Vector3.UP*4.0,Vector3(0.8,16.0,0.8),facing)
		m.box(pos[i]+Vector3.UP*12.0,Vector3(width[i],0.8,0.8),facing)
		_chunk_body([[m.commit(),material,false]],"Gate")
		return
	m.box(pos[i]+upv[i]*0.08,Vector3(width[i],0.10,1.0),Basis.looking_at(tangents[i],upv[i]))
	_chunk_body([[m.commit(),material,false]],"Gate")

## Directed crossing, not merely proximity. Same gate test for player and rivals.
func crossed_gate(previous: float,current: float,p: Vector3,gate: float) -> bool:
	var travel := delta_s(previous,current)
	var ahead := delta_s(previous,gate)
	# A fall down a mountain can move the nearest road a long way in one step, and crosses gates
	# high above the road. Circuits keep the tight limits, so a missed corner does not count.
	var is_race_to_finish := finish_s>=0.0 or ignores_height()
	if travel<=0.0 or travel>(120.0 if is_race_to_finish else 25.0) or ahead<=0.0 or ahead>travel: return false
	var i := idx(gate)
	var offset := p-pos[i]
	# The floor you built can sit a little under the lane.
	var lowest := -LaneFloor.BELOW if data.is_open_sample(i) else -3.0
	return absf(offset.dot(right[i]))<=width[i]*0.5+1.0 and offset.dot(upv[i])>=lowest and offset.dot(upv[i])<=(400.0 if is_race_to_finish else 30.0)

# V2 interpolates reference stations and projects onto actual segments.
# Keep the V1 query path unchanged for historical comparators.
func idx(s: float) -> int:
	return data.idx(s) if data.version==2 else super.idx(s)

func _fraction(s: float) -> float:
	return fposmod(s,length)/length*n if data.closed else clampf(s/length,0,1)*(n-1)

func _pair(s: float) -> Vector3:
	var f:=_fraction(s)
	var i:=mini(n-1,int(f))
	var j:=(i+1)%n if data.closed else mini(i+1,n-1)
	return Vector3(i,j,f-i)

func center(s: float) -> Vector3:
	if data.version==1: return super.center(s)
	var p:=_pair(s)
	var at:=pos[int(p.x)].lerp(pos[int(p.y)],p.z)
	var y:=_floor_y(s,0.0)
	if not is_nan(y): at.y=y
	return at

func forward(s: float) -> Vector3:
	if data.version==1: return super.forward(s)
	var p:=_pair(s)
	return tangents[int(p.x)].lerp(tangents[int(p.y)],p.z).normalized()

func lateral_dir(s: float) -> Vector3:
	if data.version==1: return super.lateral_dir(s)
	var p:=_pair(s)
	return right[int(p.x)].lerp(right[int(p.y)],p.z).normalized()

func road_width(s: float) -> float:
	if data.version==1: return super.road_width(s)
	var p:=_pair(s)
	return lerpf(width[int(p.x)],width[int(p.y)],p.z)

func surface_at(s: float, lateral_offset: float) -> Vector3:
	var p:=_pair(s)
	var a:=int(p.x)
	var b:=int(p.y)
	var u:=lateral_offset/maxf(road_width(s)*0.5,0.001)
	var at:=data.edge(a,u).lerp(data.edge(b,u),p.z)
	var y:=_floor_y(s,lateral_offset)
	if not is_nan(y): at.y=y
	return at

func surface_normal(s: float, lateral_offset: float = 0.0) -> Vector3:
	# The step at the edge of a hole is not a slope.
	if data.crosses_gap(s-0.8,s+0.8): return Vector3.UP if data.in_gap(s) else upv[idx(s)]
	if ground!=null and data.in_open(s):
		# Readings are two metres apart; look that far, and don't mistake a step for a slope.
		var along:=surface_at(s+2.0,lateral_offset)-surface_at(s-2.0,lateral_offset)
		var across:=surface_at(s,lateral_offset+2.0)-surface_at(s,lateral_offset-2.0)
		var n_:=across.cross(along).normalized()
		return n_ if n_.y>0.75 else Vector3.UP
	return lateral_dir(s).cross(surface_at(s+0.3,lateral_offset)-surface_at(s-0.3,lateral_offset)).normalized()

func horizontal_curvature(s: float) -> float:
	var a:=forward(s-1.0)*Vector3(1,0,1)
	var b:=forward(s+1.0)*Vector3(1,0,1)
	return a.signed_angle_to(b,Vector3.UP)/2.0

func vertical_curvature(s: float) -> float:
	if data.in_open(s): return 0.0   # the lane is not the ground; paths carry their own heights here
	return (asin(clampf(forward(s+1.0).y,-1,1))-asin(clampf(forward(s-1.0).y,-1,1)))/2.0

func nearest_s(p: Vector3, hint_s := -1.0) -> float:
	if data.version==1: return super.nearest_s(p,hint_s)
	var best:=INF
	var station:=0.0
	var hint:=idx(hint_s)
	var window:=ceili(60.0/(length/(n if data.closed else n-1)))
	for attempt in 2:
		var local:=attempt==0 and hint_s>=0
		var first:=hint-window if local else 0
		var last:=hint+window if local else n-1
		if not data.closed:
			first=maxi(first,0)
			last=mini(last,n-2)
		# Following a machine through the air, height says nothing about progress.
		var level := local and ignores_height()
		for k in range(first,last+1):
			var i:=posmod(k,n)
			var j:=(i+1)%n
			var segment:=pos[j]-pos[i]
			var offset:=p-pos[i]
			if level:
				segment.y=0.0
				offset.y=0.0
			var f:=clampf(offset.dot(segment)/maxf(segment.length_squared(),0.000001),0,1)
			var d:=offset.distance_squared_to(segment*f)
			if d<best:
				best=d
				station=s_of[i]+f*pos[i].distance_to(pos[j])
		if not local or best<60.0*60.0: break
	return fposmod(station,length) if data.closed else clampf(station,0,length)

func respawn_xform(s: float) -> Transform3D:
	if data.version==1: return super.respawn_xform(s)
	if ground!=null and data.in_open(s): return respawn_beside(s,0.0)
	var normal:=surface_normal(s)
	return Transform3D(Basis.looking_at(forward(s),normal),center(s)+normal)

## A restart as near as possible to `sideways` metres right of the middle. On open ground that means
## a clear bit of floor, backing up along the lane if there is none right here.
func respawn_beside(s: float, sideways: float) -> Transform3D:
	var preferred := sideways
	if data.custom_gates.has(idx(s)) and data.in_open(s):
		preferred+=float(data.custom_gates[idx(s)].side)
	var spot := ground.restart_near(s,preferred) if ground!=null and data.in_open(s) else {}
	if not spot.is_empty():
		var surface_up:=surface_normal(spot.s,spot.sideways)
		return Transform3D(Basis.looking_at(forward(spot.s),surface_up),surface_at(spot.s,spot.sideways)+surface_up)
	var normal:=surface_normal(s)
	return Transform3D(Basis.looking_at(forward(s),normal),center(s)+normal+lateral_dir(s)*sideways)

## The reference lane remains a routing guide, not a collision boundary.
func uses_world_bounds() -> bool:
	return data.world_boundaries

func out_of_bounds(from: Vector3,to: Vector3) -> bool:
	if not uses_world_bounds(): return to.y<kill_y(nearest_s(to))
	if minf(from.y,to.y)<data.world_reset_y: return true
	for zone in data.reset_volumes:
		var inverse: Transform3D=zone.inverse
		var size: Vector3=zone.size
		var box := AABB(-size*0.5,size)
		var a := inverse*from
		var b := inverse*to
		if box.has_point(a) or box.has_point(b) or box.intersects_segment(a,b)!=null: return true
	return false

## Actual directed plane intersection, not nearest-lane station projection.
func world_gate_crossed(from: Vector3,to: Vector3,gate: float,check_bounds := true) -> bool:
	var i := idx(gate)
	if data.custom_gates.has(i):
		var opening: Dictionary = data.custom_gates[i]
		var inverse := Transform3D(opening.basis,opening.origin).inverse()
		var start := inverse*from
		var end := inverse*to
		if start.z<=0.0 or end.z>0.0: return false
		if not check_bounds: return true
		var hit := start.lerp(end,start.z/(start.z-end.z))
		return absf(hit.x)<=opening.half and hit.y>=-opening.below and hit.y<=opening.above
	var front := Vector3(tangents[i].x,0,tangents[i].z).normalized()
	if front.length_squared()<0.01: front=tangents[i]
	var a := (from-pos[i]).dot(front)
	var b := (to-pos[i]).dot(front)
	if a>=0.0 or b<0.0 or b<=a: return false
	if not check_bounds: return true
	var offset := from.lerp(to,-a/(b-a))-pos[i]
	var side := front.cross(Vector3.UP).normalized()
	return absf(offset.dot(side))<=width[i]*0.5+data.gate_extra_width and offset.y>=-data.gate_below and offset.y<=data.gate_above

func kill_y(s: float) -> float:
	if uses_world_bounds(): return data.world_reset_y
	if data.version==1: return super.kill_y(s)
	if data.in_open(s): return data.pos[idx(s)].y-LaneFloor.BELOW-1.0
	for gap in data.gaps:
		if s>=gap.s0 and s<=gap.s1: return minf(gap.lip_y,gap.landing_y)-15.0
	return center(s).y-15.0

func in_gap(s: float) -> bool:
	return data.in_gap(s) or (ground!=null and ground.is_hole(s))

func crosses_gap(from: float,to: float) -> bool:
	return data.crosses_gap(from,to) or (ground!=null and ground.crosses_hole(from,to))

func ignores_height() -> bool:
	return not (data.gaps.is_empty() and data.open_stretches.is_empty())

## Warnings a driver can read at speed, as on the descent: three, two, one lit bars beside the
## road, then tall pylons and a lit edge at the lip.
func _build_gap_signs() -> void:
	var lit := KitMesh.new()
	var posts := KitMesh.new()
	for gap in data.gaps:
		for k in range(1,4):
			var s: float = gap.s0-k*80.0
			if (not data.closed and s<5.0) or data.in_gap(s): continue
			var i := idx(s)
			var surface_facing := Basis.looking_at(Vector3(tangents[i].x,0,tangents[i].z).normalized())
			for side: float in [-1.0,1.0]:
				var foot := data.edge(i,side)+right[i]*side*1.5
				posts.box(foot+Vector3.UP*5.0,Vector3(0.6,10.0,0.6),surface_facing)
				for bar in k: lit.box(foot+Vector3.UP*(9.4-bar*2.0),Vector3(5.0,1.1,0.5),surface_facing)
		var lip := idx(gap.s0-1.0)
		var facing := Basis.looking_at(Vector3(tangents[lip].x,0,tangents[lip].z).normalized())
		for side: float in [-1.0,1.0]:
			var foot := data.edge(lip,side)+right[lip]*side*1.5
			posts.box(foot+Vector3.UP*11.0,Vector3(1.4,22.0,1.4),facing)
			lit.box(foot+Vector3.UP*22.6,Vector3(2.6,1.6,2.6),facing)
		lit.box(center(gap.s0-2.0)+upv[lip]*0.08,Vector3(width[lip]-2.0,0.1,3.0),Basis.looking_at(tangents[lip],upv[lip]))
	_chunk_body([[posts.commit(),mat_steel,false],[lit.commit(),Game.glow_mat(Color(1.0,0.55,0.12),1.0),false]],"GapSigns")

func delta_s(a: float,b: float) -> float:
	return data.delta(a,b) if data.version==2 else super.delta_s(a,b)
