@tool
extends RefCounted
## Drives the Track Lab dock inside the real editor. Runs only for a disposable copy named
## courses/_editor_probe_*.tscn, opened with the --track-editor-probe user argument. See
## docs/TRACK_DESIGNER.md for the command.

var failed := 0


func check(name: String, ok: bool, detail := "") -> void:
	if not ok: failed += 1
	print(("PASS " if ok else "FAIL ") + name + ("  " + detail if detail != "" else ""))


func run(plugin: EditorPlugin, root: TrackLayout) -> void:
	var dock = plugin.dock
	var tree := plugin.get_tree()
	plugin._show_dock()
	check("toolbar button opens the dock", plugin.toolbar_button.pressed.is_connected(plugin._show_dock) and dock.track == root)
	var initial: Vector2 = dock.get_combined_minimum_size()
	dock._new_panel.show()
	dock.tell("Test notification ".repeat(30),dock.GOOD)
	dock.moment_view.show()
	var expanded: Vector2 = dock.get_combined_minimum_size()
	check("dynamic content cannot increase dock height",initial.y==expanded.y and expanded.y<135*EditorInterface.get_editor_scale(),str(expanded))
	dock.moment_view.hide()
	dock._new_panel.hide()
	dock.notice.hide()
	dock._with_rivals.button_pressed = true
	check("header shows pack mode",dock.drive_button.text=="Race")
	dock._with_rivals.button_pressed = false
	dock._tabs.current_tab = dock.Page.BUILD
	dock.use_tool(dock.Tool.PLACE_ITEM)
	dock._tabs.current_tab = dock.Page.SETUP
	check("leaving Build cancels placement",dock.tool==dock.Tool.NONE and dock._pages[dock.Page.SETUP].visible)
	dock._summary.pressed.emit()
	check("summary opens diagnostics",dock._tabs.current_tab==dock.Page.TEST and not dock.problem_section.folded)
	dock._tabs.current_tab = dock.Page.EDIT
	var history := plugin.get_undo_redo().get_history_undo_redo(plugin.get_undo_redo().get_object_history_id(root))

	if root.scene_file_path.get_file() == "_editor_probe_optimize.tscn":
		_collision_test(plugin,root,history)
		return

	# An old V1 course: tools explain themselves, upgrading is undoable.
	var points := TrackEdit.points_of(root)
	var camera := EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	var point := points[3]
	var old_camera := camera.global_transform
	camera.global_transform = Transform3D(Basis.IDENTITY,point.position + Vector3.BACK * 10)
	var click := InputEventMouseButton.new()
	click.position = camera.unproject_position(point.position)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var geo := root.geometry
	check("hidden road dots pass through clicks",not root._point_marks.visible and plugin._forward_3d_gui_input(camera,click)==EditorPlugin.AFTER_GUI_INPUT_PASS)
	dock._points_button.button_pressed = true
	check("Points shows dots without rebuilding",root._point_marks.visible and root._point_marks.get_child_count()==points.size()*2 and geo==root.geometry)
	check("direct dot click picks point",plugin._marker_near(camera,click.position)==point)
	check("beside dot is free for transforms",plugin._marker_near(camera,click.position+Vector2.RIGHT*9*EditorInterface.get_editor_scale())==null)
	root.refresh()
	check("road rebuild keeps points on",root._point_marks.visible)
	dock._points_button.button_pressed = false
	camera.global_transform = old_camera
	var before := root.geometry.fingerprint
	dock.add_piece(0)
	check("old tracks ask to be upgraded first", dock.notice.visible and root.geometry.fingerprint == before)
	var old_height := points[8].position.y
	points[8].position.y = 105.0
	root.refresh()
	var steep: Array = root.geometry.warnings.filter(func(w: String) -> bool: return w.begins_with("Steep "))
	await dock.show_nodes(root.geometry.diagnostic_nodes.get(steep[0], []))
	await tree.process_frame
	check("a warning selects the points it is about", EditorInterface.get_selection().get_selected_nodes().size() == 2 and dock.selected_points.size() == 2)
	check("warnings use point numbers", dock._plain(steep[0], root.geometry).contains("point ") and not dock._plain(steep[0], root.geometry).contains("Road0"), dock._plain(steep[0], root.geometry))
	points[8].position.y = old_height
	root.refresh()
	dock.upgrade_track()
	check("upgrade to V2", root.geometry_version == 2 and root.geometry.errors.is_empty())
	history.undo()
	check("upgrade undo", root.geometry_version == 1)
	history.redo()
	root.refresh()

	# Tagging several props persists on save without editing the underlying asset.
	var cars := [MeshInstance3D.new(),MeshInstance3D.new()]
	for car in cars:
		root.add_child(car,true)
		car.owner = root
	dock._tag_targets(cars,true)
	var packed_cars := PackedScene.new()
	packed_cars.pack(root)
	var saved_layout := packed_cars.instantiate()
	check("ram target tags survive save",saved_layout.get_node(NodePath(str(cars[0].name))).is_in_group("ram_target") and saved_layout.get_node(NodePath(str(cars[1].name))).is_in_group("ram_target"))
	saved_layout.free()
	history.undo()
	check("undo car tags together",not cars[0].is_in_group("ram_target") and not cars[1].is_in_group("ram_target"))
	for car in cars: car.free()

	# Exercise the dock controls and native editor history.
	dock.pick(points[1])
	await tree.process_frame
	var template: RaceMoment = load("res://cinematics/flyby.tres")
	var moment_copy: RaceMoment = dock._copy_moment(template,"res://cinematics/_probe_copy")
	check("moment_copy has its own timeline scene",moment_copy != null and moment_copy.cinematic != template.cinematic)
	if moment_copy:
		var template_scene := template.cinematic.instantiate()
		var scene := moment_copy.cinematic.instantiate()
		check("independent animation keys",scene.has_node("AnimationPlayer") and scene.get_node("AnimationPlayer").get_animation("play") != template_scene.get_node("AnimationPlayer").get_animation("play"))
		scene.free()
		template_scene.free()
		dock._set_property([points[1]],"moment",moment_copy,"Assign moment")
		root.refresh()
		check("standalone moment compiles",root.geometry.cutaways.values().has(moment_copy))
		history.undo()
		check("undo moment",points[1].moment == null)
		DirAccess.remove_absolute(moment_copy.cinematic.resource_path)
		DirAccess.remove_absolute(moment_copy.resource_path)
		await tree.process_frame
	for button in dock._selection_box.find_children("*","Button",true,false):
		if button.text == "Insert after selected":
			button.pressed.emit()
			break
	await tree.process_frame
	check("insert between existing neighbours",TrackEdit.points_of(root).size()==points.size()+1 and TrackEdit.points_of(root)[3]==points[2])
	history.undo()
	await tree.process_frame
	check("undo insertion restores order",TrackEdit.points_of(root)==points)
	dock.pick(points[1])
	dock.pick(points[3],true)
	await tree.process_frame
	plugin.speed_preview.enabled.button_pressed = true
	plugin.speed_preview.speed.value = 360
	await tree.process_frame
	await tree.process_frame
	check("editor speed ruler draws temporary guide",is_instance_valid(plugin.speed_preview.markers) and plugin.speed_preview.markers.owner==null and not plugin.speed_preview.readout.text.is_empty())
	plugin.speed_preview.enabled.button_pressed = false
	check("speed ruler clears",plugin.speed_preview.markers==null)
	var old_pos := points[2].position
	var after := points[4].position
	for button in dock._selection_box.find_children("*","Button",true,false):
		if button.text == "Apply section move":
			var panel: Node = button.get_parent()
			panel.find_children("*","SpinBox",true,false)[0].value = 75
			button.pressed.emit()
			break
	check("section includes intervening points",points[2].position == old_pos+Vector3.RIGHT*75 and points[4].position==after)
	history.undo()
	check("undo section",points[2].position==old_pos)
	for button in dock._build_section.find_children("*","Button",true,false):
		if button.text == "Add terrain region":
			button.pressed.emit()
			break
	await tree.process_frame
	var region := root.get_node_or_null("RoadTerrain") as FreeformTerrain
	check("terrain preview built",region!=null and region._preview!=null and region._body!=null and region.owner==root)
	history.undo()
	await tree.process_frame
	check("undo terrain",not root.has_node("RoadTerrain"))
	root.refresh()

	# Scatter must survive the real selection and undo stack.
	dock.pick(points[1])
	await tree.process_frame
	var previous_count := root.get_child_count()
	for button in dock._selection_box.find_children("*","Button",true,false):
		if button.text == "Add scatter": button.pressed.emit()
		if button.text == "Generate scatter": button.pressed.emit()
	await tree.process_frame
	var placed := root.get_child_count()==previous_count+1 and root.get_child(-1).has_method("build_scatter")
	# The generated preview can also be the last child.
	for child in root.get_children():
		if child.has_method("build_scatter"): placed = true
	check("scatter from selected road point",placed)
	if placed:
		for button in dock._selection_box.find_children("*","Button",true,false):
			if button.text == "Rebuild scatter": button.pressed.emit()
		await tree.process_frame
		check("one scatter layer after rebuild",root.get_child_count()==previous_count+1)
		dock.pick(points[1])
		await tree.process_frame
		var original: int = dock._layer_ids[0] if not dock._layer_ids.is_empty() else 0
		for button in dock._selection_box.find_children("*","Button",true,false):
			if button.text=="Generate scatter": button.pressed.emit()
		await tree.process_frame
		dock.pick(points[1])
		await tree.process_frame
		check("both scatter layers listed",dock._layer_ids.size()==2)
		if dock._layer_ids.size()==2:
			var prior: Array = dock._layer_ids.duplicate()
			dock.commit(TrackEdit.split(root, points[1], [0.25,0.5,0.75]))
			await tree.process_frame
			check("inserting points preserves layer endpoints",prior.all(func(id): return instance_from_id(id).recipe.segments==4))
			history.undo()
			await tree.process_frame
			check("undo restores layer spans",prior.all(func(id): return instance_from_id(id).recipe.segments==1))
			dock.pick(points[1])
			await tree.process_frame
			dock._layer_box.find_children("*","Button",true,false)[-1].pressed.emit()
			await tree.process_frame
			dock._sync_layers()
			check("both layers rebuilt",dock._layer_ids.size()==2 and not dock._layer_ids.has(prior[0]) and not dock._layer_ids.has(prior[1]))
			history.undo()
			await tree.process_frame
			dock._sync_layers()
			check("one undo restores saved layers in order",dock._layer_ids==prior)
			var buttons: Array = dock._layer_box.find_children("*","Button",true,false)
			buttons[0].pressed.emit()
			await tree.process_frame
			check("edit first layer",EditorInterface.get_selection().get_selected_nodes().has(instance_from_id(original)))
			dock.pick(points[1])
			await tree.process_frame
			dock._layer_box.find_children("*","Button",true,false)[3].pressed.emit()
			await tree.process_frame
			dock._sync_layers()
			check("delete only second layer",dock._layer_ids==[original])
			history.undo()
			await tree.process_frame
			dock._sync_layers()
			check("undo restores both layers",dock._layer_ids.size()==2)
		history.undo()
		history.undo()
		history.undo()
		await tree.process_frame
		check("undo scatter leaves original scene",root.get_child_count()==previous_count)

	# Selected point fields, including several at once.
	before = root.geometry.fingerprint
	dock.pick(points[1])
	dock.pick(points[2], true)
	await tree.process_frame
	check("dock follows the selection", Array(dock.selected_points) == [points[1], points[2]])
	dock._set_property(dock.selected_points, "road_width", 52.0, "Change road width")
	check("one edit changes every selected point", points[1].road_width == 52.0 and points[2].road_width == 52.0)
	history.undo()
	root.refresh()
	check("width undo", root.geometry.fingerprint == before)
	var pickers: Array = dock._selection_box.find_children("*", "ColorPickerButton", true, false)
	check("color pickers for the stretch and the track", pickers.size() == 2)
	if pickers.size() == 2:
		var width_before: float = points[1].road_width
		pickers[0].color_changed.emit(Color.RED)
		check("picked color reaches every selected point", points[1].road_color == Color.RED and points[2].road_color == Color.RED)
		pickers[0].get_parent().get_child(1).pressed.emit()
		check("reset clears it", points[1].road_color.a == 0.0 and points[1].road_width == width_before)

	# Exact arc with a radius.
	dock.pick(points[1])
	await tree.process_frame
	dock.commit(TrackEdit.set_arc(root, points[1], 140.0, 60.0, false))
	check("exact arc radius", absf(TrackEdit.arc_radius(points[1], points[2]) - 140.0) < 0.1)
	history.undo()
	root.refresh()
	check("arc undo", root.geometry.fingerprint == before)

	# Dragging on the map.
	dock._on_map_point_moved(points[3], points[3].position, points[3].position + Vector3(10, 0, 0))
	var moved := root.geometry.fingerprint
	history.undo()
	root.refresh()
	check("map drag and undo", moved != before and root.geometry.fingerprint == before)

	# Adding, splitting and deleting.
	var count := root.geometry.blockers.size()
	dock.commit(TrackEdit.place_item(root, TrackEdit.Item.SLALOM, 700.0, 5.0, 4.0))
	check("place a slalom", root.geometry.blockers.size() == count + 3 and root.geometry.errors.is_empty(), str(root.geometry.errors))
	history.undo()
	root.refresh()
	check("place undo", root.geometry.blockers.size() == count)
	history.redo()
	root.refresh()
	check("place redo", root.geometry.blockers.size() == count + 3)
	history.undo()
	root.refresh()
	dock.pick(points[4])
	dock.pick(points[6], true)
	await tree.process_frame
	dock.delete_selected()
	check("delete two points", TrackEdit.points_of(root).size() == points.size() - 2)
	history.undo()
	root.refresh()
	check("delete undo restores order", TrackEdit.points_of(root) == points and root.geometry.fingerprint == before)

	# Circuit to A to B, extend, and back to a circuit.
	dock.commit(TrackEdit.set_type(root, TrackEdit.TrackType.A_TO_B))
	await tree.process_frame
	check("switch to A to B", root.geometry.finish_s > 0.0 and root.geometry.solo_errors.is_empty() and dock._open_road_tools.visible, str(root.geometry.solo_errors))
	EditorInterface.get_selection().clear()
	await tree.process_frame
	var length := root.geometry.length
	for piece in 3: dock.add_piece(piece)
	await tree.process_frame
	check("pieces extend from the newest point", root.geometry.length > length + 300.0 and Array(dock.selected_points) == [TrackEdit.points_of(root)[-1]])
	for i in 4: history.undo()
	root.refresh()
	check("undo back to the original circuit", root.geometry.fingerprint == before and root.closed_circuit)

	# Making things move.
	EditorInterface.get_selection().clear()
	dock.commit(TrackEdit.place_item(root, TrackEdit.Item.BOX, 700.0, 5.0, 4.0))
	await tree.process_frame
	var block: TrackBlocker = root.get_children().filter(func(c: Node) -> bool: return c is TrackBlocker)[-1]
	var stood := block.transform
	check("road can't be made to move", plugin.make_it_move(points[1]) == null and Mover.on(points[1]) == null, dock.notice.text)
	var mover: Mover = plugin.make_it_move(block)
	await tree.process_frame
	check("make it move adds one Mover and selects it", mover != null and Mover.on(block) == mover and mover.owner == root and EditorInterface.get_selection().get_selected_nodes() == [mover])
	check("a second one is refused", plugin.make_it_move(block) == null and Mover.all_under(block).size() == 1)
	dock._send_across(mover)
	var width := root.geometry.widths[root.geometry.idx(root.geometry.nearest(block.position))]
	check("across the road", mover.distance() > width * 0.6 and mover.distance() < width, "%.1f m on a %.0f m road" % [mover.distance(), width])
	check("dock describes it", TrackEdit.describe_mover(root.geometry, root, mover).contains("open by"), TrackEdit.describe_mover(root.geometry, root, mover))
	history.undo()
	check("across the road undoes in one step", mover.to_offset == Vector3(20, 0, 0) and mover.from_offset == Vector3.ZERO)
	history.redo()
	mover.toggle_preview()
	await tree.create_timer(0.4).timeout
	check("preview moves a copy, never the object", mover.previewing() and block.transform == stood and mover._ghost.global_position.distance_to(block.global_position) > 1.0)
	mover.toggle_preview()
	check("preview stops", not mover.previewing())
	plugin.stop_moving(mover)
	check("stop it moving", Mover.on(block) == null)
	history.undo()
	check("and undo brings it back", Mover.on(block) == mover and mover.owner == root)
	mover.toggle_preview()

	# Open ground: no road, and the dock reads what was placed there with the editor's own collision.
	var lane := TrackEdit.points_of(root)[2]
	var runs := root.geometry.road_runs().size()
	dock.pick(lane)
	await tree.process_frame
	dock._set_property([lane], "open_ground", true, "Open ground")
	check("open ground takes the road out", root.geometry.errors.is_empty() and root.geometry.open_stretches.size() == 1 and root.geometry.road_runs().size() == maxi(runs, 1), str(root.geometry.errors))
	var middle: float = root.geometry.open_stretches[0].s0 + 20.0
	check("an empty stretch says so", TrackEdit.describe_open(root.read_floor(), middle).contains("nothing to drive on"), TrackEdit.describe_open(root.read_floor(), middle))
	check("lane ends stay with the road", not TrackEdit.set_on_floor(root, [lane]).problem.is_empty(), TrackEdit.set_on_floor(root, [lane]).problem)
	dock.commit(TrackEdit.split(root, lane))
	var inside := TrackEdit.points_of(root)[3]
	check("a point added to open ground stays open", inside.is_open())
	var floor_piece: Node3D = load("res://kits/macro/elevated_deck.tscn").instantiate()
	root.add_child(floor_piece)
	floor_piece.owner = root
	floor_piece.position = inside.position + Vector3.DOWN * 9.0
	await tree.process_frame
	var y := TrackEdit.floor_below(root, inside.position)
	check("the editor finds a deck you placed", not is_nan(y), "%.2f m" % (y - inside.position.y))
	var said := TrackEdit.describe_open(root.read_floor(), root.geometry.open_stretches[0].s0 + 20.0)
	check("the dock describes it", said.contains("floor under") or said.contains("nothing"), said)
	dock.commit(TrackEdit.set_on_floor(root, dock._open_run(lane)))
	check("lane lands on the deck", is_equal_approx(inside.position.y, y), dock.notice.text)
	said = TrackEdit.describe_open(root.read_floor(), root.geometry.open_stretches[0].s0 + 20.0)
	check("and the readout follows", said.contains("floor under"), said)
	dock.pick(inside)
	for i in 3: await tree.process_frame
	count = TrackEdit.points_of(root).size()
	dock.draw_road_to(inside.position + Vector3(0, 60, 40), Vector3.DOWN)
	for i in 3: await tree.process_frame
	var drawn: Array = dock.selected_points
	check("clicking on the deck puts the lane there", TrackEdit.points_of(root).size() == count + 1 and drawn.size() == 1 and drawn[0] != inside and drawn[0].is_open() and absf(drawn[0].position.y - y) < 0.1, str(drawn))
	if TrackEdit.points_of(root).size() > count: history.undo()
	root.refresh()
	for i in 2: await tree.process_frame
	dock.pick(inside)
	for i in 3: await tree.process_frame
	dock._sync_fields()
	check("found floor is drawn in the 3D view", root._floor_tiles.mesh != null)
	while root.geometry.open_stretches.size() > 0 and history.has_undo(): 
		history.undo()
		root.refresh()
	check("all of it undoes", root.geometry.open_stretches.is_empty())
	root.remove_child(floor_piece)
	floor_piece.queue_free()
	root.refresh()

	# Saving keeps only the source.
	dock.commit(TrackEdit.place_item(root, TrackEdit.Item.CYLINDER, 700.0, 5.0, 4.0))
	var error := EditorInterface.save_scene()
	var contents := FileAccess.get_file_as_string(root.scene_file_path)
	check("save excludes the preview", error == OK and not contents.contains("_GeneratedPreview") and contents.contains("Cylinder"))
	check("save keeps the movement but not its preview", contents.contains("to_offset") and not contents.contains("_MoverPreview"))
	var reopened := (ResourceLoader.load(root.scene_file_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var kept := Mover.all_under(reopened)
	check("movement survives a reload", kept.size() == 1 and kept[0].settings() == mover.settings())
	reopened.free()
	mover.stop_preview()

	# Creating: refuses bad names, never overwrites, copies the open track.
	dock.new_name.text = "autocross_lab"
	dock.create_track()
	check("existing tracks are never overwritten", dock.notice.text.contains("already exists"), dock.notice.text)
	dock.new_name.text = "bad?name"
	dock.create_track()
	check("bad names are explained", dock.notice.text.contains("name"))
	var copy := "res://courses/_editor_probe_folder/copy.tscn"
	dock.new_name.text = "_editor_probe_folder/copy"
	dock.new_type.select(dock.COPY_OPEN_TRACK)
	dock.create_track()
	var copied := (ResourceLoader.load(copy, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate() as TrackLayout
	var copied_geometry := TrackGeometry.new()
	copied_geometry.compile(copied)
	check("copy keeps the road under a new name", copied_geometry.fingerprint == TrackCatalog.compile(TrackCatalog.id_for(root.scene_file_path)).fingerprint and copied.display_name == "Copy", copied.display_name)
	copied.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(copy))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(copy.get_base_dir()))
	print("=== TRACK EDITOR DONE: %d failures ===" % failed)
	tree.quit(failed)

## Run only against a disposable copy of a real, collision-heavy course.
func _collision_test(plugin: EditorPlugin, root: TrackLayout, history: UndoRedo) -> void:
	const Optimizer = preload("res://addons/track_designer/collision_optimizer.gd")
	var groups := Optimizer.candidates(root)
	var ids := {}
	var fingerprint := root.geometry.fingerprint
	for shape in groups:
		for n in groups[shape]: ids[root.get_path_to(n)] = shape
	check("large inline shapes found",not groups.is_empty(),str(groups.size()))
	if groups.is_empty():
		plugin.get_tree().quit(1)
		return
	var start := Time.get_ticks_msec()
	plugin.dock._optimize_scene()
	check("all shapes externalized",Optimizer.candidates(root).is_empty(),str(Time.get_ticks_msec()-start)+" ms")
	var files := {}
	for path in ids:
		var resource: Shape3D = root.get_node(path).shape
		files[resource.resource_path] = true
	check("shared shapes stay shared",files.size()==groups.size() and not files.has(""))
	check("second run skips external resources",Optimizer.prepare(root).values.is_empty())
	history.undo()
	check("one undo restores original shared resources",ids.keys().all(func(path): return root.get_node(path).shape==ids[path]))
	history.redo()
	start = Time.get_ticks_msec()
	var err := EditorInterface.save_scene()
	check("save optimized course",err==OK,str(Time.get_ticks_msec()-start)+" ms")
	start = Time.get_ticks_msec()
	var loaded := TrackCatalog.layout(TrackCatalog.id_for(root.scene_file_path))
	check("reload course",loaded!=null,str(Time.get_ticks_msec()-start)+" ms")
	if loaded:
		var geometry := TrackGeometry.new()
		geometry.compile(loaded)
		check("same course fingerprint",geometry.fingerprint==fingerprint)
		var same := true
		for path in ids:
			var node := loaded.get_node_or_null(path) as CollisionShape3D
			if not node or not node.shape or node.shape.is_built_in() or node.shape.get_faces()!=ids[path].get_faces(): same=false
		check("same collision triangles after save and reload",same,str(ids.size())+" colliders")
		loaded.free()
	print("OPTIMIZE SCENE: ",failed," failures")
	plugin.get_tree().quit(failed)
