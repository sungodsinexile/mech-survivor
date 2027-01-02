extends CanvasLayer
## Esc menu → Tuning → Sound mixer: live controls and sound previews.
## Choose bus faders (whole groups: Music, Flight, Combat…) or individual
## sounds by category, with faders and previews. Save writes straight back
## into sounds/sound_board.tscn and default_bus_layout.tres, the same files
## you can edit in the Godot editor, so there's one mix, not two.

const DB_MIN := -40.0
const DB_MAX := 12.0

var _panel: PanelContainer
var _list: VBoxContainer
var _status: Label
var _dirty := false
var _category: OptionButton
var _scroll: ScrollContainer
var _sections: Array[VBoxContainer] = []
var _first: Button
var _last_scroll := 0


func _ready() -> void:
	layer = 21
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.95)
	sb.set_content_margin_all(10)
	sb.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_left = 12
	_panel.offset_top = 12
	_panel.offset_right = 540
	_panel.offset_bottom = -12
	var vb := VBoxContainer.new()
	_panel.add_child(vb)
	var title := Label.new()
	title.text = "SOUND MIXER"
	vb.add_child(title)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	for b in [["Back", func(): close(); DevMenu.open()], ["Save mix", _save], ["Revert", _revert]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		hb.add_child(btn)
		if _first == null:
			_first = btn
	var tools := HBoxContainer.new()
	vb.add_child(tools)
	for item in [["Sync audio files", _sync], ["Stop previews", _stop]]:
		var btn := Button.new()
		btn.text = item[0]
		btn.pressed.connect(item[1])
		tools.add_child(btn)
	_category = OptionButton.new()
	_category.item_selected.connect(_show_group)
	vb.add_child(_category)
	_status = Label.new()
	_status.modulate = Color(0.7, 0.9, 1.0)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Faders are in dB: -6 is about half as loud, +6 about twice. Hover a name for what it is."
	vb.add_child(_status)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	visible = false


func _rebuild() -> void:
	var selected := _category.get_item_text(_category.selected) if _category.selected >= 0 else "Buses"
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_sections.clear()
	_category.clear()
	_header("Buses")
	for i in AudioServer.bus_count:
		var bname := AudioServer.get_bus_name(i)
		var depth := 0
		var send := AudioServer.get_bus_send(i)
		while send != "" and send != "Master" and AudioServer.get_bus_index(send) >= 0:
			depth += 1
			send = AudioServer.get_bus_send(AudioServer.get_bus_index(send))
		if bname != "Master":
			depth += 1
		var idx := i
		_row("  ".repeat(depth) + bname, "", AudioServer.get_bus_volume_db(i),
			func(v): AudioServer.set_bus_volume_db(idx, v),
			Callable(), func(m): AudioServer.set_bus_mute(idx, m), AudioServer.is_bus_mute(idx), false)
	var b: SoundBoard = Sfx.board
	if b == null:
		var notice := Label.new()
		notice.text = "No sound board found. Bus levels are still available."
		_sections[0].add_child(notice)
		_show_group(0)
		return
	for cat in b.get_children():
		var evs: Array[SoundEvent] = []
		b._collect(cat, evs)
		if cat is SoundEvent:
			evs.push_front(cat)
		if evs.is_empty():
			continue
		_header(String(cat.name))
		for e in evs:
			var n := String(e.name)
			var files := 1 if e.stream != null else 0
			if e.stream is AudioStreamRandomizer:
				files = (e.stream as AudioStreamRandomizer).streams_count
			var tip := "%s\nfiles: %s_NN (%d)   bus: %s%s%s" % [e.notes, e.key, files, e.bus,
				"   positional" if e.positional else "", "   loop" if e.loop else ""]
			var synth := files > 0 and SoundFiles.is_synth(e.stream)
			if e.stand_in:
				tip += "\nStand-in: borrowing %s_NN at pitch %.2f until this has files of its own." % [e.borrow, e.pitch_scale]
			elif synth:
				tip += "\nStand-in: made by code (scripts/audio/sound_synth.gd) until this has files of its own."
			var ee := e
			_row(n + ("  (no files)" if files == 0 else ("  · stand-in" if e.stand_in or synth else "")), tip, e.volume_db,
				func(v): ee.volume_db = v,
				func(): Sfx.preview(n), Callable(), false, files == 0)

	var index := 0
	for i in _category.item_count:
		if _category.get_item_text(i) == selected:
			index = i
	_show_group(index)


func _header(group_name: String) -> void:
	_category.add_item(group_name)
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 12)
	_list.add_child(section)
	_sections.append(section)


func _show_group(index: int) -> void:
	_category.select(index)
	for i in _sections.size():
		_sections[i].visible = i == index
	_scroll.scroll_vertical = 0


func _row(label: String, tip: String, db: float, on_change: Callable, on_play: Callable, on_mute: Callable, muted: bool, missing: bool) -> void:
	var row := VBoxContainer.new()
	DevMenu.stripe(row, _sections.back().get_child_count())
	_sections.back().add_child(row)
	var hb := HBoxContainer.new()
	row.add_child(hb)
	var l := Label.new()
	l.text = label
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if missing:
		l.modulate = Color(1.0, 0.5, 0.45)
	hb.add_child(l)
	var sl := HSlider.new()
	sl.min_value = DB_MIN
	sl.max_value = DB_MAX
	sl.step = 0.5
	sl.value = db
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val := Label.new()
	val.text = "%+.1f dB" % db
	val.custom_minimum_size.x = 70
	hb.add_child(val)
	sl.value_changed.connect(func(v):
		on_change.call(v)
		val.text = "%+.1f dB" % v
		_dirty = true)
	if on_play.is_valid():
		var pb := Button.new()
		pb.text = "▶"
		pb.tooltip_text = "No audio files available" if missing else "Preview at this level"
		pb.disabled = missing
		pb.pressed.connect(on_play)
		hb.add_child(pb)
	if on_mute.is_valid():
		var mb := CheckBox.new()
		mb.text = "mute"
		mb.button_pressed = muted
		mb.toggled.connect(func(m):
			on_mute.call(m)
			_dirty = true)
		hb.add_child(mb)
	row.add_child(sl)


func _save() -> void:
	_status.text = Sfx.save_mix()
	if _status.text.begins_with("Saved to "):
		_dirty = false


func _revert() -> void:
	Sfx.load_bus_layout()
	Sfx.load_board()
	_rebuild()
	_dirty = false
	_status.text = "Back to the saved mix."


func _sync() -> void:
	if Sfx.board == null:
		return
	var r: Dictionary = Sfx.board.sync()
	Sfx.load_board_events()
	_rebuild()
	_dirty = true
	_status.text = "Audio synced: %d added, %d missing. See output for file details. Import new files in the editor first; save to keep." % [r["added"].size(), r["missing"].size()]


func _stop() -> void:
	if Sfx.board != null:
		Sfx.board.stop_all()


func open() -> void:
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rebuild()
	_status.text = "Unsaved changes." if _dirty else "Faders are in dB: -6 is about half as loud, +6 about twice. Hover a name for what it is."
	_first.grab_focus()
	_scroll.set_deferred("scroll_vertical", _last_scroll)


func close() -> void:
	_last_scroll = _scroll.scroll_vertical
	visible = false
	DevMenu.panel_closed()


func toggle() -> void:
	if visible:
		close()
	else:
		open()
