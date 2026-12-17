extends Node3D
## Arena controller: places the player and keeps the swarm topped up.
## Level markers (groups): player_spawn, enemy_spawn.

@export var wasp_count := 10
@export var brute_count := 2
@export var spawn_interval := 1.5
@export var min_spawn_distance := 70.0

var player: FlightMech
var elapsed := 0.0
var _spawn_t := 0.0


func _ready() -> void:
	Game.ui_open = false
	player = $Player
	var sp := get_tree().get_nodes_in_group("player_spawn")
	if sp.size() > 0:
		player.place_at((sp[0] as Node3D).global_transform)
	for i in wasp_count:
		_spawn(Wasp, true)
	for i in brute_count:
		_spawn(Brute, true)
	var hud := FlightHud.new()
	hud.player = player
	hud.main = self
	add_child(hud)
	var tp := TuningPanel.new()
	tp.player = player
	add_child(tp)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.say("Build speed. Speed is damage.")
	var tests := [["--probe", "res://tests/probe.gd"], ["--shots", "res://tests/shots.gd"]]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			tests.append([arg, arg.substr(7)])
	for test in tests:
		if test[0] in OS.get_cmdline_user_args():
			var probe: Node = load(test[1]).new()
			probe.set("player", player)
			add_child(probe)


func _count(type: Script) -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.get_script() == type and e.is_alive():
			n += 1
	return n


func _spawn(type: Script, anywhere := false) -> void:
	var pts := get_tree().get_nodes_in_group("enemy_spawn")
	if pts.is_empty():
		return
	for attempt in 12:
		var m := pts[Game.rng.randi() % pts.size()] as Node3D
		if anywhere or m.global_position.distance_to(player.global_position) > min_spawn_distance:
			var e: Enemy = type.new()
			e.position = m.global_position + Vector3(Game.rng.randf_range(-6, 6), Game.rng.randf_range(-3, 3), Game.rng.randf_range(-6, 6))
			add_child(e)
			return


func _process(dt: float) -> void:
	elapsed += dt
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = spawn_interval
		if _count(Wasp) < wasp_count:
			_spawn(Wasp)
		elif _count(Brute) < brute_count:
			_spawn(Brute)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
