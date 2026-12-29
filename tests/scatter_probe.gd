extends "res://tests/probe_base.gd"
const Scatter = preload("res://addons/track_designer/scatter_edit.gd")

func _run() -> void:
	var layout := TrackLayout.new()
	layout.geometry_version=2
	layout.closed_circuit=false
	for i in 5:
		var p := TrackPoint.new()
		p.position = Vector3(0,0,-240*i)
		p.segment_mode = TrackPoint.SHAPE_STRAIGHT
		p.open_ground = i==3
		layout.add_child(p,true)
		p.owner=layout
	layout.refresh()
	var point := layout.get_child(1) as TrackPoint
	var opts := Scatter.DEFAULTS.duplicate()
	var kit := Scatter.sources("res://kits/dry_dock")
	check("highway kit loads",kit.size()>=16,str(kit.size()))
	var posts := Scatter.sources("res://kits/dry_dock","POST, box")
	check("filter a mixed kit",posts.size()==5,str(posts.size()))
	for rule in 7:
		opts.rule=rule
		opts.path="res://kits/dry_dock" if rule<5 else "res://kits/dry_dock/highway_wall_side.obj"
		var one := Scatter.generate(layout,point,opts)
		var two := Scatter.generate(layout,point,opts)
		check("generated rule %d"%rule,one.problem.is_empty(),one.problem)
		if one.added.is_empty(): continue
		var layer := one.added[0] as Scatter.Layer
		check("repeatable",layer.placements==two.added[0].placements)
		layer.build_scatter()
		check("decoration only",layer.find_children("*","StaticBody3D",true,false).is_empty())
		var visual := layer.get_child(0) as MeshInstance3D
		var box := visual.transform*visual.mesh.get_aabb()
		check("base sits on road",absf(box.position.y)<0.01)
		if rule>=5:
			var next := layer.get_child(1) as MeshInstance3D
			check("wall seams",absf(box.position.z-(next.transform*next.mesh.get_aabb()).end.z)<0.01)
		layer.free()
		two.added[0].free()
	opts.path = "res://kits/dry_dock/small_box.obj"
	opts.rule=3
	opts.solid=true
	var change := Scatter.generate(layout,point,opts)
	check("solid generated",not change.added.is_empty(),change.problem)
	if not change.added.is_empty():
		change.apply_to(layout)
		layout.refresh()
		var layer := change.added[0] as Scatter.Layer
		check("AI sees every box",layout.geometry.blockers.size()==layer.placements.size())
		check("physics sees every box",layer.find_children("*","StaticBody3D",true,false).size()==layer.placements.size())
		var packed := PackedScene.new()
		check("pack",packed.pack(layout)==OK)
		var copy := packed.instantiate() as TrackLayout
		copy.refresh()
		check("saved layer reproduces race",copy.geometry.blockers==layout.geometry.blockers and copy.geometry.fingerprint==layout.geometry.fingerprint)
		copy.free()
		var rebuild := Scatter.generate(layout,point,opts,layer)
		rebuild.apply_to(layout)
		layout.refresh()
		check("replace without duplication",layout.get_child_count()==6)
		layer.free()
	var empty := Scatter.generate(layout,layout.get_child(3),opts)
	check("skip open ground",not empty.problem.is_empty())
	layout.free()
	print("SCATTER: ",fails," failures")
	get_tree().quit(int(fails>0))
