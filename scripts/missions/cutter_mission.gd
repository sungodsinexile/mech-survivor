class_name CutterMission
extends Node
## Level 4, THE CUTTER (the user's outline, December 19).
##
## Briefing: the anti-Steward forces have overridden this mining machine's safety
## measures and sent it at Storehouse 4, to cut the Steward's supply to its
## supporters. Catch it and stop it before too much damage is done.
## In game terms: if it reaches the storehouse, you lose.
##
## The run (trench.tscn): a bored tunnel, then the first basin, where the Cutter
## is drilling into a rock wall. It breaks through and runs for the second wall
## (a 4 km chase), drills, breaks through again, and makes its last run at the
## storehouse (4.5 km, lined with turrets and enemies).
##
## Step 1 (the level): the drilling stops are timed. Step 3 replaces the timers
## with the waves you fight while it drills.

const DRILL_TIME := [22.0, 30.0]

var main: Node
var lvl: Node3D
var cutter: Cutter
var _warn_t := 0.0
var failed := false


func _ready() -> void:
	main = get_parent()
	lvl = main.get_node("Level") as Node3D
	CanyonPath.use(String(lvl.get_meta("profile", "canyon")))
	main.boss_mode = true
	main.par_time = 300.0
	main.finish_title = "CUTTER DOWN"
	main.respawn_override = _respawn_point
	lvl.set_meta("no_wagons", true)
	_clear_path()
	_start.call_deferred()


## Low obstacles in its line go (it's been here before); what's above stays.
func _clear_path() -> void:
	var cleared := 0
	for c in lvl.get_children():
		if not (c is StaticBody3D):
			continue
		var nm := String(c.name).get_slice("_", 0)
		if not (nm in ["Pillar", "Overhang", "Boulder", "Island", "Arch"]):
			continue
		var cs := c.get_node_or_null("Shape") as CollisionShape3D
		var size := (cs.shape as BoxShape3D).size if cs and cs.shape is BoxShape3D else Vector3.ONE
		var p := (c as Node3D).global_position
		var su := CanyonPath.project(p)
		var half := maxf(size.x, size.z) * 0.6
		var lat := absf(su.y - Cutter.u_off(su.x))
		var low := p.y - size.y * 0.5 < Cutter.spine(su.x).y + Cutter.R + 60.0
		var in_basin := CanyonPath.in_node(su.x, 0.0)
		if low and (lat < Cutter.R + 14.0 + half or (in_basin and nm in ["Island", "Pillar", "Boulder"])):
			lvl.remove_child(c)
			c.free()
			cleared += 1
	print("cutter mission: cleared %d obstacles from its path" % cleared)


func _start() -> void:
	if not Game.enemies_enabled:
		Game.say("Enemies OFF — free flight (no Cutter)", Color(0.9, 0.95, 1.0))
		for k in CanyonPath.DRILL_WALLS.size():
			_open_wall(k)
		return
	cutter = Cutter.new()
	cutter.mission = self
	main.add_child(cutter)
	Game.say("STOP THE CUTTER before it reaches Storehouse 4.", Color(1.0, 0.6, 0.4))
	on_drilling(0)


func on_drilling(k: int) -> void:
	Game.say("IT'S DRILLING INTO THE WALL", Color(1.0, 0.7, 0.4))
	var t := get_tree().create_timer(DRILL_TIME[mini(k, DRILL_TIME.size() - 1)], false)
	t.timeout.connect(func():
		if cutter != null and not cutter.dead:
			_open_wall(k)
			cutter.break_through())


## The plug goes: the bore through the wall is open.
func _open_wall(k: int) -> void:
	for c in lvl.get_children():
		if String(c.name).begins_with("Plug_%d_" % k):
			lvl.remove_child(c)
			c.queue_free()
	var vis := lvl.get_node_or_null("Dressing/PlugVis_%d" % k)
	if vis:
		vis.visible = false


func _process(dt: float) -> void:
	if cutter == null or cutter.dead or main.player == null or failed:
		return
	_warn_t -= dt
	var tail := cutter.segs[Cutter.SEG_N - 1].global_position
	var behind: bool = (main.player.global_position - tail).dot(-cutter.segs[Cutter.SEG_N - 1].global_basis.z) < 0.0
	if not cutter.drilling and behind and main.player.global_position.distance_to(tail) > 500.0 and _warn_t <= 0.0:
		_warn_t = 5.0
		Game.say("IT'S GETTING AWAY", Color(1.0, 0.5, 0.4))


func _respawn_point() -> Transform3D:
	var s := 40.0
	if cutter != null:
		s = maxf(cutter.s_head - Cutter.SEG_N * Cutter.SEG_GAP - 140.0, 40.0)
		# never respawn on the wrong side of a wall it's still drilling
		for w in CanyonPath.DRILL_WALLS:
			if cutter.s_head < float(w) and s > float(w) - 200.0:
				s = minf(s, float(w) - 200.0)
	var f := CanyonPath.frame(s)
	var v := 60.0 if not CanyonPath.in_tunnel(s) else CanyonPath.TUNNEL_H * 0.5
	return Transform3D(Basis.looking_at(CanyonPath.fwd(f[1]), Vector3.UP), CanyonPath.world(s, 0.0, v))


func fail() -> void:
	if failed:
		return
	failed = true
	Game.say("MISSION FAILED — the Cutter reached the storehouse", Color(1.0, 0.35, 0.3))
	main._finish(false, "MISSION FAILED")


func finish() -> void:
	main._finish()
