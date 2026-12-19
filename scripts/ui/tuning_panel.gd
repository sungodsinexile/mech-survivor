class_name TuningPanel
extends CanvasLayer
## F1: live sliders for every FlightTuning value.
## Save keeps your changes in user://tuning_changes.cfg (see TuningStore), which
## loads automatically every time the game starts. Copy puts a report of your
## changes on the clipboard, ready to paste to Claude.

var player: Node
var _panel: PanelContainer
var _rows := {}   # prop -> control
var _labels := {}
var _status: Label
var _changes: Label
var _base: Resource


func _ready() -> void:
	layer = 20
	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 12)
	_panel.custom_minimum_size = Vector2(470, 0)
	add_child(_panel)
	var vb := VBoxContainer.new()
	_panel.add_child(vb)
	var title := Label.new()
	title.text = "FLIGHT TUNING  (F1 to close)"
	vb.add_child(title)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	for b in [["Save", _save], ["Copy changes", _copy], ["Open folder", _open_folder]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		hb.add_child(btn)
	var hb2 := HBoxContainer.new()
	vb.add_child(hb2)
	for b in [["Undo unsaved", _revert], ["Baseline (repo values)", _defaults], ["Ink mode (haze ink)", _ink], ["Sound mixer (F8)", func():
			visible = false
			Sfx.mixer.toggle()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		hb2.add_child(btn)
	var en := Button.new()
	en.text = "Enemies: %s  (F2 / D-pad down)" % ("ON" if Game.enemies_enabled else "OFF")
	en.pressed.connect(func():
		Game.enemies_enabled = not Game.enemies_enabled
		Game.ui_open = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_tree().reload_current_scene())
	vb.add_child(en)
	_status = Label.new()
	_status.modulate = Color(0.7, 0.9, 1.0)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 460
	vb.add_child(_status)
	_changes = Label.new()
	_changes.modulate = Color(1.0, 0.85, 0.5)
	vb.add_child(_changes)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460, 760)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_base = TuningStore.baseline()
	_build_rows(list)
	_refresh()
	visible = false


func _build_rows(list: VBoxContainer) -> void:
	var t: Resource = player.tuning
	for prop in t.get_property_list():
		var usage: int = prop["usage"]
		if usage & PROPERTY_USAGE_CATEGORY or (usage & PROPERTY_USAGE_GROUP and str(prop["name"]) == "Resource"):
			continue
		if usage & PROPERTY_USAGE_GROUP:
			var h := Label.new()
			h.text = "— " + str(prop["name"]).to_upper()
			h.modulate = Color(1, 0.7, 0.35)
			list.add_child(h)
			continue
		if not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (usage & PROPERTY_USAGE_EDITOR):
			continue
		var pname: String = prop["name"]
		var row := HBoxContainer.new()
		list.add_child(row)
		var lab := Label.new()
		lab.text = pname
		lab.custom_minimum_size.x = 190
		lab.clip_text = true
		row.add_child(lab)
		if prop["type"] == TYPE_BOOL:
			var cb := CheckBox.new()
			cb.button_pressed = t.get(pname)
			cb.toggled.connect(func(on: bool): t.set(pname, on); player._recalc(); _refresh())
			row.add_child(cb)
			_rows[pname] = cb
		elif prop["type"] == TYPE_FLOAT:
			var lo := 0.0
			var hi := 100.0
			var step := 0.01
			if prop["hint"] == PROPERTY_HINT_RANGE:
				var parts: PackedStringArray = str(prop["hint_string"]).split(",")
				lo = float(parts[0])
				hi = float(parts[1])
				if parts.size() > 2:
					step = float(parts[2])
			var sl := HSlider.new()
			sl.min_value = lo
			sl.max_value = hi
			sl.step = step
			sl.value = t.get(pname)
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.custom_minimum_size.x = 170
			var val := Label.new()
			val.custom_minimum_size.x = 60
			val.text = _fmt(sl.value)
			sl.value_changed.connect(func(v: float): t.set(pname, v); val.text = _fmt(v); player._recalc(); _refresh())
			row.add_child(sl)
			row.add_child(val)
			_rows[pname] = sl
		_labels[pname] = lab


func _fmt(v: float) -> String:
	return ("%.0f" % v) if absf(v) >= 100.0 else ("%.2f" % v)


func _sync() -> void:
	for pname in _rows:
		var ctl: Control = _rows[pname]
		if ctl is HSlider:
			(ctl as HSlider).set_value_no_signal(player.tuning.get(pname))
			var val: Label = ctl.get_parent().get_child(2)
			val.text = _fmt(player.tuning.get(pname))
		elif ctl is CheckBox:
			(ctl as CheckBox).set_pressed_no_signal(player.tuning.get(pname))
	player._recalc()


## Marks changed rows and shows how many changes are unsaved vs saved.
func _refresh() -> void:
	var n := 0
	for pname in _rows:
		var changed: bool = TuningStore._differs(_base.get(pname), player.tuning.get(pname))
		(_labels[pname] as Label).modulate = Color(1.0, 0.8, 0.35) if changed else Color.WHITE
		(_labels[pname] as Label).text = ("* " if changed else "") + pname
		if changed:
			n += 1
	_changes.text = "%d value%s changed from baseline (marked *)" % [n, "" if n == 1 else "s"]


func _save() -> void:
	var res := TuningStore.save(player.tuning)
	if res["ok"]:
		_status.text = "Saved %d change%s. They load automatically every time the game starts.\n%s" % [res["count"], "" if res["count"] == 1 else "s", res["path"]]
		Game.say("TUNING SAVED — %d changes" % res["count"], Color(0.6, 1.0, 0.7))
	else:
		_status.text = "Save FAILED (error %d) — use Copy changes and paste them to Claude" % res["err"]
	print("[tuning] ", _status.text)


func _copy_from(src: Resource) -> void:
	for pname in _rows:
		player.tuning.set(pname, src.get(pname))
	_sync()
	_refresh()


func _revert() -> void:
	var t := TuningStore.baseline()
	TuningStore.apply_saved(t, true)
	_copy_from(t)
	_status.text = "Back to your last save"


func _defaults() -> void:
	_copy_from(TuningStore.baseline())
	_status.text = "Baseline values (press Save to make this stick, which clears your saved changes)"


func _copy() -> void:
	var txt := TuningStore.report(player.tuning)
	DisplayServer.clipboard_set(txt)
	_status.text = "Copied to clipboard — paste it to Claude:\n" + txt
	print(txt)


func _ink() -> void:
	var ev := InputEventAction.new()
	ev.action = "cycle_ink"
	ev.pressed = true
	Input.parse_input_event(ev)
	_status.text = "Ink mode: " + Game.INK_NAMES[(Game.ink_mode + 1) % Game.INK_NAMES.size()] + " (style 5 only)"


func _open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path("user://"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_tuning"):
		visible = not visible
		Game.ui_open = visible
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
