class_name TuningPanel
extends CanvasLayer
## F1: live sliders for every MechTuning value. Save writes to the .tres so your
## tuning survives (works when running from the editor).

var player: PlayerMech
var _panel: PanelContainer
var _rows := {}   # prop -> control
var _status: Label


func _ready() -> void:
	layer = 20
	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 12)
	_panel.custom_minimum_size = Vector2(470, 0)
	add_child(_panel)
	var vb := VBoxContainer.new()
	_panel.add_child(vb)
	var title := Label.new()
	title.text = "MECH TUNING  (F1 to close)"
	vb.add_child(title)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	for b in [["Save to .tres", _save], ["Revert", _revert], ["Defaults", _defaults], ["Copy", _copy]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		hb.add_child(btn)
	_status = Label.new()
	_status.modulate = Color(0.7, 0.9, 1.0)
	vb.add_child(_status)
	var spawn_label := Label.new()
	spawn_label.text = "SPAWN SALVAGE in front of you (random quality)"
	spawn_label.modulate = Color(1, 0.7, 0.35)
	vb.add_child(spawn_label)
	var grid := GridContainer.new()
	grid.columns = 4
	vb.add_child(grid)
	for kind in Loot.KINDS:
		var btn := Button.new()
		btn.text = Loot.KIND_NAMES[kind]
		btn.pressed.connect(_spawn.bind("weapon", kind))
		grid.add_child(btn)
	for spec in [["Reverse-Joint Legs", "FRAME", "Reverse-Joint"], ["Random Legs", "FRAME", ""], ["Random Booster", "BOOSTER", ""], ["Random Generator", "GENERATOR", ""]]:
		var btn := Button.new()
		btn.text = spec[0]
		btn.pressed.connect(_spawn.bind(spec[1], spec[2]))
		grid.add_child(btn)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460, 620)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_build_rows(list)
	visible = false


func _build_rows(list: VBoxContainer) -> void:
	var t := player.tuning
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
			cb.toggled.connect(func(on: bool): t.set(pname, on); player._recalc())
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
			sl.value_changed.connect(func(v: float): t.set(pname, v); val.text = _fmt(v); player._recalc())
			row.add_child(sl)
			row.add_child(val)
			_rows[pname] = sl


func _spawn(what: String, which: String) -> void:
	var item: Resource
	if what == "weapon":
		item = Loot.roll_weapon(Game.rng, which)
	else:
		item = Loot.roll_part(Game.rng, what, which)
	var fwd := Basis(Vector3.UP, player.rig.yaw) * Vector3.FORWARD
	Pickup.spawn(get_tree().current_scene, player.global_position + fwd * 5.0 + Vector3.UP * 2.0, item)
	_status.text = "Spawned " + str(item.get("display_name"))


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


func _save() -> void:
	var path := player.tuning.resource_path
	if path == "" or not path.begins_with("res://"):
		path = "res://data/mech_tuning.tres"
	var err := ResourceSaver.save(player.tuning, path)
	if err != OK:
		path = "user://mech_tuning.tres"
		err = ResourceSaver.save(player.tuning, path)
	_status.text = ("Saved to " + path) if err == OK else ("Save failed (%d)" % err)


func _copy_from(src: Resource) -> void:
	for pname in _rows:
		player.tuning.set(pname, src.get(pname))
	_sync()


func _revert() -> void:
	var path := player.tuning.resource_path
	if path == "":
		_status.text = "Nothing saved to revert to"
		return
	_copy_from(ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE))
	_status.text = "Reverted to " + path


func _defaults() -> void:
	_copy_from(MechTuning.new())
	_status.text = "Script defaults (not saved)"


func _copy() -> void:
	var txt := ""
	for pname in _rows:
		txt += "%s = %s\n" % [pname, str(player.tuning.get(pname))]
	DisplayServer.clipboard_set(txt)
	_status.text = "Copied %d values to clipboard" % _rows.size()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_tuning"):
		visible = not visible
		Game.ui_open = visible
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
