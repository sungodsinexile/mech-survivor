extends CanvasLayer
## Grouped live camera settings. Physics pauses; the camera keeps rendering.
var _controls := {}
var _rows := {}
var _groups := {}
var _mode: OptionButton
var _category: OptionButton
var _scroll: ScrollContainer
var _status: Label
var _summary: Label
var _first: Button
var _saved := {}
var _changes: Label
var _focus: Control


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
	var layout := VBoxContainer.new()
	panel.add_child(layout)
	var title := Label.new()
	title.text = "CAMERA & VIBRATION"
	layout.add_child(title)
	var bar := HBoxContainer.new()
	layout.add_child(bar)
	for item in [["Back", func(): close(); DevMenu.open()], ["Save", _save], ["Copy", _copy], ["Open save folder", _open_folder]]:
		var b := Button.new()
		b.text = item[0]
		b.pressed.connect(item[1])
		bar.add_child(b)
		if _first == null:
			_first = b
	var actions := HBoxContainer.new()
	layout.add_child(actions)
	for item in [["Undo unsaved", _revert], ["Factory defaults", _reset], ["Import local", _import_local]]:
		var b := Button.new()
		b.text = item[0]
		b.pressed.connect(item[1])
		if item[0] == "Import local":
			b.disabled = not TuningStore.development_build() or not FileAccess.file_exists(Game.camera_settings.local_path())
		actions.add_child(b)
	_saved = Game.camera_settings.snapshot() if DevMenu.camera_saved.is_empty() else DevMenu.camera_saved.duplicate(true)
	DevMenu.camera_saved = _saved.duplicate(true)
	_changes = _help("")
	layout.add_child(_changes)
	_category = OptionButton.new()
	for group in Game.camera_settings.GROUPS:
		_category.add_item(group)
	_category.item_selected.connect(_show_group)
	layout.add_child(_category)
	_summary = _help("")
	layout.add_child(_summary)
	_status = _help(_source_message())
	layout.add_child(_status)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(list)
	for group in Game.camera_settings.GROUPS:
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 12)
		list.add_child(section)
		_groups[group] = section
	_mode = OptionButton.new()
	for mode in Game.camera_settings.MODES:
		_mode.add_item(mode)
	_mode.item_selected.connect(func(i):
		Game.camera_settings.mode = i
		_refresh_dependencies())
	var tracking: VBoxContainer = _groups["Tracking & look"]
	var mode_label := Label.new()
	mode_label.text = "Automatic tracking direction"
	tracking.add_child(mode_label)
	tracking.add_child(_mode)
	tracking.add_child(_help("Facing follows the nose; travel follows momentum. Speed-adaptive blends toward travel as speed rises."))

	for spec in Game.camera_settings.FIELDS:
		var key: String = spec[0]
		var row := VBoxContainer.new()
		DevMenu.stripe(row, _groups[spec[6]].get_child_count())
		_groups[spec[6]].add_child(row)
		var header := HBoxContainer.new()
		row.add_child(header)
		var label := Label.new()
		label.text = spec[1]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(label)
		var number := Label.new()
		header.add_child(number)
		var slider := HSlider.new()
		slider.min_value = spec[3]
		slider.max_value = spec[4]
		slider.step = spec[5]
		row.add_child(slider)
		var description := _help(spec[7])
		row.add_child(description)
		slider.value_changed.connect(func(v: float):
			Game.camera_settings.values[key] = v
			number.text = "%.2f" % v
			_refresh_dependencies())
		_controls[key] = [slider, number]
		_rows[key] = [row, description, spec[7], label]
	_sync()
	_show_group(clampi(DevMenu.camera_category, 0, _category.item_count - 1), false)
	visible = false


func _help(message: String) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	label.modulate = Color(0.77, 0.81, 0.87)
	return label


func _show_group(index: int, reset_scroll := true) -> void:
	_category.select(index)
	for group in _groups:
		_groups[group].visible = group == Game.camera_settings.GROUPS[index]
	DevMenu.camera_category = index
	if reset_scroll:
		_scroll.scroll_vertical = 0
		DevMenu.camera_scroll = 0
	_refresh_dependencies()


func _refresh_dependencies() -> void:
	var settings = Game.camera_settings
	if _changes != null:
		_changes.text = "Unsaved changes" if settings.snapshot() != _saved else "No unsaved changes"
	for key in _controls:
		var reason: String = settings.inactive_reason(key)
		var slider: HSlider = _controls[key][0]
		slider.editable = reason.is_empty()
		slider.focus_mode = Control.FOCUS_ALL if reason.is_empty() else Control.FOCUS_NONE
		_rows[key][0].modulate = Color.WHITE if reason.is_empty() else Color(0.65, 0.65, 0.65)
		_rows[key][1].text = _rows[key][2] if reason.is_empty() else reason
	match Game.camera_settings.GROUPS[_category.selected]:
		"Comfort":
			_summary.text = "FOV: %.0f° at rest → %.0f° at full effect. Set speed FOV change, pullback, and inertia & effects to zero for reduced motion. Speed lines and boost shake are in Visuals." % [settings.fov_target(0.0), settings.fov_target(1000.0)]
		"FOV timing":
			_summary.text = "FOV ramp: %.0f–%.0f km/h." % [settings.number("fov_start_kmh"), settings.number("fov_start_kmh") + settings.number("fov_ramp_kmh")]
		"Position spring":
			var critical := 2.0 * sqrt(settings.number("spring_stiffness"))
			_summary.text = "Critical damping: %.1f. Below = rebound; above = no rebound, slower catch-up." % critical if settings.spring_enabled() else "Direct follow is active."
		"Controller":
			_summary.text = "Fine = small motor; heavy = large motor. Vibration is paused in menus; test on track."
		_:
			_summary.text = "Live preview. Settings apply to both chassis."


func _sync() -> void:
	_mode.select(Game.camera_settings.mode)
	for key in _controls:
		var v: float = Game.camera_settings.number(key)
		_controls[key][0].set_value_no_signal(v)
		_controls[key][1].text = "%.2f" % v
	_refresh_dependencies()


func _source_message() -> String:
	var source: String = Game.camera_settings.source_path()
	var target: String = Game.camera_settings.save_path()
	if source.is_empty():
		return "Factory values loaded. Save to " + target
	if source != target and TuningStore.development_build():
		return "Local settings loaded (no shared file yet). Save to " + target + " to commit them."
	return "Loaded " + source + "\nSave destination: " + target


func _save() -> void:
	var err: Error = Game.camera_settings.save()
	if err == OK:
		_saved = Game.camera_settings.snapshot()
		DevMenu.camera_saved = _saved.duplicate(true)
		_refresh_dependencies()
		_status.text = "Saved to %s. %s" % [Game.camera_settings.save_path(), "Ready to commit." if TuningStore.development_build() else "Local player settings."]
	else:
		_status.text = "Save failed (%d). Changes remain unsaved." % err


func _revert() -> void:
	Game.camera_settings.restore_snapshot(_saved)
	_sync()
	_status.text = "Restored last loaded or saved snapshot."


func _reset() -> void:
	Game.camera_settings.reset_defaults()
	_sync()
	_status.text = "Factory defaults restored. Save to keep."


func _import_local() -> void:
	if Game.camera_settings.import_local():
		_sync()
		_status.text = "Local camera tune imported. Review, then Save to share. Original file is unchanged."
	else:
		_status.text = "No readable local camera tune found."


func _open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(Game.camera_settings.save_path()).get_base_dir())


func _copy() -> void:
	DisplayServer.clipboard_set(JSON.stringify(Game.camera_settings.snapshot(), "\t"))
	_status.text = "Camera configuration copied."


func open() -> void:
	_sync()
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_focus) and _focus.is_visible_in_tree() and _focus.focus_mode != Control.FOCUS_NONE:
		_focus.grab_focus()
	else:
		_first.grab_focus()
	_scroll.set_deferred("scroll_vertical", DevMenu.camera_scroll)


func close() -> void:
	DevMenu.camera_scroll = _scroll.scroll_vertical
	_focus = get_viewport().gui_get_focus_owner()
	visible = false
	DevMenu.panel_closed()
