@tool
extends RefCounted

var failures := 0
func check(label: String, ok: bool) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func run(plugin: EditorPlugin, track: TrackLayout) -> void:
	var tree := plugin.get_tree()
	await tree.process_frame
	plugin._show_dock()
	var dock = plugin.dock
	var view = dock.moment_view
	var path := "res://cinematics/flyby.tscn"
	var data := track.geometry
	for button in dock._track_area.find_children("*","Button",true,false):
		if button.text == "Edit scene":
			button.pressed.emit()
			break
	check("captures track",view.path == path)
	if failures:
		tree.quit(1)
		return
	check("visible geometry",view.backdrop.get_child_count()>30)
	for i in 60: await tree.process_frame
	var stage := EditorInterface.get_edited_scene_root()
	check("stage open",stage.scene_file_path == path)
	if failures:
		tree.quit(1)
		return
	check("temporary backdrop",view.backdrop.get_parent() == stage and view.backdrop.owner == null)
	var player := stage.get_node("AnimationPlayer") as AnimationPlayer
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(player)
	EditorInterface.edit_node(player)
	for i in 5: await tree.process_frame
	check("camera preview stays in the dock scroll",dock._scroll.is_ancestor_of(view) and dock.get_combined_minimum_size().y < 135*EditorInterface.get_editor_scale())
	var base := EditorInterface.get_base_control()
	# The headless display reports a dummy 64 px window. Compare editor layout
	# against the short test workspace requested on the command line.
	var visible_timeline := false
	for node in base.find_children("*","AnimationPlayerEditor",true,false):
		if not node.is_visible_in_tree(): continue
		var rect: Rect2 = node.get_global_rect()
		print("Timeline ",rect)
		visible_timeline = rect.size.y > 0 and rect.end.y <= 600*EditorInterface.get_editor_scale()
	check("animation timeline fits short workspace",visible_timeline)
	player.play("play")
	player.pause()
	var clip := player.get_animation("play")
	var cuts := clip.find_track(NodePath(".:shot"),Animation.TYPE_VALUE)
	for pair in [[0,"Vista/Glide","RoadPoint69"],[1,"Drop/Dive","RoadPoint82"],[2,"Finish/Goal","@finish"],[3,"Grid",""],[0,"Vista/Glide","RoadPoint69"]]:
		player.seek(clip.track_get_key_time(cuts,pair[0])+0.05,true)
		await tree.process_frame
		await tree.process_frame
		check("cut "+pair[1],view.active == stage.get_node(pair[1]))
		var s: float = data.start_s+6.0 if pair[2]=="" else (data.finish_s if pair[2]=="@finish" else data.moment_stations[pair[2]])
		check("road centered "+pair[1],(view.backdrop.transform * data.pos[data.idx(s)]).length() < 3.0)
		check("monitor tracks camera",view.lens.global_transform.is_equal_approx(view.active.global_transform))
	check("pivots unchanged",stage.get_node("Vista").transform == Transform3D.IDENTITY)
	var saved := PackedScene.new()
	check("clean pack",saved.pack(stage)==OK and saved.get_state().get_node_count()==load(path).get_state().get_node_count())
	EditorInterface.open_scene_from_path(track.scene_file_path)
	for i in 35: await tree.process_frame
	check("returns to track",EditorInterface.get_edited_scene_root() == track and not view.visible)
	EditorInterface.open_scene_from_path(path)
	for i in 35: await tree.process_frame
	check("preview survives tab switches",view.visible and is_instance_valid(view.backdrop) and view.backdrop.get_parent() == stage)
	EditorInterface.open_scene_from_path(track.scene_file_path)
	for i in 35: await tree.process_frame
	var point := track.get_node("RoadPoint69") as TrackPoint
	var reveal := point.moment.cinematic.resource_path
	var original := track.get_node("BoraSun") as DirectionalLight3D
	var day := original.basis
	var original_world := original.get_node("WorldEnvironment") as WorldEnvironment
	var ambient := original_world.environment.ambient_light_color
	check("capture sunset",view.capture(track,point,reveal) and view.lighting!=null)
	EditorInterface.open_scene_from_path(reveal)
	for i in 60: await tree.process_frame
	stage = EditorInterface.get_edited_scene_root()
	player = stage.get_node("AnimationPlayer") as AnimationPlayer
	player.play("play")
	player.pause()
	player.seek(7.0,true)
	for i in 3: await tree.process_frame
	check("scrub to dusk",is_equal_approx(view.lighting.light.basis.z.y,sin(deg_to_rad(5))) and view.lighting.environment.ambient_light_color!=ambient)
	check("track unchanged",original.basis.is_equal_approx(day) and original_world.environment.ambient_light_color==ambient)
	player.seek(0.0,true)
	for i in 3: await tree.process_frame
	check("scrub back to day",view.lighting.light.basis.is_equal_approx(day) and view.lighting.environment.ambient_light_color==ambient)
	print("MOMENT VIEW: %d failures" % failures)
	tree.quit(failures)
