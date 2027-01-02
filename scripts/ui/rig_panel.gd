class_name RigPanel
extends CanvasLayer
## Esc menu → Visuals → Racer motion & IK: live sliders for every number in RigFrames, one machine at a
## time. The rows come from RigSettings. Works like Frame physics: Save writes a Git-trackable file in
## development or a local override in exports.

const Settings := preload("res://scripts/racer/rig/rig_settings.gd")
const HANDS := {"hR": "hL", "hL": "hR"}

var player: Node3D
var preview := RigPreview.new()
var _panel: PanelContainer
var _first: Button
var _title: Label
var _frame_select: OptionButton
var _save_all_button: Button
var _import_button: Button
var _category: OptionButton
var _preview_row: HBoxContainer
var _preview_select: OptionButton
var _view_select: OptionButton
var _changes: Label
var _summary: Label
var _status: Label
var _mirror: CheckBox
var _scroll: ScrollContainer
var _groups := {}        # group -> section
var _rows := {}          # path -> [control, value label, name label, comparison label, plain name]
var _id := "light"
var _focus: Control


func _ready() -> void:
	add_to_group("rig_panel")
	layer = 25
	var settings := Game.rig_settings
	_panel = PanelContainer.new()
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_left = 12
	_panel.offset_top = 12
	_panel.offset_right = 540
	_panel.offset_bottom = -12
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.94)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	var layout := VBoxContainer.new()
	_panel.add_child(layout)
	_title = Label.new()
	layout.add_child(_title)
	var bar := HBoxContainer.new()
	layout.add_child(bar)
	for item in [["Back", func(): close(); DevMenu.open()], ["Save machine", _save], ["Copy changes", _copy], ["Open save folder", _open_folder]]:
		var b := _button(bar, item[0], item[1])
		if _first == null:
			_first = b
	var actions := HBoxContainer.new()
	layout.add_child(actions)
	_button(actions, "Undo unsaved", _revert)
	_button(actions, "Factory defaults", _defaults)
	_import_button = _button(actions, "Import local", _import_local)
	var frame_bar := HBoxContainer.new()
	layout.add_child(frame_bar)
	_frame_select = OptionButton.new()
	_frame_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id in RigFrames.ORDER:
		_frame_select.add_item(id)
	_frame_select.item_selected.connect(_select_frame)
	frame_bar.add_child(_frame_select)
	_save_all_button = _button(frame_bar, "Save all edited", _save_all)
	_preview_row = HBoxContainer.new()
	layout.add_child(_preview_row)
	_preview_select = OptionButton.new()
	_preview_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_select.tooltip_text = "Plays a test over and over on the machine you are editing while the race is paused."
	for m in RigPreview.MODES:
		_preview_select.add_item("Preview: " + m)
	_preview_select.item_selected.connect(func(i: int):
		DevMenu.rig_preview = i
		preview.set_mode(i)
		_update_preview())
	_preview_row.add_child(_preview_select)
	_view_select = OptionButton.new()
	_view_select.tooltip_text = "Judge size and speed from the chase camera. The others are for checking joints."
	for v in RigPreview.VIEWS:
		_view_select.add_item(v)
	_view_select.item_selected.connect(func(i: int):
		DevMenu.rig_view = i
		preview.set_view(i))
	_preview_row.add_child(_view_select)
	_category = OptionButton.new()
	for group in settings.groups:
		_category.add_item(group)
	_category.item_selected.connect(_show_group)
	layout.add_child(_category)
	_changes = _help("")
	layout.add_child(_changes)
	_summary = _help("")
	layout.add_child(_summary)
	_status = _help("")
	layout.add_child(_status)
	_mirror = CheckBox.new()
	_mirror.text = "Move both hands together"
	_mirror.button_pressed = true
	layout.add_child(_mirror)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(list)
	for group in settings.groups:
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 12)
		list.add_child(section)
		_groups[group] = section
	for row in settings.fields:
		_build_slider(row)
	for row in settings.COLOURS:
		_build_colour(row)
	preview.player = player
	add_child(preview)
	_preview_row.visible = player != null
	preview.mode = DevMenu.rig_preview
	preview.view = DevMenu.rig_view
	_preview_select.select(DevMenu.rig_preview)
	_view_select.select(DevMenu.rig_view)
	settings.changed.connect(func(id: String):
		if visible and id == _id:
			_refresh())
	var at := DevMenu.rig_frame if DevMenu.rig_frame in RigFrames.ORDER else _driven()
	_select_frame(maxi(RigFrames.ORDER.find(at), 0))
	_show_group(clampi(DevMenu.rig_category, 0, _category.item_count - 1), false)
	visible = false


func _button(parent: Control, title: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _help(message: String) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	label.modulate = Color(0.77, 0.81, 0.87)
	return label


## The shared top half of a row. Returns [row, header, name label].
func _row(group: String, title: String) -> Array:
	var row := VBoxContainer.new()
	DevMenu.stripe(row, _groups[group].get_child_count())
	_groups[group].add_child(row)
	var header := HBoxContainer.new()
	row.add_child(header)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	return [row, header, label]


func _finish_row(row: Control, description: String) -> Label:
	if description != "":
		row.add_child(_help(description))
	var compare := _help("")
	row.add_child(compare)
	return compare


func _build_slider(spec: Array) -> void:
	var path: String = spec[0]
	var made := _row(spec[5], spec[1])
	var number := Label.new()
	made[1].add_child(number)
	var slider := HSlider.new()
	slider.min_value = spec[2]
	slider.max_value = spec[3]
	slider.step = spec[4]
	made[0].add_child(slider)
	slider.value_changed.connect(func(v: float): _edit(path, v))
	_rows[path] = [slider, number, made[2], _finish_row(made[0], spec[6]), spec[1]]


func _build_colour(spec: Array) -> void:
	var path := "colors/" + str(spec[0])
	var made := _row("Colours", spec[1])
	var number := Label.new()
	made[1].add_child(number)
	var pick := ColorPickerButton.new()
	pick.edit_alpha = false
	pick.custom_minimum_size.y = 34
	made[0].add_child(pick)
	pick.color_changed.connect(func(c: Color): _edit(path, c))
	_rows[path] = [pick, number, made[2], _finish_row(made[0], spec[2]), spec[1]]


func _edit(path: String, v: Variant) -> void:
	var settings := Game.rig_settings
	settings.set_value(_id, path, v)
	var parts := path.split("/")
	if parts.size() == 4 and HANDS.has(parts[2]) and _mirror.button_pressed:
		parts[2] = HANDS[parts[2]]
		settings.set_value(_id, "/".join(parts), v)
	_refresh()


func _driven() -> String:
	return str(player.tuning.frame_id) if player is RacerMech else RigFrames.ORDER[0]


func _group() -> String:
	return Game.rig_settings.groups[_category.selected]


func _show_group(index: int, reset_scroll := true) -> void:
	_category.select(index)
	for group in _groups:
		_groups[group].visible = group == _group()
	_mirror.visible = Settings.pose_of(_group()) != ""
	DevMenu.rig_category = index
	if reset_scroll:
		_scroll.scroll_vertical = 0
		DevMenu.rig_scroll = 0
	_update_preview()
	_refresh()


func _select_frame(index: int) -> void:
	_id = RigFrames.ORDER[index]
	DevMenu.rig_frame = _id
	_title.text = "RACER MOTION & IK" + (" — driving %s" % _driven().capitalize() if player != null else "")
	_import_button.disabled = not TuningStore.development_build() or not FileAccess.file_exists(Settings.local_path(_id))
	_status.text = _source_message()
	_update_preview()
	_refresh()


## A pose category holds that pose. Everything else plays the chosen test.
func _update_preview() -> void:
	if player == null or not visible:
		return
	preview.hold = Settings.pose_of(_group())
	_preview_select.disabled = preview.hold != ""
	preview.start(_id)


## Rows, marks and comparisons for the machine being edited. Hidden categories wait until shown.
func _refresh() -> void:
	var settings := Game.rig_settings
	var saved: Dictionary = settings.saved(_id)
	var n := 0
	for path: String in _rows:
		var row: Array = _rows[path]
		var v: Variant = settings.value(_id, path)
		var changed: bool = Settings.differs(saved[path], v)
		n += int(changed)
		var ctl: Control = row[0]
		if not ctl.get_parent().get_parent().visible:
			continue
		if ctl is HSlider:
			(ctl as HSlider).set_value_no_signal(v)
		else:
			(ctl as ColorPickerButton).color = v
		row[1].text = Settings.show_value(v)
		row[2].text = ("* " if changed else "") + str(row[4])
		row[2].modulate = Color(1.0, 0.8, 0.35) if changed else Color.WHITE
		var others := PackedStringArray()
		for id in RigFrames.ORDER:
			if id != _id:
				others.append("%s: %s" % [id.capitalize(), Settings.show_value(settings.value(id, path))])
		row[3].text = "   •   ".join(others)
	var edited := 0
	for i in RigFrames.ORDER.size():
		var id: String = RigFrames.ORDER[i]
		var dirty := n > 0 if id == _id else not settings.diff(id, settings.saved(id)).is_empty()
		edited += int(dirty)
		_frame_select.set_item_text(i, "Edit %s%s%s" % [id.capitalize(), " (driving)" if player != null and id == _driven() else "", " *" if dirty else ""])
	_frame_select.select(RigFrames.ORDER.find(_id))
	_save_all_button.disabled = edited == 0
	_changes.text = "%d unsaved change%s (marked *) · %d from factory" % [n, "" if n == 1 else "s", settings.diff(_id, settings.factory(_id)).size()]
	_summary.text = _summarise()


## What a spring's two numbers mean, so a floppy one is obvious before you see it.
static func describe_spring(hz: float, damp: float) -> String:
	if damp >= 1.0:
		return "no overshoot, settles in about %.1f s" % (4.7 * damp / (TAU * hz))
	return "overshoots %d%%, settles in about %.1f s" % [roundi(100.0 * exp(-PI * damp / sqrt(1.0 - damp * damp))), 4.0 / (damp * TAU * hz)]


func _summarise() -> String:
	var s := Game.rig_settings
	var pace := float(s.value(_id, "pace"))
	var damp := float(s.value(_id, "damp"))
	match _group():
		"Arms: swing & shake":
			return "Arms: %s." % describe_spring(s.value(_id, "follow/arm_hz"), s.value(_id, "follow/arm_damp"))
		"Thrusters":
			return "Thrusters: %s." % describe_spring(s.value(_id, "follow/thr_hz"), s.value(_id, "follow/thr_damp"))
		"Weight & character", "Body springs":
			return "Hips, with pace and damping applied: %s." % describe_spring(float(s.value(_id, "body/hips_hz")) * pace, float(s.value(_id, "body/hips_damp")) * damp)
		"Body reactions":
			return "Steering, with pace and damping applied: %s." % describe_spring(float(s.value(_id, "body/steer_hz")) * pace, float(s.value(_id, "body/steer_damp")) * damp)
		"Flames, soot & dust":
			return "Skate dust and soot only show on track, not in the preview."
		"Colours":
			return "Rivals of this kind update too, except their trim and glow."
	if Settings.pose_of(_group()) != "":
		return "The preview holds this pose. Swing, stride and springs carry on underneath." if player != null else "Pick the same pose on the bench to see it."
	return "Live preview. Applies to every %s on track." % _id.capitalize()


# ------------------------------------------------------------------ actions
func _source_message() -> String:
	var source := Settings.source_path(_id)
	var target := Settings.save_path(_id)
	if source.is_empty():
		return "Factory values loaded. Save to " + target
	if source != target and TuningStore.development_build():
		return "Local settings loaded (no shared file yet). Save to " + target + " to commit them."
	return "Loaded " + source + "\nSave destination: " + target


func _save() -> void:
	var err: Error = Game.rig_settings.save(_id)
	_refresh()
	if err == OK:
		_status.text = "Saved %s to %s. %s" % [_id.capitalize(), Settings.save_path(_id), "Ready to commit." if TuningStore.development_build() else "Local player settings."]
	else:
		_status.text = "Save failed (%s). Changes remain unsaved." % error_string(err)


func _save_all() -> void:
	var settings := Game.rig_settings
	var done := PackedStringArray()
	var failed := PackedStringArray()
	for id in RigFrames.ORDER:
		if settings.diff(id, settings.saved(id)).is_empty():
			continue
		if settings.save(id) == OK:
			done.append(id.capitalize())
		else:
			failed.append(id.capitalize())
	_refresh()
	_status.text = "Saved: " + ", ".join(done) if not done.is_empty() else "Nothing saved."
	if not failed.is_empty():
		_status.text += " Failed (still unsaved): " + ", ".join(failed)


func _revert() -> void:
	Game.rig_settings.restore(_id, Game.rig_settings.saved(_id))
	_status.text = "Restored last loaded or saved snapshot."


func _defaults() -> void:
	Game.rig_settings.restore(_id, Game.rig_settings.factory(_id))
	_status.text = "Factory values restored. Save to keep them."


func _import_local() -> void:
	if Game.rig_settings.import_local(_id):
		_status.text = "Local settings imported. Review, then Save to share. Original file is unchanged."
	else:
		_status.text = "No readable local settings found."


func _copy() -> void:
	var text := Game.rig_settings.report(_id)
	DisplayServer.clipboard_set(text)
	_status.text = "Copied change report to clipboard."
	print(text)


func _open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(Settings.save_path(_id)).get_base_dir())


func open() -> void:
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_preview()
	_refresh()
	if is_instance_valid(_focus) and _focus.is_visible_in_tree() and _focus.focus_mode != Control.FOCUS_NONE:
		_focus.grab_focus()
	else:
		_first.grab_focus()
	_scroll.set_deferred("scroll_vertical", DevMenu.rig_scroll)


func close() -> void:
	DevMenu.rig_scroll = _scroll.scroll_vertical
	_focus = get_viewport().gui_get_focus_owner()
	preview.stop()
	visible = false
	DevMenu.panel_closed()
