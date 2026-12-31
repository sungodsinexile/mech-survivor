extends Node
## Sound. An autoload ("Sfx").
##
## Every sound is a SoundEvent node on the sound board (sounds/sound_board.tscn):
## its volume, bus, variants, polyphony, pitch jitter and so on live there, and
## you mix them in the editor or live in game with the mixer (Esc menu). Game code only
## names the sound: Sfx.play("punch"), or Sfx.play("clang", where).
## Loops (engine, wind, booster, drift) are driven here from the racer's state.
## A sound with no files is just silent.
##
## Many sounds are still stand-ins: another sound's recording, repitched, trimmed and
## sent through an effect bus (see SoundEvent), or made from tones and noise by
## SoundSynth. RaceAudio (scripts/audio/race_audio.gd) listens to the race and
## decides when most of them play.

const BOARD_PATH := "res://sounds/sound_board.tscn"
const USER_BOARD := "user://sound_board.tscn"
const BUS_PATH := "res://default_bus_layout.tres"
const USER_BUS := "user://bus_layout.tres"
const MUSIC_FADE := 4.0
## A sound with no files yet plays this one instead (so new attacks aren't silent).
const FALLBACK := {"scrape": "clang", "land": "dodge", "land_hard": "crash", "jump": "dodge", "quick_boost": "dodge", "countdown": "perfect_dodge", "go": "boost_kick", "lap": "perfect_dodge", "best_lap": "drift_boost", "fall": "player_death", "lateral_thrust": "dodge", "shove_hit": "heavy", "blade_hit": "heavy",
	"interloper_brake": "scrape", "interloper_arrival": "boost_kick",
	"interloper_run": "go", "interloper_charge": "dash",
	"interloper_counter": "crash", "interloper_hit": "clang"}

var board: SoundBoard
var events := {}          # name -> SoundEvent
var _voices := {}         # name -> Array of live 3D players
var _loops := {}          # name -> player (2D or 3D)
var _music: Array[AudioStreamPlayer] = []
var _music_i := 0
var _music_last := -1
var _now := 0.0
var _prev_over := 0.0
var enabled := true
var mixer: CanvasLayer
var race_audio: RaceAudio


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
	race_audio = RaceAudio.new()
	add_child(race_audio)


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
	race_audio.rest_effects()   # don't save a tunnel's echo into the mix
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
	# Runtime saves can strip the project reference from a freshly generated layout.
	var layout_uid := ResourceLoader.get_resource_uid(lp) if FileAccess.file_exists(lp) else -1
	var err2 := ResourceSaver.save(AudioServer.generate_bus_layout(), lp)
	if err2 == OK and layout_uid != -1:
		err2 = ResourceSaver.set_uid(lp, layout_uid)
	if err != OK or err2 != OK:
		return "Save failed (errors %d, %d)." % [err, err2]
	return "Saved to %s and %s." % [bp, lp]


func ev(event_name: String) -> SoundEvent:
	return events.get(event_name)


func has_sound(event_name: String) -> bool:
	var e := ev(event_name)
	if e == null or e.stream == null:
		return false
	return not (e.stream is AudioStreamRandomizer) or (e.stream as AudioStreamRandomizer).streams_count > 0


## A one-shot. pos: where it happens, for positional sounds (ignored otherwise).
func play(event_name: String, pos: Variant = null, extra_db := 0.0, pitch := 1.0) -> Node:
	if not has_sound(event_name) and FALLBACK.has(event_name):
		event_name = FALLBACK[event_name]
	if not enabled or not has_sound(event_name):
		return null
	var e := ev(event_name)
	if _now - e.last_play < e.min_gap:
		return null
	e.last_play = _now
	if e.stream is AudioStreamRandomizer:
		(e.stream as AudioStreamRandomizer).random_pitch = 1.0 + e.pitch_jitter
	for other in e.also:
		if other != event_name:
			play(other, pos, extra_db, pitch)
	var in_world := e.positional and pos is Vector3
	if not in_world and not e.trimmed() and is_zero_approx(extra_db) and is_equal_approx(pitch, 1.0):
		e.play()
		return e
	return _voice(e, pos if in_world else null, extra_db, pitch)


## A throwaway player for one shot: placed in the world, or with its own level, pitch or length.
func _voice(e: SoundEvent, pos: Variant, extra_db: float, pitch: float) -> Node:
	var event_name := String(e.name)
	var live: Array = (_voices.get(event_name, []) as Array).filter(func(v): return is_instance_valid(v) and v.playing)
	if live.size() >= e.max_polyphony:
		live.pop_front().queue_free()
	var p: Node
	if pos is Vector3:
		p = _placed(e, 0.8)
	else:
		p = AudioStreamPlayer.new()
	p.stream = e.stream
	p.bus = e.bus
	p.volume_db = e.volume_db + extra_db
	p.pitch_scale = clampf(e.pitch_scale * pitch, 0.2, 4.0)
	add_child(p)
	if pos is Vector3:
		p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play(e.start_point())
	if e.cut > 0.0:
		var tw := p.create_tween()
		tw.tween_interval(e.cut)
		tw.tween_property(p, "volume_db", p.volume_db - 50.0, e.release)
		tw.tween_callback(p.queue_free)
	live.append(p)
	_voices[event_name] = live
	return p


func _placed(e: SoundEvent, panning: float) -> AudioStreamPlayer3D:
	var p3 := AudioStreamPlayer3D.new()
	p3.unit_size = e.range_m * 0.12
	p3.max_distance = e.range_m * 6.0
	p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p3.panning_strength = panning
	p3.max_db = 6.0
	p3.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return p3


## Preview from the mixer: flat, at the board level (loops for a few seconds).
func preview(event_name: String) -> void:
	if not has_sound(event_name):
		return
	var e := ev(event_name)
	if event_name == "music":
		_start_track(true)
		return
	e.stop()
	if not e.loop:
		e.last_play = -99.0
		play(event_name)
		return
	e.play()
	get_tree().create_timer(4.0, true, false, true).timeout.connect(func(): if is_instance_valid(e): e.stop())


func _loop(event_name: String, is_3d: bool, who := "") -> Node:
	var id := event_name + who
	if _loops.has(id) and is_instance_valid(_loops[id]):
		return _loops[id]
	if not has_sound(event_name):
		return null
	var e := ev(event_name)
	var st: AudioStream = e.stream
	if st is AudioStreamRandomizer:
		var r := st as AudioStreamRandomizer
		st = r.get_stream(randi() % r.streams_count)
	st = _looped(st)
	var p: Node
	if is_3d:
		p = _placed(e, 0.6)
	else:
		p = AudioStreamPlayer.new()
	p.stream = st
	p.bus = e.bus
	p.volume_db = -80.0
	p.set_meta("level_db", -80.0)
	add_child(p)
	_loops[id] = p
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


## Set a loop's level (0..1, on top of its board volume) and pitch. The same loop can
## run on several machines at once: give each its own `who`.
func set_loop(event_name: String, level: float, pitch := 1.0, pos: Variant = null, who := "") -> void:
	if not enabled:
		level = 0.0
	if level <= 0.001 and not _loops.has(event_name + who):
		return
	var e := ev(event_name)
	if e == null:
		return
	var p := _loop(event_name, e.positional and pos is Vector3, who)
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
	p.pitch_scale = clampf(pitch * e.pitch_scale, 0.2, 4.0)
	if level > 0.001 and not p.playing:
		# Rivals start at different points, or several copies of one engine would phase.
		p.play(e.start_point())
	elif level <= 0.001 and p.playing and cur < -60.0:
		p.stop()


## Is this loop audible, or still fading?
func loop_live(event_name: String, who := "") -> bool:
	var p = _loops.get(event_name + who)
	return is_instance_valid(p) and p.playing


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
	race_audio.drive_loops(pl, dt)


func _drive_racer(pl: RacerMech) -> void:
	var t := pl.tuning
	var sp := pl.speed()
	var k := clampf(sp / maxf(t.top_speed, 1.0), 0.0, 1.4)
	var th := pl.throttle_in
	var voice := RaceAudio.voice(pl)
	set_loop("engine_cruise", lerpf(0.45, 1.0, k) * (0.6 + 0.4 * th), (0.75 + 0.45 * k) * voice)
	set_loop("engine_boost", smoothstep(0.1, 0.9, th) * smoothstep(0.2, 0.8, k) + (0.7 if pl.boosting else 0.0), (0.8 + 0.35 * k) * voice * race_audio.strain())
	# Wind is speed alone. The first part is full near 300 km/h; the extra carries on from there.
	var rush := SpeedSense.extra(sp) * Game.fx_settings.number("sense_wind")
	set_loop("wind", smoothstep(0.2, 1.2, k) + 0.6 * rush, 0.85 + 0.25 * k + 0.35 * rush)
	set_loop("cockpit", 1.0)
	set_loop("drift", 1.0 if pl.drifting and pl.drift_t > 0.08 else 0.0, 0.9 + 0.2 * k)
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


var _playlist_owner: Node

func hold_playlist(scene: Node, hold: bool) -> void:
	_playlist_owner = scene if hold else null
	for channel in _music: channel.stream_paused = hold

func _drive_music(dt: float) -> void:
	if is_instance_valid(_playlist_owner) and _playlist_owner.is_inside_tree(): return
	for channel in _music:
		if channel.stream_paused: channel.stream_paused = false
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
