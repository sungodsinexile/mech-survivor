class_name CutterMission
extends Node
## Level 4 prototype, THE CUTTER: the canyon, no arenas, no fodder down the
## corridor. The machine is already ahead of you when you launch. It has cleared
## its own path (obstacles low in its line are gone), so it never clips through
## rock; what's above it is still there to weave through.
##
## On death you come back behind its tail. No fail state yet: it waits in the last
## basin and fights there until one of you is done.

var main: Node
var cutter: Cutter
var _warn_t := 0.0


func _ready() -> void:
	main = get_parent()
	main.boss_mode = true
	main.par_time = 210.0
	main.finish_title = "CUTTER DOWN"
	main.respawn_override = _respawn_point
	var lvl := main.get_node("Level") as Node3D
	lvl.set_meta("no_wagons", true)
	_clear_path(lvl)
	_start.call_deferred()


func _clear_path(lvl: Node3D) -> void:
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
		var low := p.y - size.y * 0.5 < 78.0
		var in_basin := CanyonPath.in_node(su.x, 0.0)
		# its body and stacks low in its line; in the basins, its arms' sweep too
		if low and (lat < Cutter.R + 10.0 + half or (in_basin and nm in ["Island", "Pillar", "Boulder"])):
			lvl.remove_child(c)
			c.free()
			cleared += 1
	print("cutter mission: cleared %d obstacles from its path" % cleared)


func _start() -> void:
	if not Game.enemies_enabled:
		Game.say("Enemies OFF — free flight (no Cutter)", Color(0.9, 0.95, 1.0))
		return
	cutter = Cutter.new()
	cutter.mission = self
	main.add_child(cutter)
	Game.say("THE CUTTER — it's carving toward the colony. Stop it.", Color(1.0, 0.6, 0.4))


func _process(dt: float) -> void:
	if cutter == null or cutter.dead or main.player == null:
		return
	_warn_t -= dt
	var tail := cutter.segs[Cutter.SEG_N - 1].global_position
	if main.player.global_position.distance_to(tail) > 500.0 and _warn_t <= 0.0 and cutter.phase != "D":
		_warn_t = 5.0
		Game.say("IT'S GETTING AWAY", Color(1.0, 0.5, 0.4))


func _respawn_point() -> Transform3D:
	var s := cutter.s_head - Cutter.SEG_N * Cutter.SEG_GAP - 120.0 if cutter != null else 40.0
	s = maxf(s, 40.0)
	var f := CanyonPath.frame(s)
	var p := CanyonPath.world(s, Cutter.u_off(s), 70.0)
	return Transform3D(Basis.looking_at(CanyonPath.fwd(f[1]), Vector3.UP), p)


func finish() -> void:
	main._finish()
