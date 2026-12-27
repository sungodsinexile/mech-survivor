class_name FreeformCourse
extends Course
## Compatibility adapter for solo A-to-B races. Guide samples are only
## progress/direction metadata: all physical contact uses the world scene.
## The AI workstream can consume layout, world_root and explicit gates.
var layout: FreeformLayout
var world_root: Node3D
var gates: Array[FreeformGate] = []
var resets: Array[Transform3D] = []
var revision := ""
var start_transform: Transform3D
## First transform is player Start; optional Grid markers are additional slots.
var grid_transforms: Array[Transform3D] = []
var errors := PackedStringArray()

func configure(source: FreeformLayout, id: String) -> bool:
	layout = source
	errors = layout.issues()
	if not errors.is_empty(): return false
	revision = FreeformCatalog.revision(id)
	var world_node := layout.world.instantiate()
	if not world_node is Node3D:
		world_node.free()
		errors.append("World root must be Node3D.")
		return false
	world_root = world_node
	# Source nodes are detached until _ready. Layout identity is validated.
	_sample()
	if length<2.0:
		errors.append("Guidance needs a nonzero route.")
		return false
	_features()
	var previous := start_s
	for s in checkpoints:
		if s<=previous+0.1: errors.append("Checkpoint order must follow the guide.")
		previous = s
	if finish_s<=previous+0.1: errors.append("Finish must follow the last checkpoint.")
	return errors.is_empty()

func dispose_unattached() -> void:
	if is_instance_valid(world_root) and world_root.get_parent()==null: world_root.free()
	if is_instance_valid(layout) and layout.get_parent()==null: layout.free()

func _ready() -> void:
	# Deliberately bypass legacy Course._ready: no generated road, walls or
	# scenery. These are ordinary owned world and layout nodes.
	add_child(world_root)
	add_child(layout)
	layout.name = "RaceLayout"

func _sample() -> void:
	pos.clear()
	s_of.clear()
	tan.clear()
	right.clear()
	upv.clear()
	width.clear()
	top_l.clear()
	top_r.clear()
	var points := PackedVector3Array()
	var cumulative := PackedFloat32Array([0.0])
	var guide := layout.get_node("Guidance") as Node3D
	for child in guide.get_children():
		var p := guide.transform * (child as Marker3D).position
		if points.is_empty():
			points.append(p)
		elif points[-1].distance_to(p)>0.01:
			cumulative.append(cumulative[-1]+points[-1].distance_to(p))
			points.append(p)
	length = cumulative[-1]
	if points.size()<2: return
	n = maxi(2,ceili(length/4.0)+1)
	var seg := 0
	for i in n:
		var s := length*float(i)/(n-1)
		while seg<cumulative.size()-2 and s>cumulative[seg+1]: seg+=1
		var t := (s-cumulative[seg])/maxf(cumulative[seg+1]-cumulative[seg],0.001)
		pos.append(points[seg].lerp(points[seg+1],t))
		s_of.append(s)
	for i in n:
		var direction := (pos[mini(i+1,n-1)]-pos[maxi(i-1,0)]).normalized()
		var lateral := direction.cross(Vector3.UP).normalized()
		if lateral.length_squared()<0.01: lateral = Vector3.RIGHT
		tan.append(direction)
		right.append(lateral)
		upv.append(lateral.cross(direction).normalized())
		width.append(maxf(layout.guide_width,1.0))
		top_l.append(0.0)
		top_r.append(0.0)

func _features() -> void:
	checkpoints.clear()
	gates.clear()
	resets.clear()
	var start := layout.get_node("Start") as Marker3D
	start_transform = start.transform
	grid_transforms.assign([start_transform])
	var grid := layout.get_node_or_null("Grid") as Node3D
	if grid != null:
		for slot in grid.get_children():
			if slot is Marker3D: grid_transforms.append(grid.transform*slot.transform)
	start_s = nearest_s(start.position)
	var group := layout.get_node_or_null("Checkpoints") as Node3D
	if group != null:
		for child in group.get_children():
			var gate := child as FreeformGate
			gates.append(gate)
			checkpoints.append(nearest_s(group.transform*gate.position))
			var reset := gate.get_node("Reset") as Marker3D
			resets.append(group.transform*gate.transform*reset.transform)
	var finish := layout.get_node("Finish") as FreeformGate
	gates.append(finish)
	finish_s = nearest_s(finish.position)

func idx(s: float) -> int:
	return clampi(roundi(clampf(s/length,0.0,1.0)*(n-1)),0,n-1)

func nearest_s(p: Vector3, hint_s := -1.0) -> float:
	# Ground-independent progress. Explicit gate crossing remains authoritative.
	var best := INF
	var station := 0.0
	for attempt in 2:
		var first := 0
		var last := n-2
		if attempt==0 and hint_s>=0.0:
			first = maxi(0,idx(hint_s)-40)
			last = mini(n-2,idx(hint_s)+40)
		for i in range(first,last+1):
			var a := pos[i]
			var b := pos[i+1]
			var d := Vector2(b.x-a.x,b.z-a.z)
			var offset := Vector2(p.x-a.x,p.z-a.z)
			var f := clampf(offset.dot(d)/maxf(d.length_squared(),0.001),0.0,1.0)
			var distance := (offset-d*f).length_squared()
			if distance<best:
				best=distance
				station=lerpf(s_of[i],s_of[i+1],f)
		if hint_s<0.0 or best<1600.0: break
	return station

func delta_s(a: float,b: float) -> float:
	return b-a

func ignores_height() -> bool:
	return true

func off_course(p: Vector3,_s: float) -> bool:
	return not layout.playable_bounds.has_point(p)

func kill_y(_s: float) -> float:
	return layout.playable_bounds.position.y

func respawn_xform(s: float) -> Transform3D:
	for i in checkpoints.size():
		if absf(s-checkpoints[i])<0.1: return resets[i]
	return start_transform

func crossed_gate_volume(index: int, from: Vector3, to: Vector3) -> bool:
	return index>=0 and index<gates.size() and gates[index].crossed(from,to)
