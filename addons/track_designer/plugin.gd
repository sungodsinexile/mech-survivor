@tool
extends EditorPlugin
var dock: VBoxContainer
var dock_root: ScrollContainer
var editor_dock: Control
var toolbar_button: Button
var info: Label
var diagnostics: VBoxContainer
var _diagnostic_signature := ""
var slug: LineEdit
var preset: OptionButton
var offset: SpinBox
var height: SpinBox
var size: SpinBox
var radius: SpinBox
var sweep: SpinBox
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
	_button("New open test from name",_new_open)
	_button("Upgrade selected scene to V2",_upgrade)
	_button("Open starter",func(): EditorInterface.open_scene_from_path("res://courses/autocross_lab.tscn"))
	dock.add_child(HSeparator.new())
	var hint := Label.new()
	hint.text="V2: select a RoadPoint to edit outgoing segment type, arc angle / Bezier handles, elevation grade and cross-section in Inspector. Presets insert editable markers."
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(hint)
	preset=OptionButton.new()
	for title in TrackPresets.NAMES: preset.add_item(title)
	dock.add_child(preset)
	offset=_number("Lateral offset (m)",-300,300,10)
	height=_number("Crest height (m)",-300,300,10)
	size=_number("Blocker diameter/width (m)",1,24,4)
	_button("Insert selected feature",_insert)
	dock.add_child(HSeparator.new())
	radius=_number("V2 arc radius (m)",2,2000,65)
	sweep=_number("Signed arc angle (°)",-270,270,90)
	_button("Set exact arc to next marker",_set_arc)
	var arc_hint:=Label.new()
	arc_hint.text="Moves the next marker in XZ to fit radius/angle; keeps its height. Align neighboring tangents in Inspector."
	arc_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(arc_hint)
	_button("Validate / regenerate",_refresh)
	_button("Save and play full race (F6)",func(): _play(false))
	_button("Save and play section",func(): _play(true))
	info=Label.new()
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(info)
	diagnostics = VBoxContainer.new()
	dock.add_child(diagnostics)
	# Use the native dock API where available; older Godot releases can
	# still use the original dock registration.
	if ClassDB.class_exists("EditorDock") and has_method("add_dock"):
		editor_dock = ClassDB.instantiate("EditorDock") as Control
		editor_dock.name = "FRAMECROSSTrackLab"
		editor_dock.set("title", "Track Lab")
		editor_dock.set("layout_key", "framecross_track_lab")
		editor_dock.set("default_slot", DOCK_SLOT_RIGHT_UL)
		editor_dock.add_child(dock_root)
		dock_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		call("add_dock", editor_dock)
	else:
		add_control_to_dock(DOCK_SLOT_RIGHT_UL,dock_root)
	add_tool_menu_item("Open FRAMECROSS Track Lab", _show_dock)
	toolbar_button = Button.new()
	toolbar_button.text = "Track Lab"
	toolbar_button.tooltip_text = "Open FRAMECROSS Track Lab"
	toolbar_button.pressed.connect(_show_dock)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU,toolbar_button)
	set_process(true)

func _exit_tree() -> void:
	remove_tool_menu_item("Open FRAMECROSS Track Lab")
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU,toolbar_button)
	toolbar_button.queue_free()
	if is_instance_valid(editor_dock):
		call("remove_dock",editor_dock)
		editor_dock.queue_free()
	else:
		remove_control_from_docks(dock_root)
		dock_root.queue_free()

func _show_dock() -> void:
	if is_instance_valid(editor_dock):
		editor_dock.call("make_visible")
	else:
		dock_root.show()
		var parent := dock_root.get_parent()
		if parent is TabContainer:
			parent.current_tab = parent.get_tab_idx_from_control(dock_root)
	_refresh()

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
		if not _diagnostic_signature.is_empty(): _clear_diagnostics()
		return
	var g := _active.geometry
	if g==null: return
	info.text="V%d · %s · %.0f m | %d checkpoints | %d blockers\n" % [g.version,"circuit" if g.closed else "open test",g.length,g.checkpoints.size(),g.blockers.size()]
	if g.errors.is_empty():
		info.text+="Geometry valid. Save with Ctrl+S."
	else:
		info.text+="FIX BEFORE PLAY: %d errors" % g.errors.size()
	if not g.warnings.is_empty():
		info.text+="\n%d advisory warnings — play is allowed if no errors." % g.warnings.size()
	var session_notes:=g.solo_errors+g.pack_errors+g.section_errors
	if not session_notes.is_empty(): info.text+="\nSession restrictions: "+str(session_notes.size())
	var signature := str([_active.get_instance_id(),g.errors,g.warnings,session_notes,g.diagnostic_nodes])
	if signature==_diagnostic_signature: return
	_clear_diagnostics()
	_diagnostic_signature=signature
	for fatal in [true,false]:
		for message in (g.errors if fatal else g.warnings+session_notes):
			var row := VBoxContainer.new()
			diagnostics.add_child(row)
			var label := Label.new()
			label.text=("Error: " if fatal else ("Session: " if message in session_notes else "Warning: "))+message
			label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			label.modulate=Color(1.0,0.45,0.45) if fatal else Color(1.0,0.82,0.45)
			row.add_child(label)
			var names: Array = g.diagnostic_nodes.get(message,[])
			if not names.is_empty():
				var select := Button.new()
				select.text="Select markers (F to frame)"
				select.pressed.connect(_select_diagnostic.bind(names))
				row.add_child(select)
			row.add_child(HSeparator.new())

func _clear_diagnostics() -> void:
	_diagnostic_signature=""
	for child in diagnostics.get_children():
		diagnostics.remove_child(child)
		child.queue_free()

func _select_diagnostic(names: Array) -> void:
	if not is_instance_valid(_active): return
	var selection := EditorInterface.get_selection()
	selection.clear()
	for marker_name in names:
		var node := _active.get_node_or_null(NodePath(str(marker_name)))
		if is_instance_valid(node) and not selection.get_selected_nodes().has(node):
			selection.add_node(node)

func _refresh() -> void:
	_active=EditorInterface.get_edited_scene_root() as TrackLayout
	if is_instance_valid(_active): _active.refresh()
	_status()

func _new_course() -> void:
	var path := TrackCatalog.ROOT+slug.text.strip_edges()+".tscn"
	var id := TrackCatalog.id_for(path)
	if id.is_empty() or FileAccess.file_exists(path):
		_alert("Enter a valid, unique course filename. Existing courses are never overwritten.")
		return
	var root := TrackCatalog.layout("custom_autocross_lab")
	if root==null:
		_alert("Starter course missing.")
		return
	root.display_name=slug.text.replace("_"," ").capitalize()
	root.section_on_f6=false
	root.geometry_version=2
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err==OK: err=ResourceSaver.save(packed,path)
	root.free()
	if err!=OK:
		_alert("Could not save course: "+error_string(err))
		return
	EditorInterface.get_resource_filesystem().scan()
	EditorInterface.open_scene_from_path(path)

func _upgrade() -> void:
	_refresh()
	if not is_instance_valid(_active) or _active.geometry_version==2: return
	var undo:=get_undo_redo()
	undo.create_action("Upgrade track geometry to V2",UndoRedo.MERGE_DISABLE,_active)
	undo.add_do_property(_active,"geometry_version",2)
	undo.add_undo_property(_active,"geometry_version",1)
	undo.commit_action()
	_refresh()

func _new_open() -> void:
	var path:=TrackCatalog.ROOT+slug.text.strip_edges()+".tscn"
	if TrackCatalog.id_for(path).is_empty() or FileAccess.file_exists(path):
		_alert("Enter a valid, unique course filename.")
		return
	var root:=TrackLayout.new()
	root.name="OpenTest"
	root.display_name=slug.text.replace("_"," ").capitalize()
	root.geometry_version=2
	root.closed_circuit=false
	root.section_on_f6=true
	for i in 2:
		var point:=TrackPoint.new()
		point.name="Road%02d"%(i+1)
		point.position=Vector3(0,0,-300*i)
		point.segment_mode=1
		point.road_width=60
		point.left_wall=0
		point.right_wall=0
		root.add_child(point)
		point.owner=root
	var packed:=PackedScene.new()
	var err:=packed.pack(root)
	if err==OK: err=ResourceSaver.save(packed,path)
	root.free()
	if err!=OK:
		_alert("Could not save open test: "+error_string(err))
		return
	EditorInterface.get_resource_filesystem().scan()
	EditorInterface.open_scene_from_path(path)

func _set_arc() -> void:
	_refresh()
	if not is_instance_valid(_active) or _active.geometry_version!=2:
		_alert("Open a V2 layout first.")
		return
	var selected:=EditorInterface.get_selection().get_selected_nodes()
	if selected.size()!=1 or not selected[0] is TrackPoint or selected[0].get_parent()!=_active:
		_alert("Select exactly one RoadPoint.")
		return
	var pts:Array[TrackPoint]=[]
	for child in _active.get_children():
		if child is TrackPoint: pts.append(child)
	var a:=selected[0] as TrackPoint
	var i:=pts.find(a)
	if pts.size()<2 or (not _active.closed_circuit and i==pts.size()-1) or absf(sweep.value)<1.0:
		_alert("Select a segment with a next marker and nonzero arc angle.")
		return
	var b:=pts[(i+1)%pts.size()]
	var direction:=TrackPathV2.flat(b.position-a.position).normalized()
	if direction.length_squared()<0.9:
		_alert("Move next marker horizontally first.")
		return
	var target:=a.position+direction*2.0*radius.value*sin(absf(deg_to_rad(sweep.value))*0.5)
	target.y=b.position.y
	var undo:=get_undo_redo()
	undo.create_action("Set exact circular arc",UndoRedo.MERGE_DISABLE,_active)
	undo.add_do_property(a,"segment_mode",2)
	undo.add_do_property(a,"arc_angle_deg",sweep.value)
	undo.add_do_property(b,"position",target)
	undo.add_undo_property(a,"segment_mode",a.segment_mode)
	undo.add_undo_property(a,"arc_angle_deg",a.arc_angle_deg)
	undo.add_undo_property(b,"position",b.position)
	undo.commit_action()
	_refresh()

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
	if _active.geometry_version==2 and not _active.closed_circuit and a==points[-1]:
		_alert("Select a point with a following segment; the open road does not wrap.")
		return
	var b := points[(points.find(a)+1)%points.size()]
	if _active.geometry_version==2 and preset.selected<4 and a.segment_mode!=0:
		_alert("Road-point presets replace freeform spans. Set outgoing segment to Auto spline first, or edit the exact segment directly.")
		return
	var nodes := TrackPresets.make(a,b,preset.selected,offset.value,height.value,size.value)
	if _active.geometry_version==2 and preset.selected>=4 and _active.geometry!=null and _active.geometry.errors.is_empty():
		TrackPresets.place_on_surface(nodes,a,b,_active.geometry)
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
	if not _active.geometry.closed: section=true
	var issues:=_active.geometry.session_errors(section,false)
	if not issues.is_empty():
		_alert("; ".join(issues))
		return
	if section and _active.geometry.section_start<0:
		_alert("Add a Section start marker first.")
		return
	if TrackCatalog.id_for(_active.scene_file_path).is_empty():
		_alert("Save a .tscn directly under res://courses/ first.")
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
