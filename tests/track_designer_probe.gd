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
	# Reproduce creating an inherited scene via Godot's FileSystem context menu.
	# Steep experiments must still build, and warnings must identify editable points.
	var steep_point := root.get_node("Road09") as TrackPoint
	var previous_height := steep_point.position.y
	steep_point.position.y=105.0
	var steep := TrackGeometry.new()
	steep.compile(root)
	check("steep track remains playable",steep.errors.is_empty() and not steep.checkpoints.is_empty(),str(steep.errors))
	var grade_count := 0
	for warning in steep.warnings:
		if not warning.begins_with("Steep "): continue
		grade_count+=1
		var names: Array=steep.diagnostic_nodes.get(warning,[])
		check("grade warning identifies two real markers",names.size()==2 and root.has_node(NodePath(names[0])) and root.has_node(NodePath(names[1])),warning)
	check("grade diagnostics present and bounded by authored segments",grade_count>0 and grade_count<=points.size(),str(steep.warnings))
	steep_point.position.y=previous_height
	var inherited_path := "res://courses/_track_probe_%s Test-Course.tscn" % OS.get_process_id()
	var inherited_text := '[gd_scene format=3]\n\n[ext_resource type="PackedScene" path="res://courses/autocross_lab.tscn" id="1"]\n\n[node name="AutocrossLab" instance=ExtResource("1")]\n\n[node name="Road02" parent="." index="1"]\nroad_width = 48.0\n'
	var file := FileAccess.open(inherited_path,FileAccess.WRITE)
	file.store_string(inherited_text)
	file.close()
	var inherited_id := TrackCatalog.id_for(inherited_path)
	check("mixed-case, spaced filename round trips",not inherited_id.is_empty() and TrackCatalog.path_for(inherited_id)==inherited_path)
	check("inherited course discovered immediately",TrackCatalog.ids().has(inherited_id))
	var inherited := TrackCatalog.compile(inherited_id)
	check("inherited course compiles with edited geometry",inherited!=null and inherited.errors.is_empty() and inherited.fingerprint!=original.fingerprint)
	check("inherited course menu label includes filename",TrackCatalog.menu_title(inherited_id).contains("Test-Course"))
	DevMenu._sync()
	var menu_index := DevMenu._course_ids.find(inherited_id)
	check("inherited course present in actual race selector",menu_index>=0 and DevMenu._selectors["course"].get_item_text(menu_index).contains("Test-Course"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(inherited_path))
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
