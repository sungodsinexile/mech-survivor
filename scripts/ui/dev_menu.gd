extends CanvasLayer
## The menu: Esc on the keyboard, Select on the controller. Every dev tool is a
## button here (no F-keys: Godot's editor owns those while the game runs inside
## it, e.g. F8 stops the game). The game keeps running underneath.
## Autoload ("DevMenu").

var _panel: PanelContainer
var _box: VBoxContainer
var _enemies_btn: Button
var _first: Button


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
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_panel.add_child(_box)
	var title := Label.new()
	title.text = "MENU   (Esc / Select to close)"
	title.modulate = Color(1.0, 0.85, 0.5)
	_box.add_child(title)
	_first = _button("Resume", close)
	_button("Flight tuning", func(): _open_panel(get_tree().get_first_node_in_group("tuning_panel")))
	_button("Sound mixer", func(): _open_panel(Sfx.mixer))
	_enemies_btn = _button("", func():
		close()
		Game.enemies_enabled = not Game.enemies_enabled
		get_tree().reload_current_scene())
	_button("Restart level   (Start)", func():
		close()
		get_tree().reload_current_scene())
	_button("Ace duel (1v1 arena)", func():
		close()
		get_tree().change_scene_to_file("res://scenes/duel_main.tscn"))
	_button("The Cutter", func():
		close()
		get_tree().change_scene_to_file("res://scenes/cutter_main.tscn"))
	_button("Next level   (D-pad up)", func():
		close()
		_action("switch_level"))
	_button("Next style   (D-pad left)", func(): _action("cycle_style"))
	_button("Next palette   (D-pad right)", func(): _action("cycle_palette"))
	_button("Next ink mode", func(): _action("cycle_ink"))
	_button("Quit game", func(): get_tree().quit())
	visible = false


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
	_enemies_btn.text = "Enemies: %s   (D-pad down)" % ("ON" if Game.enemies_enabled else "OFF")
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
	return (tp != null and tp.visible) or (Sfx.mixer != null and Sfx.mixer.visible)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		# Esc closes whatever is open; with nothing open, it opens the menu.
		var tp := get_tree().get_first_node_in_group("tuning_panel")
		if tp != null and tp.visible:
			tp.close()
		elif Sfx.mixer != null and Sfx.mixer.visible:
			Sfx.mixer.close()
		elif visible:
			close()
		else:
			open()
