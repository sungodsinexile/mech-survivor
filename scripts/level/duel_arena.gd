class_name DuelArena
extends OpenField
## The duel level's root: the crater, a spawn on its edge facing in, soft edges
## and a soft ceiling (turned back, never stopped).

func _ready() -> void:
	set_meta("open", true)
	_environment()
	var b := DuelBuilder.new()
	b.build(self)
	set_meta("stats", b.stats)
	var spawn := Vector3(0, 70.0, DuelBuilder.R_PLAY - 60.0)
	_marker("PlayerSpawn", "player_spawn", spawn, Vector3.FORWARD)
	for i in 8:
		_marker("Path_%04d" % i, "path", spawn.lerp(Vector3(0, 70, -300), i / 7.0), Vector3.FORWARD)
	_marker("AceSpawn", "ace_spawn", Vector3(0, 90.0, 40.0), Vector3.BACK)


func _physics_process(dt: float) -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player") as FlightMech
		if player == null:
			return
	_warn_t -= dt
	var p := player.global_position
	var flat := Vector2(p.x, p.z)
	var push := Vector3.ZERO
	if flat.length() > DuelBuilder.R_PLAY:
		var o := flat.normalized() * (flat.length() - DuelBuilder.R_PLAY)
		push = Vector3(-o.x, 0.0, -o.y)
	if p.y > DuelBuilder.CEIL:
		push.y = -(p.y - DuelBuilder.CEIL)
	if push == Vector3.ZERO:
		return
	var v := player.velocity
	var spd := v.length()
	var want := push.normalized()
	var k := clampf(push.length() / 60.0, 0.1, 1.0) * 2.5 * dt
	var into := v.dot(-want)
	if into > 0.0:
		v += want * into * k * 2.0
	v += want * 30.0 * k
	player.velocity = v.normalized() * maxf(spd, 1.0) if spd > 1.0 else v
	if _warn_t <= 0.0:
		_warn_t = 3.0
		Game.say("EDGE OF THE ARENA", Color(0.8, 1.0, 0.6))
