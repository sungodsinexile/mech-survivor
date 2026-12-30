extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 -- --test=res://tests/open_scatter_probe.gd
const Scatter = preload("res://addons/track_designer/scatter_edit.gd")
const Y := 3000.0

class Sandbox extends TrackLayout:
	func _ready() -> void:
		set_process(false)


func _deck(layout: TrackLayout, distance: float, elevation: float, width := 64.0, bank := 0.0) -> StaticBody3D:
	var floor_piece := StaticBody3D.new()
	floor_piece.position = Vector3(0,Y+elevation,-distance)
	floor_piece.rotation.z = bank
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width,1,45)
	shape.shape = box
	shape.position.y = -0.5
	floor_piece.add_child(shape)
	layout.add_child(floor_piece)
	return floor_piece


func _run() -> void:
	var layout := Sandbox.new()
	layout.geometry_version = 2
	layout.closed_circuit = false
	add_child(layout)
	for i in 5:
		var p := TrackPoint.new()
		p.position = Vector3(0,Y,-200*i)
		p.segment_mode = TrackPoint.SHAPE_STRAIGHT
		p.road_width = 40
		p.open_ground = i==1
		layout.add_child(p,true)
		p.owner = layout
	layout.refresh()
	var point := layout.get_child(1) as TrackPoint
	var opts := Scatter.DEFAULTS.duplicate()
	opts.merge({"path":"res://kits/scatter/small_box.obj","spacing":49.5,"rule":3,"yaw":1},true)
	var flat := _deck(layout,225,-2)
	var ramp := _deck(layout,275,1,64,0.2)
	_deck(layout,325,-16)
	_deck(layout,375,0,0.1)
	await _frames(3)
	check("road only by default",not Scatter.generate(layout,point,opts).problem.is_empty())
	opts.surface = 2
	opts.lift = 0.5
	var props := Scatter.generate(layout,point,opts)
	check("deck scatter generated",props.problem.is_empty(),props.problem)
	if not props.added.is_empty():
		var layer := props.added[0] as Scatter.Layer
		check("unsupported corners and missing deck skipped",layer.placements.size()==2,str(layer.placements.size()))
		for item in layer.placements:
			var pose: Transform3D = item.pose
			var support := flat if pose.origin.z > -250 else ramp
			check("prop follows collision normal",pose.basis.y.dot(support.basis.y)>0.999)
			check("lift follows floor normal",absf((pose.origin-support.position).dot(support.basis.y)-0.5)<0.01)
		layer.free()
	opts.segments = 2
	opts.surface = 1
	var mixed := Scatter.generate(layout,point,opts)
	check("mix deck and following road",not mixed.added.is_empty() and mixed.added[0].placements.size()==6,mixed.problem)
	if not mixed.added.is_empty(): mixed.added[0].free()
	opts.surface = 2
	opts.solid = true
	opts.lift = 0.0
	check("deck initially clear",layout.read_floor().blocked(220,0,230,0).is_empty())
	var solid := Scatter.generate(layout,point,opts)
	check("open only excludes built road",not solid.added.is_empty() and solid.added[0].placements.size()==2,solid.problem)
	if not solid.added.is_empty():
		solid.apply_to(layout)
		layout.refresh()
		await _frames(3)
		var old := solid.added[0] as Scatter.Layer
		check("lane scan finds the new obstacle",layout.read_floor().blocked(220,0,230,0)=="something in the way")
		var rebuilt := Scatter.generate(layout,point,opts,old)
		check("own solids ignored during rebuild",not rebuilt.added.is_empty() and old.placements==rebuilt.added[0].placements,rebuilt.problem)
		if not rebuilt.added.is_empty(): rebuilt.added[0].free()
		var packed := PackedScene.new()
		check("pack baked layer",packed.pack(layout)==OK)
		var restored := packed.instantiate()
		check("recipe and poses survive save",restored.get_node(NodePath(old.name)).recipe.surface==2 and restored.get_node(NodePath(old.name)).placements==old.placements)
		restored.free()
		flat.position.y -= 20
		ramp.position.y -= 20
		await _frames(3)
		var missing := Scatter.generate(layout,point,opts,old)
		check("missing floor explains height window and keeps original",missing.problem.contains("static collision") and old.get_parent()==layout,missing.problem)
	layout.free()
	print("OPEN SCATTER: ",fails," failures")
	get_tree().quit(int(fails>0))
