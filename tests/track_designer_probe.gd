extends "res://tests/probe_base.gd"
## Creates a course using the dock's preset factory, saves, reloads and validates
## without overwriting the real starter or touching tuning/ghosts.
func _run() -> void:
	await _frames(2)
	check("authored runtime course loaded",race.course is AuthoredCourse)
	if not race.course is AuthoredCourse:
		get_tree().quit(1)
		return
	var c := race.course as AuthoredCourse
	var root := TrackCatalog.layout("custom_autocross_lab")
	check("catalog locates named authored course",root!=null and TrackCatalog.ids().has("custom_autocross_lab"))
	var points: Array[TrackPoint]=[]
	for node in root.get_children():
		if node is TrackPoint: points.append(node)
	var original := TrackGeometry.new()
	original.compile(root)
	check("starter validates",original.errors.is_empty(),str(original.errors))
	# Add chicane and slalom with the same factory used by the editor dock.
	var nodes := TrackPresets.make(points[5],points[6],2,7.0,10.0,4.0)
	var at := points[5].get_index()+1
	for node in nodes:
		root.add_child(node,true)
		node.owner=root
		root.move_child(node,at)
		at+=1
	var blocks := TrackPresets.make(points[1],points[2],4,5.0,10.0,4.0)
	for node in blocks:
		root.add_child(node,true)
		node.owner=root
	var g := TrackGeometry.new()
	g.compile(root)
	check("preset expands into editable ordinary nodes",nodes.size()==3 and blocks.size()==3 and blocks[0] is TrackBlocker)
	check("edited feature geometry validates",g.errors.is_empty(),str(g.errors))
	check("revision fingerprint changes",original.fingerprint!=g.fingerprint)
	var box := TrackPresets.make(points[6],points[7],5,10.0,10.0,4.0)
	check("Chicago box expands into two offset gates and central island",box.size()==5)
	for node in box: node.free()
	var bad := TrackGeometry.new()
	var old_position := points[1].position
	points[1].position=points[0].position
	bad.compile(root)
	check("degenerate segment rejected",not bad.errors.is_empty())
	points[1].position=old_position
	var mesh := TrackGeometry.blocker_mesh(g.blockers[0]) as CylinderMesh
	var shape := TrackGeometry.blocker_shape(g.blockers[0]) as CylinderShape3D
	check("blocker mesh matches physical shape",is_equal_approx(mesh.top_radius,shape.radius) and is_equal_approx(mesh.height,shape.height))
	var path := "res://courses/.track_probe_%s.tscn" % OS.get_process_id()
	var packed := PackedScene.new()
	check("pack authored source",packed.pack(root)==OK)
	check("save source scene",ResourceSaver.save(packed,path)==OK)
	var bytes := FileAccess.get_file_as_string(path)
	check("second save unchanged",ResourceSaver.save(packed,path)==OK and bytes==FileAccess.get_file_as_string(path))
	var reopened := (ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var reread := TrackGeometry.new()
	reread.compile(reopened)
	check("reopen identical source and sampled geometry",reread.errors.is_empty() and reread.fingerprint==g.fingerprint and reread.pos==g.pos and reread.widths==g.widths,str(reread.errors))
	check("generated preview not serialized",not bytes.contains("_GeneratedPreview"))
	reopened.free()
	root.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	# Directed, ordered checkpoint and physical envelope validation.
	var gate := c.checkpoints[0]
	var p := c.center(gate)
	check("forward checkpoint crossing",c.crossed_gate(gate-4,gate,p,gate))
	check("wrong direction not accepted",not c.crossed_gate(gate+4,gate,p,gate))
	check("outside road not accepted",not c.crossed_gate(gate-4,gate,p+c.lateral_dir(gate)*c.road_width(gate),gate))
	check("missed jump across checkpoint not accepted",not c.crossed_gate(gate-80,gate,p,gate))
	race._previous_s=gate-4
	player.progress_s=gate
	player.global_position=p+Vector3.UP
	race._checkpoints()
	check("race accepts only next ordered checkpoint",race.next_cp==1)
	race._on_fell()
	check("reset returns to accepted checkpoint",absf(c.delta_s(gate,player.progress_s))<5.0)
	check("custom ghost contains geometry revision",race._ghost_path().contains(c.data.fingerprint))
	check("closed seam samples",c.pos[-1].distance_to(c.pos[0])<5.0)
	print("=== TRACK DESIGNER DONE: %d failures ==="%fails)
	get_tree().quit(1 if fails else 0)
