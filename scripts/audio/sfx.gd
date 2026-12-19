extends Node
## Sound. An autoload ("Sfx").
##
## Files: drop them anywhere in the project (audio/ is the tidy place) named
## <key>_NN.<ext> (wav, ogg, mp3), e.g. punch_01.wav … punch_04.wav. Every file whose name minus its
## trailing _NN matches a key is a variant of it, picked at random (never the
## same one twice in a row). A missing file is simply silent, so the game runs
## with any subset of the list.
##
## Game code calls a logical event (Sfx.play("punch")); EVENTS maps it to a
## file key and a mix. Loops (engine, wind, gun, the Cutter) are driven here
## from game state every frame, so gameplay code doesn't manage them.
##
## Mix: every event's volume is in EVENTS, in dB. Buses: Music, SFX.

const AUDIO_DIR := "res://"
const SKIP_DIRS := ["tests", "docs", "tools", "addons"]
const EXTS := ["wav", "ogg", "mp3"]

## event: [file key, volume dB, pitch jitter, min gap s, max voices]
const EVENTS := {
	# flight
	"dodge": ["boost_start", -4.0, 0.08, 0.05, 3],
	"crash": ["crash", 0.0, 0.06, 0.25, 2],
	# combat
	"dash": ["attack_boost", -9.0, 0.1, 0.04, 3],
	"punch": ["punch", -1.0, 0.07, 0.03, 5],
	"heavy": ["hard_punch", 1.0, 0.05, 0.05, 3],
	"clang": ["clang", -3.0, 0.08, 0.06, 3],
	"enemy_explode": ["small_explosion", -2.0, 0.08, 0.03, 6],
	# you
	"player_hit": ["player_hit", 0.0, 0.05, 0.12, 2],
	"big_hit": ["huge_impact", 3.0, 0.03, 0.3, 2],
	"perfect_dodge": ["witch_time", 0.0, 0.0, 0.3, 1],
	# enemies
	"tell": ["dodge_alarm", -6.0, 0.0, 0.35, 2],
	# the Cutter
	"breakthrough": ["wall_fall", 4.0, 0.0, 1.0, 1],
	"vent_warn": ["vent", -2.0, 0.06, 0.2, 4],
	"weak_open": ["confirm_target", -4.0, 0.0, 0.08, 3],
	"weak_destroyed": ["explosion_flames", 2.0, 0.05, 0.1, 3],
	"mouth_open": ["mouth_open", 4.0, 0.0, 1.0, 1],
	"slam_warning": ["big_attack_warning", 2.0, 0.0, 0.5, 1],
	"slam_impact": ["big_attack", 5.0, 0.0, 0.3, 2],
}

## loops: [file key, volume dB at full]
const LOOPS := {
	"engine_cruise": ["engine_cruise", -10.0],
	"engine_boost": ["engine_boost", -7.0],
	"wind": ["wind_rush", -6.0],
	"gun": ["machine_gun_loop", -9.0],
	"cutter_body": ["cutter_atmos", 6.0],
	"drilling": ["cutter_grinding", 6.0],
	"flame": ["flame", 2.0],
}

const MUSIC_KEY := "ambient_music"
const MUSIC_DB := -12.0
const MUSIC_FADE := 4.0

var files := {}           # key -> Array[String] of paths
var _cache := {}          # path -> AudioStream
var _last := {}           # key -> last variant index
var _gap := {}            # event -> time of last play
var _voices := {}         # event -> Array of live players
var _loops := {}          # loop name -> player (2D or 3D)
var _music: Array[AudioStreamPlayer] = []
var _music_i := 0
var _music_last := -1
var _now := 0.0
var _threat_prev := {}    # enemy instance id -> threat last frame
var enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_bus("Music", MUSIC_DB)
	_make_bus("SFX", 0.0)
	scan()
	for i in 2:
		var mp := AudioStreamPlayer.new()
		mp.bus = "Music"
		mp.volume_db = -80.0
		add_child(mp)
		_music.append(mp)


func _make_bus(bus_name: String, db: float) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(i, db)


## Index every audio file under res://audio by key (the name minus _NN).
func scan() -> void:
	files.clear()
	_scan_dir(AUDIO_DIR)
	for k in files:
		(files[k] as Array).sort()


func _scan_dir(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if d.current_is_dir():
			var sub := path.path_join(f)
			if not f.begins_with(".") and not f in SKIP_DIRS and not FileAccess.file_exists(sub.path_join(".gdignore")):
				_scan_dir(sub)
		else:
			var name := f.trim_suffix(".import").trim_suffix(".remap")
			var ext := name.get_extension().to_lower()
			if ext in EXTS:
				var key := key_of(name)
				var full := path.path_join(name)
				if not files.has(key):
					files[key] = []
				if not full in files[key]:
					files[key].append(full)
		f = d.get_next()


static func key_of(file_name: String) -> String:
	var stem := file_name.get_basename().to_lower().strip_edges()
	var re := RegEx.create_from_string("[ _-]*\\(?\\d+\\)?$")
	return re.sub(stem, "").strip_edges()


func has_key(key: String) -> bool:
	return files.has(key) and not (files[key] as Array).is_empty()


func _stream(key: String) -> AudioStream:
	if not has_key(key):
		return null
	var arr: Array = files[key]
	var i := randi() % arr.size()
	if arr.size() > 1 and i == int(_last.get(key, -1)):
		i = (i + 1) % arr.size()
	_last[key] = i
	var path: String = arr[i]
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]


## A one-shot. pos: a world position for a 3D sound (heard from the camera), or
## null for a flat one. Returns the player (or null if silent).
func play(event: String, pos: Variant = null, extra_db := 0.0, range_m := 220.0) -> Node:
	if not enabled or not EVENTS.has(event):
		return null
	var ev: Array = EVENTS[event]
	if _now - float(_gap.get(event, -99.0)) < float(ev[3]):
		return null
	var live: Array = _voices.get(event, [])
	live = live.filter(func(p): return is_instance_valid(p) and p.playing)
	if live.size() >= int(ev[4]):
		var oldest = live.pop_front()
		oldest.queue_free()
	var st := _stream(String(ev[0]))
	if st == null:
		return null
	_gap[event] = _now
	var p: Node
	if pos is Vector3:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = range_m * 0.12
		p3.max_distance = range_m * 6.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.panning_strength = 0.8
		add_child(p3)
		p3.global_position = pos
		p = p3
	else:
		p = AudioStreamPlayer.new()
		add_child(p)
	p.stream = st
	p.bus = "SFX"
	p.volume_db = float(ev[1]) + extra_db
	p.pitch_scale = 1.0 + randf_range(-float(ev[2]), float(ev[2]))
	p.finished.connect(p.queue_free)
	p.play()
	live.append(p)
	_voices[event] = live
	return p


## A loop's player, made on first use (3D if `follow` is given: it's moved each
## frame by whoever drives it).
func _loop(name: String, is_3d := false) -> Node:
	if _loops.has(name) and is_instance_valid(_loops[name]):
		return _loops[name]
	var key: String = LOOPS[name][0]
	var st := _stream(key)
	if st == null:
		return null
	st = _looped(st)
	var p: Node
	if is_3d:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 70.0
		p3.max_distance = 2200.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.panning_strength = 0.6
		p = p3
	else:
		p = AudioStreamPlayer.new()
	p.stream = st
	p.bus = "SFX"
	p.volume_db = -80.0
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


## Set a loop's level (0..1 of its full volume) and pitch; starts/stops it.
func set_loop(name: String, level: float, pitch := 1.0, pos: Variant = null) -> void:
	if not enabled:
		level = 0.0
	if level <= 0.001 and not _loops.has(name):
		return
	var p := _loop(name, pos is Vector3)
	if p == null:
		return
	if pos is Vector3:
		(p as Node3D).global_position = pos
	var full: float = LOOPS[name][1]
	var db := full + linear_to_db(maxf(level, 0.0001))
	p.volume_db = lerpf(p.volume_db, db, 0.25) if p.volume_db > -70.0 else db
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	if level > 0.001 and not p.playing:
		p.play()
	elif level <= 0.001 and p.playing and p.volume_db < -60.0:
		p.stop()


func stop_all_loops() -> void:
	for n in _loops:
		if is_instance_valid(_loops[n]):
			_loops[n].stop()
			_loops[n].volume_db = -80.0


func _process(dt: float) -> void:
	_now += dt
	_drive_music(dt)
	var pl := Game.player() as FlightMech
	if pl == null or not is_instance_valid(pl) or not pl.is_inside_tree():
		stop_all_loops()
		return
	_drive_flight(pl)
	_drive_tells()
	_drive_cutter(pl)


func _drive_flight(pl: FlightMech) -> void:
	var t := pl.tuning
	var sp := pl.speed()
	var cruise := clampf(sp / maxf(t.cruise_speed, 1.0), 0.0, 1.0)
	var over := clampf((sp - t.cruise_speed) / maxf(t.boost_speed - t.cruise_speed, 1.0), 0.0, 1.6)
	set_loop("engine_cruise", lerpf(0.35, 1.0, cruise) * (1.0 - 0.35 * minf(over, 1.0)), 0.8 + 0.25 * cruise + 0.3 * over)
	set_loop("engine_boost", smoothstep(0.05, 0.6, over), 0.85 + 0.3 * over)
	set_loop("wind", smoothstep(0.15, 1.6, sp / maxf(t.cruise_speed, 1.0)) , 0.9 + 0.25 * over)
	set_loop("gun", 1.0 if pl.firing else 0.0)


## Any enemy winding up (its threat crossing into the red "!") gets the one
## shared warning sound, from where it is.
func _drive_tells() -> void:
	var seen := {}
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or e.has_meta("carrier"):
			continue
		var th = e.get("threat")
		if th == null:
			continue
		var id: int = e.get_instance_id()
		seen[id] = true
		if float(th) > 0.75 and float(_threat_prev.get(id, 0.0)) <= 0.75 and e.call("is_alive"):
			play("tell", (e as Node3D).global_position, 0.0, 300.0)
		_threat_prev[id] = float(th)
	for id in _threat_prev.keys():
		if not seen.has(id):
			_threat_prev.erase(id)


func _drive_cutter(_pl: FlightMech) -> void:
	var cs := get_tree().get_nodes_in_group("boss")
	var c: Cutter = null
	for n in cs:
		if n is Cutter and is_instance_valid(n):
			c = n
	if c == null or c.dead or c.segs.is_empty():
		set_loop("cutter_body", 0.0)
		set_loop("drilling", 0.0)
		set_loop("flame", 0.0)
		return
	set_loop("cutter_body", 1.0, 0.9 + clampf(c.speed / 60.0, 0.0, 1.0) * 0.2, c.segs[2].global_position)
	set_loop("drilling", 1.0 if c.drilling else 0.0, 1.0, c.segs[0].global_position + c.segs[0].global_basis.z * -30.0)
	var venting: Node3D = null
	for st in c.stacks:
		if st.get("venting", false):
			venting = st["part"]
		if st.get("warn", false) and not st.get("_warned", false):
			st["_warned"] = true
			if is_instance_valid(st["part"]):
				play("vent_warn", (st["part"] as Node3D).global_position, 0.0, 300.0)
		if not st.get("warn", false):
			st["_warned"] = false
	set_loop("flame", 1.0 if venting != null else 0.0, 1.0, venting.global_position if venting != null else null)


# --- music -------------------------------------------------------------------

func _drive_music(dt: float) -> void:
	if not has_key(MUSIC_KEY):
		return
	var cur := _music[_music_i]
	if not cur.playing:
		_start_track()
		return
	var left := cur.stream.get_length() - cur.get_playback_position()
	if left < MUSIC_FADE and _music[1 - _music_i].volume_db < -70.0:
		_start_track()
	for i in 2:
		var p := _music[i]
		var target := 0.0 if i == _music_i else -80.0
		p.volume_db = move_toward(p.volume_db, target, dt * 80.0 / MUSIC_FADE)
		if i != _music_i and p.volume_db <= -79.0 and p.playing:
			p.stop()


func _start_track() -> void:
	var arr: Array = files[MUSIC_KEY]
	var i := randi() % arr.size()
	if arr.size() > 1 and i == _music_last:
		i = (i + 1) % arr.size()
	_music_last = i
	var path: String = arr[i]
	if not _cache.has(path):
		_cache[path] = load(path)
	var nxt := 1 - _music_i if _music[_music_i].playing else _music_i
	var p := _music[nxt]
	p.stream = _cache[path]
	p.volume_db = -80.0 if _music[_music_i].playing else -20.0
	p.play()
	_music_i = nxt
