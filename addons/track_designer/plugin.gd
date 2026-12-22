@tool
extends EditorPlugin
var dock: VBoxContainer
var dock_root: ScrollContainer
var info: Label
var slug: LineEdit
var preset: OptionButton
var offset: SpinBox
var height: SpinBox
var size: SpinBox
var _active: TrackLayout
var _timer := 0.0
var _probe_started := false

func _enter_tree() -> void:
	dock_root = ScrollContainer.new()
	dock_root.name = "Track Lab"
	dock_root.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock = VBoxContainer.new()
	dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock_root.add_child(dock)
	var label := Label.new()
	label.text="FRAMECROSS / TRACK LAB"
	dock.add_child(label)
	slug=LineEdit.new()
	slug.placeholder_text="new_course_name"
	dock.add_child(slug)
	_button("New course from starter",_new_course)
	_button("Open starter",func(): EditorInterface.open_scene_from_path("res://courses/autocross_lab.tscn"))
	dock.add_child(HSeparator.new())
	var hint := Label.new()
	hint.text="Select a RoadPoint in the scene tree. Insert a feature between it and the next road point; then move/edit its nodes."
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(hint)
	preset=OptionButton.new()
	for title in TrackPresets.NAMES: preset.add_item(title)
	dock.add_child(preset)
	offset=_number("Lateral offset (m)",-60,60,10)
	height=_number("Crest height (m)",0,40,10)
	size=_number("Blocker diameter/width (m)",1,24,4)
	_button("Insert selected feature",_insert)
	_button("Validate / regenerate",_refresh)
	_button("Save and play full race (F6)",func(): _play(false))
	_button("Save and play section",func(): _play(true))
	info=Label.new()
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(info)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL,dock_root)
	set_process(true)

func _exit_tree() -> void:
	remove_control_from_docks(dock_root)
	dock_root.queue_free()

func _button(title: String,action: Callable) -> void:
	var b := Button.new()
	b.text=title
	b.pressed.connect(action)
	dock.add_child(b)

func _number(title: String,lo: float,hi: float,initial: float) -> SpinBox:
	var l := Label.new()
	l.text=title
	dock.add_child(l)
	var s := SpinBox.new()
	s.min_value=lo
	s.max_value=hi
	s.value=initial
	s.step=0.5
	dock.add_child(s)
	return s

func _process(dt: float) -> void:
	_timer+=dt
	if _timer<0.5: return
	_timer=0.0
	_active=EditorInterface.get_edited_scene_root() as TrackLayout
	_status()
	if not _probe_started and "--track-editor-probe" in OS.get_cmdline_user_args() and is_instance_valid(_active) and _active.scene_file_path.get_file().begins_with("_editor_probe_") and _active.geometry!=null:
		_probe_started=true
		var probe = load("res://tests/track_editor_probe.gd").new()
		probe.run(self,_active)

func _status() -> void:
	if not is_instance_valid(_active):
		info.text="Open or create a course scene to begin."
		return
	var g := _active.geometry
	if g==null: return
	info.text="%.0f m | %d checkpoints | %d blockers\n" % [g.length,g.checkpoints.size(),g.blockers.size()]
	if g.errors.is_empty():
		info.text+="Valid for test. Save with Ctrl+S."
	else:
		info.text+="FIX BEFORE PLAY:\n"+"\n".join(g.errors)
	if not g.warnings.is_empty(): info.text+="\nWarnings:\n"+"\n".join(g.warnings)

func _refresh() -> void:
	_active=EditorInterface.get_edited_scene_root() as TrackLayout
	if is_instance_valid(_active): _active.refresh()
	_status()

func _new_course() -> void:
	var path := TrackCatalog.ROOT+slug.text.strip_edges()+".tscn"
	var id := TrackCatalog.id_for(path)
	if id.is_empty() or FileAccess.file_exists(path):
		_alert("Use a unique lowercase filename (letters, digits, underscores). Existing courses are never overwritten.")
		return
	var root := TrackCatalog.layout("custom_autocross_lab")
	if root==null:
		_alert("Starter course missing.")
		return
	root.display_name=slug.text.replace("_"," ").capitalize()
	root.section_on_f6=false
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err==OK: err=ResourceSaver.save(packed,path)
	root.free()
	if err!=OK:
		_alert("Could not save course: "+error_string(err))
		return
	EditorInterface.get_resource_filesystem().scan()
	EditorInterface.open_scene_from_path(path)

func _insert() -> void:
	_active=EditorInterface.get_edited_scene_root() as TrackLayout
	if not is_instance_valid(_active): return
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if selected.size()!=1 or not selected[0] is TrackPoint or selected[0].get_parent()!=_active:
		_alert("Select exactly one road point in the course scene tree.")
		return
	var a := selected[0] as TrackPoint
	var points: Array[TrackPoint]=[]
	for n in _active.get_children():
		if n is TrackPoint: points.append(n)
	if points.size()<2: return
	var b := points[(points.find(a)+1)%points.size()]
	var nodes := TrackPresets.make(a,b,preset.selected,offset.value,height.value,size.value)
	var undo := get_undo_redo()
	undo.create_action("Insert "+preset.get_item_text(preset.selected),UndoRedo.MERGE_DISABLE,_active)
	var next_index := a.get_index()+1
	for n in nodes:
		undo.add_do_method(_active,"add_child",n,true)
		undo.add_do_method(n,"set_owner",_active)
		if n is TrackPoint:
			undo.add_do_method(_active,"move_child",n,next_index)
			next_index+=1
		undo.add_undo_method(_active,"remove_child",n)
		undo.add_do_reference(n)
	undo.commit_action()
	_refresh()
	EditorInterface.get_selection().clear()
	for n in nodes: EditorInterface.get_selection().add_node(n)

func _play(section: bool) -> void:
	_refresh()
	if not is_instance_valid(_active) or not _active.geometry.errors.is_empty():
		_alert("Open a valid course and resolve validation errors before play.")
		return
	if section and _active.geometry.section_start<0:
		_alert("Add a Section start marker first.")
		return
	if TrackCatalog.id_for(_active.scene_file_path).is_empty():
		_alert("Save under res://courses/ with a lowercase filename first.")
		return

	var err := EditorInterface.save_scene()
	if err!=OK:
		_alert("Save failed: "+error_string(err))
		return
	# One-shot local session request, not a geometry edit or Git diff.
	var cfg := ConfigFile.new()
	cfg.set_value("launch","course",TrackCatalog.id_for(_active.scene_file_path))
	cfg.set_value("launch","section",section)
	err=cfg.save("user://track_lab_launch.cfg")
	if err!=OK:
		_alert("Could not write test launch request: "+error_string(err))
		return
	EditorInterface.play_current_scene()

func _alert(message: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.dialog_text=message
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dock.add_child(dialog)
	dialog.popup_centered()
