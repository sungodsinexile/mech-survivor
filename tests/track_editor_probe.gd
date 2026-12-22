@tool
extends RefCounted
## Invoked by the editor dock only for a disposable _editor_probe_ scene.
func run(plugin: EditorPlugin,root: TrackLayout) -> void:
	var failed := 0
	plugin._show_dock()
	if not is_instance_valid(plugin.toolbar_button) or not plugin.toolbar_button.pressed.is_connected(plugin._show_dock):
		failed+=1
		print("FAIL Track Lab toolbar shortcut")
	else: print("PASS Track Lab toolbar shortcut and show dock")
	var steep_point := root.get_node("Road09") as TrackPoint
	var previous_height := steep_point.position.y
	steep_point.position.y=105.0
	root.refresh()
	plugin._status()
	var linked := false
	for warning in root.geometry.warnings:
		if not warning.begins_with("Steep "): continue
		var names: Array = root.geometry.diagnostic_nodes.get(warning,[])
		plugin._select_diagnostic(names)
		var selected := EditorInterface.get_selection().get_selected_nodes()
		linked=names.size()==2 and selected.size()==2 and selected.has(root.get_node(NodePath(names[0]))) and selected.has(root.get_node(NodePath(names[1])))
		break
	if not linked or not root.geometry.errors.is_empty():
		failed+=1
		print("FAIL grade diagnostic selection ",root.geometry.errors)
	else: print("PASS grade advisory selects authored markers")
	steep_point.position.y=previous_height
	root.refresh()
	var before := root.geometry.fingerprint
	var a := root.get_node("Road02")
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(a)
	plugin.preset.select(4)
	plugin.offset.value=5.0
	plugin._insert()
	if root.geometry.blockers.size()!=3 or not root.geometry.errors.is_empty():
		failed+=1
		print("FAIL editor insertion ",root.geometry.errors)
	else: print("PASS editor selection -> insert preset -> preview")
	var history := plugin.get_undo_redo().get_history_undo_redo(plugin.get_undo_redo().get_object_history_id(root))
	history.undo()
	root.refresh()
	if root.geometry.fingerprint!=before:
		failed+=1
		print("FAIL editor undo")
	else: print("PASS editor undo")
	history.redo()
	root.refresh()
	if root.geometry.blockers.size()!=3:
		failed+=1
		print("FAIL editor redo")
	else: print("PASS editor redo")
	var err := EditorInterface.save_scene()
	var contents := FileAccess.get_file_as_string(root.scene_file_path)
	if err!=OK or contents.contains("_GeneratedPreview") or not contents.contains("Cone"):
		failed+=1
		print("FAIL editor save")
	else: print("PASS editor save excludes transient preview")
	# V2 upgrade and exact arc controls operate on the disposable scene only.
	plugin._upgrade()
	if root.geometry_version!=2 or not root.geometry.errors.is_empty():
		failed+=1
		print("FAIL V2 upgrade ",root.geometry.errors)
	else: print("PASS editor V2 upgrade")
	var marker:=root.get_node("Road02") as TrackPoint
	var following:=root.get_node("Road03") as TrackPoint
	var old_pos:=following.position
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(marker)
	plugin.radius.value=140.0
	plugin.sweep.value=60.0
	plugin._set_arc()
	var chord:=TrackPathV2.flat(following.position-marker.position).length()
	if marker.segment_mode!=2 or absf(chord-140.0)>0.1 or not is_equal_approx(following.position.y,old_pos.y):
		failed+=1
		print("FAIL exact arc authoring")
	else: print("PASS exact arc radius and unchanged elevation")
	history.undo()
	root.refresh()
	if marker.segment_mode!=0 or not following.position.is_equal_approx(old_pos):
		failed+=1
		print("FAIL arc undo")
	else: print("PASS arc undo")
	print("=== TRACK EDITOR DONE: %d failures ==="%failed)
	plugin.get_tree().quit(failed)
