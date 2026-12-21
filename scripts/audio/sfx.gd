extends Node
## Sound. An autoload ("Sfx").
##
## Every sound is a SoundEvent node on the sound board (sounds/sound_board.tscn):
## its volume, bus, variants, polyphony, pitch jitter and so on live there, and
## you mix them in the editor or live in game with the mixer (Esc menu). Game code only
## names the sound: Sfx.play("punch"), or Sfx.play("clang", where).
## Loops (engine, wind, booster, drift) are driven here from the racer's state.
## A sound with no files is just silent.

const BOARD_PATH := "res://sounds/sound_board.tscn"
const USER_BOARD := "user://sound_board.tscn"
const BUS_PATH := "res://default_bus_layout.tres"
const USER_BUS := "user://bus_layout.tres"
const MUSIC_FADE := 4.0
## A sound with no files yet plays this one instead (so new attacks aren't silent).
const FALLBACK := {"scrape": "hit", "land": "dodge", "land_hard": "crash", "jump": "dodge", "quick_boost": "dodge", "countdown": "perfect_dodge", "go": "boost_kick", "lap": "perfect_dodge", "best_lap": "drift_boost", "fall": "player_death", "jets": "engine_boost"}

var board: SoundBoard
var events := {}          # name -> SoundEvent
var _voices := {}         # name -> Array of live 3D players
var _loops := {}          # name -> player (2D or 3D)
var _music: Array[AudioStreamPlayer] = []
var _music_i := 0
var _music_last := -1
var _now := 0.0
var _threat_prev := {}
var _prev_over := 0.0
var enabled := true
var mixer: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_bus_layout()
	load_board()
	for i in 2:
		var mp := AudioStreamPlayer.new()
		mp.bus = "Music"
		mp.volume_db = -80.0
		mp.set_meta("lvl", 0.0)
		add_child(mp)
		_music.append(mp)
	mixer = preload("res://scripts/ui/mixer_panel.gd").new()
	add_child(mixer)


## Exported builds can't write into the project, so their saved mix lives in user://.
static func _editor_build() -> bool:
	return OS.has_feature("editor")


func load_bus_layout() -> void:
	var path := USER_BUS if not _editor_build() and FileAccess.file_exists(USER_BUS) else BUS_PATH
	if ResourceLoader.exists(path):
		var lay = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if lay is AudioBusLayout:
			AudioServer.set_bus_layout(lay)
	for b in ["Music", "SFX"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)


func load_board() -> void:
	if board != null and is_instance_valid(board):
		remove_child(board)
		board.queue_free()
	events.clear()
	for k in _loops:
		if is_instance_valid(_loops[k]):
			_loops[k].queue_free()
	_loops.clear()
	var path := USER_BOARD if not _editor_build() and FileAccess.file_exists(USER_BOARD) else BOARD_PATH
	if not ResourceLoader.exists(path):
		push_warning("No sound board at %s: silent" % path)
		return
	var ps = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	if not ps is PackedScene:
		return
	board = ps.instantiate()
	add_child(board)
	load_board_events()


func load_board_events() -> void:
	events.clear()
	if board == null:
		return
	for e in board.events():
		events[String(e.name)] = e


## Write the current mix back into the board scene and the bus layout.
func save_mix(board_to := "", bus_to := "") -> String:
	if board == null:
		return "No board loaded."
	for e in board.events():
		e.stop()
		e.playing = false
	var ps := PackedScene.new()
	var sfp := board.scene_file_path
	board.scene_file_path = ""   # (or it would be saved as an instance of itself)
	var err := ps.pack(board)
	board.scene_file_path = sfp
	if err != OK:
		return "Couldn't pack the board (error %d)." % err
	var bp := board_to if board_to != "" else (BOARD_PATH if _editor_build() else USER_BOARD)
	var lp := bus_to if bus_to != "" else (BUS_PATH if _editor_build() else USER_BUS)
	err = ResourceSaver.save(ps, bp)
	var err2 := ResourceSaver.save(AudioServer.generate_bus_layout(), lp)
	if err != OK or err2 != OK:
		return "Save failed (errors %d, %d)." % [err, err2]
	return "Saved to %s and %s." % [bp, lp]


func ev(name: String) -> SoundEvent:
	return events.get(name)


func has_sound(name: String) -> bool:
	var e := ev(name)
	if e == null or e.stream == null:
		return false
	return not (e.stream is AudioStreamRandomizer) or (e.stream as AudioStreamRandomizer).streams_count > 0


## A one-shot. pos: where it happens, for positional sounds (ignored otherwise).
func play(name: String, pos: Variant = null, extra_db := 0.0, _unused := 0.0) -> Node:
	if not has_sound(name) and FALLBACK.has(name):
		name = FALLBACK[name]
	if not enabled or not has_sound(name):
		return null
	var e := ev(name)
	if _now - e.last_play < e.min_gap:
		return null
	e.last_play = _now
	if e.stream is AudioStreamRandomizer:
		(e.stream as AudioStreamRandomizer).random_pitch = 1.0 + e.pitch_jitter
	if e.positional and pos is Vector3:
		var live: Array = (_voices.get(name, []) as Array).filter(func(p): return is_instance_valid(p) and p.playing)
		if live.size() >= e.max_polyphony:
			live.pop_front().queue_free()
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = e.stream
		p3.bus = e.bus
		p3.volume_db = e.volume_db + extra_db
		p3.unit_size = e.range_m * 0.12
		p3.max_distance = e.range_m * 6.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.panning_strength = 0.8
		add_child(p3)
		p3.global_position = pos
		p3.finished.connect(p3.queue_free)
		p3.play()
		live.append(p3)
		_voices[name] = live
		return p3
	e.play()
	return e


## Preview from the mixer: flat, at the board level (loops for a few seconds).
func preview(name: String) -> void:
	if not has_sound(name):
		return
	var e := ev(name)
	if name == "music":
		_start_track(true)
		return
	e.stop()
	e.play()
	if e.loop:
		get_tree().create_timer(4.0, true, false, true).timeout.connect(func(): if is_instance_valid(e): e.stop())


func _loop(name: String, is_3d: bool) -> Node:
	if _loops.has(name) and is_instance_valid(_loops[name]):
		return _loops[name]
	if not has_sound(name):
		return null
	var e := ev(name)
	var st: AudioStream = e.stream
	if st is AudioStreamRandomizer:
		var r := st as AudioStreamRandomizer
		st = r.get_stream(randi() % r.streams_count)
	st = _looped(st)
	var p: Node
	if is_3d:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = e.range_m * 0.12
		p3.max_distance = e.range_m * 6.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.panning_strength = 0.6
		p = p3
	else:
		p = AudioStreamPlayer.new()
	p.stream = st
	p.bus = e.bus
	p.volume_db = -80.0
	p.set_meta("level_db", -80.0)
	add_child(p)
	_loops[name] = p
	return p


func _looped(st: AudioStream) -> AudioStream:
	var s := st.duplicate()
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	elif s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	return s


## Set a loop's level (0..1, on top of its board volume) and pitch.
func set_loop(name: String, level: float, pitch := 1.0, pos: Variant = null) -> void:
	if not enabled:
		level = 0.0
	if level <= 0.001 and not _loops.has(name):
		return
	var e := ev(name)
	if e == null:
		return
	var p := _loop(name, e.positional and pos is Vector3)
	if p == null:
		return
	if pos is Vector3 and p is Node3D:
		(p as Node3D).global_position = pos
	var target := linear_to_db(maxf(level, 0.0001))
	var cur: float = p.get_meta("level_db")
	cur = lerpf(cur, target, 0.25) if cur > -70.0 else target
	p.set_meta("level_db", cur)
	p.volume_db = e.volume_db + cur   # the board's volume, live
	p.bus = e.bus
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	if level > 0.001 and not p.playing:
		p.play()
	elif level <= 0.001 and p.playing and cur < -60.0:
		p.stop()


func stop_all_loops() -> void:
	for n in _loops:
		if is_instance_valid(_loops[n]):
			_loops[n].stop()
			_loops[n].set_meta("level_db", -80.0)


func _process(dt: float) -> void:
	_now += dt
	_drive_music(dt)
	var pl := Game.player() as RacerMech
	if pl == null or not is_instance_valid(pl) or not pl.is_inside_tree():
		stop_all_loops()
		return
	_drive_racer(pl)


func _drive_racer(pl: RacerMech) -> void:
	var t := pl.tuning
	var sp := pl.speed()
	var k := clampf(sp / maxf(t.top_speed, 1.0), 0.0, 1.4)
	var th := pl.throttle_in
	set_loop("engine_cruise", lerpf(0.45, 1.0, k) * (0.6 + 0.4 * th), 0.75 + 0.45 * k)
	set_loop("engine_boost", smoothstep(0.1, 0.9, th) * smoothstep(0.2, 0.8, k) + (0.7 if pl.jetting or pl.boosting else 0.0), 0.8 + 0.35 * k)
	set_loop("wind", smoothstep(0.2, 1.2, k), 0.85 + 0.25 * k)
	set_loop("cockpit", 1.0)
	set_loop("drift", 1.0 if pl.drifting and pl.drift_t > 0.08 else (0.6 if pl.grounded and pl.slip > 0.25 and sp > 20.0 else 0.0), 0.9 + 0.2 * k)
	# The burner lighting as you crest 70% throttle.
	if th > 0.7 and _prev_over <= 0.7:
		play("boost_kick")
	_prev_over = th


func _music_tracks() -> Array:
	var e := ev("music")
	if e == null or not e.stream is AudioStreamRandomizer:
		return []
	var r := e.stream as AudioStreamRandomizer
	var out := []
	for i in r.streams_count:
		out.append(r.get_stream(i))
	return out


func _drive_music(dt: float) -> void:
	var e := ev("music")
	if e == null or _music_tracks().is_empty():
		return
	var cur := _music[_music_i]
	if not cur.playing:
		_start_track()
		return
	var left := cur.stream.get_length() - cur.get_playback_position()
	if left < MUSIC_FADE and not _music[1 - _music_i].playing:
		_start_track()
	for i in 2:
		var p := _music[i]
		var lvl: float = p.get_meta("lvl", 0.0)
		lvl = move_toward(lvl, 1.0 if i == _music_i else 0.0, dt / MUSIC_FADE)
		p.set_meta("lvl", lvl)
		p.volume_db = e.volume_db + linear_to_db(maxf(lvl, 0.0001))   # the board's volume, live
		p.bus = e.bus
		if i != _music_i and lvl <= 0.0 and p.playing:
			p.stop()


func _start_track(now := false) -> void:
	var tracks := _music_tracks()
	if tracks.is_empty():
		return
	var i := randi() % tracks.size()
	if tracks.size() > 1 and i == _music_last:
		i = (i + 1) % tracks.size()
	_music_last = i
	var nxt := 1 - _music_i if _music[_music_i].playing else _music_i
	var p := _music[nxt]
	p.stream = tracks[i]
	p.set_meta("lvl", 1.0 if now else 0.0)
	p.play()
	_music_i = nxt
