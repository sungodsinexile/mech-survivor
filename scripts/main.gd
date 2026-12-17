extends Node3D
## Sector controller: places the player, spawns drones and random salvage at
## the level's markers, runs the timer, and handles the checkpoint/restart.
## Level markers (groups): player_spawn, enemy_spawn, loot_spawn, checkpoint.

@export var loot_count := 3
@export var drone_count := 3

var player: PlayerMech
var elapsed := 0.0
var finished := false


func _ready() -> void:
	Game.ui_open = false
	player = $Player
	var sp := _markers("player_spawn")
	if sp.size() > 0:
		player.place_at(sp[0].global_transform)

	var es := _shuffled(_markers("enemy_spawn"))
	for i in mini(drone_count, es.size()):
		var d := PracticeDrone.new()
		d.position = es[i].global_position + Vector3.UP * 7.0
		add_child(d)

	var ls := _shuffled(_markers("loot_spawn"))
	for i in mini(loot_count, ls.size()):
		var item: Resource = Loot.roll_weapon(Game.rng) if i % 2 == 0 else Loot.roll_part(Game.rng)
		Pickup.spawn(self, ls[i].global_position, item, false)

	var cps := _markers("checkpoint")
	if cps.size() > 0:
		var cp := Checkpoint.new()
		cp.position = cps[0].global_position
		add_child(cp)
		cp.reached.connect(_on_checkpoint)

	var hud := Hud.new()
	hud.player = player
	hud.main = self
	add_child(hud)
	var tp := TuningPanel.new()
	tp.player = player
	add_child(tp)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.say("SECTOR %02d — scavenge, survive, reach the beacon" % Game.sector)

	var tests := [["--probe", "res://tests/probe.gd"], ["--shots", "res://tests/shots.gd"]]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			tests.append([arg, arg.substr(7)])
	for test in tests:
		if test[0] in OS.get_cmdline_user_args():
			var probe: Node = load(test[1]).new()
			probe.set("player", player)
			add_child(probe)


func _process(dt: float) -> void:
	if not finished:
		elapsed += dt


func _markers(group: String) -> Array:
	var out := []
	for n in get_tree().get_nodes_in_group(group):
		if n is Node3D:
			out.append(n)
	return out


func _shuffled(a: Array) -> Array:
	var b := a.duplicate()
	for i in range(b.size() - 1, 0, -1):
		var j := Game.rng.randi_range(0, i)
		var tmp = b[i]
		b[i] = b[j]
		b[j] = tmp
	return b


func _on_checkpoint() -> void:
	if finished:
		return
	finished = true
	Game.say("CHECKPOINT REACHED — %02d:%05.2f" % [int(elapsed / 60.0), fmod(elapsed, 60.0)], Color(0.4, 1.0, 0.55))
	Game.say("Loadout carried to the next sector", Color(0.4, 1.0, 0.55))
	Game.sector += 1
	Game.saved_loadout = player.get_loadout()
	await get_tree().create_timer(3.0).timeout
	get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		Game.saved_loadout = player.get_loadout()
		get_tree().reload_current_scene()
	elif event.is_action_pressed("reset_loadout"):
		Game.saved_loadout = null
		get_tree().reload_current_scene()
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
