extends Node3D
## Run controller for a linear level: spawns enemies at markers, tracks progress
## along the racing-line path markers, times the run, handles the finish and
## respawns (at your furthest progress point).
## Level markers (groups): player_spawn, path (ordered by name), finish,
## spawn_wasp, spawn_brute.

var player: FlightMech
var elapsed := 0.0
var finished := false
var path: Array[Node3D] = []
var path_index := 0
var best_index := 0
var finish_time := 0.0


func _ready() -> void:
	Game.ui_open = false
	Engine.time_scale = 1.0
	if "--no-enemies" in OS.get_cmdline_user_args():
		Game.enemies_enabled = false
	player = $Player
	var sp := get_tree().get_nodes_in_group("player_spawn")
	if sp.size() > 0:
		player.place_at((sp[0] as Node3D).global_transform)
	for n in get_tree().get_nodes_in_group("path"):
		path.append(n)
	path.sort_custom(func(a, b): return String(a.name) < String(b.name))
	if Game.enemies_enabled:
		for m in get_tree().get_nodes_in_group("spawn_wasp"):
			_spawn(Wasp, (m as Node3D).global_position)
		for m in get_tree().get_nodes_in_group("spawn_brute"):
			_spawn(Brute, (m as Node3D).global_position)
	var hud := FlightHud.new()
	hud.player = player
	hud.main = self
	add_child(hud)
	var tp := TuningPanel.new()
	tp.player = player
	add_child(tp)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.say("GO. Forward is the default." if Game.enemies_enabled else "Enemies OFF — free flight", Color(0.9, 0.95, 1.0))
	var tests := [["--probe", "res://tests/probe.gd"], ["--shots", "res://tests/shots.gd"]]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			tests.append([arg, arg.substr(7)])
	for test in tests:
		if test[0] in OS.get_cmdline_user_args():
			var probe: Node = load(test[1]).new()
			probe.set("player", player)
			add_child(probe)


func _spawn(type: Script, pos: Vector3) -> void:
	var e: Enemy = type.new()
	e.position = pos
	add_child(e)


func progress() -> float:
	return float(best_index) / maxf(1.0, path.size() - 1.0)


## Where you come back after going down: the last path point you reached.
func respawn_point() -> Transform3D:
	if path.is_empty():
		return player.spawn_xform
	var m := path[clampi(best_index - 2, 0, path.size() - 1)]
	return m.global_transform


func _process(dt: float) -> void:
	if not finished:
		elapsed += dt
	_track_progress()


func _track_progress() -> void:
	if path.is_empty() or player == null:
		return
	# Advance the nearest-path index locally (the path is long; search a window).
	var best := path_index
	var bd := INF
	for i in range(maxi(0, path_index - 3), mini(path.size(), path_index + 8)):
		var d := path[i].global_position.distance_squared_to(player.global_position)
		if d < bd:
			bd = d
			best = i
	path_index = best
	best_index = maxi(best_index, path_index)
	if not finished and best_index >= path.size() - 1:
		_finish()


func _finish() -> void:
	finished = true
	finish_time = elapsed
	var best_txt := ""
	if Game.best_time <= 0.0 or elapsed < Game.best_time:
		Game.best_time = elapsed
		best_txt = "  NEW BEST"
	Game.say("FINISH  %s%s" % [_fmt(elapsed), best_txt], Color(0.5, 1.0, 0.6))
	Game.say("kills %d · time at S %.1fs" % [player.kills, player.time_at_s], Color(0.5, 1.0, 0.6))
	await get_tree().create_timer(4.0).timeout
	get_tree().reload_current_scene()


func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("switch_level"):
		get_tree().change_scene_to_file("res://scenes/arena_main.tscn")
	elif event.is_action_pressed("toggle_enemies"):
		Game.enemies_enabled = not Game.enemies_enabled
		get_tree().reload_current_scene()
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
