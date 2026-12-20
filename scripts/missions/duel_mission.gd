class_name DuelMission
extends Node
## THE DUEL: you and the ace, nobody else (the user: zero other enemies, to
## isolate the variables). It's 1.5x your size. Beat it: ACE DOWN. Go down: SHOT
## DOWN. Either way Start (or Esc → Restart) runs it again in seconds.

const ACE_SCALE := 1.5

var main: Node
var ace: Enemy
var done := false
var started := false   # (a freed ace compares equal to null, so track this)


func _ready() -> void:
	main = get_parent()
	if Game.mob_lab:
		# MOB LAB: the same crater, empty. Spawn enemies from the Esc menu.
		main.respawn_override = _lab_respawn
		Game.say.call_deferred("MOB LAB — Esc → Spawn to add enemies", Color(0.6, 1.0, 0.8))
		return
	main.boss_mode = true
	main.par_time = 150.0
	main.finish_title = "ACE DOWN"
	main.respawn_override = _respawn_point
	_start.call_deferred()


func _start() -> void:
	if not Game.enemies_enabled:
		Game.say("ENEMIES OFF — the arena's yours", Color(0.9, 0.95, 1.0))
		return
	var m := get_tree().get_first_node_in_group("ace_spawn") as Node3D
	var xf := m.global_transform if m != null else Transform3D(Basis.IDENTITY, Vector3(0, 90, -260))
	ace = main._spawn("ace", xf, 50)
	started = true
	ace.engage_range = 2000.0
	ace.leash = 2000.0
	_scale_up(ace)
	Game.say("DUEL — no one else is coming", Color(1.0, 0.75, 0.5))


## Bigger, not different: the ace's model and its hit size grow together.
func _scale_up(e: Enemy) -> void:
	var model = e.get("model")
	if model is Node3D:
		(model as Node3D).scale *= ACE_SCALE
	e.radius *= ACE_SCALE
	for c in e.find_children("*", "CollisionShape3D", true, false):
		(c as CollisionShape3D).scale *= ACE_SCALE


func _process(_dt: float) -> void:
	if done or not started:
		return
	if not is_instance_valid(ace) or not ace.is_alive():
		done = true
		main._finish(true, "ACE DOWN")


func _lab_respawn() -> Transform3D:
	var m := get_tree().get_first_node_in_group("player_spawn") as Node3D
	return m.global_transform if m != null else Transform3D(Basis.IDENTITY, Vector3(0, 70, 400))


func _respawn_point() -> Transform3D:
	if not done:
		done = true
		main._finish(false, "SHOT DOWN")
	var m := get_tree().get_first_node_in_group("player_spawn") as Node3D
	return m.global_transform if m != null else Transform3D(Basis.IDENTITY, Vector3(0, 70, 400))
