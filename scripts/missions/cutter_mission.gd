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
## While it drills, its weak points are shut and it's guarded: the first wall
## by one wave and a few turrets, the second by two waves with more kinds of
## enemy. It breaks through once its defenders are down (it always drills at
## least MIN_DRILL s). The last run is the gauntlet: turrets on the walls and
## mobs on the line, waking up as you come.

## Each wall: a list of waves, each wave {type: count}; then how many turrets.
const DRILL_WAVES := [
	[{"swarm": 5, "lancer": 1}],
	[{"swarm": 4, "shield": 2}, {"lancer": 2, "brute": 1, "swarm": 3}],
]
const DRILL_TURRETS := [3, 4]
const MIN_DRILL := 8.0
const GAUNTLET_AHEAD := 650.0
const GAUNTLET_MAX_MOBS := 3
## the user found the last run too busy to keep up with: only every Nth marker is used
const GAUNTLET_TURRET_EVERY := 3
const GAUNTLET_MOB_EVERY := 2
## at most this many enemies wake per frame (waking 15 at once hitched the frame)
const SPAWNS_PER_FRAME := 1
## mobs don't wake up this close to the Cutter: around the boss they only steal your lock
const GAUNTLET_BOSS_CLEAR := 320.0

var drill_k := -1
var drill_t := 0.0
var drill_wave := -1
var drill_next_t := 0.0
var drill_done := false
var defenders: Array = []
var _gauntlet_left: Array = []
var gauntlet_on := false
var gauntlet_reach := 0.0   # how far ahead it has woken
var briefing: CanvasLayer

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
	_briefing()
	on_drilling(0)


## Placeholder briefing card (the user writes the real one, and the dialogue).
func _briefing() -> void:
	briefing = CanvasLayer.new()
	briefing.layer = 25
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.9)
	sb.set_content_margin_all(22)
	sb.border_color = Color(1.0, 0.6, 0.35)
	sb.border_width_left = 4
	pc.add_theme_stylebox_override("panel", sb)
	pc.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pc.position = Vector2(-330, 90)
	pc.custom_minimum_size = Vector2(660, 0)
	briefing.add_child(pc)
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 616
	l.text = """OPERATION: CUTTER        (placeholder briefing)

Anti-Steward forces have overridden the safety interlocks on a mining cutter and sent it at Storehouse 4, the colony's supply depot. If it gets there, it's over.

It has to drill through two rock walls on the way. While it drills, its weak points are shut: take out its defenders.
On the chase, break the lit weak points and it stops and opens its mouth. Get in front, hit the eye, and get out before it bites.

Watch for the big attacks: the arm, the stacks, the siphon. They tell you first."""
	pc.add_child(l)
	add_child(briefing)
	get_tree().create_timer(9.0, false).timeout.connect(func():
		if is_instance_valid(briefing):
			var tw := create_tween()
			tw.tween_property(pc, "modulate:a", 0.0, 0.8)
			tw.tween_callback(briefing.queue_free))


func on_drilling(k: int) -> void:
	Game.say("IT'S DRILLING INTO THE WALL — TAKE OUT ITS DEFENDERS", Color(1.0, 0.7, 0.4))
	drill_k = k
	drill_t = 0.0
	drill_wave = -1
	drill_next_t = 1.0
	drill_done = false
	defenders.clear()
	# turrets on the basin walls, spread out
	var mounts := []
	for m in get_tree().get_nodes_in_group("turret_mount"):
		if int(m.get_meta("arena", 0)) == -10 - k:
			mounts.append(m)
	var n: int = DRILL_TURRETS[mini(k, DRILL_TURRETS.size() - 1)]
	for i in mini(n, mounts.size()):
		var m: Node3D = mounts[int(float(i) * mounts.size() / n)]
		defenders.append(_spawn("turret", m.global_transform))


func _spawn(type: String, xf: Transform3D) -> Enemy:
	var e: Enemy = main._spawn(type, xf, 90)
	e.engage_range = 420.0
	e.leash = 220.0
	return e


func _next_wave() -> void:
	var waves: Array = DRILL_WAVES[mini(drill_k, DRILL_WAVES.size() - 1)]
	drill_wave += 1
	if drill_wave >= waves.size():
		return
	var spots := []
	for m in get_tree().get_nodes_in_group("wave_spawn"):
		if int(m.get_meta("basin", -1)) == drill_k:
			spots.append(m)
	spots.shuffle()
	var i := 0
	var wave: Dictionary = waves[drill_wave]
	for type in wave:
		for j in int(wave[type]):
			var m: Node3D = spots[i % spots.size()]
			i += 1
			defenders.append(_spawn(type, m.global_transform))
	Game.say("WAVE %d / %d" % [drill_wave + 1, waves.size()], Color(1.0, 0.8, 0.5))


func defenders_left() -> int:
	defenders = defenders.filter(func(e): return is_instance_valid(e) and e.is_alive())
	return defenders.size()


## For the boss bar while it drills.
func drill_status() -> String:
	if drill_done:
		return "IT'S ALMOST THROUGH"
	var waves: Array = DRILL_WAVES[mini(maxi(drill_k, 0), DRILL_WAVES.size() - 1)]
	return "DEFENDERS LEFT %d   WAVE %d/%d" % [defenders_left(), maxi(drill_wave + 1, 1), waves.size()]


func _drill(dt: float) -> void:
	if cutter == null or not cutter.drilling or drill_k < 0:
		return
	drill_t += dt
	if drill_done:
		return
	var waves: Array = DRILL_WAVES[mini(drill_k, DRILL_WAVES.size() - 1)]
	var left := defenders_left()
	var wave_alive := 0
	for e in defenders:
		if not (e is Turret):
			wave_alive += 1
	if wave_alive == 0 and drill_wave < waves.size() - 1:
		drill_next_t -= dt
		if drill_next_t <= 0.0:
			drill_next_t = 2.0
			_next_wave()
		return
	if left == 0 and drill_wave >= waves.size() - 1 and drill_t >= MIN_DRILL:
		drill_done = true
		Game.say("DEFENDERS DOWN — IT'S BREAKING THROUGH", Color(0.6, 1.0, 0.7))
		var k := drill_k
		get_tree().create_timer(2.5, false).timeout.connect(func():
			if cutter != null and not cutter.dead and cutter.drilling:
				_open_wall(k)
				cutter.break_through())


## The last run: turrets and mobs along the stretch to the storehouse, woken as
## you get near them (so the stretch fills in ahead of you, never all at once).
func _start_gauntlet() -> void:
	gauntlet_on = true
	_gauntlet_left.clear()
	var ti := 0
	for m in get_tree().get_nodes_in_group("turret_mount"):
		if int(m.get_meta("arena", 0)) == -20:
			if ti % GAUNTLET_TURRET_EVERY == 0:
				_gauntlet_left.append(m)
			ti += 1
	var mi := 0
	for m in get_tree().get_nodes_in_group("gauntlet_enemy"):
		if mi % GAUNTLET_MOB_EVERY == 0:
			_gauntlet_left.append(m)
		mi += 1
	Game.say("THE LAST RUN — THEY'VE LINED THE TRENCH", Color(1.0, 0.6, 0.4))


func _near_cutter(p: Vector3) -> bool:
	if cutter == null:
		return false
	for sg in cutter.segs:
		if (sg as Node3D).global_position.distance_to(p) < GAUNTLET_BOSS_CLEAR:
			return true
	return false


func _gauntlet() -> void:
	if not gauntlet_on or main.player == null:
		return
	var ps := CanyonPath.project(main.player.global_position).x
	gauntlet_reach = maxf(gauntlet_reach, ps + GAUNTLET_AHEAD)
	var mobs := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if int(e.get_meta("arena", -1)) == 91 and not (e is Turret):
			mobs += 1
	var keep := []
	var spawned := 0
	for m in _gauntlet_left:
		var ms := CanyonPath.project((m as Node3D).global_position).x
		if spawned >= SPAWNS_PER_FRAME:
			if ms >= ps - 150.0:
				keep.append(m)
			continue
		if ms < ps + GAUNTLET_AHEAD and ms > ps - 150.0:
			var is_turret: bool = m.is_in_group("turret_mount")
			if not is_turret and (mobs >= GAUNTLET_MAX_MOBS or _near_cutter((m as Node3D).global_position)):
				keep.append(m)
				continue
			spawned += 1
			var e: Enemy = main._spawn("turret" if is_turret else String(m.get_meta("type", "swarm")), (m as Node3D).global_transform, 91)
			e.engage_range = 300.0
			e.leash = 160.0
			if not is_turret:
				mobs += 1
		elif ms >= ps - 150.0:
			keep.append(m)
	_gauntlet_left = keep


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
	_drill(dt)
	_gauntlet()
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
