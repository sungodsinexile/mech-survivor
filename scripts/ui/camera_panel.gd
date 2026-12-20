extends CanvasLayer
## Live camera sliders. Physics pauses, but RacerCamera keeps rendering.
var _controls := {}
var _mode: OptionButton
var _status: Label
var _first: Button


func _ready() -> void:
	add_to_group("camera_panel")
	layer = 25
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 12
	panel.offset_top = 12
	panel.offset_right = 520
	panel.offset_bottom = -12
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.94)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var title := Label.new()
	title.text = "CAMERA TUNING (live preview)"
	list.add_child(title)
	var bar := HBoxContainer.new()
	list.add_child(bar)
	for item in [["Close", close], ["Save", _save], ["Reset", _reset], ["Copy", _copy]]:
		var b := Button.new()
		b.text = item[0]
		b.pressed.connect(item[1])
		bar.add_child(b)
		if _first == null:
			_first = b
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(_status)
	_mode = OptionButton.new()
	for label in Game.camera_settings.MODES:
		_mode.add_item(label)
	_mode.item_selected.connect(func(i): Game.camera_settings.mode = i)
	list.add_child(_mode)
	for spec in Game.camera_settings.FIELDS:
		var key: String = spec[0]
		var row := VBoxContainer.new()
		list.add_child(row)
		var label := Label.new()
		label.text = spec[1]
		row.add_child(label)
		var slider := HSlider.new()
		slider.min_value = spec[3]
		slider.max_value = spec[4]
		slider.step = spec[5]
		row.add_child(slider)
		var number := Label.new()
		row.add_child(number)
		slider.value_changed.connect(func(v: float):
			Game.camera_settings.values[key] = v
			number.text = "%.2f" % v)
		_controls[key] = [slider, number]
	_sync()
	visible = false


func _sync() -> void:
	_mode.select(Game.camera_settings.mode)
	for key in _controls:
		var v: float = Game.camera_settings.number(key)
		_controls[key][0].set_value_no_signal(v)
		_controls[key][1].text = "%.2f" % v


func _save() -> void:
	_status.text = "Saved for next launch." if Game.camera_settings.save() == OK else "Save failed."


func _reset() -> void:
	Game.camera_settings.reset_defaults()
	_sync()
	_status.text = "Defaults restored. Save to keep."


func _copy() -> void:
	DisplayServer.clipboard_set(JSON.stringify(Game.camera_settings.snapshot(), "\t"))
	_status.text = "Camera configuration copied."


func open() -> void:
	_sync()
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_first.grab_focus()


func close() -> void:
	visible = false
	DevMenu.panel_closed()
