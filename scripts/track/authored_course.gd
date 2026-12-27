class_name AuthoredCourse
extends Course
## Adapter from the authoring compiler to the existing physics/race/AI interface.
var data: TrackGeometry

func _sample() -> void:
	pos=data.pos
	tan=data.tan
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
		_chunk_body([[chunk[0],mat_road,true],[chunk[1],mat_steel,true],[chunk[2],mat_strip,false]],"AuthoredRoad%d"%i)
		i+=1

func _build_extras() -> void:
	var mat := Game.standard_mat(Color(0.95,0.36,0.06),0.1,0.65)
	_adopt_scenery()
	for b in data.blockers:
		if b.has("kit"): continue   # the piece brings its own mesh and collision
		var body := StaticBody3D.new()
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
	var layout := TrackCatalog.layout(data.source_id)
	if layout==null: return
	for child in layout.get_children():
		if child is TrackPoint or child is TrackBlocker or child is TrackMarker: continue
		layout.remove_child(child)
		child.owner=null
		add_child(child)
	layout.free()

func _build_start_gate() -> void:
	_paint_gate(start_s,mat_strip)
	if finish_s>=0.0: _paint_gate(finish_s,mat_strip)

func _paint_gate(s: float,material: Material) -> void:
	var i := idx(s)
	var m := KitMesh.new()
	m.box(pos[i]+upv[i]*0.08,Vector3(width[i],0.10,1.0),Basis.looking_at(tan[i],upv[i]))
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
	return absf(offset.dot(right[i]))<=width[i]*0.5+1.0 and offset.dot(upv[i])>=-3.0 and offset.dot(upv[i])<=(400.0 if is_race_to_finish else 30.0)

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
	return pos[int(p.x)].lerp(pos[int(p.y)],p.z)

func forward(s: float) -> Vector3:
	if data.version==1: return super.forward(s)
	var p:=_pair(s)
	return tan[int(p.x)].lerp(tan[int(p.y)],p.z).normalized()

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
	return data.edge(a,u).lerp(data.edge(b,u),p.z)

func surface_normal(s: float, lateral_offset: float = 0.0) -> Vector3:
	# The step at the edge of a hole is not a slope.
	if data.crosses_gap(s-0.8,s+0.8): return Vector3.UP if data.in_gap(s) else upv[idx(s)]
	return lateral_dir(s).cross(surface_at(s+0.3,lateral_offset)-surface_at(s-0.3,lateral_offset)).normalized()

func horizontal_curvature(s: float) -> float:
	var a:=forward(s-1.0)*Vector3(1,0,1)
	var b:=forward(s+1.0)*Vector3(1,0,1)
	return a.signed_angle_to(b,Vector3.UP)/2.0

func vertical_curvature(s: float) -> float:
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
	var normal:=surface_normal(s)
	return Transform3D(Basis.looking_at(forward(s),normal),center(s)+normal)

func kill_y(s: float) -> float:
	if data.version==1: return super.kill_y(s)
	for gap in data.gaps:
		if s>=gap.s0 and s<=gap.s1: return minf(gap.lip_y,gap.landing_y)-15.0
	return center(s).y-15.0

func in_gap(s: float) -> bool:
	return data.in_gap(s)

func crosses_gap(from: float,to: float) -> bool:
	return data.crosses_gap(from,to)

func ignores_height() -> bool:
	return not data.gaps.is_empty()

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
			var facing := Basis.looking_at(Vector3(tan[i].x,0,tan[i].z).normalized())
			for side: float in [-1.0,1.0]:
				var foot := data.edge(i,side)+right[i]*side*1.5
				posts.box(foot+Vector3.UP*5.0,Vector3(0.6,10.0,0.6),facing)
				for bar in k: lit.box(foot+Vector3.UP*(9.4-bar*2.0),Vector3(5.0,1.1,0.5),facing)
		var lip := idx(gap.s0-1.0)
		var facing := Basis.looking_at(Vector3(tan[lip].x,0,tan[lip].z).normalized())
		for side: float in [-1.0,1.0]:
			var foot := data.edge(lip,side)+right[lip]*side*1.5
			posts.box(foot+Vector3.UP*11.0,Vector3(1.4,22.0,1.4),facing)
			lit.box(foot+Vector3.UP*22.6,Vector3(2.6,1.6,2.6),facing)
		lit.box(center(gap.s0-2.0)+upv[lip]*0.08,Vector3(width[lip]-2.0,0.1,3.0),Basis.looking_at(tan[lip],upv[lip]))
	_chunk_body([[posts.commit(),mat_steel,false],[lit.commit(),Game.glow_mat(Color(1.0,0.55,0.12),1.0),false]],"GapSigns")

func delta_s(a: float,b: float) -> float:
	return data.delta(a,b) if data.version==2 else super.delta_s(a,b)
