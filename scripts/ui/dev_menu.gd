extends CanvasLayer
## The menu: Esc on the keyboard, Select on the controller. Every dev tool is a
## button here (no F-keys: Godot's editor owns those while the game runs inside
## it, e.g. F8 stops the game). The game keeps running underneath.
## Autoload ("DevMenu").

var _panel: PanelContainer
var _box: VBoxContainer
var _first: Button
var _lab_buttons: Array[Button] = []
var _race_buttons: Array[Button] = []


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not InputMap.has_action("menu"):
		InputMap.add_action("menu")
		var k := InputEventKey.new()
		k.keycode = KEY_ESCAPE
		InputMap.action_add_event("menu", k)
		var j := InputEventJoypadButton.new()
		j.button_index = JOY_BUTTON_BACK
		InputMap.action_add_event("menu", j)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.95)
	sb.set_content_margin_all(14)
	sb.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_left = 12
	_panel.offset_top = 12
	_panel.offset_right = 400
	_panel.offset_bottom = -12
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	var title := Label.new()
	title.text = "MENU   (Esc / Select to close)"
	title.modulate = Color(1.0, 0.85, 0.5)
	_box.add_child(title)
	_first = _button("Resume", close)
	_race_buttons.append(_button("Piloting laboratory", func():
		close()
		get_tree().change_scene_to_file("res://scenes/piloting_lab.tscn")))
	_lab_buttons.append(_button("Return to race", func():
		close()
		get_tree().change_scene_to_file("res://scenes/race.tscn")))
	for item in [["Next lab scenario", "next_scenario"], ["Lab: toggle crash recovery", "toggle_recovery"], ["Lab: toggle air alignment", "toggle_air_alignment"], ["Lab: cycle camera", "cycle_camera"], ["Lab: export telemetry", "export_trial"]]:
		var method: String = item[1]
		_lab_buttons.append(_button(item[0], func():
			var lab := get_tree().get_first_node_in_group("piloting_lab")
			if lab != null:
				lab.call(method)
			close()))
	for mode in ["legacy", "separate", "shared"]:
		var selected: String = mode
		_button("Resource: " + selected.capitalize(), func(): _select_resource(selected))
	_button("Handling: Momentum experiment", func(): _select_handling("momentum"))
	_button("Handling: Legacy comparison", func(): _select_handling("legacy"))
	for mode in ["sustained", "pulse"]:
		var selected: String = mode
		_button("Boost: " + selected.capitalize(), func(): _select_boost(selected))
	_race_buttons.append(_button("Race: 4 rivals / 3 laps", func(): _select_race_mode("pack")))
	_race_buttons.append(_button("Race: Solo time trial", func(): _select_race_mode("trial")))
	for ai in ["classic", "sport", "expert"]:
		var level: String = ai
		_race_buttons.append(_button("Rivals: " + level.capitalize(), func():
			close()
			Game.ai_skill = level
			Game.race_mode = "pack"
			get_tree().reload_current_scene()))
	_button("Speedway (high speed)", func(): _select_course("speedway"))
	_button("Ridgeline (mixed)", func(): _select_course("ridgeline"))
	_button("Technical circuit", func(): _select_course("technical"))
	_button("Original proving ground", func(): _select_course("original"))
	_button("Camera tuning", _open_camera_panel)
	_button("Frame tuning", func(): _open_panel(get_tree().get_first_node_in_group("tuning_panel")))
	_button("Sound mixer", func(): _open_panel(Sfx.mixer))
	_button("Restart   (Start)", func():
		close()
		var lab := get_tree().get_first_node_in_group("piloting_lab")
		if lab != null:
			lab.call("reset_trial")
		else:
			get_tree().reload_current_scene())
	_button("Frame: LIGHT", func():
		close()
		Game.frame_id = "light"
		get_tree().reload_current_scene())
	_button("Frame: HEAVY", func():
		close()
		Game.frame_id = "heavy"
		get_tree().reload_current_scene())
	_race_buttons.append(_button("Hide / show controls", func():
		for h in get_tree().get_nodes_in_group("race_hud"):
			h.show_help = not h.show_help))
	_race_buttons.append(_button("Clear solo best + ghost (this frame)", func():
		var path := Race.ghost_path_for(Game.course_id, Game.frame_id, Game.resource_mode, Game.boost_mode, Game.handling_mode)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		close()
		get_tree().reload_current_scene()))
	_race_buttons.append(_button("Next style", func(): _action("cycle_style")))
	_race_buttons.append(_button("Next palette   (D-pad up)", func(): _action("cycle_palette")))
	_race_buttons.append(_button("Next ink mode", func(): _action("cycle_ink")))
	_button("Quit game", func(): get_tree().quit())
	visible = false


func _select_resource(mode: String) -> void:
	close()
	Game.resource_mode = mode
	var lab := get_tree().get_first_node_in_group("piloting_lab")
	if lab != null:
		lab.player.resource_mode = mode
		lab.reset_trial()
	else:
		get_tree().reload_current_scene()


func _select_handling(mode: String) -> void:
	close()
	if Game.handling_mode == mode:
		return
	Game.handling_mode = mode
	get_tree().reload_current_scene()


func _select_boost(mode: String) -> void:
	close()
	Game.boost_mode = mode
	var lab := get_tree().get_first_node_in_group("piloting_lab")
	if lab != null:
		lab.player.boost_mode = mode
		lab.reset_trial()
	else:
		get_tree().reload_current_scene()


func _select_race_mode(mode: String) -> void:
	close()
	Game.race_mode = mode
	get_tree().reload_current_scene()


func _select_course(id: String) -> void:
	close()
	Game.course_id = id
	get_tree().change_scene_to_file("res://scenes/race.tscn")


func _open_camera_panel() -> void:
	var p := get_tree().get_first_node_in_group("camera_panel")
	if p == null:
		p = preload("res://scripts/ui/camera_panel.gd").new()
		get_tree().current_scene.add_child(p)
	_open_panel(p)


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 34)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	_box.add_child(b)
	return b


## Fire one of the game's existing actions, as if its button were pressed.
func _action(name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = name
	up.pressed = false
	Input.parse_input_event(up)


func open() -> void:
	var in_lab := get_tree().get_first_node_in_group("piloting_lab") != null
	for b in _lab_buttons:
		b.visible = in_lab
	for b in _race_buttons:
		b.visible = not in_lab
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_first.grab_focus()   # so the D-pad and ✕ work the menu too


func close() -> void:
	visible = false
	Game.ui_open = _any_panel_open()
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_panel(p: Node) -> void:
	visible = false
	if p != null and p.has_method("open"):
		p.open()


## A panel closed: back to the game.
func panel_closed() -> void:
	Game.ui_open = _any_panel_open() or visible
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _any_panel_open() -> bool:
	var tp := get_tree().get_first_node_in_group("tuning_panel")
	var cp := get_tree().get_first_node_in_group("camera_panel")
	return (tp != null and tp.visible) or (cp != null and cp.visible) or (Sfx.mixer != null and Sfx.mixer.visible)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		# Esc closes whatever is open; with nothing open, it opens the menu.
		var tp := get_tree().get_first_node_in_group("tuning_panel")
		var cp := get_tree().get_first_node_in_group("camera_panel")
		if cp != null and cp.visible:
			cp.close()
		elif tp != null and tp.visible:
			tp.close()
		elif Sfx.mixer != null and Sfx.mixer.visible:
			Sfx.mixer.close()
		elif visible:
			close()
		else:
			open()
