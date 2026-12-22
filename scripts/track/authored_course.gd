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

func _overpass() -> void: pass
func _build_walls() -> void: pass

func _build_road() -> void:
	var i := 0
	for chunk in data.mesh_chunks():
		_chunk_body([[chunk[0],mat_road,true],[chunk[1],mat_steel,true],[chunk[2],mat_strip,false]],"AuthoredRoad%d"%i)
		i+=1

func _build_extras() -> void:
	var mat := Game.standard_mat(Color(0.95,0.36,0.06),0.1,0.65)
	for b in data.blockers:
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
	for s in checkpoints: _paint_gate(s,mat_paint)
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

func _build_start_gate() -> void:
	_paint_gate(start_s,mat_strip)

func _paint_gate(s: float,material: Material) -> void:
	var i := idx(s)
	var m := KitMesh.new()
	m.box(pos[i]+upv[i]*0.08,Vector3(width[i],0.10,1.0),Basis.looking_at(tan[i],upv[i]))
	_chunk_body([[m.commit(),material,false]],"Gate")

## Directed crossing, not merely proximity. Same gate test for player and rivals.
func crossed_gate(previous: float,current: float,p: Vector3,gate: float) -> bool:
	var travel := delta_s(previous,current)
	var ahead := delta_s(previous,gate)
	if travel<=0.0 or travel>25.0 or ahead<=0.0 or ahead>travel: return false
	var i := idx(gate)
	var offset := p-pos[i]
	return absf(offset.dot(right[i]))<=width[i]*0.5+1.0 and offset.dot(upv[i])>=-3.0 and offset.dot(upv[i])<=30.0
