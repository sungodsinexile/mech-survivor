extends Node3D
## The level: fly the canyon, get locked into arenas, clear their waves to open the
## gate, keep going. Graded at the finish.
##
## Level markers (groups): player_spawn, path (ordered by name, every 20 m on the
## racing line), finish, spawn_wasp (canyon swarm), turret_mount (meta arena: -1 for
## the canyon, or the arena id), arena_zone (meta arena, s0, s1), barrier (meta arena,
## kind entry/exit, width, height), arena_spawn (meta arena).

const PATH_STEP := 20.0
## Waves per arena. Keys: swarm, lancer, shield, turret.
const ARENA_WAVES := [
	[{"swarm": 5}, {"swarm": 4, "lancer": 1}, {"swarm": 3, "turret": 2}],
	[{"swarm": 4, "shield": 1}, {"lancer": 2, "turret": 2}, {"swarm": 4, "shield": 2}, {"swarm": 3, "lancer": 2, "shield": 1}],
	[{"swarm": 5, "turret": 2}, {"lancer": 3}, {"swarm": 3, "shield": 2, "turret": 3}, {"swarm": 4, "lancer": 2, "shield": 2}, {"swarm": 6, "lancer": 3, "shield": 2, "turret": 2}, {"ace": 1}],
]
const TYPES := {
	"swarm": "res://scripts/enemies/wasp.gd", "lancer": "res://scripts/enemies/lancer.gd",
	"shield": "res://scripts/enemies/shield_bearer.gd", "turret": "res://scripts/enemies/turret.gd",
	"ace": "res://scripts/enemies/ace.gd", "brute": "res://scripts/enemies/brute.gd",
	# The new mobs (Dec 20)
	"gyre": "res://scripts/enemies/gyre.gd", "grappler": "res://scripts/enemies/grappler.gd",
	"bombard": "res://scripts/enemies/bombard.gd", "silo": "res://scripts/enemies/silo.gd",
	"spotter": "res://scripts/enemies/spotter.gd",
}
const PAR_TIME := 240.0

var player: FlightMech
var elapsed := 0.0
var finished := false
var results := {}
## Boss missions (scripts/missions/): no arenas or fodder from the level, their own
## respawn point, finish when the boss dies.
var boss_mode := false
var par_time := PAR_TIME
var finish_title := "FINISH"
var respawn_override := Callable()
var path: Array[Node3D] = []
var path_index := 0
var best_index := 0
var arenas: Array = []        # [{id, s0, s1, state, wave, t, barriers: {entry, exit}, spawns, mounts}]
var current := -1             # arena you're locked in (-1 = none)
var arenas_cleared := 0
var deaths := 0
var tempo_sum := 0.0
var tempo_samples := 0


func _ready() -> void:
	Game.ui_open = false
	Engine.time_scale = 1.0
	Game.witch_t = 0.0
	if "--no-enemies" in OS.get_cmdline_user_args():
		Game.enemies_enabled = false
	player = $Player
	if has_node("Level") and not $Level.has_meta("open"):
		CanyonPath.use(String($Level.get_meta("profile", "canyon")))
	if not "--no-dress" in OS.get_cmdline_user_args() and has_node("Level") and not $Level.has_meta("open"):
		var d := CanyonDresser.dress($Level)
		print("level kit: ", d.get_meta("stats"))
	var sp := get_tree().get_nodes_in_group("player_spawn")
	if sp.size() > 0:
		player.place_at((sp[0] as Node3D).global_transform)
	for n in get_tree().get_nodes_in_group("path"):
		path.append(n)
	path.sort_custom(func(a, b): return String(a.name) < String(b.name))
	if not boss_mode:
		_build_arenas()
	if Game.enemies_enabled and not boss_mode:
		for m in get_tree().get_nodes_in_group("spawn_wasp"):
			_spawn("swarm", (m as Node3D).global_transform, -1)
		for m in get_tree().get_nodes_in_group("spawn_enemy"):
			_spawn(String(m.get_meta("type", "swarm")), (m as Node3D).global_transform, -1)
		for m in get_tree().get_nodes_in_group("turret_mount"):
			if int(m.get_meta("arena", -1)) == -1:
				_spawn("turret", (m as Node3D).global_transform, -1)
	var hud := FlightHud.new()
	hud.player = player
	hud.main = self
	add_child(hud)
	var loaded := TuningStore.apply_saved(player.tuning)
	if loaded > 0:
		player._recalc()
		player.ap = player.tuning.ap_max
		Game.say("Your saved tuning: %d change%s loaded (Esc → Flight tuning to see them)" % [loaded, "" if loaded == 1 else "s"], Color(0.6, 1.0, 0.7))
	add_child(StyleDirector.new())
	var tp := TuningPanel.new()
	tp.player = player
	add_child(tp)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not boss_mode:
		Game.say("GO. Clear each arena to open the gate." if Game.enemies_enabled else "Enemies OFF — free flight, gates open", Color(0.9, 0.95, 1.0))
	var tests := [["--probe", "res://tests/probe.gd"], ["--shots", "res://tests/shots.gd"]]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			tests.append([arg, arg.substr(7)])
	for test in tests:
		if test[0] in OS.get_cmdline_user_args():
			var probe: Node = load(test[1]).new()
			probe.set("player", player)
			add_child(probe)


# --- arenas ---------------------------------------------------------------------
func _build_arenas() -> void:
	for z in get_tree().get_nodes_in_group("arena_zone"):
		var id := int(z.get_meta("arena"))
		while arenas.size() <= id:
			arenas.append({})
		arenas[id] = {"id": id, "s0": float(z.get_meta("s0")), "s1": float(z.get_meta("s1")), "state": "idle",
			"wave": -1, "t": 0.0, "barriers": {}, "spawns": [], "mounts": []}
		if z.has_meta("radius"):
			# Open ground: a ring arena around a centre, locked when you fly in.
			arenas[id]["center"] = (z as Node3D).global_position
			arenas[id]["radius"] = float(z.get_meta("radius"))
	for b in get_tree().get_nodes_in_group("barrier"):
		var a: Dictionary = arenas[int(b.get_meta("arena"))]
		a["barriers"][String(b.get_meta("kind"))] = _make_barrier(b as Node3D)
	for m in get_tree().get_nodes_in_group("arena_spawn"):
		(arenas[int(m.get_meta("arena"))]["spawns"] as Array).append(m)
	for m in get_tree().get_nodes_in_group("turret_mount"):
		var id := int(m.get_meta("arena", -1))
		if id >= 0:
			(arenas[id]["mounts"] as Array).append(m)


## An energy wall across the canyon. Starts down (no collision, invisible).
func _make_barrier(m: Node3D) -> StaticBody3D:
	if m.has_meta("radius"):
		return _make_ring(m)
	var w := float(m.get_meta("width"))
	var h := float(m.get_meta("height"))
	var sb := StaticBody3D.new()
	sb.collision_layer = 0
	add_child(sb)
	sb.global_transform = m.global_transform
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, 3.0)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.45, 0.15, 0.45)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	# Bright frame + bars so the wall reads from far down the canyon.
	var glow := Game.glow_mat(Color(1.0, 0.5, 0.15), 3.0).duplicate() as StandardMaterial3D
	glow.disable_fog = true
	var bars: Array = [[Vector3(w, 1.2, 1.2), Vector3(0, h * 0.5, 0)], [Vector3(w, 1.2, 1.2), Vector3(0, -h * 0.5, 0)],
		[Vector3(1.2, h, 1.2), Vector3(w * 0.5, 0, 0)], [Vector3(1.2, h, 1.2), Vector3(-w * 0.5, 0, 0)]]
	for i in range(1, 6):
		bars.append([Vector3(w, 0.4, 0.4), Vector3(0, -h * 0.5 + h * i / 6.0, 0)])
	for b in bars:
		var bmi := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = b[0]
		bmi.mesh = bb
		bmi.position = b[1]
		bmi.material_override = glow
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sb.add_child(bmi)
	# Collision runs far into the rock on both sides and high above the rim, so
	# jagged walls or climbing can't open a gap around it.
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w + 160.0, h + 600.0, 6.0)
	cs.shape = sh
	cs.position = Vector3(0, 300.0, 0)
	sb.add_child(cs)
	sb.visible = false
	sb.set_meta("w", w)
	return sb


## A ring fence for open ground: segments of energy wall around the arena.
func _make_ring(m: Node3D) -> StaticBody3D:
	var r := float(m.get_meta("radius"))
	var h := float(m.get_meta("height"))
	var sb := StaticBody3D.new()
	sb.collision_layer = 0
	add_child(sb)
	sb.global_position = m.global_position
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.45, 0.15, 0.3)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	var glow := Game.glow_mat(Color(1.0, 0.5, 0.15), 3.0).duplicate() as StandardMaterial3D
	glow.disable_fog = true
	var n := 48
	var seg := TAU * r / n * 1.02
	for i in n:
		var a := TAU * (i + 0.5) / n
		var p := Vector3(cos(a) * r, h * 0.5, sin(a) * r)
		var basis := Basis(Vector3.UP, -a + PI * 0.5)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(seg, h, 1.0)
		mi.mesh = bm
		mi.material_override = mat
		mi.transform = Transform3D(basis, p)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sb.add_child(mi)
		for y in [0.0, h * 0.33, h * 0.66, h]:
			var bmi := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(seg, 1.0, 1.2)
			bmi.mesh = bb
			bmi.material_override = glow
			bmi.transform = Transform3D(basis, Vector3(p.x, y, p.z))
			bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sb.add_child(bmi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(seg, h + 400.0, 6.0)
		cs.shape = sh
		cs.transform = Transform3D(basis, Vector3(p.x, (h + 400.0) * 0.5 - 20.0, p.z))
		sb.add_child(cs)
	sb.visible = false
	return sb


func _set_barrier(b: StaticBody3D, up: bool) -> void:
	if b == null:
		return
	b.visible = up
	b.collision_layer = Game.LAYER_WORLD if up else 0
	Game.flash(b.global_position, Color(1.0, 0.5, 0.2), 30.0, 0.5)


func arena_enemies(id: int) -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_alive() and int(e.get_meta("arena", -1)) == id:
			n += 1
	return n


## VESPER brings expendable drones: something to bounce off for speed, EN and
## tempo mid-duel. They keep coming while the ace lives and blow up when it falls.
const ESCORTS := 3
const ESCORT_DELAY := 2.5

func _escorts(a: Dictionary, dt: float) -> void:
	var boss: Ace = null
	var escorts: Array = []
	for e in get_tree().get_nodes_in_group("enemy"):
		if int(e.get_meta("arena", -1)) != int(a["id"]) or not e.is_alive():
			continue
		if e is Ace:
			boss = e
		elif e.has_meta("escort"):
			escorts.append(e)
	if boss == null:
		if not escorts.is_empty() and a.has("escort_t"):
			for e in escorts:
				e._explode()
		return
	var want := ESCORTS + (1 if boss.phase == 2 else 0)
	a["escort_t"] = float(a.get("escort_t", 1.0)) - dt
	if escorts.size() < want and float(a["escort_t"]) <= 0.0:
		a["escort_t"] = ESCORT_DELAY
		var sp: Array = a["spawns"]
		var m := sp[Game.rng.randi() % sp.size()] as Node3D
		var w: Wasp = load(TYPES["swarm"]).new()
		w.max_hp = 30.0
		w.shot_damage = 25.0
		w.burst_count = 2
		w.telegraph_time = 0.7
		w.position = m.global_position + Vector3(Game.rng.randf_range(-8, 8), Game.rng.randf_range(-3, 6), Game.rng.randf_range(-8, 8))
		w.set_meta("arena", a["id"])
		w.set_meta("escort", true)
		w.engage_range = 400.0
		w.leash = 160.0
		Game.flash(w.position, Color(1.0, 0.35, 0.3), 4.0, 0.3)
		add_child(w)


func _update_arenas(dt: float) -> void:
	if not Game.enemies_enabled:
		return
	var s := best_index * PATH_STEP
	for a in arenas:
		match a["state"]:
			"idle":
				if a.has("center"):
					var off: Vector3 = player.global_position - (a["center"] as Vector3)
					off.y = 0.0
					if off.length() < float(a["radius"]) * 0.7:
						_lock(a)
				elif s >= float(a["s0"]) + 30.0:
					_lock(a)
			"intro":
				a["t"] -= dt
				if a["t"] <= 0.0:
					_start_wave(a, int(a["wave"]) + 1)
			"fight":
				_escorts(a, dt)
				if arena_enemies(a["id"]) == 0:
					var waves: Array = ARENA_WAVES[a["id"]]
					if int(a["wave"]) + 1 >= waves.size():
						_open(a)
					else:
						Game.say("WAVE %d CLEAR" % (int(a["wave"]) + 1), Color(0.5, 1.0, 0.6))
						a["state"] = "intro"
						a["t"] = 2.0
						if (waves[int(a["wave"]) + 1] as Dictionary).has("ace"):
							a["t"] = 3.5
							Game.say("WARNING — ACE APPROACHING", Color(1.0, 0.3, 0.3))


## Safety net: if you're somehow outside the arena you're locked in (past the exit,
## back past the entry), you're put back inside.
func _contain() -> void:
	if current < 0 or path.is_empty():
		return
	var a: Dictionary = arenas[current]
	if a.has("center"):
		var c: Vector3 = a["center"]
		var off := player.global_position - c
		off.y = 0.0
		if off.length() > float(a["radius"]) - 2.0:
			print("contain: put the player back inside arena %d" % (current + 1))
			var p := c + off.normalized() * (float(a["radius"]) - 40.0) + Vector3.UP * maxf(player.global_position.y, 30.0)
			player.place_at(Transform3D(Basis.looking_at(-off.normalized(), Vector3.UP), p))
			Game.say("STAY IN THE ARENA", Color(1.0, 0.6, 0.3))
		return
	var entry: Node3D = a["barriers"].get("entry")
	var exit: Node3D = a["barriers"].get("exit")
	var back := -1.0
	# Barrier -Z points along the path (into the next stretch).
	if exit != null and (player.global_position - exit.global_position).dot(-exit.global_basis.z) > 4.0:
		back = float(a["s1"]) - 20.0
	elif entry != null and (player.global_position - entry.global_position).dot(-entry.global_basis.z) < -4.0:
		back = float(a["s0"]) + 20.0
	if back < 0.0:
		return
	print("contain: put the player back inside arena %d" % (current + 1))
	var i := clampi(int(back / PATH_STEP), 0, path.size() - 1)
	player.place_at(path[i].global_transform)
	path_index = i
	Game.say("STAY IN THE ARENA", Color(1.0, 0.6, 0.3))


func _lock(a: Dictionary) -> void:
	current = a["id"]
	a["state"] = "intro"
	a["t"] = 1.5
	a["wave"] = -1
	_set_barrier(a["barriers"].get("entry"), true)
	_set_barrier(a["barriers"].get("exit"), true)
	_set_barrier(a["barriers"].get("ring"), true)
	Game.say("ARENA %d — LOCKED. %d waves." % [int(a["id"]) + 1, (ARENA_WAVES[a["id"]] as Array).size()], Color(1.0, 0.6, 0.3))


func _start_wave(a: Dictionary, i: int) -> void:
	a["wave"] = i
	a["state"] = "fight"
	var spec: Dictionary = ARENA_WAVES[a["id"]][i]
	if spec.has("ace"):
		a["checkpoint"] = i   # going down to the ace restarts the duel, not the arena
		Game.say("ACE — VESPER", Color(1.0, 0.35, 0.35))
	else:
		Game.say("WAVE %d / %d" % [i + 1, (ARENA_WAVES[a["id"]] as Array).size()], Color(1.0, 0.85, 0.5))
	var spawns: Array = (a["spawns"] as Array).duplicate()
	var mounts: Array = (a["mounts"] as Array).duplicate()
	spawns.shuffle()
	mounts.shuffle()
	var k := 0
	var mk := 0
	for type in spec:
		for j in int(spec[type]):
			if type == "ace":
				# Enters from the far end of the arena, away from you.
				var far: Node3D = spawns[0]
				for sm in spawns:
					if (sm as Node3D).global_position.distance_to(player.global_position) > far.global_position.distance_to(player.global_position):
						far = sm
				var ax := far.global_transform
				ax.origin += Vector3.UP * 15.0
				_spawn("ace", ax, a["id"])
			elif type == "turret":
				if mk < mounts.size():
					_spawn("turret", (mounts[mk] as Node3D).global_transform, a["id"])
					mk += 1
			else:
				var m := spawns[k % spawns.size()] as Node3D
				k += 1
				var x := m.global_transform
				x.origin += Vector3(Game.rng.randf_range(-8, 8), Game.rng.randf_range(-4, 4), Game.rng.randf_range(-8, 8))
				_spawn(type, x, a["id"])


func _open(a: Dictionary) -> void:
	a["state"] = "cleared"
	current = -1
	arenas_cleared += 1
	_set_barrier(a["barriers"].get("entry"), false)
	_set_barrier(a["barriers"].get("exit"), false)
	_set_barrier(a["barriers"].get("ring"), false)
	Game.say("ARENA %d CLEAR — GATE OPEN" % (int(a["id"]) + 1), Color(0.5, 1.0, 0.6))
	player.add_tempo(15.0, "GATE OPEN")


func _spawn(type: String, xform: Transform3D, arena_id: int) -> Enemy:
	var e: Enemy = load(TYPES[type]).new()
	e.position = xform.origin
	e.set_meta("arena", arena_id)
	if e is Turret:
		(e as Turret).facing = -xform.basis.z
	if arena_id >= 0:
		e.engage_range = 400.0
		e.leash = 160.0
		Game.flash(xform.origin, e.hud_color, 6.0, 0.4)
	add_child(e)
	return e


# --- progress, respawn, finish ------------------------------------------------------
func progress() -> float:
	return float(best_index) / maxf(1.0, path.size() - 1.0)


func respawn_point() -> Transform3D:
	deaths += 1
	if respawn_override.is_valid():
		return respawn_override.call()
	if current >= 0:
		# Died in an arena: back to its entrance, arena restarts from wave 1.
		var a: Dictionary = arenas[current]
		for e in get_tree().get_nodes_in_group("enemy"):
			if int(e.get_meta("arena", -1)) == current:
				e.queue_free()
		a["state"] = "intro"
		a["t"] = 2.0
		if a.has("checkpoint"):
			a["wave"] = int(a["checkpoint"]) - 1
			Game.say("REMATCH", Color(1.0, 0.4, 0.35))
		else:
			a["wave"] = -1
			Game.say("ARENA %d RESTARTS" % (current + 1), Color(1.0, 0.6, 0.3))
		var idx := clampi(int((float(a["s0"]) + 10.0) / PATH_STEP), 0, path.size() - 1)
		return path[idx].global_transform
	if path.is_empty():
		return player.spawn_xform
	return path[clampi(best_index - 2, 0, path.size() - 1)].global_transform


func arena_status() -> String:
	if current >= 0:
		var a: Dictionary = arenas[current]
		var n := (ARENA_WAVES[current] as Array).size()
		if a["state"] == "intro" and int(a["wave"]) < 0:
			return "ARENA %d / %d — LOCKED" % [current + 1, arenas.size()]
		return "ARENA %d / %d    WAVE %d / %d    enemies %d" % [current + 1, arenas.size(), int(a["wave"]) + 1, n, arena_enemies(current)]
	if not results.is_empty() or boss_mode:
		return ""
	return "arenas cleared %d / %d" % [arenas_cleared, arenas.size()]


func _process(dt: float) -> void:
	if not finished:
		elapsed += dt
		tempo_sum += player.tempo
		tempo_samples += 1
	_track_progress()
	_contain()
	_update_arenas(dt)


func _track_progress() -> void:
	if path.is_empty() or player == null:
		return
	var best := path_index
	var bd := INF
	for i in range(maxi(0, path_index - 3), mini(path.size(), path_index + 8)):
		var d := path[i].global_position.distance_squared_to(player.global_position)
		if d < bd:
			bd = d
			best = i
	path_index = best
	best_index = maxi(best_index, path_index)
	if not finished and best_index >= path.size() - 1 and not boss_mode:
		_finish()


func _finish(cleared := true, title := "") -> void:
	if finished:
		return
	finished = true
	var avg_tempo := tempo_sum / maxf(1.0, tempo_samples)
	var time_pts := clampf(1.0 - (elapsed - par_time) / par_time, 0.0, 1.0) * 35.0
	var dmg_pts := clampf(1.0 - player.damage_taken / (player.tuning.ap_max * 2.0), 0.0, 1.0) * 30.0
	var tempo_pts := avg_tempo / 100.0 * 35.0
	var score := (time_pts + dmg_pts + tempo_pts) * (1.0 if deaths == 0 else 0.85)
	if Game.best_time <= 0.0 or elapsed < Game.best_time:
		Game.best_time = elapsed
	results = {
		"title": title if title != "" else finish_title, "cleared": cleared, "wave": arenas_cleared, "time": elapsed, "damage": player.damage_taken,
		"hits": player.hits_taken, "perfect": player.perfect_dodges, "kills": player.kills, "deaths": deaths,
		"avg_tempo": avg_tempo, "time_at_s": player.time_at_s, "score": score, "grade": _grade(score),
	}
	if cleared:
		Game.say(finish_title, Color(0.5, 1.0, 0.6))
	print("RUN RESULT ", results)
	print("FLOW crashes %d (within 1.5 s of a kill: %d), exits that had to slow for a wall %d" % [player.crashes, player.kill_crashes, player.exits_blocked])


func _grade(score: float) -> String:
	for g in [[96.0, "SSS"], [90.0, "SS"], [80.0, "S"], [65.0, "A"], [50.0, "B"], [30.0, "C"]]:
		if score >= g[0]:
			return g[1]
	return "D"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("switch_level"):
		# canyon -> open field -> THE CUTTER -> THE DUEL -> arena test -> canyon
		var order := ["res://scenes/main.tscn", "res://scenes/open_main.tscn", "res://scenes/cutter_main.tscn",
			"res://scenes/duel_main.tscn", "res://scenes/arena_main.tscn"]
		var i := order.find(scene_file_path)
		Game.mob_lab = false
		get_tree().change_scene_to_file(order[(i + 1) % order.size()])
	elif event.is_action_pressed("toggle_enemies"):
		Game.enemies_enabled = not Game.enemies_enabled
		get_tree().reload_current_scene()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
