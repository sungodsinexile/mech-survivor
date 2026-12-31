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
	player.play("play")
	player.pause()
	for pair in [[0.1,"Vista/Glide","RoadPoint69"],[3.0,"Drop/Dive","RoadPoint82"],[5.0,"Finish/Goal","@finish"],[7.0,"Grid",""],[0.3,"Vista/Glide","RoadPoint69"]]:
		player.seek(pair[0],true)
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
	print("MOMENT VIEW: %d failures" % failures)
	tree.quit(failures)
