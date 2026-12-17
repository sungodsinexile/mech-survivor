class_name FlightCombat
extends Node
## Face-button melee. Press any attack: you dash at the target at your own speed
## and hit it. Mash to keep hitting: the speed you entered the combo with carries
## (decaying a little per hit), so a fast entry makes every follow-up hit hard.
## Tempo rank upgrades every button (tier 1: D-C, tier 2: B-A, tier 3: S).
##
##   ✕ strike  T1 punch (keeps the enemy in front of you: the mash button)
##             T2 vanish: if something is launched, blink ahead of it and spike it
##             T3 triple rush, last hit launches
##   □ slash   T1 arc cleave in front   T2 360° spin slash   T3 spin + air slash (60 m cone)
##   △ slam    T1 hammer it downward    T2 + shockwave 10 m  T3 + shockwave 16 m
##   ○ kick    T1 kick it along your flight path (wall splats)
##             T2 flip kick: launch it upward   T3 tornado: 3 hits then launch
##   L3        OVERDRIVE (meter full): blink through every enemy nearby

const COLORS := {
	"strike": Color(1.0, 0.85, 0.45), "slash": Color(0.45, 0.9, 1.0),
	"slam": Color(1.0, 0.5, 0.2), "kick": Color(0.8, 1.0, 0.45),
}

var mech: FlightMech
var queue: Array[String] = []
var move := ""
var target: Node3D = null
var dash_t := 0.0
var dash_speed := 0.0
var recover_t := 0.0
var stick_t := 0.0
var combo_n := 0
var combo_t := 0.0
var momentum := 0.0
var pending: Array = []       # [delay, target, mult, launch, kind]
var last_launched: Node3D = null
var last_damage := 0.0
var last_move := ""
var last_tier := 1
var overdrive_running := false


func tier() -> int:
	var t := mech.tuning
	if mech.tempo >= t.tier3_tempo:
		return 3
	if mech.tempo >= t.tier2_tempo:
		return 2
	return 1


## Name of what each button does right now (for the HUD).
func move_name(m: String, tr := -1) -> String:
	if tr < 0:
		tr = tier()
	match m:
		"strike":
			return ["PUNCH", "VANISH" if vanish_candidate() != null else "HEAVY PUNCH", "TRIPLE RUSH"][tr - 1] if not (tr == 3 and vanish_candidate() != null) else "VANISH"
		"slash":
			return ["SLASH", "SPIN SLASH", "AIR SLASH"][tr - 1]
		"slam":
			return ["SLAM", "METEOR", "CRATER"][tr - 1]
		"kick":
			return ["KICK", "FLIP KICK", "TORNADO"][tr - 1]
	return m


func controlling() -> bool:
	return dash_t > 0.0 or overdrive_running or (stick_t > 0.0 and _valid(target))


func focus_target() -> Node3D:
	if (dash_t > 0.0 or stick_t > 0.0) and _valid(target):
		return target
	return null


func press(m: String) -> void:
	if overdrive_running:
		return
	if queue.size() < 2:
		queue.append(m)


## Getting hit breaks your combo and cancels whatever you were doing.
func break_combo() -> void:
	queue.clear()
	pending.clear()
	dash_t = 0.0
	stick_t = 0.0
	combo_n = 0
	combo_t = 0.0
	momentum = 0.0


func _valid(e) -> bool:
	return e != null and is_instance_valid(e) and e.is_alive()


func physics(dt: float) -> void:
	recover_t = maxf(0.0, recover_t - dt)
	stick_t = maxf(0.0, stick_t - dt)
	combo_t = maxf(0.0, combo_t - dt)
	if combo_t <= 0.0:
		combo_n = 0
		momentum = 0.0
	_pending(dt)
	if overdrive_running:
		return
	if mech.stun_t > 0.0:
		queue.clear()
		dash_t = 0.0
		stick_t = 0.0
		return
	if dash_t > 0.0:
		_dash(dt)
		return
	if stick_t > 0.0 and _valid(target):
		# Stay on the enemy while mashing (only if it's actually within reach).
		var to: Vector3 = target.aim_center() - mech.aim_center()
		if to.length() > mech.tuning.reach * 3.0 + target.hit_radius():
			stick_t = 0.0
		else:
			var hold: Vector3 = to - to.normalized() * (mech.tuning.reach * 0.7 + target.hit_radius())
			mech.velocity = (target.get("velocity") as Vector3) + (hold * 6.0).limit_length(25.0)
	if recover_t <= 0.0 and not queue.is_empty():
		_start(queue.pop_front())


func _start(m: String) -> void:
	var tr := tier()
	var tun := mech.tuning
	last_move = m
	last_tier = tr
	if m == "strike" and tr >= 2:
		var v := vanish_candidate()
		if v != null:
			_vanish(v)
			return
	if m == "slash" and tr >= 3:
		_air_slash()
	var rng := tun.dash_range + mech.speed() * 0.35
	var t: Node3D = null
	if _valid(target) and combo_t > 0.0 and target.aim_center().distance_to(mech.aim_center()) < rng:
		t = target
	elif _valid(mech.lock_target) and mech.lock_target.aim_center().distance_to(mech.aim_center()) < rng:
		t = mech.lock_target
	elif _valid(mech.soft_target) and mech.soft_target.aim_center().distance_to(mech.aim_center()) < rng:
		t = mech.soft_target
	if t == null:
		mech.model.attack(m, tr)
		var fwd: Vector3 = mech.basis_vectors()[0]
		mech.velocity += fwd * 6.0
		recover_t = tun.attack_recovery
		return
	target = t
	move = m
	var to: Vector3 = t.aim_center() - mech.aim_center()
	if to.length() <= tun.reach + t.hit_radius():
		_execute(m, t, to.normalized())
	else:
		dash_speed = maxf(mech.speed() + tun.dash_bonus, tun.dash_min_speed)
		dash_t = clampf(to.length() / dash_speed + 0.3, 0.4, 2.5)


func _dash(dt: float) -> void:
	dash_t -= dt
	if not _valid(target):
		dash_t = 0.0
		return
	var to: Vector3 = target.aim_center() - mech.aim_center()
	var d: float = to.length()
	var dir: Vector3 = to / maxf(d, 0.01)
	mech.velocity = dir * dash_speed
	if d <= mech.tuning.reach + target.hit_radius():
		dash_t = 0.0
		_execute(move, target, dir)
	elif dash_t <= 0.0:
		recover_t = mech.tuning.attack_recovery


func _execute(m: String, t: Node3D, dir: Vector3) -> void:
	var tun := mech.tuning
	var tv: Vector3 = t.get("velocity")
	var closing := maxf(0.0, (mech.velocity - tv).dot(dir))
	if combo_t <= 0.0:
		combo_n = 0
		momentum = 0.0
	momentum = maxf(momentum * tun.momentum_keep_per_hit, closing)
	var eff := maxf(closing, momentum)
	combo_n += 1
	combo_t = tun.combo_window
	var tr := tier()
	var base := mech.strike_damage(eff)
	var fly := mech.velocity.normalized() if mech.speed() > 5.0 else dir
	var launch_v := tun.launch_speed + eff * tun.launch_per_speed
	var col: Color = COLORS[m]
	var res := ""
	match m:
		"strike":
			# Punches never launch on their own: they keep the enemy in front of you for mashing.
			# (Launching is ○ kick / △ slam's job, or the tier 3 rush finisher.)
			var ram := false
			var mult := 1.0 if tr == 1 else 1.25
			if tr == 3:
				mult = 0.8
				pending.append([0.07, t, 0.6, false, "strike"])
				pending.append([0.14, t, 0.8, true, "strike"])
			res = _apply(t, base * mult, (dir + Vector3.UP * 0.1).normalized() * launch_v if ram else dir * (5.0 + eff * 0.08), ram, dir, col)
		"slash":
			var radius := tun.reach + 2.5 if tr == 1 else 9.0
			var hit_main := false
			for e in get_tree().get_nodes_in_group("enemy"):
				if not e.is_alive():
					continue
				var to: Vector3 = e.aim_center() - mech.aim_center()
				if to.length() > radius + e.hit_radius():
					continue
				if tr == 1 and to.length() > 2.5 and dir.angle_to(to) > deg_to_rad(80.0):
					continue
				var out := to.normalized() if to.length() > 0.1 else dir
				var r := _apply(e, base * 0.85, out * (6.0 + eff * 0.1), false, out, col)
				if e == t:
					res = r
					hit_main = true
			if not hit_main:
				res = _apply(t, base * 0.85, dir * 6.0, false, dir, col)
			if tr >= 2:
				Game.ring(mech.aim_center(), radius, Color(0.45, 0.9, 1.0, 0.8), 0.22)
			else:
				Game.beam(t.aim_center() + mech.global_basis.x * 3.0 + Vector3.UP * 1.5, t.aim_center() - mech.global_basis.x * 3.0 - Vector3.UP * 1.5, col, 0.25, 0.18)
		"slam":
			var down := (Vector3.DOWN * 0.9 + fly * 0.35).normalized()
			res = _apply(t, base * 1.2, down * launch_v, true, dir, col)
			if tr >= 2:
				var r2 := 10.0 if tr == 2 else 16.0
				var wave_mult := 0.5 if tr == 2 else 0.8
				Game.ring(t.aim_center(), r2, Color(1.0, 0.55, 0.2, 0.9), 0.35)
				for e in get_tree().get_nodes_in_group("enemy"):
					if e == t or not e.is_alive():
						continue
					var to: Vector3 = e.aim_center() - t.aim_center()
					if to.length() < r2 + e.hit_radius():
						var out := (to.normalized() + Vector3.UP * 0.4).normalized()
						_apply(e, base * wave_mult, out * (25.0 + eff * 0.2), true, out, col)
		"kick":
			if tr == 1:
				res = _apply(t, base, (fly + Vector3.UP * 0.12).normalized() * launch_v, true, dir, col)
			elif tr == 2:
				res = _apply(t, base, (Vector3.UP * 0.85 + fly * 0.35).normalized() * launch_v * 0.9, true, dir, col)
				mech.model.flip()
			else:
				res = _apply(t, base * 0.5, dir * 4.0, false, dir, col)
				pending.append([0.07, t, 0.5, false, "kick"])
				pending.append([0.15, t, 1.0, true, "kick"])
				mech.model.spin()
	mech.model.attack(m, tr)
	recover_t = tun.attack_recovery
	if res == "clang" or res == "block":
		mech.velocity = -dir * 16.0 + Vector3.UP * 3.0
		Game.style_event.emit("CLANG — come in faster" if res == "clang" else "BLOCKED — hit it from the side", 0.0)
		combo_n = 0
		combo_t = 0.0
		stick_t = 0.0
		recover_t = 0.3
		return
	if res == "kill":
		stick_t = 0.0
		return
	if _valid(t) and t.launched():
		stick_t = 0.0
		mech.velocity = dir * eff * 0.3
	else:
		stick_t = 0.35


## One hit on one enemy. Returns "clang" / "hit" / "kill".
func _apply(e, dmg: float, knock: Vector3, launch: bool, dir: Vector3, col: Color) -> String:
	var tun := mech.tuning
	if not _valid(e):
		return "none"
	if e.get("broken"):
		dmg *= tun.broken_bonus
		launch = true
		if knock.length() < tun.launch_speed:
			knock = (dir + Vector3.UP * 0.15).normalized() * (tun.launch_speed + momentum * 0.4)
		Game.style_event.emit("BREAK", 0.0)
	var res: String = e.take_hit(dmg, knock, launch)
	if res == "clang" or res == "block":
		return res
	last_damage = dmg
	Game.hit_confirmed.emit()
	Game.damage_number.emit(e.aim_center(), dmg, col)
	Game.flash(e.aim_center() - dir * e.hit_radius(), col, 1.4 + dmg * 0.012, 0.14)
	mech.add_tempo(tun.gain_hit)
	if not overdrive_running:
		mech.add_ult(dmg * tun.ult_per_damage)
	mech.rig.add_shake(clampf(0.08 + dmg * 0.0015, 0.08, 0.6))
	if not overdrive_running:
		Game.hitstop(clampf(tun.hitstop_base + dmg * 0.0003, 0.0, 0.12))
	if launch:
		last_launched = e
	if res == "kill":
		mech.register_kill(e, momentum)
		if overdrive_running:
			mech.ult = 0.0
	return res


func _pending(dt: float) -> void:
	for p in pending:
		p[0] -= dt
	var due := pending.filter(func(p): return p[0] <= 0.0)
	pending = pending.filter(func(p): return p[0] > 0.0)
	for p in due:
		var t = p[1]
		if not _valid(t) or t.aim_center().distance_to(mech.aim_center()) > mech.tuning.reach * 3.0:
			continue
		var dir: Vector3 = (t.aim_center() - mech.aim_center()).normalized()
		var launch: bool = p[3]
		var base := mech.strike_damage(momentum) * float(p[2])
		var fly := mech.velocity.normalized() if mech.speed() > 5.0 else dir
		var kv: Vector3 = (fly + Vector3.UP * 0.15).normalized() * (mech.tuning.launch_speed + momentum * mech.tuning.launch_per_speed) if launch else dir * 4.0
		var res := _apply(t, base, kv, launch, dir, COLORS[p[4]])
		mech.model.attack(p[4], 3)
		combo_n += 1
		combo_t = mech.tuning.combo_window
		if res == "kill" or (launch and _valid(t)):
			stick_t = 0.0
		else:
			stick_t = 0.3


func vanish_candidate() -> Node3D:
	for e in [last_launched, mech.lock_target]:
		if e != null and is_instance_valid(e) and e.is_alive() and e.launched() and e.aim_center().distance_to(mech.aim_center()) < 100.0:
			return e
	return null


## Blink ahead of a launched enemy and spike it back the way it came (or down).
## Where a teleport from `from` toward `to` may land without passing through world
## geometry (walls, arena barriers): `to`, or just short of the first wall.
func _safe_point(from: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD)
	var hit := mech.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return to
	return (hit.position as Vector3) - (to - from).normalized() * 2.5


func _blocked(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD)
	return not mech.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _vanish(e: Node3D) -> void:
	var tun := mech.tuning
	mech.tempo = maxf(0.0, mech.tempo - tun.vanish_cost)
	var ev: Vector3 = e.get("velocity")
	var evd := ev.normalized()
	var old := mech.global_position
	mech.global_position = _safe_point(e.aim_center(), e.aim_center() + evd * 5.0 + Vector3.UP * 0.6)
	mech.reset_physics_interpolation()
	Game.flash(old, Color(0.5, 0.9, 1.0, 0.7), 3.0, 0.3)
	Game.beam(old, mech.global_position, Color(0.5, 0.9, 1.0, 0.5), 0.5, 0.25)
	var high := _height_above_ground(e.aim_center()) > 10.0
	var dir := (Vector3.DOWN - evd * 0.35).normalized() if high else -evd
	momentum = maxf(momentum, ev.length() + tun.dash_bonus)
	combo_n += 1
	combo_t = tun.combo_window
	var res := _apply(e, mech.strike_damage(momentum) * 1.2, dir * (tun.launch_speed + ev.length() * 0.6), true, dir, Color(0.6, 0.95, 1.0))
	mech.model.attack("slam", 2)
	mech.velocity = -dir * 4.0
	recover_t = tun.attack_recovery
	target = e
	if res != "clang":
		Game.style_event.emit("VANISH", 0.0)


func _air_slash() -> void:
	var fwd: Vector3 = mech.basis_vectors()[0]
	var origin := mech.aim_center()
	Game.beam(origin + fwd * 2.0, origin + fwd * 60.0, Color(0.45, 0.9, 1.0, 0.7), 1.6, 0.25)
	var space := mech.get_world_3d().direct_space_state
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - origin
		if to.length() < 60.0 and fwd.angle_to(to) < deg_to_rad(18.0):
			var q := PhysicsRayQueryParameters3D.create(origin, e.aim_center(), Game.LAYER_WORLD)
			if space.intersect_ray(q).is_empty():
				_apply(e, mech.strike_damage(maxf(mech.speed(), momentum)) * 0.6, to.normalized() * 10.0, false, to.normalized(), COLORS["slash"])


func _height_above_ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 200.0, Game.LAYER_WORLD)
	var hit := mech.get_world_3d().direct_space_state.intersect_ray(q)
	return p.y - (hit.position as Vector3).y if not hit.is_empty() else 200.0


## OVERDRIVE: blink through every enemy in range, hitting each, then a shockwave.
func overdrive() -> void:
	var tun := mech.tuning
	if mech.ult < 100.0 or overdrive_running:
		return
	var targets := []
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_alive() and (e as Node3D).global_position.distance_to(mech.global_position) < tun.ult_range:
			targets.append(e)
	if targets.is_empty():
		Game.style_event.emit("OVERDRIVE: no targets", 0.0)
		return
	targets.sort_custom(func(a, b): return a.global_position.distance_to(mech.global_position) < b.global_position.distance_to(mech.global_position))
	targets = targets.slice(0, tun.ult_max_targets)
	mech.ult = 0.0
	overdrive_running = true
	queue.clear()
	dash_t = 0.0
	mech.iframes = 10.0
	mech.add_tempo(20.0, "OVERDRIVE")
	Engine.time_scale = 0.55
	var prev := mech.global_position
	var fwd := mech.velocity.normalized() if mech.speed() > 3.0 else -mech.global_basis.z
	momentum = maxf(momentum, tun.boost_speed * 1.5)
	var i := 0
	for e in targets:
		if not _valid(e):
			continue
		var c: Vector3 = e.aim_center()
		if _blocked(prev, c):
			continue   # never chain through a wall or an arena barrier
		var dir := (c - prev).normalized()
		mech.global_position = c - dir * 3.5
		mech.reset_physics_interpolation()
		mech.velocity = Vector3.ZERO
		Game.beam(prev, mech.global_position, Color(0.55, 0.95, 1.0, 0.6), 0.7, 0.3)
		Game.flash(prev, Color(0.5, 0.9, 1.0, 0.6), 2.5, 0.25)
		var m: String = ["strike", "kick", "slam", "slash"][i % 4]
		_apply(e, mech.strike_damage(momentum) * tun.ult_damage_mult, (dir + Vector3.UP * 0.2).normalized() * (tun.launch_speed + 40.0), true, dir, COLORS[m])
		mech.model.attack(m, 3)
		mech.rig.add_shake(0.3)
		combo_n += 1
		combo_t = tun.combo_window
		prev = mech.global_position
		fwd = dir
		i += 1
		await get_tree().create_timer(0.1, true, false, true).timeout
	Game.ring(mech.aim_center(), 30.0, Color(0.6, 0.95, 1.0, 0.9), 0.5)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_alive() and (e as Node3D).global_position.distance_to(mech.global_position) < 30.0:
			var out := ((e as Node3D).global_position - mech.global_position).normalized()
			_apply(e, mech.strike_damage(momentum), out * 50.0, true, out, Color(0.6, 0.95, 1.0))
	Engine.time_scale = 1.0
	mech.iframes = 0.6
	mech.velocity = fwd * tun.boost_speed * 1.3
	overdrive_running = false
