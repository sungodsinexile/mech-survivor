class_name FlightCombat
extends Node
## Face-button melee. Every button has ONE job. TAP it for the free light attack;
## HOLD it (hold_time) for the heavy version, which costs EN (see FlightMech.en).
## Tempo tiers make each job bigger, they don't swap moves.
##
##   ✕ STRIKE  single target. Tap PUNCH: never launches, keeps the enemy in front of
##             you, so it's the mash button (tier 3: 3-hit flurry).
##             Hold VANISH: blink to your target from up to vanish_range away (or onto
##             a launched enemy) and spike it. The way back in after you peel off.
##   □ SLASH   crowds. Tap SLASH: an arc that hits everything in front (tier 2+: a
##             full 360° spin, wider at tier 3). Hold BLADE WAVE: a crescent that
##             cuts everything in a long cone ahead.
##   △ SLAM    breaker. Tap SLAM: hammer it down; goes through armor (no CLANG) and
##             cracks an ace's guard (tier 2+: shockwave). Hold METEOR: a huge
##             crash with a wide shockwave that SHATTERS shields and smashes guard.
##   ○ KICK    spacing. Tap KICK: boot it along your flight path (into walls, into
##             other enemies: BOWLED) and KICK OFF, rebounding back and up at speed:
##             your way out. Hold TORNADO: three spinning kicks, a big launch, kick off.
##   L3        OVERDRIVE (meter full): blink through every enemy nearby

const COLORS := {
	"strike": Color(1.0, 0.85, 0.45), "slash": Color(0.45, 0.9, 1.0),
	"slam": Color(1.0, 0.5, 0.2), "kick": Color(0.8, 1.0, 0.45),
}
const TAP_NAMES := {"strike": "PUNCH", "slash": "SLASH", "slam": "SLAM", "kick": "KICK"}
const HEAVY_NAMES := {"strike": "VANISH", "slash": "BLADE WAVE", "slam": "METEOR", "kick": "TORNADO"}

var mech: FlightMech
var queue: Array = []          # [move, heavy]
var move := ""
var heavy := false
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
var last_heavy := false
var last_tier := 1
var overdrive_running := false
## What the current hit is ("punch", "slash", "slam", "meteor", "kick", "tornado",
## "vanish", "wave", "overdrive"): enemies read it (armor, shields, the ace's guard).
var hit_kind := ""
var bowled := 0


func tier() -> int:
	var t := mech.tuning
	if mech.tempo >= t.tier3_tempo:
		return 3
	if mech.tempo >= t.tier2_tempo:
		return 2
	return 1


func cost(m: String) -> float:
	var t := mech.tuning
	return {"strike": t.cost_vanish, "slash": t.cost_wave, "slam": t.cost_meteor, "kick": t.cost_tornado}[m]


## Name of what each button does (for the HUD). Tier shows as I / II / III.
func move_name(m: String, tr := -1) -> String:
	if tr < 0:
		tr = tier()
	if not TAP_NAMES.has(m):
		return m
	return TAP_NAMES[m] + ["", " II", " III"][tr - 1]


func heavy_name(m: String) -> String:
	return HEAVY_NAMES.get(m, m)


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
		queue.append([m, false])


func press_heavy(m: String) -> void:
	if overdrive_running:
		return
	if queue.size() < 2:
		queue.append([m, true])


## Getting hit breaks your combo and cancels whatever you were doing.
func break_combo() -> void:
	queue.clear()
	pending.clear()
	dash_t = 0.0
	stick_t = 0.0
	combo_n = 0
	combo_t = 0.0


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
		var q: Array = queue.pop_front()
		_start(q[0], q[1])


func _pick_target(rng: float) -> Node3D:
	if _valid(target) and combo_t > 0.0 and target.aim_center().distance_to(mech.aim_center()) < rng:
		return target
	if _valid(mech.lock_target) and mech.lock_target.aim_center().distance_to(mech.aim_center()) < rng:
		return mech.lock_target
	if _valid(mech.soft_target) and mech.soft_target.aim_center().distance_to(mech.aim_center()) < rng:
		return mech.soft_target
	return null


func _start(m: String, hv: bool) -> void:
	var tr := tier()
	var tun := mech.tuning
	if hv:
		# Heavies with nothing to use them on don't charge you.
		if m == "strike" and _vanish_target() == null:
			Game.style_event.emit("VANISH: no target", 0.0)
			hv = false
		elif not mech.spend_en(cost(m)):
			hv = false
	last_move = m
	last_heavy = hv
	last_tier = tr
	if hv and m == "strike":
		_vanish(_vanish_target())
		return
	if hv and m == "slash":
		_blade_wave()
		return
	var rng := tun.dash_range + mech.speed() * 0.35
	var t := _pick_target(rng)
	if t == null:
		mech.model.attack(m, tr, hv)
		if hv and m == "slam":
			_shockwave(mech.aim_center(), tun.meteor_radius, mech.strike_damage(mech.speed()) * 0.8, "meteor")
		var fwd: Vector3 = mech.basis_vectors()[0]
		mech.velocity += fwd * 6.0
		recover_t = tun.attack_recovery
		return
	target = t
	move = m
	heavy = hv
	var to: Vector3 = t.aim_center() - mech.aim_center()
	if to.length() <= tun.reach + t.hit_radius():
		_execute(m, hv, t, to.normalized())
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
		_execute(move, heavy, target, dir)
	elif dash_t <= 0.0:
		recover_t = mech.tuning.attack_recovery


func _execute(m: String, hv: bool, t: Node3D, dir: Vector3) -> void:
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
	var kick_off := false
	match m:
		"strike":
			# Punches never launch: they keep the enemy in front of you for mashing.
			hit_kind = "punch"
			var mult: float = [1.0, 1.2, 0.8][tr - 1]
			if tr == 3:
				pending.append([0.07, t, 0.6, false, "strike"])
				pending.append([0.14, t, 0.8, false, "strike"])
			res = _apply(t, base * mult, dir * (5.0 + eff * 0.08), false, dir, col)
			Game.ring(t.aim_center() - dir * t.hit_radius(), 2.5, Color(col.r, col.g, col.b, 0.7), 0.12, dir)
		"slash":
			hit_kind = "slash"
			var radius: float = [tun.reach + 3.0, 9.0, 12.0][tr - 1]
			var full := tr >= 2
			var hit_main := false
			for e in get_tree().get_nodes_in_group("enemy"):
				if not e.is_alive():
					continue
				var to: Vector3 = e.aim_center() - mech.aim_center()
				if to.length() > radius + e.hit_radius():
					continue
				if not full and to.length() > 2.5 and dir.angle_to(to) > deg_to_rad(60.0):
					continue
				var out := to.normalized() if to.length() > 0.1 else dir
				var r := _apply(e, base * 0.75, out * (6.0 + eff * 0.1), false, out, col)
				if e == t:
					res = r
					hit_main = true
			if not hit_main:
				res = _apply(t, base * 0.75, dir * 6.0, false, dir, col)
			var side: Vector3 = mech.global_basis.x
			if full:
				Game.arc(mech.aim_center(), dir, side, radius, 0.0, TAU, Color(0.5, 0.95, 1.0, 0.9), 0.25, 0.22)
			else:
				var sgn := -1.0 if mech.model.slash_dir > 0.0 else 1.0   # attack() flips slash_dir next
				Game.arc(mech.aim_center(), dir, side * sgn + Vector3.UP * 0.3, radius, -1.1, 1.1, Color(0.5, 0.95, 1.0, 0.95), 0.4, 0.18)
		"slam":
			hit_kind = "meteor" if hv else "slam"
			var down := (Vector3.DOWN * 0.9 + fly * 0.35).normalized()
			res = _apply(t, base * (1.8 if hv else 1.2), down * launch_v * (1.3 if hv else 1.0), true, dir, col)
			var r2: float = tun.meteor_radius + (4.0 if tr == 3 else 0.0) if hv else [0.0, 8.0, 12.0][tr - 1]
			if r2 > 0.0:
				_shockwave(t.aim_center(), r2, base * (0.9 if hv else 0.5), hit_kind, t)
			Game.beam(t.aim_center() + Vector3.UP * 8.0, t.aim_center() - Vector3.UP * 4.0, Color(1.0, 0.6, 0.25, 0.8), 1.4 if hv else 0.8, 0.2)
			if hv:
				Game.shake_at(t.aim_center(), 0.7, 80.0)
				Game.style_event.emit("METEOR", 0.0)
		"kick":
			hit_kind = "tornado" if hv else "kick"
			var lv: float = launch_v * [1.0, 1.2, 1.4][tr - 1]
			if hv:
				res = _apply(t, base * 0.5, dir * 4.0, false, dir, col)
				pending.append([0.08, t, 0.5, false, "kick"])
				pending.append([0.17, t, 1.3, true, "kick_up"])
			else:
				res = _apply(t, base * [1.0, 1.15, 1.3][tr - 1], (fly + Vector3.UP * 0.12).normalized() * lv, true, dir, col)
				kick_off = true
	mech.model.attack(m, tr, hv)
	recover_t = tun.attack_recovery
	if res == "clang" or res == "block":
		mech.velocity = -dir * 16.0 + Vector3.UP * 3.0
		var msg := "CLANG — come in faster, or △ slam it"
		if res == "block":
			msg = "BLOCKED — hit it from the side, or hold △"
		if t is Ace:
			msg = "CLASH!"
		Game.style_event.emit(msg, 0.0)
		combo_n = 0
		combo_t = 0.0
		stick_t = 0.0
		recover_t = 0.3
		return
	if res == "kill":
		stick_t = 0.0   # the kill's speed boost / ricochet carries you on
		return
	if kick_off:
		_kick_off(dir, eff)
		return
	if _valid(t) and t.launched():
		stick_t = 0.0
		mech.velocity = dir * eff * 0.3
	else:
		stick_t = 0.35


## ○: push off the enemy, back and up, at a good fraction of the speed you hit with.
## Disengaging is a move, not a retreat: you're already moving fast for the next pass.
func _kick_off(dir: Vector3, eff: float) -> void:
	var tun := mech.tuning
	stick_t = 0.0
	var sp := maxf(tun.kickoff_min, eff * tun.kickoff_speed)
	mech.velocity = (-dir + Vector3.UP * 0.35).normalized() * sp
	mech.model.flip()
	Game.style_event.emit("KICK OFF", 0.0)


func _shockwave(center: Vector3, r: float, dmg: float, kind: String, skip: Node3D = null) -> void:
	hit_kind = kind
	Game.ring(center, r, Color(1.0, 0.55, 0.2, 0.9), 0.35)
	if kind == "meteor":
		Game.ring(center, r * 0.6, Color(1.0, 0.85, 0.5, 0.9), 0.25, Vector3.UP)
		Game.flash(center, Color(1.0, 0.6, 0.3), r * 0.5, 0.3)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == skip or not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - center
		if to.length() < r + e.hit_radius():
			var out := (to.normalized() + Vector3.UP * 0.4).normalized()
			_apply(e, dmg, out * (30.0 if kind == "meteor" else 25.0), true, out, COLORS["slam"])
	hit_kind = kind


## ✕ hold: who VANISH goes to: a launched enemy first, else your target in range.
func _vanish_target() -> Node3D:
	var v := vanish_candidate()
	if v != null:
		return v
	for e in [mech.lock_target, mech.soft_target]:
		if _valid(e) and e.aim_center().distance_to(mech.aim_center()) < mech.tuning.vanish_range and not _blocked(mech.aim_center(), e.aim_center()):
			return e
	return null


func vanish_candidate() -> Node3D:
	for e in [last_launched, mech.lock_target]:
		if e != null and is_instance_valid(e) and e.is_alive() and e.launched() and e.aim_center().distance_to(mech.aim_center()) < 100.0:
			return e
	return null


## Blink to the enemy and spike it. A launched enemy gets spiked back the way it
## came (or down if it's high); otherwise you appear past it and bat it back
## toward where you were.
func _vanish(e: Node3D) -> void:
	var tun := mech.tuning
	hit_kind = "vanish"
	var old := mech.global_position
	var ev: Vector3 = e.get("velocity")
	var dir: Vector3
	var dest: Vector3
	if e.launched() and ev.length() > 5.0:
		var evd := ev.normalized()
		dest = _safe_point(e.aim_center(), e.aim_center() + evd * 5.0 + Vector3.UP * 0.6)
		var high := _height_above_ground(e.aim_center()) > 10.0
		dir = (Vector3.DOWN - evd * 0.35).normalized() if high else -evd
	else:
		var through: Vector3 = (e.aim_center() - mech.aim_center()).normalized()
		dest = _safe_point(e.aim_center(), e.aim_center() + through * (e.hit_radius() + 3.5) + Vector3.UP * 0.8)
		dir = (-through + Vector3.UP * 0.25).normalized()
	mech.global_position = dest
	mech.reset_physics_interpolation()
	Game.flash(old, Color(0.5, 0.9, 1.0, 0.7), 3.0, 0.3)
	Game.beam(old, mech.global_position, Color(0.5, 0.9, 1.0, 0.5), 0.5, 0.25)
	Game.flash(mech.global_position, Color(0.6, 0.95, 1.0, 0.8), 4.0, 0.25)
	momentum = maxf(maxf(momentum, mech.speed()), tun.boost_speed)
	combo_n += 1
	combo_t = tun.combo_window
	target = e
	var res := _apply(e, mech.strike_damage(momentum) * 1.5, dir * (tun.launch_speed + momentum * 0.6), true, dir, Color(0.6, 0.95, 1.0))
	mech.model.attack("strike", tier(), true)
	mech.velocity = -dir * 6.0
	recover_t = tun.attack_recovery
	stick_t = 0.0
	if res != "clang" and res != "block":
		Game.style_event.emit("VANISH", 0.0)


## □ hold: a crescent that cuts everything in a cone ahead (walls stop it).
func _blade_wave() -> void:
	var tun := mech.tuning
	hit_kind = "wave"
	var t := _pick_target(tun.wave_range)
	var fwd: Vector3 = (t.aim_center() - mech.aim_center()).normalized() if t != null else mech.basis_vectors()[0]
	var origin := mech.aim_center()
	var side := fwd.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	Game.arc(origin + fwd * 3.0, -side, fwd, 7.0, 0.35, PI - 0.35, Color(0.5, 0.95, 1.0, 1.0), 0.3, 0.32, fwd * tun.wave_range)
	Game.arc(origin + fwd * 3.0, -side, fwd, 5.0, 0.6, PI - 0.6, Color(0.8, 1.0, 1.0, 0.8), 0.25, 0.28, fwd * tun.wave_range * 0.9)
	var space := mech.get_world_3d().direct_space_state
	var dmg: float = mech.strike_damage(maxf(mech.speed(), tun.boost_speed * 0.7)) * float([0.9, 1.0, 1.2][tier() - 1])
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - origin
		if to.length() < tun.wave_range and fwd.angle_to(to) < deg_to_rad(tun.wave_cone):
			var q := PhysicsRayQueryParameters3D.create(origin, e.aim_center(), Game.LAYER_WORLD)
			if space.intersect_ray(q).is_empty():
				# Arrives as the wave reaches it.
				pending.append([to.length() / (tun.wave_range / 0.32), e, 1.0, false, "wave", dmg])
				n += 1
	mech.model.attack("slash", tier(), true)
	recover_t = tun.attack_recovery + 0.1
	Game.style_event.emit("BLADE WAVE" + (" ×%d" % n if n > 1 else ""), 0.0)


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
	var tun := mech.tuning
	for p in due:
		var t = p[1]
		var kind: String = p[4]
		var ranged := kind == "wave"
		if not _valid(t) or (not ranged and t.aim_center().distance_to(mech.aim_center()) > tun.reach * 3.0):
			continue
		var dir: Vector3 = (t.aim_center() - mech.aim_center()).normalized()
		var launch: bool = p[3]
		var dmg: float = p[5] if p.size() > 5 else mech.strike_damage(momentum) * float(p[2])
		var fly := mech.velocity.normalized() if mech.speed() > 5.0 else dir
		var lv := tun.launch_speed + momentum * tun.launch_per_speed
		var kv: Vector3 = dir * 4.0
		if kind == "kick_up":
			kv = (Vector3.UP * 0.85 + fly * 0.3).normalized() * lv * 1.3
		elif launch:
			kv = (fly + Vector3.UP * 0.15).normalized() * lv
		elif ranged:
			kv = dir * 12.0
		hit_kind = {"strike": "punch", "kick": "tornado", "kick_up": "tornado", "wave": "wave"}.get(kind, kind)
		var col: Color = COLORS["slash"] if ranged else (COLORS["kick"] if kind.begins_with("kick") else COLORS.get(kind, Color.WHITE))
		var res := _apply(t, dmg, kv, launch, dir, col)
		if ranged:
			continue
		mech.model.attack("kick" if kind.begins_with("kick") else kind, 3, kind != "strike")
		combo_n += 1
		combo_t = tun.combo_window
		if kind == "kick_up":
			_kick_off(dir, maxf(momentum, mech.speed()))
		elif res == "kill" or (launch and _valid(t)):
			stick_t = 0.0
		else:
			stick_t = 0.3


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
		hit_kind = "overdrive"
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
