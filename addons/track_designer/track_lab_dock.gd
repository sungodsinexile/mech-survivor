@tool
extends VBoxContainer
## The Track Lab dock. Everything needed to make a track is here or in the 3D view: open or create a
## track, drive it, select and edit road points, build ahead, place obstacles and gates, and fix
## problems. Edits come from TrackEdit and are all undoable.

const Scatter := preload("res://addons/track_designer/scatter_edit.gd")
const TrackMap := preload("res://addons/track_designer/track_map.gd")
enum Tool { NONE, DRAW_ROAD, PLACE_ITEM }
const GOOD := Color(0.5, 0.95, 0.6)
const CAUTION := Color(1.0, 0.82, 0.45)
const BAD := Color(1.0, 0.5, 0.5)
const COPY_OPEN_TRACK := 3
## Distance the wheel changes per notch in Godot's 3D view.
const ZOOM_STEP := 1.08

var plugin: EditorPlugin
var track: TrackLayout
var tool := Tool.NONE
var selected_points: Array[TrackPoint] = []

# Pinned at the top
var _open_menu: MenuButton
var _new_button: Button
var _points_button := Button.new()
var moment_view := preload("res://addons/track_designer/moment_view.gd").new()
var _new_panel: VBoxContainer
var new_name: LineEdit
var new_type: OptionButton
var _new_help: Label
var title_label: Label
var status_label: Label
var notice: Label
var _track_area: VBoxContainer
var drive_button: Button
var drive_from_button: Button
var _drive_section_button: Button
var _with_rivals: CheckBox
var _start_speed: EditorSpinSlider
var plan_map: TrackMap
var height_map: TrackMap

# Sections
var _selection_section: FoldableContainer
var _selection_box: VBoxContainer
var _build_section: FoldableContainer
var _open_road_tools: VBoxContainer
var _circuit_note: Label
var _draw_button: Button
var _open_box: CheckBox
var piece_size := TrackEdit.PieceSize.new()
var item_choice: OptionButton
var _item_help: Label
var _place_button: Button
var item_width := 4.0
var problem_section: FoldableContainer
var problem_box: VBoxContainer
var _upgrade_box: VBoxContainer
var _type_help: Label

# Options kept while the editor is open
var carry_rest := true
var bend_sideways := 10.0
var crest_height := 6.0
var draw_open := false

var _bindings: Array[Dictionary] = []   # {control, read, scope}: keeps fields in step with the track
var _syncing := false
var _selection_signature := ""
var _shown_ids: Array = []             # nodes the Selected panel is describing
var _problem_signature := ""
var _sync_wait := 0.0
var _notice_seconds := 0.0


# Only two compact rows may contribute to the editor's minimum height.
# Keep every dynamic control (including notices and moment previews) inside _body.
enum Page { EDIT, BUILD, TEST, SETUP }
var _tabs := TabBar.new()
var _scroll := ScrollContainer.new()
var _body := VBoxContainer.new()
var _pages: Array[VBoxContainer] = []
var _offsets := [0,0,0,0]
var _folds := {}
var _current_page := Page.EDIT
var _build_context: Label
var _summary: Button
var _scene_root: Node

func _ready() -> void:
	custom_minimum_size.x = 235 * EditorInterface.get_editor_scale()
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	add_child(_tabs)
	_tabs.clip_tabs = true
	for caption in ["Edit","Build","Test","Setup"]:
		_tabs.add_tab(caption)
	for i in _tabs.tab_count:
		_tabs.set_tab_tooltip(i,["Selected object, road shape, scatter and map","Draw road, add pieces and place objects","Drive from a point, set rivals and review issues","Course rules, checkpoints and opening shot"][i])
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	add_child(_scroll)
	_body.size_flags_horizontal = SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	_scroll.add_child(_body)
	_track_area = VBoxContainer.new()
	for i in _tabs.tab_count:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 6)
		_track_area.add_child(page)
		_pages.append(page)
		page.visible = i == _current_page
	_build_top(toolbar)
	notice = _text(_body, "")
	notice.hide()
	_body.add_child(_track_area)
	_selection_section = _section(Page.EDIT,"Selected")
	_selection_box = _selection_section.get_child(0)
	_build_maps()
	_build_road_tools()
	_build_items()
	_build_problems()
	plugin.call("add_timing_controls", _section(Page.TEST,"Speed preview",true).get_child(0))
	_build_track_settings()
	_tabs.tab_changed.connect(_switch_page)
	EditorInterface.get_selection().selection_changed.connect(_on_selection_changed)
	look_for_track()
	_refresh_all()


func _switch_page(index: int) -> void:
	if _current_page == index: return
	if tool != Tool.NONE: use_tool(Tool.NONE)
	_offsets[_current_page] = _scroll.scroll_vertical
	_pages[_current_page].hide()
	_current_page = index
	_pages[index].show()
	_scroll.set_deferred("scroll_vertical",_offsets[index])


func _review_problems() -> void:
	_tabs.current_tab = Page.TEST
	problem_section.folded = false
	_scroll.call_deferred("ensure_control_visible",problem_box.get_child(0) if problem_box.get_child_count() else problem_section)


func _build_top(row: HBoxContainer) -> void:
	_open_menu = MenuButton.new()
	_open_menu.text = "Open"
	_open_menu.icon = get_theme_icon("Folder","EditorIcons")
	_open_menu.size_flags_horizontal = SIZE_EXPAND_FILL
	_open_menu.tooltip_text = "Every track saved under res://courses/, including subfolders."
	_open_menu.about_to_popup.connect(_fill_open_menu)
	_open_menu.get_popup().id_pressed.connect(func(id: int) -> void: EditorInterface.open_scene_from_path(_open_menu.get_popup().get_item_metadata(_open_menu.get_popup().get_item_index(id))))
	row.add_child(_open_menu)
	_new_button = _button(row, "New", "Create a track, or a copy of this one.", func() -> void:
		_new_panel.visible = _new_button.button_pressed
		if _new_panel.visible:
			_scroll.scroll_vertical = 0
			new_name.grab_focus())
	_new_button.toggle_mode = true
	_new_button.size_flags_horizontal = SIZE_EXPAND_FILL

	_points_button.text = "Points"
	_points_button.toggle_mode = true
	_points_button.tooltip_text = "Show and pick numbered road points in 3D. Turn off for scenery and transform work."
	_points_button.toggled.connect(func(on: bool) -> void:
		if is_instance_valid(track): track.point_marks_visible = on)
	row.add_child(_points_button)

	_new_panel = VBoxContainer.new()
	_body.add_child(_new_panel)
	new_name = LineEdit.new()
	new_name.placeholder_text = "Track name"
	new_name.tooltip_text = "Becomes the file name in res://courses/. Type “folder/name” to put it in a subfolder."
	new_name.text_submitted.connect(func(_text: String) -> void: create_track())
	_new_panel.add_child(new_name)
	new_type = OptionButton.new()
	for type_name in TrackEdit.TRACK_TYPE_NAMES: new_type.add_item(type_name)
	new_type.add_item("Copy of the open track")
	new_type.select(TrackEdit.TrackType.A_TO_B)
	new_type.item_selected.connect(func(_i: int) -> void: _describe_new_type())
	_new_panel.add_child(new_type)
	_new_help = _text(_new_panel, "", true)
	_button(_new_panel, "Create track", "Save the new track and open it.", create_track)
	_new_panel.add_child(HSeparator.new())
	_describe_new_type()

	title_label = _text(_body,"")
	title_label.add_theme_font_size_override("font_size", roundi(get_theme_default_font_size() * 1.15))
	_body.add_child(moment_view)
	drive_button = _button(row,"Drive","Save and drive the whole course. Set rivals in Test.",func() -> void: drive_track(false))
	drive_button.icon = get_theme_icon("Play","EditorIcons")
	drive_button.add_theme_color_override("icon_normal_color",get_theme_color("accent_color","Editor"))
	drive_button.size_flags_horizontal = SIZE_EXPAND_FILL
	_summary = _button(_body,"","Review course checks in Test.",_review_problems)
	_summary.flat = true
	_summary.clip_text = true
	_summary.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var drive: VBoxContainer = _section(Page.TEST,"Playtest").get_child(0)
	status_label = _text(drive,"",true)
	var options := VBoxContainer.new()
	drive.add_child(options)
	drive_from_button = _button(drive,"Drive from point","Save and start at the selected road point.",drive_from_selected)
	_drive_section_button = _button(drive,"Drive test section","Save and drive between the test gates.",func() -> void: drive_track(true))
	_with_rivals = CheckBox.new()
	_with_rivals.text = "With rivals"
	_with_rivals.tooltip_text = "“Race” starts a pack race instead of a solo run."
	options.add_child(_with_rivals)
	_with_rivals.toggled.connect(func(_on: bool): _update_drive_label())
	_start_speed = _slider(0, 500, 10, "km/h")
	_start_speed.label = "Point speed"
	_start_speed.value = 150
	_start_speed.size_flags_horizontal = SIZE_EXPAND_FILL
	_start_speed.tooltip_text = "Speed the machine already has when you use “Drive from point”."
	options.add_child(_start_speed)


func _update_drive_label() -> void:
	var pack := _with_rivals.button_pressed and not _with_rivals.disabled
	drive_button.text = "Race" if pack else "Drive"
	drive_button.tooltip_text = ("Drive with rivals" if pack else "Drive solo") + ". Change this in Test."


func _build_problems() -> void:
	_upgrade_box = VBoxContainer.new()
	_track_area.add_child(_upgrade_box)
	_track_area.move_child(_upgrade_box, 0)
	_text(_upgrade_box, "This track uses the old V1 road format, so most tools are off. Upgrading can shift the road slightly and starts new ghost records. To keep the original, make a copy first.").modulate = CAUTION
	_button(_upgrade_box, "Upgrade this track", "Switch to the V2 road format. Undo reverses it.", upgrade_track)
	problem_section = _section(Page.TEST,"Problems")
	problem_box = problem_section.get_child(0)


func _build_maps() -> void:
	var box: VBoxContainer = _section(Page.EDIT,"Map & elevation",true).get_child(0)
	plan_map = TrackMap.new()
	height_map = TrackMap.new()
	height_map.view = TrackMap.View.HEIGHT
	for map: TrackMap in [plan_map, height_map]:
		map.custom_minimum_size.y = (160 if map == plan_map else 90) * EditorInterface.get_editor_scale()
		map.point_picked.connect(pick)
		map.point_moved.connect(_on_map_point_moved)
		box.add_child(map)
	plan_map.tooltip_text = "Click a point to select it. Drag to move it."
	height_map.tooltip_text = "Drag a point up or down to change its height."
	var row := HBoxContainer.new()
	box.add_child(row)
	for entry: Array in [["See whole track", "Pull the 3D view back until the whole track fits.", see_whole_track], ["Go to selected", "Centre the 3D view on what is selected (F).", go_to_selected]]:
		_button(row, entry[0], entry[1], entry[2]).size_flags_horizontal = SIZE_EXPAND_FILL


func _build_road_tools() -> void:
	_build_section = _section(Page.BUILD,"Build road")
	var box: VBoxContainer = _build_section.get_child(0)
	_build_context = _text(box,"",true)
	_draw_button = _button(box, "Draw road with clicks", "Then click in the 3D view. Road is added after the selected point, or at the end if none is selected, at the same height.", func() -> void: use_tool(Tool.DRAW_ROAD if _draw_button.button_pressed else Tool.NONE))
	_draw_button.toggle_mode = true
	var open_box := CheckBox.new()
	open_box.text = "Draw open ground instead of road"
	open_box.tooltip_text = "Your clicks lay down a guide lane with no road under it. Click on decks, ramps or terrain you have placed and the lane lands on them. Turn it off to start the road again from there."
	open_box.toggled.connect(func(on: bool) -> void: draw_open = on)
	box.add_child(open_box)
	_open_box = open_box
	_button(box,"Add terrain region","Add a 1 km patch around the selected point. Edit in the Inspector.",func():
		var terrain := preload("res://scripts/track/road_terrain.gd").new()
		terrain.name = "RoadTerrain"
		terrain.size = Vector2(1000,1000)
		terrain.cell_size = 5.0
		if not selected_points.is_empty(): terrain.position = selected_points[0].position
		var change := TrackEdit.Change.new("Add terrain region")
		change.add(terrain)
		change.select.append(terrain)
		commit(change))

	_circuit_note = _text(box, "On a circuit, drawing bends the road after the selected point. To build with ready-made pieces, set Track type to “A to B race”, add pieces, then close the loop.", true)
	_open_road_tools = VBoxContainer.new()
	box.add_child(_open_road_tools)
	var grid := GridContainer.new()
	grid.columns = 2
	_open_road_tools.add_child(grid)
	var short_names := ["Straight", "Left", "Right", "S-bend", "Hill", "Rollers", "Gap", "Open"]
	var help := ["Uses Length and Climb.", "Uses Turn radius, Turn angle and Climb.", "Uses Turn radius, Turn angle and Climb.", "A left turn, then the same turn right.", "Up and back down over Length. Uses Hill height.", "Three bumps in a row over Length. Uses Hill height.", "A ramp, a hole to jump and a landing. Uses Gap width, Gap drop and Ramp angle.", "No road, only a guide lane over Length. You place what machines drive on."]
	for i in TrackEdit.PIECES.size():
		_button(grid, short_names[i], TrackEdit.PIECES[i] + ". " + help[i] + "\nGoes after the selected point, or at the end if none is selected. The rest of the road moves to make room.", add_piece.bind(i)).size_flags_horizontal = SIZE_EXPAND_FILL
	var sizes := GridContainer.new()
	sizes.columns = 1
	_group(_open_road_tools,"Piece dimensions").add_child(sizes)
	for entry: Array in [
		["Length", "How long the piece is.", "length", 5, 2000, 5, "m"],
		["Turn radius", "Smaller is tighter.", "radius", 5, 2000, 5, "m"],
		["Turn angle", "How far the road turns. 90° is a right-angle corner, 180° a hairpin.", "angle_deg", 5, 270, 5, "°"],
		["Climb", "Height gained from the start of the piece to its end. Negative goes downhill.", "climb", -500, 500, 1, "m"],
		["Hill height", "How high each bump rises. Used by Hill and Rollers.", "hill_height", 0.5, 200, 0.5, "m"],
		["Gap width", "From the lip to where the road starts again.", "gap_width", 2, 400, 1, "m"],
		["Gap drop", "How much lower the landing is than the lip. Large drops make a cliff.", "gap_drop", -50, 500, 1, "m"],
		["Ramp angle", "How steeply the road rises at the lip of a gap. 0 is level.", "ramp_deg", 0, 40, 1, "°"]]:
		var property: String = entry[2]
		var slider := _slider(entry[3], entry[4], entry[5], entry[6])
		slider.label = entry[0]
		slider.tooltip_text = "Size of the next piece. " + entry[1]
		slider.value = piece_size.get(property)
		slider.value_changed.connect(func(value: float) -> void: piece_size.set(property, value))
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		sizes.add_child(slider)
	_button(_open_road_tools, "Close the loop", "Join the end of the road back to its start, turning this into a circuit.", func() -> void: commit(TrackEdit.close_loop(track)))


func _build_items() -> void:
	var box: VBoxContainer = _section(Page.BUILD,"Obstacles and gates").get_child(0)
	item_choice = OptionButton.new()
	item_choice.item_selected.connect(func(_i: int) -> void: _describe_item())
	box.add_child(item_choice)
	_item_help = _text(box, "", true)
	_number(box, "Obstacle width", "Width of each box or cylinder. Gates ignore it.", 1, 24, 0.5, "m", func() -> float: return item_width, func(value: float) -> void: item_width = value)
	_place_button = _button(box, "Place with a click", "Then click the road in the 3D view. Keep clicking to place more.", func() -> void: use_tool(Tool.PLACE_ITEM if _place_button.button_pressed else Tool.NONE))
	_place_button.toggle_mode = true


func _optimize_scene() -> void:
	const Optimizer = preload("res://addons/track_designer/collision_optimizer.gd")
	if not is_instance_valid(track) or track != EditorInterface.get_edited_scene_root(): return
	var change := Optimizer.prepare(track)
	if not change.problem.is_empty():
		tell(change.problem,BAD)
	elif change.values.is_empty():
		tell("No large embedded collision shapes to extract.", GOOD)
	elif commit(change):
		EditorInterface.get_resource_filesystem().scan()
		tell("Optimized %d collision nodes. Save the scene and commit %s with it. Undo keeps the files." % [change.values.size(),Optimizer.folder_for(track)], GOOD)


func _build_track_settings() -> void:
	var section := _section(Page.SETUP,"Course")
	var box: VBoxContainer = section.get_child(0)
	var display := LineEdit.new()
	display.text_submitted.connect(func(text: String) -> void: _set_property([track], "display_name", text, "Rename track"))
	display.focus_exited.connect(func() -> void:
		if is_instance_valid(track) and display.text != track.display_name: _set_property([track], "display_name", display.text, "Rename track"))
	_field(box, "Name in game", "Shown in the course menu. The file keeps its own name.", display)
	_bind(display, func() -> Variant: return track.display_name)
	_choice(box, "Track type", "Whether the road loops or runs from A to B. Changing it keeps the road where it is.", TrackEdit.TRACK_TYPE_NAMES,
		func() -> int: return TrackEdit.type_of(track),
		func(i: int) -> void:
			if i != TrackEdit.type_of(track): commit(TrackEdit.set_type(track, i)))
	_type_help = _text(box, "", true)
	_track_toggle(box, "Round off sharp corners", "Smooths the road where two stretches meet at an angle. Without it, a small kink makes the track undrivable.", "round_sharp_joins")
	_track_toggle(box, "Show surface direction", "Lines standing straight up out of the road, for checking banking.", "show_surface_normals")
	_track_toggle(box,"Wall brace","Hold jump into a wall to kick off. Tap just before contact for a stronger rebound.","wall_brace")
	box = _section(Page.SETUP,"Checkpoints & recovery").get_child(0)
	_track_number(box, "Checkpoint every", "Distance between automatic checkpoints. Manual gates replace automatic gates unless Hybrid checkpoints is enabled.", "checkpoint_spacing", 60, 250, 5, "m")
	_track_toggle(box,"Hybrid checkpoints","Keep automatic gates around manual ones. On world-boundary A to B courses, use collision to find restarts on open ground too.","hybrid_checkpoints")
	_track_toggle(box, "World boundaries", "Use explicit world Y and reset boxes instead of the road's height. Allows landing below the guide.", "world_boundaries")
	_track_number(box, "Reset below world Y", "Absolute elevation of water or abyss.", "world_reset_y", -20000, 20000, 1, "m")
	_track_number(box, "Gate extra width / side", "Additional space beyond each side of the lane.", "gate_extra_width", 0, 500, 1, "m")
	_track_number(box, "Gate depth below", "How far below the reference guide a gate reaches.", "gate_below", 0, 500, 1, "m")
	_track_number(box, "Gate height above", "How far above the reference guide a gate reaches.", "gate_above", 1, 500, 1, "m")
	_button(box, "Add reset volume", "Adds a non-solid box at the selected road point. Move it with the normal 3D transform gizmo.", _add_reset_volume)
	box = _section(Page.SETUP,"Opening cinematic",true).get_child(0)
	_moment_tools(box)
	box = _section(Page.SETUP,"Scene maintenance",true).get_child(0)
	_button(box,"Optimize scene","Write large local collision shapes to .res files beside this course. Save the scene to keep the new references. Undo leaves the files on disk.",_optimize_scene)
	box = _section(Page.TEST,"Test section settings",true).get_child(0)
	_track_number(box, "Section start speed", "Speed the machine already has when a test section starts.", "section_speed_kmh", 0, 500, 10, "km/h")
	_track_number(box, "Section start boost", "Boost energy at the start of a test section. 1 is full.", "section_charge_fraction", 0, 1, 0.05, "")
	_track_toggle(box, "F6 drives the test section", "Off: F6 drives the whole track.", "section_on_f6")


# ------------------------------------------------------------------ the selected thing

func _on_selection_changed() -> void:
	if not is_instance_valid(track): return
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	var points: Array[TrackPoint] = []
	for point in TrackEdit.points_of(track):
		if nodes.has(point): points.append(point)
	selected_points = points
	var signature := str([track.get_instance_id(), track.geometry_version, TrackEdit.points_of(track).size(), nodes.map(func(n: Node) -> int: return n.get_instance_id())])
	if signature != _selection_signature:
		_selection_signature = signature
		_rebuild_selection(nodes)
	_refresh_all()


func _rebuild_selection(nodes: Array) -> void:
	_bindings = _bindings.filter(func(b: Dictionary) -> bool: return b.scope != "selection")
	for child in _selection_box.get_children():
		_selection_box.remove_child(child)
		child.queue_free()
	_binding_scope = "selection"
	_shown_ids = nodes.map(func(n: Node) -> int: return n.get_instance_id())
	var others := nodes.filter(func(n: Node) -> bool: return n != track and not n is TrackPoint)
	if not selected_points.is_empty(): _show_points(_selection_box)
	elif others.size() == 1 and others[0] is TrackBlocker: _show_blocker(_selection_box, others[0])
	elif others.size() == 1 and others[0] is TrackMarker: _show_gate(_selection_box, others[0])
	elif others.size() == 1 and others[0] is TrackResetVolume: _show_reset_volume(_selection_box,others[0])
	elif others.size() == 1 and others[0] is KitPiece: _show_kit_piece(_selection_box, others[0])
	elif others.size() == 1 and others[0].has_method("build_scatter"):
		_scatter_panel(_selection_box,track.get_node_or_null(NodePath(others[0].recipe.point)) as TrackPoint,others[0])
	elif others.size() == 1 and others[0] is FreeformTerrain:
		_text(_selection_box,"Edit terrain in the Inspector. Use Size and Y rotation, keep scale at 1. Add TerrainStamp children for local hills, pads and slopes. Road fit runs last.")
	elif others.is_empty():
		_layers(_group(_selection_box,"All scatter layers"),null)
		_text(_selection_box, "Nothing selected. Click a numbered point in the 3D view or under Map & elevation. Hold Shift to select several.", true)
	if not others.is_empty() and selected_points.is_empty() and others.all(func(n: Node): return n is Node3D and n.owner == track and not n is TrackMarker and not n is TrackResetVolume):
		var target := CheckBox.new()
		target.text = "Interloper ram target"
		target.tooltip_text = "Mark each car separately. The default pursuit schedules a ram before each reachable car when time allows. Explicit Ram cues override this timing."
		_selection_box.add_child(target)
		_bind(target,func(): return others.all(func(n: Node): return n.is_in_group("ram_target")))
		target.toggled.connect(func(on: bool) -> void: _tag_targets(others,on))
	if track.geometry != null and (selected_points.size() != 1 or not selected_points[0].is_open()): track.hide_floor()
	if selected_points.is_empty() and others.size() == 1 and not others[0] is TrackResetVolume and not others[0].has_method("build_scatter"): _show_movement(_selection_box, others[0])
	_binding_scope = ""


func _section_tools(box: VBoxContainer, first: TrackPoint) -> void:
	var points := TrackEdit.points_of(track)
	var start := points.find(first)
	if selected_points.size() == 1 and (track.closed_circuit or start < points.size()-1):
		var row := HBoxContainer.new()
		box.add_child(row)
		var count := SpinBox.new()
		count.min_value = 1
		count.max_value = 16
		count.tooltip_text = "How many points to insert before the next point"
		row.add_child(count)
		_button(row, "Insert after selected", "Divide this stretch into equal parameter intervals.", func() -> void:
			var fractions := []
			for j in int(count.value): fractions.append((j + 1.0)/(count.value + 1.0))
			commit(TrackEdit.split(track, first, fractions))).size_flags_horizontal = SIZE_EXPAND_FILL
	var panel := VBoxContainer.new()
	_button(box,"Move / rotate section…","Choose the last point to move. Undo as one edit.",func(): panel.visible = not panel.visible)
	box.add_child(panel)
	panel.hide()
	_text(panel,"From %s through the end point, including all points between. Turn around the first point, then translate." % first.name,true)
	var end := OptionButton.new()
	end.fit_to_longest_item = false
	for i in range(start,points.size()): end.add_item("%d · %s" % [i+1,points[i].name])
	end.select(points.find(selected_points[-1])-start if selected_points.size()>1 else end.item_count-1)
	_field(panel,"Through","Inclusive, in road order.",end)
	var fields := []
	for title in ["Move X","Move Y","Move Z","Turn Y"]:
		var spin := SpinBox.new()
		var turn: bool = title == "Turn Y"
		spin.max_value = 180 if turn else 50000
		spin.min_value = -spin.max_value
		spin.step = 0.1
		spin.suffix = "°" if turn else "m"
		_field(panel,title,"Relative to current position.",spin)
		fields.append(spin)
	var extras := EditorInterface.get_selection().get_selected_nodes().filter(func(n): return not n is TrackPoint)
	var carry := CheckBox.new()
	carry.text = "Include %d selected scenery / markers" % extras.size()
	carry.visible = not extras.is_empty()
	panel.add_child(carry)
	_text(panel,"Ctrl-select scenery roots in the scene tree with the road point before opening. Rebuild scatter crossing the edit.",true)
	_button(panel,"Apply section move","Offsets apply once per click.",func():
		if points != TrackEdit.points_of(track):
			tell("Road order changed. Select the section again.",CAUTION)
			return
		var delta := Vector3(fields[0].value,fields[1].value,fields[2].value)
		if commit(TrackEdit.move_section(track,first,points[start+end.selected],delta,fields[3].value,extras if carry.button_pressed else [])):
			for field in fields: field.value = 0)


func _show_points(box: VBoxContainer) -> void:
	var one := selected_points[0]
	var single := selected_points.size() == 1
	var parent := box
	if single:
		var row := HBoxContainer.new()
		box.add_child(row)
		for entry: Array in [["Previous", -1], ["Next", 1]]:
			_button(row, entry[0], "Select the %s along the road." % String(entry[0]).to_lower(), step_selection.bind(entry[1])).size_flags_horizontal = SIZE_EXPAND_FILL
		var start := _button(row,"From here","Drive from this point. Adjust entry speed in Test.",drive_from_selected)
		start.icon = get_theme_icon("Play","EditorIcons")
		var coordinates := _group(box,"Position")
		for axis: Array in [["Height", "y", "Height above the track's zero level."], ["Position X", "x", "Sideways position in the world."], ["Position Z", "z", "Position in the world; negative is forward from the first point of a new track."]]:
			var key: String = axis[1]
			_number(coordinates, axis[0], axis[2], -20000, 20000, 0.5, "m",
				func() -> float: return one.position[key],
				func(value: float) -> void:
					var moved := one.position
					moved[key] = value
					_set_property([one], "position", moved, "Move road point"))
	else:
		_text(box, "Changes here apply to all %d points." % selected_points.size(), true)
	_point_number(box, "Road width", "Width of the road at this point. You can also drag the road's edges in the 3D view.", "road_width", 2, TrackPoint.MAX_WIDTH, 1, "m")
	_point_number(box, "Bank", "Sideways tilt. Positive lowers the right edge, which helps right turns; negative helps left turns.", "bank_deg", -85, 85, 1, "°")
	_point_number(box, "Left wall height", "On the left when driving forward. 0 is an open edge you can fall off.", "left_wall", 0, 100, 0.5, "m")
	_point_number(box, "Right wall height", "On the right when driving forward. 0 is an open edge you can fall off.", "right_wall", 0, 100, 0.5, "m")
	if track.geometry_version == 1: return
	_choice(box, "Slope", "Automatic follows the heights of the points around it. By hand fixes the slope at this point.", ["Automatic", "Set by hand"],
		func() -> int: return int(one.custom_grade),
		func(i: int) -> void: _set_property(selected_points, "custom_grade", i == 1, "Change slope"))
	var slope := _point_number(box, "Slope amount", "Metres climbed for every 100 m of road. Negative goes downhill.", "grade_percent", -200, 200, 1, "%")
	_show_when(slope, func() -> bool: return one.custom_grade)
	if single:
		_show_stretch(_group(parent,"Curve & open ground",false),one)
	_section_tools(_group(parent,"Insert or move points"),one)
	if single:
		_race_tools(_group(parent,"Checkpoint & race cue"),one)
		var scatter := _group(parent,"Scatter layers")
		_layers(scatter,one)
		_scatter_panel(scatter,one)
	box = _group(parent,"Surface & color")
	var looks := _road_surfaces()
	_choice(box, "Surface", "Look of the road from here to the next point. Select several points to cover a longer stretch. Looks only: grip and ghosts don't change.", ["Same as track"] + looks.map(_surface_name),
		func() -> int: return looks.find(one.road_surface) + 1,
		func(i: int) -> void: _set_property(selected_points, "road_surface", looks[i - 1] if i > 0 else null, "Change road surface"))
	_color(box, "Color", "Color of the road from here to the next point, plates, frame and underside together. Needs a surface. Reset goes back to the track's color.",
		func() -> Color: return _shown_color(one),
		func(c: Color) -> void: _set_property(selected_points, "road_color", c, "Change road color"))
	_choice(box, "Whole track", "Look of every stretch set to Same as track.", ["Standard road"] + looks.map(_surface_name),
		func() -> int: return looks.find(track.road_surface) + 1,
		func(i: int) -> void: _set_property([track], "road_surface", looks[i - 1] if i > 0 else null, "Change track surface"))
	_color(box, "Track color", "Color of every stretch that hasn't got its own. Reset goes back to the surface's own color.",
		func() -> Color: return _shown_color(null),
		func(c: Color) -> void: _set_property([track], "road_color", c, "Change track color"))
	_track_number(box, "Thickness", "Depth of the slab under the whole track. 0 is a thin sheet you can't see from below. Looks only: machines collide with the top alone.", "road_thickness", 0, 10, 0.1, "m")
	box = _group(parent,"Apply to all or delete")
	if single: _button(box, "Copy to every point", "Gives every road point this one's width, bank and wall heights.", copy_cross_section)
	_button(box, "Delete point" if single else "Delete %d points" % selected_points.size(), "The road joins up across the gap.", delete_selected)


## Materials in materials/surfaces/ made for roads. Copy one there under a new name to add a look.
func _road_surfaces() -> Array:
	var folder := "res://materials/surfaces/"
	var found := []
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() != "tres": continue
		var look := load(folder + file) as ShaderMaterial
		if look != null and look.shader != null and look.shader.resource_path.get_file().begins_with("track_"): found.append(look)
	return found


## The color a stretch ends up with, or the whole track without a point.
func _shown_color(point: TrackPoint) -> Color:
	if point != null and point.road_color.a > 0.0: return point.road_color
	if track.road_color.a > 0.0: return track.road_color
	var look := point.road_surface if point != null and point.road_surface != null else track.road_surface
	if look == null: return Color(0.5, 0.5, 0.5)
	var own: Variant = look.get_shader_parameter("plate")
	if own == null: own = RenderingServer.shader_get_parameter_default(look.shader.get_rid(), "plate")
	return own if own is Color else Color(0.71, 0.74, 0.68)


func _color(parent: Control, title: String, help: String, read: Callable, write: Callable) -> void:
	var row := HBoxContainer.new()
	var button := ColorPickerButton.new()
	button.edit_alpha = false
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.color_changed.connect(func(c: Color) -> void: write.call(Color(c, 1.0)))
	row.add_child(button)
	_button(row, "Reset", "Stop using a picked color here.", func() -> void:
		write.call(Color(0, 0, 0, 0))
		_sync_fields())
	_field(parent, title, help, row)
	_bind(button, read)


func _surface_name(look: ShaderMaterial) -> String:
	return look.resource_name if not look.resource_name.is_empty() else look.resource_path.get_file().get_basename().capitalize()


# Keep layer links separate from the input bindings. Undo can restore a layer
# without changing selection, and must not clear an in-progress recipe.
var _layer_box: VBoxContainer
var _layer_point: TrackPoint
var _layer_ids: Array = []


func _layers(box: VBoxContainer, point: TrackPoint) -> void:
	_layer_point = point
	_layer_box = VBoxContainer.new()
	box.add_child(_layer_box)
	_layer_ids = []
	_sync_layers()


func _sync_layers() -> void:
	if not is_instance_valid(track) or not is_instance_valid(_layer_box) or not _layer_box.is_inside_tree(): return
	var points := TrackEdit.points_of(track)
	var selected := points.find(_layer_point)
	var layers: Array[Node3D] = []
	for node in track.get_children():
		if not node.has_method("build_scatter"): continue
		var opts: Dictionary = node.recipe
		var start := points.find(track.get_node_or_null(NodePath(opts.point)))
		if selected>=0:
			if start<0: continue
			var delta := selected-start
			if track.closed_circuit: delta=posmod(delta,points.size())
			if delta<0 or delta>=opts.segments: continue
		layers.append(node)
	var ids := layers.map(func(n: Node): return n.get_instance_id())
	if ids==_layer_ids: return
	_layer_ids=ids
	for child in _layer_box.get_children():
		_layer_box.remove_child(child)
		child.queue_free()
	if layers.is_empty(): return
	_text(_layer_box,"Scatter layers (%d)" % layers.size())
	for layer in layers:
		var opts: Dictionary = layer.recipe
		var profile := int(opts.get("profile",0))
		var label := "%s · %s" % [String(opts.path).get_file(),Scatter.RULES[opts.rule]]
		if profile:
			label = "%s · %s · %.2f m" % [Scatter.PROFILES[profile],Scatter.RULES[opts.edge],opts.height]
		_text(_layer_box,"%s — %s" % [layer.name,label],true)
		var row := HBoxContainer.new()
		_layer_box.add_child(row)
		_button(row,"Edit layer","Select this layer and change its recipe.",pick.bind(layer))
		_button(row,"Delete layer","Remove only this layer. Undo restores it.",_delete_node.bind(layer))
	if layers.size() > 1:
		_button(_layer_box,"Rebuild listed layers","Regenerate these layers from current geometry and source folders. Undo together.",_rebuild_layers.bind(layers))


func _rebuild_layers(layers: Array[Node3D]) -> void:
	# Stage replacements in original sibling order. If one recipe fails, leave
	# the authored group intact rather than committing a partial rebuild.
	track.refresh()
	var batch := TrackEdit.Change.new("Rebuild scatter layers")
	var shortfalls := 0
	for layer in layers:
		var opts: Dictionary = Scatter.DEFAULTS.duplicate()
		opts.merge(layer.recipe,true)
		var source := track.get_node_or_null(NodePath(opts.point)) as TrackPoint
		var edit := Scatter.generate(track,source,opts,layer) if source else TrackEdit.fail("Missing source point " + str(opts.point))
		if not edit.problem.is_empty():
			for pending in batch.added: pending.free()
			tell("No layers changed. %s — %s" % [layer.name,edit.problem],CAUTION)
			return
		var replacement := edit.added[0] as Scatter.Layer
		if replacement.placements.size() < replacement.recipe.get("target",0): shortfalls += 1
		batch.removed.append(layer)
		batch.add(replacement,layer.get_index())
	if commit(batch):
		_sync_layers()
		var msg := "Rebuilt %d layers." % layers.size()
		if shortfalls: msg += " %d below target density." % shortfalls
		tell(msg,CAUTION if shortfalls else GOOD)


func _scatter_panel(box: VBoxContainer, point: TrackPoint, old: Node3D = null) -> void:
	var opts: Dictionary = Scatter.DEFAULTS.duplicate()
	if old != null: opts.merge(old.get("recipe"),true)
	var panel := VBoxContainer.new()
	if old == null:
		_button(box,"Add scatter","Dress the stretch leaving this point.",func() -> void: panel.visible = not panel.visible)
	else:
		_text(box,"%d pieces from %s. Rebuild after editing the road." % [old.get("placements").size(),opts.point])
		_button(box,"Remove scatter","Remove the whole layer.",_delete_node.bind(old))
		if point == null:
			_text(box,"Source point missing. This layer keeps its saved positions.")
			panel.free()
			return
		_button(box,"Back to road point","See all layers on this stretch.",pick.bind(point))
	box.add_child(panel)
	panel.visible = old != null
	_choice(panel,"Source","Build a profile or place imported meshes.",Scatter.PROFILES,func(): return opts.profile,func(i): opts.profile=i)
	var built := func() -> bool: return opts.profile!=0
	var assets := VBoxContainer.new()
	panel.add_child(assets)
	_show_when(assets,func(): return not built.call())
	var profile := VBoxContainer.new()
	panel.add_child(profile)
	_show_when(profile,built)
	_choice(profile,"Side","",Scatter.RULES.slice(0,3),func(): return opts.edge,func(i): opts.edge=i)
	var direction := _choice(profile,"Point to","Manual direction relative to travel.",["Left","Right"],func(): return opts.arrow,func(i): opts.arrow=i)
	_show_when(direction,func(): return opts.profile==3)
	for spec in [["interval","Sign spacing",4,200],["height","Profile height",0.2,30],["thickness","Thickness",0.1,5],["outset","Outward offset",-20,20],["pitch","Post interval",1,30]]:
		var key: String = spec[0]
		var field := _number(profile,spec[1],"",spec[2],spec[3],0.05,"m",func(): return opts[key],func(v): opts[key]=v)
		if key=="interval": _show_when(field,func(): return opts.profile==3)
		if key=="pitch": _show_when(field,func(): return opts.profile==2)
	_text(profile,"Visual profile follows the road. Use road wall heights for collision. Original uses structural steel.",true)
	var path := LineEdit.new()
	path.text = opts.path
	path.placeholder_text = "res:// folder or mesh"
	path.text_changed.connect(func(value: String) -> void: opts.path = value.strip_edges())
	assets.add_child(path)
	var row := HBoxContainer.new()
	assets.add_child(row)
	for folder: bool in [false,true]:
		_button(row,"Kit folder" if folder else "Mesh","Choose a project asset.",func() -> void:
			var dialog := EditorFileDialog.new()
			dialog.access = EditorFileDialog.ACCESS_RESOURCES
			dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR if folder else EditorFileDialog.FILE_MODE_OPEN_FILE
			if not folder: dialog.filters = PackedStringArray(["*.obj,*.mesh,*.res,*.tres ; Mesh"])
			assets.add_child(dialog)
			dialog.current_dir = opts.path if DirAccess.dir_exists_absolute(opts.path) else String(opts.path).get_base_dir()
			var choose := func(value: String) -> void:
				opts.path = value
				path.text = value
			dialog.file_selected.connect(choose)
			dialog.dir_selected.connect(choose)
			dialog.visibility_changed.connect(func() -> void:
				if not dialog.visible: dialog.queue_free())
			dialog.popup_centered_ratio(0.6))
	var pattern := LineEdit.new()
	pattern.placeholder_text = "Folder filter, e.g. post,box"
	pattern.tooltip_text = "Include names containing any comma-separated term. Blank includes the entire kit."
	pattern.text = opts.filter
	pattern.text_changed.connect(func(value: String) -> void: opts.filter = value.strip_edges())
	assets.add_child(pattern)
	_choice(assets,"Placement","Edge offsets use positive right.",Scatter.RULES,func(): return opts.rule,func(i): opts.rule=i)
	var finish_field := _choice(panel,"Finish","Override the mesh material.",Scatter.FINISHES,func(): return opts.finish,func(i): opts.finish=i)
	_show_when(finish_field,func(): return opts.profile!=3)
	_choice(assets,"Collision","Box obstacles for solid props only.",["Decoration","Box obstacle"],func(): return int(opts.solid),func(i): opts.solid=i==1)
	var joined := func() -> bool: return opts.rule>=5
	var surface := _choice(assets,"Surface","Open ground samples static world collision within 3 m above to 15 m below the guide.",Scatter.SURFACES,func(): return opts.surface,func(i): opts.surface=i)
	_show_when(surface,func(): return not joined.call())
	var yaw := _choice(assets,"Turn","Rotate around road normal.",["0°","90°","180°","270°"],func(): return opts.yaw,func(i): opts.yaw=i)
	_show_when(yaw,func(): return not joined.call())
	var flip := _choice(assets,"Facing","Reverse wall facing.",["Default","Reverse"],func(): return int(opts.get("reverse",false)),func(i): opts.reverse=i==1)
	_show_when(flip,joined)
	_show_when(_text(assets,"Joined runs fit one mesh end to end along its longest horizontal axis. Choose Decoration.",true),joined)
	for spec in [["segments","Stretches",1,32,1,""],["spacing","Spacing",1,200,1,"m"],["density","Density",1,100,1,"%"],["seed","Seed",0,9999,1,""],["scale","Scale",0.1,20,0.1,"×"],["offset","Right offset",-100,100,0.25,"m"],["lift","Vertical offset",-50,50,0.25,"m"]]:
		var key: String = spec[0]
		var field := _number(panel if key in ["segments","lift"] else assets,spec[1],"",spec[2],spec[3],spec[4],spec[5],func(): return opts[key],func(v): opts[key]=int(v) if key in ["segments","seed"] else v)
		if key in ["spacing","density","seed"]: _show_when(field,func(): return not joined.call())
		if key=="offset": _show_when(field,func(): return opts.rule!=4)
	_show_when(_text(panel,"Built roads only. Skips gaps and open ground.",true),func(): return built.call() or joined.call())
	_show_when(_text(assets,"Open ground needs static collision under the guide. Skips gaps and unsupported corners. Rebuild after moving the floor.",true),func(): return not joined.call() and opts.surface!=0)
	_show_when(_text(assets,"Inspect box obstacles before racing.",true),func(): return opts.solid)
	_button(panel,"Rebuild scatter" if old else "Generate scatter","Undo as one edit.",func() -> void:
		var change := Scatter.generate(track,point,opts,old)
		if commit(change):
			var layer := change.added[0] as Scatter.Layer
			var n := layer.placements.size()
			var target := int(layer.recipe.get("target",n))
			if n<target: tell("Placed %d of %d. Other sites failed road or clearance checks." % [n,target],CAUTION)
			else: tell("Generated %d %s." % [n,"runs" if opts.profile else "pieces"],GOOD))


## Copy both files. Saving an independent scene also separates its embedded timeline.
func _copy_moment(source: RaceMoment, stem: String) -> RaceMoment:
	var path := stem
	var i := 1
	while FileAccess.file_exists(path+".tscn") or FileAccess.file_exists(path+".tres"):
		i += 1
		path = stem + "_" + str(i)
	var bundle := PackedScene.new()
	var root := source.cinematic.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	var result := bundle.pack(root)
	root.free()
	if result != OK or ResourceSaver.save(bundle,path+".tscn") != OK: return null
	var copy := source.duplicate() as RaceMoment
	copy.cinematic = load(path+".tscn")
	if not copy.cinematic or ResourceSaver.save(copy,path+".tres") != OK:
		DirAccess.remove_absolute(path+".tscn")
		return null
	EditorInterface.get_resource_filesystem().scan()
	return load(path+".tres")

func _moment_tools(box: VBoxContainer, point: TrackPoint = null) -> void:
	var opening := point == null
	var field := "opening_moment" if opening else "moment"
	var target := func() -> Node: return track if opening else point
	var picker := EditorResourcePicker.new()
	picker.base_type = "RaceMoment"
	picker.resource_changed.connect(func(value: Resource) -> void:
		if not _syncing: _set_property([target.call()],field,value,"Assign moment"))
	picker.resource_selected.connect(func(value: Resource, _inspect: bool) -> void: EditorInterface.edit_resource(value))
	_field(box,"Opening moment" if opening else "Moment","Optional. Drop a RaceMoment .tres here. Click the resource for settings.",picker)
	_bind(picker,func() -> Variant: return target.call().get(field))
	var row := HBoxContainer.new()
	box.add_child(row)
	var current := func() -> RaceMoment:
		var value: RaceMoment = target.call().get(field)
		if value: return value
		if opening: return load("res://cinematics/flyby.tres")
		if point.race_cue == 1: return load("res://cinematics/interloper.tres")
		return null
	_button(row,"Copy","Create and assign a separate scene and resource under res://cinematics/.",func() -> void:
		var source: RaceMoment = current.call()
		if not source or not source.cinematic:
			source = load("res://cinematics/flyby.tres")
		var suffix := "opening" if opening else str(point.name)
		var base := track.scene_file_path.get_file().get_basename().replace(" ","_")
		var copy := _copy_moment(source,"res://cinematics/"+base+"_"+suffix)
		if copy:
			_set_property([target.call()],field,copy,"Copy moment")
			tell("Assigned "+copy.resource_path+". Save the track. Undo keeps the files.",GOOD)
		else: tell("Could not save the cinematic copy.",BAD))
	_button(row,"Edit scene","Open the timeline. An empty slot opens the shared example.",func() -> void:
		var value: RaceMoment = current.call()
		if not value or not value.cinematic or value.cinematic.resource_path.is_empty():
			tell("Assign a moment with a saved cinematic scene.",CAUTION)
			return
		track.refresh()
		if not moment_view.capture(track,point,value.cinematic.resource_path):
			tell("The backdrop needs a valid V2 course.",CAUTION)
			return
		EditorInterface.open_scene_from_path(value.cinematic.resource_path))
	_button(row,"Preview opening" if opening else "Preview moment","Save and run at this shot. An empty opening previews the sample flyby.",func() -> void:
		if not current.call():
			tell("Assign a moment first.",CAUTION)
			return
		if not _save_for_driving(): return
		if opening:
			if track.geometry.is_test_road():
				tell("Opening shots need a full race grid.",CAUTION)
				return
			_launch({"section":false,"rivals":_with_rivals.button_pressed,"preview":"@opening"})
		else:
			_drive_point(point,true))
	if not opening:
		_show_when(row,func(): return point.race_cue != 2)
		_show_when(picker,func(): return point.race_cue != 2)

## The road between this point and the next.
func _race_tools(box: VBoxContainer, point: TrackPoint) -> void:
	_button(box,"Add checkpoint here","Pin a checkpoint to this position on the guide.",func() -> void:
		var sample := track.geometry.sample_at_point(TrackEdit.points_of(track).find(point))
		if sample < 0: return
		commit(TrackEdit.place_item(track,TrackEdit.Item.CHECKPOINT,track.geometry.distances[sample],0.0,1.0)))
	if not track.closed_circuit:
		_choice(box,"Race cue","Place Ram at the intended intercept between Interloper enters and Escape. The first Ram overrides automatic vehicle timing for this pursuit.",TrackPoint.CUE_NAMES,
			func() -> int: return point.race_cue,
			func(i: int) -> void: _set_property([point],"race_cue",i,"Set race cue"))
	if track.geometry_version == 2:
		var tools := VBoxContainer.new()
		box.add_child(tools)
		_moment_tools(tools,point)
		_show_when(tools,func(): return point.race_cue < 2)
		var pattern := EditorResourcePicker.new()
		pattern.base_type = "AssaultPattern"
		pattern.resource_changed.connect(func(value: Resource):
			if not _syncing: _set_property([point],"assault",value,"Set ram lead-in"))
		pattern.resource_selected.connect(func(value: Resource,_inspect: bool): EditorInterface.edit_resource(value))
		var field := _field(box,"Lead-in","Empty inherits the entry pattern. Set missile count or burst length to zero to omit that weapon.",pattern)
		_bind(pattern,func(): return point.assault)
		_show_when(field,func(): return point.race_cue == 3)


func _show_stretch(box: VBoxContainer, point: TrackPoint) -> void:
	var points := TrackEdit.points_of(track)
	if not track.closed_circuit and point == points[-1]:
		_text(box, "This is the end of the road. Open Build to continue it.", true)
		return
	_text(box, "Road to the next point")
	_choice(box, "Shape", "How the road gets to the next point.", TrackPoint.SHAPE_NAMES,
		func() -> int: return point.segment_mode,
		func(i: int) -> void: commit(TrackEdit.set_shape(track, point, i)))
	var is_open := func() -> bool: return point.is_open()
	var no_road := CheckBox.new()
	no_road.text = "Open ground (no road)"
	no_road.tooltip_text = "Leaves the road out from here to the next point. The lane stays as a guide for progress, gates and rivals. You place what machines drive on."
	no_road.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			_set_property([point], "open_ground", on, "Open ground" if on else "Road again")
			_sync_fields())
	box.add_child(no_road)
	_bind(no_road, func() -> Variant: return point.open_ground)
	_show_when(no_road, func() -> bool: return point.segment_mode != TrackPoint.SHAPE_GAP)
	_show_when(_open_readout(box, point), is_open)
	_show_when(_button(box, "Set lane on the floor", "Moves the lane points in this open ground up or down onto whatever is under them. Points where road begins or ends stay put.", func() -> void: commit(TrackEdit.set_on_floor(track, _open_run(point)))), is_open)
	var is_arc := func() -> bool: return point.segment_mode == TrackPoint.SHAPE_ARC
	var next := func() -> TrackPoint:
		var now := TrackEdit.points_of(track)
		return now[(now.find(point) + 1) % now.size()]
	var set_arc := func(radius: float, angle: float) -> void: commit(TrackEdit.set_arc(track, point, radius, angle, carry_rest), true)
	_show_when(_choice(box, "Turns", "Direction of the arc when driving forward.", ["Left", "Right"],
		func() -> int: return 0 if point.arc_angle_deg >= 0.0 else 1,
		func(i: int) -> void: set_arc.call(TrackEdit.arc_radius(point, next.call()), absf(point.arc_angle_deg) * (1.0 if i == 0 else -1.0))), is_arc)
	_show_when(_number(box, "Turn angle", "How far the road turns. Moves the next point.", 1, 270, 1, "°",
		func() -> float: return absf(point.arc_angle_deg),
		func(value: float) -> void: set_arc.call(TrackEdit.arc_radius(point, next.call()), value * (1.0 if point.arc_angle_deg >= 0.0 else -1.0))), is_arc)
	_show_when(_number(box, "Turn radius", "Smaller is tighter. Moves the next point.", 2, 5000, 1, "m",
		func() -> float: return TrackEdit.arc_radius(point, next.call()),
		func(value: float) -> void: set_arc.call(value, point.arc_angle_deg)), is_arc)
	if not track.closed_circuit:
		var carry := CheckBox.new()
		carry.text = "Move the rest of the road too"
		carry.tooltip_text = "On: everything after this turn keeps its shape and moves with it. Off: only the next point moves."
		carry.button_pressed = carry_rest
		carry.toggled.connect(func(on: bool) -> void: carry_rest = on)
		box.add_child(carry)
		_show_when(carry, func() -> bool: return point.segment_mode in [TrackPoint.SHAPE_ARC, TrackPoint.SHAPE_GAP])
	var is_handles := func() -> bool: return point.segment_mode == TrackPoint.SHAPE_HANDLES
	_show_when(_text(box, "Drag the handles in the 3D view to shape the curve. This point holds one; the next point holds the other.", true), is_handles)
	_show_when(_button(box, "Line up with the road", "Reset both handles so the curve meets the road smoothly at each end.", func() -> void: commit(TrackEdit.set_shape(track, point, TrackPoint.SHAPE_HANDLES))), is_handles)
	var is_gap := func() -> bool: return point.segment_mode == TrackPoint.SHAPE_GAP
	var gap_width := func() -> float: return TrackPathV2.flat(next.call().position - point.position).length()
	var gap_drop := func() -> float: return point.position.y - next.call().position.y
	_show_when(_number(box, "Gap width", "From the lip to where the road starts again. Moves the next point.", 2, 400, 1, "m", gap_width,
		func(value: float) -> void: commit(TrackEdit.set_gap(track, point, value, gap_drop.call(), carry_rest), true)), is_gap)
	_show_when(_number(box, "Gap drop", "How much lower the landing is than the lip. Moves the next point.", -100, 500, 1, "m", gap_drop,
		func(value: float) -> void: commit(TrackEdit.set_gap(track, point, gap_width.call(), value, carry_rest), true)), is_gap)
	var needs := _text(box, "", true)
	_show_when(needs, func() -> bool:
		if is_gap.call(): needs.text = _describe_gap(point)
		return is_gap.call())
	var stretch_title := _text(box, "Add to this stretch")
	_show_when(stretch_title, func() -> bool: return not is_gap.call())
	var grid := GridContainer.new()
	grid.columns = 4
	box.add_child(grid)
	_show_when(grid, func() -> bool: return not is_gap.call())
	_button(grid, "Point", "Add a point halfway. The road keeps its shape.", func() -> void: commit(TrackEdit.split(track, point))).size_flags_horizontal = SIZE_EXPAND_FILL
	var help := ["One long bend out and back. Uses Sideways.", "Swings one way, then the other. Uses Sideways.", "A hump in the middle. Uses Crest height."]
	for i in 3:
		_button(grid, ["Sweeper", "Chicane", "Crest"][i], help[i], func() -> void: commit(TrackEdit.reshape(track, point, i, bend_sideways, crest_height))).size_flags_horizontal = SIZE_EXPAND_FILL
	_show_when(_number(box, "Sideways", "How far Sweeper and Chicane swing. Positive goes right first.", -300, 300, 1, "m", func() -> float: return bend_sideways, func(value: float) -> void: bend_sideways = value), func() -> bool: return not is_gap.call())
	_show_when(_number(box, "Crest height", "How high Crest rises. Negative makes a dip.", -300, 300, 1, "m", func() -> float: return crest_height, func(value: float) -> void: crest_height = value), func() -> bool: return not is_gap.call())


## Live report on what is under this open stretch. Reads it again when the lane or scenery moves.
func _open_readout(box: VBoxContainer, point: TrackPoint) -> Label:
	var label := _text(box, "")
	var known := [0]
	_bindings.append({"control": label, "scope": _binding_scope, "text": func() -> String:
		if not point.is_open(): return ""
		var now := hash([track.scenery_signature(), track.geometry.get_instance_id()])
		if now != known[0]:
			known[0] = now
			var ground := track.read_floor()
			track.show_floor(ground)
			var sample := track.geometry.sample_at_point(TrackEdit.points_of(track).find(point))
			label.set_meta("said", TrackEdit.describe_open(ground, track.geometry.distances[sample] + 1.0) if ground != null and sample >= 0 else "")
		return label.get_meta("said", "")})
	_sync_field(_bindings[-1])
	return label


## Every lane point of the open ground a point belongs to, however many stretches it has.
func _open_run(point: TrackPoint) -> Array[TrackPoint]:
	var points := TrackEdit.points_of(track)
	var i := points.find(point)
	var run: Array[TrackPoint] = []
	var first := i
	while (first > 0 or track.closed_circuit) and points[posmod(first - 1, points.size())].is_open() and i - first < points.size() - 1: first -= 1
	for k in range(first, first + points.size()):
		var at := points[posmod(k, points.size())]
		if not at.is_open() or (k >= points.size() and not track.closed_circuit): break
		run.append(at)
	return run


func _describe_gap(point: TrackPoint) -> String:
	var index := TrackEdit.points_of(track).find(point)
	for gap in track.geometry.gaps:
		if gap.point != index: continue
		if not gap.has("speed") or not is_finite(gap.speed): return "Can't be cleared at any speed. Lower the landing, or raise Slope amount to make a ramp."
		return "Needs %d km/h at the lip. The slowest frame tops out at %d. In the 3D view, orange just makes it and white is flat out. Slope amount sets the ramp." % [roundi(gap.speed * 3.6), roundi(TrackGeometry.JUMP_TOP_SPEED * 3.6)]
	return ""


func _show_blocker(box: VBoxContainer, blocker: TrackBlocker) -> void:
	_choice(box, "Shape", "", ["Box", "Cylinder"], func() -> int: return blocker.shape, func(i: int) -> void: _set_property([blocker], "shape", i, "Change obstacle shape"))
	for axis: Array in [["Width", "x"], ["Height", "y"], ["Depth", "z"]]:
		var key: String = axis[1]
		_number(box, axis[0], "", 1, 80, 0.5, "m", func() -> float: return blocker.size[key], func(value: float) -> void:
			var changed := blocker.size
			changed[key] = value
			_set_property([blocker], "size", changed, "Resize obstacle"))
	_number(box, "Turned", "Rotation seen from above.", -180, 180, 5, "°", func() -> float: return blocker.rotation_degrees.y, func(value: float) -> void: _set_property([blocker], "rotation_degrees", Vector3(0, value, 0), "Turn obstacle"))
	_button(box, "Set down on the road", "Move it straight onto the nearest road surface.", _set_down.bind(blocker))
	_button(box, "Delete obstacle", "", _delete_node.bind(blocker))


func _add_reset_volume() -> void:
	var zone := TrackResetVolume.new()
	zone.name="ResetVolume"
	var points := TrackEdit.points_of(track)
	if not selected_points.is_empty(): zone.position=selected_points[0].position
	elif not points.is_empty(): zone.position=points[0].position
	zone.position.y-=20.0
	var edit := TrackEdit.Change.new("Add reset volume")
	edit.set_value(track,"world_boundaries",true)
	edit.add(zone)
	edit.select=[zone]
	commit(edit)

func _show_reset_volume(box: VBoxContainer,zone: TrackResetVolume) -> void:
	_text(box,"Crossing this invisible box resets a racer. Move or rotate with the 3D gizmo.",true)
	for axis: String in ["x","y","z"]:
		_number(box,"Size "+axis.to_upper(),"Box dimensions in local metres.",1,20000,1,"m",func() -> float: return zone.size[axis],func(value: float) -> void:
			var size := zone.size
			size[axis]=value
			_set_property([zone],"size",size,"Resize reset volume"))
	_button(box,"Delete reset volume","",_delete_node.bind(zone))

func _show_gate(box: VBoxContainer, gate: TrackMarker) -> void:
	_choice(box, "Gate type", "What this line across the road does.", ["Start line", "Checkpoint", "Test section start", "Test section end", "Finish line (A to B)"], func() -> int: return gate.kind, func(i: int) -> void: _set_property([gate], "kind", i, "Change gate type"))
	var world := func() -> bool: return gate.kind==1 and track.world_boundaries
	var custom := func() -> bool: return world.call() and gate.custom_gate
	_show_when(_text(box, "Gates snap to the nearest point on the road.", true),func() -> bool: return not custom.call())
	_show_when(_choice(box,"Opening","World checkpoints keep their order along the guide.",["Snap to guide","Use marker position"],
		func() -> int: return int(gate.custom_gate),
		func(i: int) -> void: _set_property([gate],"custom_gate",i==1,"Change checkpoint opening")),world)
	_show_when(_text(box,"Move the marker to the base of the opening. Blue shows the crossing limits. The nearest guide point sets order and heading. Enable Hybrid checkpoints to retain automatic spacing.",true),custom)
	for spec in [["Width","gate_width",1,2000,"m"],["Above","gate_above",1,1000,"m"],["Below","gate_below",0,1000,"m"],["Yaw from guide","gate_yaw",-89,89,"°"],["Restart side","restart_side",-500,500,"m"]]:
		var property: String = spec[1]
		_show_when(_number(box,spec[0],"",spec[2],spec[3],1,spec[4],
			func() -> float: return gate.get(property),
			func(value: float) -> void: _set_property([gate],property,value,"Adjust checkpoint")),custom)
	_show_when(_text(box,"Open ground only. Restart side measures from the guide, positive right. Orange marks the preferred fallback. Select an open point to check the scanned floor.",true),custom)
	_button(box, "Set down on the road", "Move the marker onto the road centre line.", _set_down.bind(gate))
	_button(box, "Delete gate", "", _delete_node.bind(gate))


func _show_kit_piece(box: VBoxContainer, piece: KitPiece) -> void:
	var solid := CheckBox.new()
	solid.text = "Rivals steer round it"
	solid.tooltip_text = "Turn on for anything solid in the driving line, off for tunnels, bridges and things beside the road."
	solid.toggled.connect(func(on: bool) -> void: if not _syncing: _set_property([piece], "obstacle", on, "Change kit piece"))
	box.add_child(solid)
	_bind(solid, func() -> Variant: return piece.obstacle)
	_choice(box, "Paint", "", ["Teal", "Red", "Ochre", "Bone"], func() -> int: return piece.hull_paint, func(i: int) -> void: _set_property([piece], "hull_paint", i, "Paint kit piece"))


func _tag_targets(nodes: Array, on: bool) -> void:
	var undo := plugin.get_undo_redo()
	undo.create_action("Set Interloper ram targets",UndoRedo.MERGE_DISABLE,track)
	for node: Node in nodes:
		if node.is_in_group("ram_target") == on: continue
		if on:
			undo.add_do_method(node,"add_to_group","ram_target",true)
			undo.add_undo_method(node,"remove_from_group","ram_target")
		else:
			undo.add_do_method(node,"remove_from_group","ram_target")
			undo.add_undo_method(node,"add_to_group","ram_target",true)
	undo.commit_action()

## Movement of the selected object, or of the object whose Mover is selected.
func _show_movement(box: VBoxContainer, node: Node) -> void:
	var mover := node as Mover if node is Mover else Mover.on(node)
	if mover == null:
		if Mover.problem_with(node) == "":
			_button(box, "Make it move", "Slides or spins this object during the race.", func() -> void: plugin.make_it_move(node))
		return
	if mover.target() == null: return
	if box.get_child_count() > 0: box.add_child(HSeparator.new())
	_choice(box, "Movement", "Slide goes back and forth. Spin turns on the spot.", Mover.MOVEMENT_NAMES,
		func() -> int: return mover.movement, func(i: int) -> void: plugin.set_mover(mover, {"movement": i}, "Change movement"))
	var slides := func() -> bool: return mover.movement == Mover.Movement.SLIDE
	var spins := func() -> bool: return mover.movement == Mover.Movement.SPIN
	var slide_rows: Array[Control] = [
		_button(box, "Across the road", "Sets both ends so it crosses the road here, from edge to edge.", func() -> void: _send_across(mover)),
		_mover_number(box, mover, "Speed", "How fast it slides once it is up to speed.", "speed", 0.5, 100, 0.5, "m/s"),
		_mover_number(box, mover, "Wait at each end", "", "pause", 0, 30, 0.1, "s"),
		_mover_number(box, mover, "Ease in and out", "Time to get up to speed and to slow down. 0 starts and stops dead.", "ease_time", 0, 5, 0.1, "s"),
	]
	for end: Array in [["One end", "from_offset"], ["Other end", "to_offset"]]:
		for along: Array in [["X", "x"], ["height", "y"], ["Z", "z"]]:
			var property: String = end[1]
			var key: String = along[1]
			slide_rows.append(_number(box, "%s, %s" % [end[0], along[0]], "Distance from where the object stands. You can also drag the handles in the 3D view.", -2000, 2000, 0.5, "m",
				func() -> float: return mover.get(property)[key],
				func(value: float) -> void:
					var moved: Vector3 = mover.get(property)
					moved[key] = value
					plugin.set_mover(mover, {property: moved}, "Move end of slide")))
	for row in slide_rows: _show_when(row, slides)
	_show_when(_mover_number(box, mover, "Turning speed", "Negative turns the other way.", "turn_speed", -360, 360, 1, "°/s"), spins)
	_show_when(_choice(box, "Turns", "Which way it turns. The pivot is the object's own origin.", Mover.AXIS_NAMES,
		func() -> int: return mover.axis, func(i: int) -> void: plugin.set_mover(mover, {"axis": i}, "Change turning")), spins)
	_mover_number(box, mover, "Starts at", "Where in its movement it is when the race starts. 0 is one end, 0.5 the other end.", "start_at", 0, 1, 0.05, "")
	var preview := _button(box, "Preview", "Runs a see-through copy here in the editor. Your object stays where it is.", func() -> void: pass)
	preview.toggle_mode = true
	preview.set_pressed_no_signal(mover.previewing())
	preview.toggled.connect(func(on: bool) -> void: if on != mover.previewing(): mover.toggle_preview())
	var facts := _text(box, "")
	var known := [""]
	_bindings.append({"control": facts, "scope": _binding_scope, "text": func() -> String:
		var now := str([mover.settings(), mover.target().global_transform, track.geometry.get_instance_id()])
		if now != known[0]:
			known[0] = now
			facts.set_meta("said", TrackEdit.describe_mover(track.geometry, track, mover))
		return facts.get_meta("said")})
	_sync_field(_bindings[-1])
	var row := HBoxContainer.new()
	box.add_child(row)
	if node != mover: _button(row, "Show handles", "Selects the Mover, so you can drag its ends in the 3D view.", pick.bind(mover)).size_flags_horizontal = SIZE_EXPAND_FILL
	else: _button(row, "Select the object", "Goes back to the object itself.", func() -> void: pick(mover.target())).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(row, "Stop it moving", "Removes the movement and keeps the object.", func() -> void: plugin.stop_moving(mover)).size_flags_horizontal = SIZE_EXPAND_FILL


func _mover_number(parent: Control, mover: Mover, title: String, help: String, property: String, low: float, high: float, step: float, unit: String) -> HBoxContainer:
	return _number(parent, title, help, low, high, step, unit, func() -> float: return mover.get(property), func(value: float) -> void: plugin.set_mover(mover, {property: value}, "Change " + title.to_lower()))


func _send_across(mover: Mover) -> void:
	var ends := TrackEdit.across_road(track.geometry, track, mover)
	if ends.has("problem"): tell(ends.problem, CAUTION)
	else: plugin.set_mover(mover, {"from_offset": ends.from, "to_offset": ends.to}, "Send across the road")


# ------------------------------------------------------------------ actions

## Applies a TrackEdit change as one undo step. `live` merges a drag on a number into one step.
func commit(change: TrackEdit.Change, live := false) -> bool:
	if not change.problem.is_empty():
		tell(change.problem, CAUTION)
		return false
	var undo := plugin.get_undo_redo()
	undo.create_action(change.title, UndoRedo.MERGE_ENDS if live else UndoRedo.MERGE_DISABLE, track)
	for entry in change.values:
		undo.add_do_property(entry[0], entry[1], entry[2])
		undo.add_undo_property(entry[0], entry[1], entry[0].get(entry[1]))
	for node in change.added: undo.add_undo_method(track, "remove_child", node)
	for node in change.removed:
		undo.add_do_method(track, "remove_child", node)
		undo.add_undo_method(track, "add_child", node, true)
		undo.add_undo_method(track, "move_child", node, node.get_index())
		undo.add_undo_method(node, "set_owner", track)
		undo.add_undo_reference(node)
	for i in change.added.size():
		var node := change.added[i]
		undo.add_do_method(track, "add_child", node, true)
		undo.add_do_method(node, "set_owner", track)
		if change.added_at[i] >= 0: undo.add_do_method(track, "move_child", node, change.added_at[i])
		undo.add_do_reference(node)
	var selection := EditorInterface.get_selection()
	for node in change.removed: selection.remove_node(node)
	undo.commit_action()
	track.refresh()
	if not live and not change.select.is_empty():
		selection.clear()
		for node in change.select: selection.add_node(node)
	return true


func _set_property(nodes: Array, property: String, value: Variant, title: String) -> void:
	if not is_instance_valid(track): return
	var change := TrackEdit.Change.new(title)
	for node in nodes: change.set_value(node, property, value)
	commit(change, true)


func pick(node: Node3D, add_to_selection := false) -> void:
	var selection := EditorInterface.get_selection()
	if add_to_selection and selection.get_selected_nodes().has(node):
		selection.remove_node(node)
		return
	if not add_to_selection: selection.clear()
	selection.add_node(node)


func step_selection(direction: int) -> void:
	var points := TrackEdit.points_of(track)
	if points.is_empty() or selected_points.is_empty(): return
	pick(points[posmod(points.find(selected_points[0]) + direction, points.size())])


## Where new road goes: after the selected point, or at the end.
func build_from() -> TrackPoint:
	if selected_points.size() == 1: return selected_points[0]
	var points := TrackEdit.points_of(track)
	return points[-1] if not points.is_empty() else null


func add_piece(piece: int) -> void:
	if not _ready_to_edit(): return
	commit(TrackEdit.add_piece(track, build_from(), piece, piece_size))


func draw_road_to(origin: Vector3, direction: Vector3) -> void:
	if not _ready_to_edit(): return
	var after := build_from()
	var hit: Variant = Plane(Vector3.UP, after.position).intersects_ray(origin, direction)
	# Drawing over things you placed: land on what was clicked, when it is a floor.
	var inside_open := after.is_open() and after != TrackEdit.points_of(track)[-1]
	var open := inside_open or (draw_open and not track.closed_circuit and after == TrackEdit.points_of(track)[-1])
	if open:
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + direction * 20000.0, Game.LAYER_WORLD)
		var clicked := track.get_world_3d().direct_space_state.intersect_ray(ray)
		if not clicked.is_empty() and clicked.normal.y > 0.5:
			commit(TrackEdit.add_point_at(track, after, Vector3(snappedf(clicked.position.x, 0.5), clicked.position.y, snappedf(clicked.position.z, 0.5)), open))
			return
	if hit == null or origin.distance_to(hit) > 20000.0:
		tell("Look down at the ground a little more, then click.", CAUTION)
		return
	commit(TrackEdit.add_point_at(track, after, (hit as Vector3).snappedf(0.5), open))


func place_item_under(origin: Vector3, direction: Vector3) -> void:
	var hit := TrackEdit.road_under_ray(track.geometry, origin, direction)
	if hit.is_empty():
		tell("Click on the road surface.", CAUTION)
		return
	commit(TrackEdit.place_item(track, item_choice.get_selected_id(), hit.s, hit.sideways, item_width))


func use_tool(next: Tool) -> void:
	tool = next
	_draw_button.set_pressed_no_signal(tool == Tool.DRAW_ROAD)
	_place_button.set_pressed_no_signal(tool == Tool.PLACE_ITEM)
	plugin.update_overlays()


func item_name() -> String:
	return item_choice.get_item_text(item_choice.selected).to_lower()


func delete_selected() -> void:
	commit(TrackEdit.delete_points(track, selected_points))


func _delete_node(node: Node3D) -> void:
	var change := TrackEdit.Change.new("Delete " + node.name)
	change.removed.append(node)
	commit(change)


func _set_down(node: Node3D) -> void:
	var g := track.geometry
	if g == null or g.right.size() != g.n or g.n == 0: return
	var i := g.idx(g.nearest(node.position))
	var sideways := 0.0 if node is TrackMarker else clampf((node.position - g.pos[i]).dot(g.right[i]), -g.widths[i] * 0.5, g.widths[i] * 0.5)
	_set_property([node], "position", g.pos[i] + g.right[i] * sideways, "Set down on road")


func copy_cross_section() -> void:
	var change := TrackEdit.Change.new("Copy width, bank and walls")
	for point in TrackEdit.points_of(track):
		for property in ["road_width", "bank_deg", "left_wall", "right_wall"]: change.set_value(point, property, selected_points[0].get(property))
	commit(change)


func upgrade_track() -> void:
	var change := TrackEdit.Change.new("Upgrade track to V2")
	change.set_value(track, "geometry_version", 2)
	commit(change)
	_on_selection_changed()


func _on_map_point_moved(point: TrackPoint, from: Vector3, to: Vector3) -> void:
	var undo := plugin.get_undo_redo()
	undo.create_action("Move road point", UndoRedo.MERGE_DISABLE, track)
	undo.add_do_property(point, "position", to)
	undo.add_undo_property(point, "position", from)
	undo.commit_action()
	track.refresh()


func _ready_to_edit() -> bool:
	if not is_instance_valid(track): return false
	if track.geometry_version == 1:
		tell("Upgrade this track first. The button is at the top of the dock.", CAUTION)
		return false
	return true


# ------------------------------------------------------------------ files

func _fill_open_menu() -> void:
	var popup := _open_menu.get_popup()
	popup.clear()
	var id := 0
	for path in TrackCatalog.paths():
		popup.add_item(path.trim_prefix(TrackCatalog.ROOT).get_basename(), id)
		popup.set_item_metadata(id, path)
		id += 1


func _describe_new_type() -> void:
	_new_help.text = "The same road, obstacles and settings under a new name." if new_type.selected == COPY_OPEN_TRACK else TrackEdit.TRACK_TYPE_HELP[new_type.selected]


func create_track() -> void:
	var title := new_name.text.strip_edges()
	var path := TrackCatalog.ROOT + title + ".tscn"
	if title.is_empty() or TrackCatalog.id_for(path).is_empty():
		tell("Give the track a name without any of these: < > : \" \\ | ? *", CAUTION)
		return
	if FileAccess.file_exists(path):
		tell("A track called “%s” already exists. Pick another name." % title, CAUTION)
		return
	var source: TrackLayout
	var display := title.get_file().replace("_", " ").capitalize()
	var packed := PackedScene.new()
	var error := OK
	if new_type.selected == COPY_OPEN_TRACK:
		if not is_instance_valid(track):
			tell("Open the track you want to copy first.", CAUTION)
			return
		var original := track.display_name
		track.display_name = display
		error = packed.pack(track)
		track.display_name = original
	else:
		source = TrackEdit.new_layout(new_type.selected, display)
		error = packed.pack(source)
		source.free()
	if error == OK: error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if error == OK: error = ResourceSaver.save(packed, path)
	if error != OK:
		tell("Could not save the track: %s." % error_string(error), BAD)
		return
	new_name.clear()
	_new_button.button_pressed = false
	_new_panel.hide()
	EditorInterface.get_resource_filesystem().scan()
	EditorInterface.open_scene_from_path(path)
	look_for_track()
	see_whole_track()


# ------------------------------------------------------------------ driving

func drive_track(section: bool) -> void:
	if _save_for_driving(): _launch({"section": section or track.geometry.is_test_road(), "rivals": _with_rivals.button_pressed and not _with_rivals.disabled and not section})


func drive_from_selected() -> void:
	if selected_points.size() != 1:
		tell("Select one road point to start from.", CAUTION)
		return
	if not _save_for_driving(): return
	_drive_point(selected_points[0],false)

func _drive_point(point: TrackPoint, preview: bool) -> void:
	var trial := TrackGeometry.new()
	trial.compile(track)
	var s := trial.distances[trial.sample_at_point(TrackEdit.points_of(track).find(point))]
	if preview and not trial.cutaways.has(s) and not trial.pursuits.any(func(span: Vector2): return is_equal_approx(span.x,s)):
		tell("Assign a standalone moment or pair the entry with Escape.",CAUTION)
		return
	trial.begin_section_at(s, _start_speed.value / 3.6)
	if not trial.section_errors.is_empty():
		tell(trial.section_errors[0], CAUTION)
		return
	var request := {"section": true, "from_s": s, "speed_kmh": 0.0 if preview else _start_speed.value}
	if preview: request.preview = str(point.name)
	_launch(request)


func _save_for_driving() -> bool:
	if not is_instance_valid(track): return false
	track.refresh()
	if not track.geometry.errors.is_empty():
		_review_problems()
		tell("Fix the course problems before driving.", BAD)
		return false
	if TrackCatalog.id_for(track.scene_file_path).is_empty():
		tell("Save this track somewhere under res://courses/ first.", CAUTION)
		return false
	var error := EditorInterface.save_scene()
	if error != OK: tell("Could not save: %s." % error_string(error), BAD)
	return error == OK


## Leaves a one-time request for the game to pick up (see TrackLayout._launch), then runs the scene.
func _launch(request: Dictionary) -> void:
	var section: bool = request.section
	if not request.has("from_s"):
		var issues := track.geometry.session_errors(section, request.rivals)
		if not issues.is_empty():
			tell(_plain(issues[0], track.geometry), CAUTION)
			return
	var config := ConfigFile.new()
	config.set_value("launch", "course", TrackCatalog.id_for(track.scene_file_path))
	for key in request: config.set_value("launch", key, request[key])
	var error := config.save("user://track_lab_launch.cfg")
	if error != OK:
		tell("Could not start the drive: %s." % error_string(error), BAD)
		return
	EditorInterface.play_current_scene()


# ------------------------------------------------------------------ 3D view

func go_to_selected() -> void:
	_send_to_view(_focus_key())


## Selects every point for a moment, centres on them, then zooms until the track fits.
func see_whole_track() -> void:
	if not is_instance_valid(track) or track.geometry == null: return
	var selection := EditorInterface.get_selection()
	var before := selection.get_selected_nodes()
	var points := TrackEdit.points_of(track)
	var centre := Vector3.ZERO
	var reach := 50.0
	selection.clear()
	for point in points:
		selection.add_node(point)
		centre += point.position / points.size()
	for point in points: reach = maxf(reach, point.position.distance_to(centre))
	# The road can swing well outside its points, such as where a loop closes.
	for i in range(0, track.geometry.pos.size(), 20): reach = maxf(reach, track.geometry.pos[i].distance_to(centre))
	await get_tree().process_frame
	_send_to_view(_focus_key())
	await get_tree().create_timer(0.5).timeout
	selection.clear()
	for node in before:
		if is_instance_valid(node): selection.add_node(node)
	var camera := EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	if camera == null: return
	var notches := roundi(log(reach * 2.1 / maxf(0.1, camera.global_position.distance_to(centre))) / log(ZOOM_STEP))
	for i in mini(absi(notches), 200):
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN if notches > 0 else MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		wheel.factor = 1.0
		_send_to_view(wheel)


func _focus_key() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_F
	key.physical_keycode = KEY_F
	key.pressed = true
	return key


## Godot has no public call to move the 3D view, so this hands the view the same input you would.
## If a later version rearranges the view, the two map buttons stop working and nothing else does.
func _send_to_view(event: InputEvent) -> void:
	var container := EditorInterface.get_editor_viewport_3d(0).get_parent()
	if container == null or container.get_parent() == null: return
	for child in container.get_parent().get_children():
		if child is Control and child != container and not child.gui_input.get_connections().is_empty():
			child.gui_input.emit(event)
			return


# ------------------------------------------------------------------ keeping up with the track

func _process(dt: float) -> void:
	if _notice_seconds > 0.0:
		_notice_seconds -= dt
		if _notice_seconds <= 0.0: notice.hide()
	_sync_wait += dt
	if _sync_wait < 0.2: return
	_sync_wait = 0.0
	look_for_track()
	_sync_layers()
	_sync_fields()


func look_for_track() -> void:
	var scene := EditorInterface.get_edited_scene_root()
	var root := scene as TrackLayout
	if root == track and is_instance_valid(root) == _track_area.visible and scene == _scene_root: return
	_scene_root = scene
	_offsets.fill(0)
	_scroll.scroll_vertical = 0
	if is_instance_valid(track) and track.rebuilt.is_connected(_refresh_all): track.rebuilt.disconnect(_refresh_all)
	track = root
	use_tool(Tool.NONE)
	selected_points = []
	_selection_signature = ""
	if is_instance_valid(track):
		track.point_marks_visible = _points_button.button_pressed
		track.rebuilt.connect(_refresh_all)
		if track.geometry == null: track.refresh()
		_on_selection_changed()
	_refresh_all()


func _refresh_all() -> void:
	var has_track := is_instance_valid(track) and track.geometry != null
	for control: Control in [_track_area,drive_button,_tabs,_summary,_points_button]: control.visible = has_track
	_new_panel.visible = _new_button.button_pressed or not has_track
	new_type.set_item_disabled(COPY_OPEN_TRACK, not has_track)
	if not has_track:
		_drive_section_button.hide()
		var root := EditorInterface.get_edited_scene_root()
		if root and root.get_script() == preload("res://cinematics/stage.gd") and not _new_button.button_pressed:
			title_label.text = "Moment preview"
			_new_panel.hide()
		else:
			title_label.text = "Open a track, or create one."
		return
	# A deleted node can still be listed until the selection updates.
	if _selection_gone():
		selected_points = []
		_selection_signature = ""
		_rebuild_selection([])
	var g := track.geometry
	var type := TrackEdit.type_of(track)
	title_label.text = track.display_name
	var lowest := INF
	var highest := -INF
	for p in g.pos:
		lowest = minf(lowest, p.y)
		highest = maxf(highest, p.y)
	var facts := "%s · %s m" % [TrackEdit.TRACK_TYPE_NAMES[type], String.num(roundf(g.length), 0)]
	if g.n > 0 and highest - lowest >= 1.0: facts += " · %.0f m of height" % (highest - lowest)
	var ready := "Ready to race, solo or with rivals"
	status_label.modulate = GOOD
	if not g.errors.is_empty():
		ready = "Can't be driven yet: %d problem%s to fix" % [g.errors.size(), "" if g.errors.size() == 1 else "s"]
		status_label.modulate = BAD
	elif type == TrackEdit.TrackType.TEST_ROAD: ready = "Ready to drive" if g.section_errors.is_empty() else "Test section needs fixing"
	elif not g.solo_errors.is_empty():
		ready = "Can't be raced yet. See Problems"
		status_label.modulate = CAUTION
	elif not g.pack_errors.is_empty(): ready = "Ready to race solo. No room for rivals"
	status_label.text = facts + "\n" + ready
	var issues := g.errors.size()+g.solo_errors.size()+g.pack_errors.size()+g.section_errors.size()
	_summary.text = "%s m   ·   %s" % [String.num(roundf(g.length),0), ("%d issues" % issues if issues else "Ready") + ("   ·   %d warnings" % g.warnings.size() if g.warnings.size() else "")]
	_summary.icon = get_theme_icon("StatusError" if issues else ("StatusWarning" if g.warnings.size() else "StatusSuccess"),"EditorIcons")
	_summary.tooltip_text = ready + "\nReview course checks"
	_drive_section_button.visible = g.section_start >= 0.0 and not g.is_test_road()
	drive_from_button.disabled = selected_points.size() != 1
	_build_context.text = "Extend the end of the road" if selected_points.is_empty() else "Selection · " + _selection_title()
	drive_from_button.text = "Drive from point" if drive_from_button.disabled else "Drive from point %d" % (TrackEdit.points_of(track).find(selected_points[0])+1)
	_with_rivals.disabled = type == TrackEdit.TrackType.TEST_ROAD
	_update_drive_label()
	_upgrade_box.visible = track.geometry_version == 1
	_open_road_tools.visible = not track.closed_circuit and track.geometry_version == 2
	_open_box.visible = not track.closed_circuit and track.geometry_version == 2
	_circuit_note.visible = track.closed_circuit and track.geometry_version == 2
	_build_section.visible = track.geometry_version == 2
	_type_help.text = TrackEdit.TRACK_TYPE_HELP[type]
	_fill_items(type)
	_selection_section.title = _selection_title()
	plan_map.show_track(track, selected_points)
	height_map.show_track(track, selected_points)
	for point in selected_points: point.update_gizmos()
	_sync_fields()
	_show_problems(g)


func _selection_title() -> String:
	if selected_points.size() == 1:
		var points := TrackEdit.points_of(track)
		return "Road point %d of %d" % [points.find(selected_points[0]) + 1, points.size()]
	if selected_points.size() > 1: return "%d road points" % selected_points.size()
	var nodes := EditorInterface.get_selection().get_selected_nodes().filter(func(n: Node) -> bool: return n != track)
	return String(nodes[0].name) if nodes.size() == 1 else "Selected"


func _fill_items(type: TrackEdit.TrackType) -> void:
	var wanted := TrackEdit.items_for(type)
	if item_choice.item_count == wanted.size() and item_choice.get_item_id(item_choice.item_count - 1) == wanted[-1] and item_choice.get_item_index(TrackEdit.Item.FINISH) >= 0 == wanted.has(TrackEdit.Item.FINISH): return
	var chosen := item_choice.get_selected_id()
	item_choice.clear()
	for item: int in wanted: item_choice.add_item(TrackEdit.ITEM_NAMES[item], item)
	item_choice.select(maxi(0, item_choice.get_item_index(chosen)))
	_describe_item()


func _describe_item() -> void:
	_item_help.text = TrackEdit.ITEM_HELP[item_choice.get_selected_id()]
	plugin.update_overlays()


# ------------------------------------------------------------------ problems

func _show_problems(g: TrackGeometry) -> void:
	var limits: Array = [] if g.is_test_road() else g.solo_errors + g.pack_errors
	limits += g.section_errors
	var signature := str([track.get_instance_id(), g.errors, g.warnings, limits])
	if signature == _problem_signature: return
	_problem_signature = signature
	for child in problem_box.get_children():
		problem_box.remove_child(child)
		child.queue_free()
	var total := g.errors.size() + limits.size() + g.warnings.size()
	problem_section.title = "Problems (%d)" % total if not (g.errors + limits).is_empty() else ("Worth checking (%d)" % total if total > 0 else "No problems")
	problem_section.folded = (g.errors + limits).is_empty()
	if not track.round_sharp_joins and track.geometry_version == 2 and (g.errors + g.warnings).any(func(m: String) -> bool: return m.begins_with("Road folds") or m.begins_with("Sharp")):
		_button(problem_box, "Round off sharp corners", "Smooths every kink on this track. Starts new ghost records.", func() -> void: _set_property([track], "round_sharp_joins", true, "Round off sharp corners"))
	for group: Array in [[g.errors, BAD], [limits, CAUTION], [g.warnings, Color(1, 1, 1, 0.8)]]:
		for message: String in group[0]:
			_text(problem_box, _plain(message, g)).modulate = group[1]
			var names: Array = g.diagnostic_nodes.get(message, [])
			if not names.is_empty(): _button(problem_box, "Show me", "Select the points involved and centre the 3D view on them.", show_nodes.bind(names))


## Messages from the compiler use node names; the 3D view and map use point numbers.
func _plain(message: String, g: TrackGeometry) -> String:
	var names := g.source_names.duplicate()
	names.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	# Swap to placeholders first, so "RoadPoint2" is never read as "RoadPoint" and a 2.
	for name_ in names: message = message.replace(name_, "\u0001%d\u0002" % g.source_names.find(name_))
	for i in g.source_names.size(): message = message.replace("\u0001%d\u0002" % i, "point %d" % (i + 1))
	return message


func show_nodes(names: Array) -> void:
	_tabs.current_tab = Page.EDIT
	var selection := EditorInterface.get_selection()
	selection.clear()
	for node_name in names:
		var node := track.get_node_or_null(NodePath(str(node_name)))
		if node != null and not selection.get_selected_nodes().has(node): selection.add_node(node)
	await get_tree().process_frame
	go_to_selected()


func tell(message: String, color: Color) -> void:
	notice.text = message
	notice.modulate = color
	notice.show()
	_scroll.call_deferred("ensure_control_visible", notice)
	_notice_seconds = 8.0


# ------------------------------------------------------------------ small widgets

var _binding_scope := ""

func _section(page: Page, title: String, collapsed := false) -> FoldableContainer:
	var section := FoldableContainer.new()
	section.title = title
	section.folded = collapsed
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	section.add_child(box)
	_pages[page].add_child(section)
	return section


func _group(parent: VBoxContainer, title: String, collapsed := true) -> VBoxContainer:
	var fold := FoldableContainer.new()
	fold.title = title
	fold.folded = _folds.get(title,collapsed)
	fold.folding_changed.connect(func(closed: bool): _folds[title] = closed)
	var box := VBoxContainer.new()
	fold.add_child(box)
	parent.add_child(fold)
	return box


func _text(parent: Control, text: String, quiet := false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Without a minimum width a wrapping label can ask for one line per letter.
	label.custom_minimum_size.x = 80
	if quiet: label.modulate = Color(1, 1, 1, 0.65)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, help: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = help
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _field(parent: Control, title: String, help: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.tooltip_text = help
	var label := Label.new()
	label.text = title
	label.tooltip_text = help
	label.mouse_filter = MOUSE_FILTER_PASS
	label.clip_text = true
	label.custom_minimum_size.x = 60 * EditorInterface.get_editor_scale()
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	control.size_flags_horizontal = SIZE_EXPAND_FILL
	control.tooltip_text = help
	row.add_child(label)
	row.add_child(control)
	parent.add_child(row)
	return row


func _slider(low: float, high: float, step: float, unit: String) -> EditorSpinSlider:
	var slider := EditorSpinSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.suffix = unit
	slider.hide_slider = true
	return slider


func _number(parent: Control, title: String, help: String, low: float, high: float, step: float, unit: String, read: Callable, write: Callable) -> HBoxContainer:
	var slider := _slider(low, high, step, unit)
	var row := _field(parent, title, help, slider)
	_bind(slider, read)
	slider.value_changed.connect(func(value: float) -> void: if not _syncing: write.call(value))
	return row


func _choice(parent: Control, title: String, help: String, names: Array, read: Callable, write: Callable) -> HBoxContainer:
	var choice := OptionButton.new()
	# Long option names must not widen the whole dock.
	choice.clip_text = true
	choice.fit_to_longest_item = false
	for entry in names: choice.add_item(entry)
	var row := _field(parent, title, help, choice)
	_bind(choice, read)
	choice.item_selected.connect(func(i: int) -> void:
		write.call(i)
		_sync_fields())
	return row


func _point_number(parent: Control, title: String, help: String, property: String, low: float, high: float, step: float, unit: String) -> HBoxContainer:
	var first := selected_points[0]
	return _number(parent, title, help, low, high, step, unit, func() -> float: return first.get(property), func(value: float) -> void: _set_property(selected_points, property, value, "Change " + title.to_lower()))


func _track_number(parent: Control, title: String, help: String, property: String, low: float, high: float, step: float, unit: String) -> void:
	_number(parent, title, help, low, high, step, unit, func() -> float: return track.get(property), func(value: float) -> void: _set_property([track], property, value, "Change " + title.to_lower()))


func _track_toggle(parent: Control, title: String, help: String, property: String) -> void:
	var box := CheckBox.new()
	box.text = title
	box.tooltip_text = help
	box.toggled.connect(func(on: bool) -> void: if not _syncing: _set_property([track], property, on, title))
	parent.add_child(box)
	_bind(box, func() -> Variant: return track.get(property))


func _bind(control: Control, read: Callable) -> void:
	_bindings.append({"control": control, "read": read, "scope": _binding_scope})
	if is_instance_valid(track): _sync_field(_bindings[-1])


func _show_when(control: Control, condition: Callable) -> void:
	_bindings.append({"control": control, "shown": condition, "scope": _binding_scope})
	control.visible = condition.call()


func _sync_fields() -> void:
	if not is_instance_valid(track): return
	for binding in _bindings: _sync_field(binding)


func _sync_field(binding: Dictionary) -> void:
	var control: Control = binding.control
	if binding.scope == "selection" and _selection_gone(): return
	if binding.has("shown"):
		control.visible = binding.shown.call()
		return
	if binding.has("text"):
		control.text = binding.text.call()
		return
	var value: Variant = binding.read.call()
	_syncing = true
	if control is EditorResourcePicker:
		if control.edited_resource != value: control.edited_resource = value
	elif control is EditorSpinSlider:
		# Outside the usual range the real value still shows, rather than being silently clamped.
		control.allow_greater = value > control.max_value
		control.allow_lesser = value < control.min_value
		if not is_equal_approx(control.value, value): control.set_value_no_signal(value)
	elif control is ColorPickerButton:
		if not control.color.is_equal_approx(value): control.color = value
	elif control is OptionButton:
		if control.selected != value: control.select(value)
	elif control is CheckBox: control.set_pressed_no_signal(value)
	elif control is LineEdit and not control.has_focus(): control.text = value
	_syncing = false


## True while the panel still describes something that was just deleted or undone.
func _selection_gone() -> bool:
	return _shown_ids.any(func(id: int) -> bool:
		if not is_instance_id_valid(id): return true
		var node := instance_from_id(id) as Node
		return not node.is_inside_tree())
