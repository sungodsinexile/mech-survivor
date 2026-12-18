extends Node3D
## Arena test: a sealed arena, five escalating waves, graded at the end.
## Going down ends the run. Enemies-off (D-pad down / F2) = free flight in the arena.
## Level markers (groups): player_spawn, arena_spawn.

const WAVES := [
	{"swarm": 6},
	{"swarm": 4, "lancer": 1},
	{"swarm": 4, "shield": 2},
	{"swarm": 4, "lancer": 2, "shield": 1},
	{"swarm": 6, "lancer": 3, "shield": 2},
]
const TYPES := {"swarm": "res://scripts/enemies/wasp.gd", "lancer": "res://scripts/enemies/lancer.gd", "shield": "res://scripts/enemies/shield_bearer.gd"}
## Par time for the whole arena (seconds) used in grading.
const PAR_TIME := 75.0

var player: FlightMech
var elapsed := 0.0
var wave := -1
var state := "intro"      # intro, spawning, fight, done
var state_t := 2.0
var spawned := 0
var results := {}
var tempo_sum := 0.0
var tempo_samples := 0
var wave_times: Array[float] = []
var _wave_start := 0.0


func _ready() -> void:
	Game.ui_open = false
	Engine.time_scale = 1.0
	Game.witch_t = 0.0
	if "--no-enemies" in OS.get_cmdline_user_args():
		Game.enemies_enabled = false
	player = $Player
	var sp := get_tree().get_nodes_in_group("player_spawn")
	if sp.size() > 0:
		player.place_at((sp[0] as Node3D).global_transform)
	var hud := FlightHud.new()
	hud.player = player
	hud.main = self
	add_child(hud)
	var loaded := TuningStore.apply_saved(player.tuning)
	if loaded > 0:
		player._recalc()
		player.ap = player.tuning.ap_max
		Game.say("Your saved tuning: %d change%s loaded (F1 to see them)" % [loaded, "" if loaded == 1 else "s"], Color(0.6, 1.0, 0.7))
	add_child(StyleDirector.new())
	var tp := TuningPanel.new()
	tp.player = player
	add_child(tp)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Game.enemies_enabled:
		Game.say("ARENA — 5 waves. Enemies fight back.", Color(1.0, 0.85, 0.5))
	else:
		Game.say("Enemies OFF — free flight", Color(0.9, 0.95, 1.0))
		state = "done"
	var tests := [["--probe", "res://tests/probe.gd"], ["--shots", "res://tests/shots.gd"]]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			tests.append([arg, arg.substr(7)])
	for test in tests:
		if test[0] in OS.get_cmdline_user_args():
			var probe: Node = load(test[1]).new()
			probe.set("player", player)
			add_child(probe)


func alive_enemies() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_alive():
			n += 1
	return n


## Text for the HUD's top bar.
func arena_status() -> String:
	if not Game.enemies_enabled:
		return "ENEMIES OFF — free flight"
	if not results.is_empty():
		return ""
	if wave < 0:
		return "GET READY"
	return "WAVE %d / %d    enemies %d" % [wave + 1, WAVES.size(), alive_enemies()]


func _process(dt: float) -> void:
	if not Game.enemies_enabled or not results.is_empty():
		return
	elapsed += dt
	tempo_sum += player.tempo
	tempo_samples += 1
	state_t -= dt
	match state:
		"intro":
			if state_t <= 0.0:
				_start_wave(wave + 1)
		"fight":
			if alive_enemies() == 0:
				wave_times.append(elapsed - _wave_start)
				Game.say("WAVE %d CLEAR  %.1fs" % [wave + 1, elapsed - _wave_start], Color(0.5, 1.0, 0.6))
				if wave + 1 >= WAVES.size():
					_finish(true)
				else:
					state = "intro"
					state_t = 2.5


func _start_wave(i: int) -> void:
	wave = i
	_wave_start = elapsed
	state = "fight"
	Game.say("WAVE %d" % (i + 1), Color(1.0, 0.85, 0.5))
	var pts := get_tree().get_nodes_in_group("arena_spawn")
	pts.shuffle()
	var k := 0
	var spec: Dictionary = WAVES[i]
	for type in spec:
		for j in int(spec[type]):
			var m := pts[k % pts.size()] as Node3D
			k += 1
			_spawn(type, m.global_position + Vector3(Game.rng.randf_range(-8, 8), Game.rng.randf_range(-4, 4), Game.rng.randf_range(-8, 8)))


func _spawn(type: String, pos: Vector3) -> Enemy:
	var e: Enemy = load(TYPES[type]).new()
	e.position = pos
	e.engage_range = 400.0
	e.leash = 400.0
	add_child(e)
	Game.flash(pos, e.hud_color, 6.0, 0.4)
	spawned += 1
	return e


## FlightMech calls this instead of respawning: going down ends the arena run.
func on_player_down() -> void:
	if results.is_empty():
		_finish(false)


func grade_letter(score: float) -> String:
	if score >= 96.0:
		return "SSS"
	if score >= 90.0:
		return "SS"
	if score >= 80.0:
		return "S"
	if score >= 65.0:
		return "A"
	if score >= 50.0:
		return "B"
	if score >= 30.0:
		return "C"
	return "D"


func _finish(cleared: bool) -> void:
	var avg_tempo := tempo_sum / maxf(1.0, tempo_samples)
	var time_pts := clampf(1.0 - (elapsed - PAR_TIME) / PAR_TIME, 0.0, 1.0) * 35.0 if cleared else 0.0
	var dmg_pts := clampf(1.0 - player.damage_taken / player.tuning.ap_max, 0.0, 1.0) * 30.0
	var tempo_pts := avg_tempo / 100.0 * 35.0
	var score := time_pts + dmg_pts + tempo_pts
	results = {
		"cleared": cleared, "wave": wave + 1, "time": elapsed, "damage": player.damage_taken,
		"hits": player.hits_taken, "perfect": player.perfect_dodges, "kills": player.kills,
		"avg_tempo": avg_tempo, "time_at_s": player.time_at_s, "score": score,
		"grade": grade_letter(score) if cleared else "—", "wave_times": wave_times,
	}
	Game.say("ARENA CLEAR" if cleared else "DOWN ON WAVE %d" % (wave + 1), Color(0.5, 1.0, 0.6) if cleared else Color(1, 0.4, 0.35))
	print("ARENA RESULT ", results)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("switch_level"):
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	elif event.is_action_pressed("toggle_enemies"):
		Game.enemies_enabled = not Game.enemies_enabled
		get_tree().reload_current_scene()
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
