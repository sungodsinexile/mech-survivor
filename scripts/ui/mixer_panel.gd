extends CanvasLayer
## F8: the sound mixer, live while you play.
## Bus faders on top (whole groups: Music, Flight, Combat…), then every sound
## on the board with its own fader and a ▶ preview. Save writes straight back
## into sounds/sound_board.tscn and default_bus_layout.tres, the same files
## you can edit in the Godot editor, so there's one mix, not two.

const DB_MIN := -40.0
const DB_MAX := 12.0

var _panel: PanelContainer
var _list: VBoxContainer
var _status: Label
var _dirty := false


func _ready() -> void:
	layer = 21
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 12)
	_panel.custom_minimum_size = Vector2(560, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.95)
	sb.set_content_margin_all(10)
	sb.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var vb := VBoxContainer.new()
	_panel.add_child(vb)
	var title := Label.new()
	title.text = "SOUND MIXER  (F8 to close)   the game keeps running so you can hear it"
	vb.add_child(title)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	for b in [["Save mix", _save], ["Revert to saved", _revert], ["Sync audio files", _sync], ["Stop previews", _stop]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		hb.add_child(btn)
	_status = Label.new()
	_status.modulate = Color(0.7, 0.9, 1.0)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 540
	_status.text = "Faders are in dB: -6 is about half as loud, +6 about twice. Hover a name for what it is."
	vb.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(550, 780)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	visible = false


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()
	_header("BUSES (groups)")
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
		_header("(no sound board found)")
		return
	for cat in b.get_children():
		_header(String(cat.name).to_upper())
		var evs: Array[SoundEvent] = []
		b._collect(cat, evs)
		for e in evs:
			var n := String(e.name)
			var files := 0
			if e.stream is AudioStreamRandomizer:
				files = (e.stream as AudioStreamRandomizer).streams_count
			var tip := "%s\nfiles: %s_NN (%d)   bus: %s%s%s" % [e.notes, e.key, files, e.bus,
				"   positional" if e.positional else "", "   loop" if e.loop else ""]
			var ee := e
			_row(n + ("" if files > 0 else "  (no files)"), tip, e.volume_db,
				func(v): ee.volume_db = v,
				func(): Sfx.preview(n), Callable(), false, files == 0)


func _header(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1.0, 0.85, 0.5)
	_list.add_child(l)


func _row(label: String, tip: String, db: float, on_change: Callable, on_play: Callable, on_mute: Callable, muted: bool, missing: bool) -> void:
	var hb := HBoxContainer.new()
	_list.add_child(hb)
	var l := Label.new()
	l.text = label
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.custom_minimum_size.x = 170
	l.clip_text = true
	if missing:
		l.modulate = Color(1.0, 0.5, 0.45)
	hb.add_child(l)
	var sl := HSlider.new()
	sl.min_value = DB_MIN
	sl.max_value = DB_MAX
	sl.step = 0.5
	sl.value = db
	sl.custom_minimum_size.x = 230
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sl)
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
		pb.tooltip_text = "Preview at this level"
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


func _save() -> void:
	_status.text = Sfx.save_mix()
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
	_status.text = "%s\n(New files must be imported by the editor first. Save to keep.)" % r["message"]


func _stop() -> void:
	if Sfx.board != null:
		Sfx.board.stop_all()


func toggle() -> void:
	visible = not visible
	Game.ui_open = visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
	if visible:
		_rebuild()
		_status.text = "Unsaved changes." if _dirty else "Faders are in dB: -6 is about half as loud, +6 about twice. Hover a name for what it is."


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		toggle()
		get_viewport().set_input_as_handled()
