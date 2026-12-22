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
	print("=== TRACK EDITOR DONE: %d failures ==="%failed)
	plugin.get_tree().quit(failed)
