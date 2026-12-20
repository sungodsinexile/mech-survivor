class_name Ace
extends Enemy
## VESPER: the rival ace. Same frame as you, in black and crimson.
##
## How it fights:
## - FOCUS (its guard: the pilot's nerve): in neutral it rolls with your hits (20% damage, never launched), and if
##   you mash it, it REPELS you (a telegraphed burst; dodge it). Perfect dodges,
##   punishes and clashes break its guard; at zero it's STAGGERED for a moment:
##   launches, splats and real damage. Guard comes back if you ease off.
## - EVADE: it reads slow approaches. A melee dash slower than `evade_below` gets
##   sidestepped. Come in fast (speed is damage) or catch it while it's spent.
## - RUSH: a telegraphed 130 m/s dash, then follow-up dashes (2, or 3 in phase 2).
##   Each can be perfect-dodged; after the string it's spent (PUNISH).
## - GUN: circles you firing telegraphed bursts.
## - CLASH: hit it during a wind-up and you both bounce off in a big flash (no
##   damage to you, a big chunk of its guard).
## - Phase 2 (half HP): faster, 3-dash strings, and a VANISH strike that blinks
##   it in behind you.

enum S { INTRO, ORBIT, WINDUP, DASH, GUN, RECOVER, STAGGER, REPEL }

@export var orbit_range := 55.0
@export var orbit_speed := 70.0
@export var dash_speed := 130.0
@export var windup_time := 0.7
@export var string_windup := 0.42
@export var vanish_windup := 0.55
## Aim stops tracking this long before a dash: the moment to dodge.
@export var aim_lock := 0.2
@export var dash_damage := 120.0
@export var recover_time := 1.7
@export var guard_max := 100.0
@export var guard_regen := 12.0
@export var stagger_time := 2.5
## Damage taken: in neutral, while spent (punish), while staggered.
@export var neutral_mult := 0.2
@export var punish_mult := 0.7
@export var stagger_mult := 0.45
## REPEL: this many neutral hits within `repel_window` seconds, and it bursts you off.
@export var repel_hits := 3
@export var repel_window := 1.5
@export var repel_windup := 0.5
@export var repel_radius := 22.0
## SWEEP: hug it while its focus is high and it bursts you off. Inside the radius
## a dodge doesn't save you; getting out does.
@export var hug_range := 22.0
@export var hug_time := 1.0
@export var hug_focus := 0.5
## Perfect dodges near it drain focus at most this often.
@export var dodge_drain_gap := 1.5
@export var repel_damage := 80.0
## No single hit takes more than this fraction of its HP (it can't be one-shot).
@export var max_hit_frac := 0.05
## Each stagger can take at most this fraction of its HP; then it recovers at once.
@export var stagger_budget := 0.17
@export var evade_below := 70.0
@export var evade_cd := 2.2
@export var shot_damage := 30.0
@export var shot_speed := 170.0

var state := S.INTRO
var state_t := 1.6
var guard := 100.0
var guard_regen_t := 0.0
var phase := 1
var model: FlightModel
var boosting := false
var strafe := 1.0
var flip_t := 3.0
var alt := 6.0
var aim := Vector3.FORWARD
var dash_dir := Vector3.FORWARD
var dash_len := 0.0
var dash_traveled := 0.0
var dashes_left := 0
var cur_windup := 0.7
var hit_done := false
var dodged := false
var evade_t := 0.0
var bursts_left := 0
var burst_t := 0.0
var shots_left := 0
var shot_t := 0.0
var pattern_i := 0
var staggers := 0
var clashes := 0
var evades := 0
var repels := 0
var stagger_dmg := 0.0
var boss_immune_bowl := true
## Guard damage multiplier by what hit it: the breaker (△) is what cracks a guard.
## FOCUS damage multiplier by what hit it: the big contextual hits rattle it most.
const GUARD_MULT := {"hook": 1.3, "heavy": 3.0, "grab": 1.0, "punch": 1.0, "spin": 1.0, "slam": 2.0, "meteor": 0.0, "uppercut": 1.5, "ram": 2.0, "counter": 4.0, "vanish": 2.0, "overdrive": 0.6}
## While it's composed (circling, shooting), only arriving hits rattle it: a punch
## in its face glances off its focus. Punishing it when it's spent still works.
const NEUTRAL_MULT := {"punch": 0.15, "spin": 0.3, "overdrive": 0.5}
const METEOR_GUARD := 25.0
## Every perfect dodge you pull off near it wears its focus.
const FOCUS_PER_DODGE := 8.0
## Gunfire: focus lost per point of bullet damage (it can't hurt its HP).
const FOCUS_PER_BULLET := 0.3
var _neutral_hits: Array[float] = []
var _clock := 0.0
var _hug_t := 0.0
var _last_drain := -99.0
var sweeps := 0


func _init() -> void:
	tell_sound = true
	max_hp = 6000.0
	radius = 2.6
	move_speed = 70.0
	engage_range = 800.0
	leash = 130.0
	hud_color = Color(1.0, 0.22, 0.28)
	kind_name = "ACE"


func _build() -> void:
	add_to_group("boss")
	# The silver fox x wasp (the user's references). FoxAceModel carries its own palette.
	model = FoxAceModel.new()
	model.driver = self
	model.ref_boost = 100.0
	model.ref_cruise = 40.0
	model.scale = Vector3.ONE * 1.15
	body_root.add_child(model)
	guard = guard_max


## 0..1: how far into a lunge or burst it is (the model curls its tail and flattens
## its ears). Not the gun: that's its own, smaller tell.
func sting_tell() -> float:
	if state == S.WINDUP or state == S.DASH or state == S.REPEL:
		return threat
	return 0.0


func boss_name() -> String:
	return "ACE — VESPER"


func aim_center() -> Vector3:
	return global_position + Vector3.UP * 0.4


func staggered() -> bool:
	return state == S.STAGGER


func spent() -> bool:
	return state == S.RECOVER


# --- taking hits -----------------------------------------------------------------
func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	if not is_alive():
		return "none"
	var p := Game.player() as FlightMech
	var cap := max_hp * max_hit_frac
	if player_hit_kind() == "grab" and state != S.STAGGER:
		# a grab goes through its guard and rattles it hard, but doesn't carry it off
		_guard_hit(35.0, "grab")
		Game.style_event.emit("GRABBED", 0.0)
		model.hit_flash()
		return "hit"
	match state:
		S.WINDUP:
			_clash(p)
			return "block"
		S.REPEL:
			# Braced to burst: hits glance off. Get out (or dodge through it).
			Game.flash(aim_center(), Color(1.0, 0.5, 0.4), radius * 1.5, 0.1)
			return "block"
		S.STAGGER:
			if OS.get_environment("ACE_LOG") != "":
				print("  ace hurt %.0f STAGGERED (hp %.0f)" % [dmg * stagger_mult, hp])
			var allowed := max_hp * stagger_budget - stagger_dmg
			var d := minf(minf(dmg * stagger_mult, cap * 0.8), allowed)
			stagger_dmg += d
			if allowed - d <= 1.0:
				state_t = 0.0   # opening used up: it recovers now
				launch = false
				knock_vel *= 0.3
			var res := super.take_hit(d, knock_vel, launch)
			model.hit_flash()
			if res == "kill":
				_on_down()
			return res
		S.RECOVER:
			Game.style_event.emit("PUNISH", 0.0)
			_guard_kind(6.0 + dmg * 0.04)
			return _hurt(minf(dmg * punish_mult, cap), knock_vel * 0.15)
	_guard_kind(2.0 + dmg * 0.01, true)
	var res2 := _hurt(minf(dmg * neutral_mult, cap), knock_vel * 0.08)
	_neutral_hits.append(_clock)
	while not _neutral_hits.is_empty() and _clock - _neutral_hits[0] > repel_window:
		_neutral_hits.pop_front()
	if res2 == "hit" and _neutral_hits.size() >= repel_hits and state != S.STAGGER:
		_neutral_hits.clear()
		_repel_start()
	return res2


func _repel_start() -> void:
	repels += 1
	threat = 1.0
	model.burst()
	# show the danger circle for the whole wind-up: get outside it
	Game.ring(aim_center(), repel_radius, Color(1.0, 0.35, 0.3, 0.55), repel_windup)
	_go(S.REPEL, repel_windup)


func _hurt(dmg: float, push: Vector3) -> String:
	if OS.get_environment("ACE_LOG") != "":
		print("  ace hurt %.0f in state %d (hp %.0f)" % [dmg, state, hp])
	hp -= dmg
	flash_t = 0.08
	model.hit_flash()
	velocity += push
	if hp <= 0.0:
		dying = true
		knock_t = 1.0
		velocity = push * 4.0 + Vector3.UP * 8.0
		_on_down()
		return "kill"
	if phase == 1 and hp <= max_hp * 0.5:
		_phase_two()
	return "hit"


## Bullets wear its FOCUS (and suppress its gun) but don't hurt it: pelt it to set
## up the stagger, like softening a target before you close.
func take_damage(amount: float, _from := Vector3.ZERO, _knock := 0.0) -> void:
	if not is_alive() or state == S.STAGGER:
		return
	_guard_hit(amount * FOCUS_PER_BULLET, "gun")
	suppress = minf(suppress + 0.08, 1.0)
	flash_t = 0.03


## Called for every perfect dodge you make nearby.
func on_player_dodged() -> void:
	if is_alive() and _clock - _last_drain >= dodge_drain_gap:
		_last_drain = _clock
		_guard_hit(FOCUS_PER_DODGE, "perfect dodge")


func _guard_kind(amount: float, neutral := false) -> void:
	var k := player_hit_kind()
	if k == "meteor":
		_guard_hit(METEOR_GUARD)
	else:
		var m := float(GUARD_MULT.get(k, 1.0))
		if neutral:
			m *= float(NEUTRAL_MULT.get(k, 1.0))
		_guard_hit(amount * m)


var focus_log := {}

func _guard_hit(amount: float, src := "") -> void:
	if state == S.STAGGER:
		return
	var key := src if src != "" else "%s in %s" % [player_hit_kind(), S.keys()[state]]
	focus_log[key] = float(focus_log.get(key, 0.0)) + amount
	guard -= amount
	guard_regen_t = 1.5
	if guard <= 0.0:
		_stagger()


func _stagger() -> void:
	guard = 0.0
	stagger_dmg = 0.0
	staggers += 1
	state = S.STAGGER
	state_t = stagger_time
	threat = 0.0
	boosting = false
	velocity = velocity * 0.2 + Vector3.UP * 4.0
	Game.say("FOCUS BROKEN — VESPER STAGGERED", Color(1.0, 0.85, 0.3))
	Game.style_event.emit("FOCUS BROKEN", 0.0)
	Game.flash(aim_center(), Color(1.0, 0.85, 0.4), 9.0, 0.35)
	Game.ring(aim_center(), 12.0, Color(1.0, 0.8, 0.3), 0.4)
	Game.hitstop(0.12, 0.05)
	var p := Game.player() as FlightMech
	if p != null:
		p.add_tempo(20.0, "")


func _clash(p: FlightMech) -> void:
	clashes += 1
	var mid := aim_center()
	var away := Vector3.FORWARD
	if p != null:
		mid = (mid + p.aim_center()) * 0.5
		away = (p.global_position - global_position).normalized()
		p.combat.break_combo()
		p.velocity = away * 45.0 + Vector3.UP * 4.0
		p.add_tempo(18.0, "CLASH!")
		p.rig.add_shake(0.5)
	velocity = -away * 45.0
	Game.flash(mid, Color(1.0, 0.95, 0.85), 10.0, 0.3)
	Game.ring(mid, 9.0, Color(1.0, 0.6, 0.3), 0.35, away)
	Game.shake_at(mid, 0.6, 80.0)
	Game.hitstop(0.14, 0.04)
	threat = 0.0
	state = S.ORBIT
	state_t = 1.0
	_guard_hit(8.0 if player_hit_kind() == "punch" else 30.0, "clash (%s)" % player_hit_kind())


func _phase_two() -> void:
	phase = 2
	Game.say("VESPER: LIMIT BREAK", Color(1.0, 0.3, 0.3))
	Game.flash(aim_center(), Color(1.0, 0.3, 0.25), 14.0, 0.5)
	Game.ring(aim_center(), 20.0, Color(1.0, 0.3, 0.25), 0.5)
	model.accent_base = 1.6
	model.mat_glow.emission_energy_multiplier = 9.0
	pattern_i = 0


func _on_down() -> void:
	threat = 0.0
	Game.say("ACE DOWN", Color(1.0, 0.85, 0.4))
	Game.style_event.emit("ACE DOWN", 0.0)
	Game.hitstop(0.25, 0.05)


func _explode() -> void:
	for i in 5:
		var off := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 8.0
		Game.flash(global_position + off, Color(1.0, 0.45, 0.25), 6.0 + i * 2.0, 0.5 + i * 0.1)
	Game.ring(global_position, 30.0, Color(1.0, 0.5, 0.3), 0.6)
	Game.shake_at(global_position, 0.8, 120.0)
	super._explode()


# --- behaviour ----------------------------------------------------------------------
## An ace isn't fooled for long: witch time slows it to 60% at most (not 25%), and
## its stagger runs on real time, so a perfect dodge can't stretch its openings 4x.
func _ts() -> float:
	return maxf(Game.enemy_ts(), 0.6)


func _move() -> void:
	var ts := _ts()
	velocity *= ts
	move_and_slide()
	velocity /= ts


func _physics_process(dt: float) -> void:
	if not alive:
		return
	var edt := dt * _ts()
	_clock += edt
	evade_t -= edt
	if state == S.STAGGER:
		state_t -= dt   # real time
		if state_t <= 0.0 and knock_t > 0.0 and not dying:
			knock_t = 0.0   # juggling can't extend the stagger
	elif guard_regen_t > 0.0:
		guard_regen_t -= edt
	else:
		guard = minf(guard_max, guard + guard_regen * edt)
	flash_t = maxf(0.0, flash_t - dt)
	if knock_t > 0.0 or dying:
		knock_t -= edt
		threat = 0.0
		var pre := velocity
		velocity *= exp(-0.7 * edt)
		velocity.y -= 9.0 * edt
		_move()
		body_root.rotate_x(dt * minf(pre.length(), 40.0) * 0.4)
		for i in get_slide_collision_count():
			var n := get_slide_collision(i).get_normal()
			if pre.dot(-n) > 16.0:
				_splat(pre.dot(-n), n, pre)
				return
		if dying and knock_t <= 0.0:
			_explode()
		return
	suppress = maxf(0.0, suppress - dt)
	if frozen:
		velocity = Vector3.ZERO
		return
	_ai(edt)


func _ai(dt: float) -> void:
	var p := Game.player() as FlightMech
	threat = 0.0
	boosting = false
	if p == null or not p.is_alive():
		velocity = velocity.lerp(_leash(Vector3.ZERO), 1.0 - exp(-2.0 * dt))
		_move()
		return
	var to := p.aim_center() - aim_center()
	var d := to.length()
	var spd_mult := 1.15 if phase == 2 else 1.0
	_check_evade(p, d)
	# Hugging it while it's composed gets you swept off.
	if (state == S.ORBIT or state == S.GUN) and d < hug_range and guard >= guard_max * hug_focus:
		_hug_t += dt
		if _hug_t >= hug_time:
			_hug_t = 0.0
			sweeps += 1
			Game.style_event.emit("SWEEP — GET OUT", 0.0)
			_repel_start()
	else:
		_hug_t = maxf(0.0, _hug_t - dt * 0.5)
	match state:
		S.INTRO:
			state_t -= dt
			var want := to.normalized() * orbit_speed * 0.8 if d > orbit_range else Vector3.ZERO
			velocity = velocity.lerp(_leash(want), 1.0 - exp(-2.0 * dt))
			_move()
			_face(p.global_position, dt, 6.0)
			boosting = velocity.length() > 40.0
			if state_t <= 0.0:
				_go(S.ORBIT, 1.2)
		S.ORBIT:
			state_t -= dt
			_orbit(p, dt, spd_mult)
			if state_t <= 0.0:
				_choose_attack(p, d)
		S.WINDUP:
			state_t -= dt
			velocity = velocity.lerp(-aim * 8.0, 1.0 - exp(-5.0 * dt))
			_move()
			if state_t > aim_lock:
				var lead := p.aim_center() + p.velocity * 0.22
				aim = aim.slerp((lead - aim_center()).normalized(), 1.0 - exp(-10.0 * dt)).normalized()
			_face(global_position + aim, dt, 22.0)
			threat = clampf(1.0 - state_t / cur_windup, 0.0, 1.0)
			model.mat_glow.emission_energy_multiplier = 5.0 + threat * 14.0
			if state_t <= 0.0:
				dash_dir = aim
				dash_len = d + 12.0   # overshoots just past you: spent within reach
				dash_traveled = 0.0
				hit_done = false
				dodged = false
				model.burst()
				Game.flash(aim_center(), Color(1.0, 0.35, 0.25), 4.0, 0.2)
				_go(S.DASH, 1.1)
		S.DASH:
			state_t -= dt
			threat = 1.0
			boosting = true
			var sp := dash_speed * spd_mult
			velocity = dash_dir * sp
			var pre := velocity
			_move()
			dash_traveled += sp * dt
			_face(global_position + dash_dir, dt, 22.0)
			if not hit_done:
				var pd := p.aim_center().distance_to(aim_center())
				if pd < 5.5 + p.hit_radius():
					hit_done = true
					model.attack("punch")
					if p.is_dodging():
						dodged = true
						p.perfect_dodge(dash_damage)
						_guard_hit(14.0)
					else:
						p.take_damage(dash_damage, global_position - dash_dir * 3.0)
				elif p.is_dodging() and p.dodge_distance(aim_center()) < 12.0:
					hit_done = true
					dodged = true
					p.perfect_dodge(dash_damage)
					_guard_hit(14.0)
			if state != S.DASH:
				return   # the dodge broke its guard
			var crashed := get_slide_collision_count() > 0 and pre.length() > 60.0
			if crashed:
				Game.flash(global_position + dash_dir * radius, Color(1, 0.6, 0.4), 6.0, 0.3)
				Game.shake_at(global_position, 0.3, 60.0)
			if crashed or dash_traveled >= dash_len or state_t <= 0.0:
				if dashes_left > 0 and not dodged and not crashed:
					dashes_left -= 1
					_windup(p, string_windup)
				else:
					_go(S.RECOVER, recover_time + (0.8 if crashed else 0.0))
					velocity *= 0.2   # it brakes hard and hangs there, spent
					threat = 0.0
		S.GUN:
			_orbit(p, dt, spd_mult * 0.85)
			_gun(p, dt)
		S.RECOVER:
			state_t -= dt
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * dt))
			_move()
			model.mat_glow.emission_energy_multiplier = 1.0
			_face(p.global_position, dt, 2.0)
			if state_t <= 0.0:
				model.mat_glow.emission_energy_multiplier = 9.0 if phase == 2 else 5.0
				_go(S.ORBIT, rng.randf_range(0.8, 1.8))
		S.REPEL:
			state_t -= dt
			threat = 1.0
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * dt))
			_move()
			model.mat_glow.emission_energy_multiplier = 18.0
			if rng.randf() < dt * 20.0:
				Game.flash(aim_center(), Color(1.0, 0.4, 0.3, 0.5), 3.0 + (1.0 - state_t / repel_windup) * 5.0, 0.08)
			if state_t <= 0.0:
				Game.ring(aim_center(), repel_radius, Color(1.0, 0.4, 0.3), 0.3)
				Game.flash(aim_center(), Color(1.0, 0.5, 0.35), 8.0, 0.25)
				Game.shake_at(aim_center(), 0.4, 60.0)
				var pd := p.aim_center().distance_to(aim_center())
				var reach := repel_radius + p.hit_radius()
				if pd < reach:
					# Inside the burst: a dodge in place doesn't save you.
					p.combat.break_combo()
					p.take_damage(repel_damage, aim_center(), 0.0, true)
					p.velocity += (p.global_position - global_position).normalized() * 45.0
				elif p.is_dodging() and p.qb_origin.distance_to(aim_center()) < reach:
					# You dashed out of it in time: that's the perfect dodge.
					p.perfect_dodge(repel_damage)
					_guard_hit(7.0)
				model.mat_glow.emission_energy_multiplier = 9.0 if phase == 2 else 5.0
				if state == S.REPEL:
					_go(S.ORBIT, rng.randf_range(0.5, 1.0))
		S.STAGGER:
			velocity = velocity.lerp(Vector3(0, -2.0, 0), 1.0 - exp(-2.0 * dt))
			_move()
			body_root.rotate_z(dt * 3.0)
			if rng.randf() < dt * 8.0:
				Game.flash(aim_center() + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 4.0, Color(1.0, 0.85, 0.35), 0.9, 0.12)
			if state_t <= 0.0 and knock_t <= 0.0:
				body_root.rotation = Vector3.ZERO
				guard = guard_max
				Game.say("VESPER RECOVERED", Color(1.0, 0.4, 0.35))
				_go(S.ORBIT, 0.8)


func _go(s: S, t: float) -> void:
	state = s
	state_t = t


func _windup(p: FlightMech, t: float) -> void:
	cur_windup = t
	aim = (p.aim_center() - aim_center()).normalized()
	model.burst()
	_go(S.WINDUP, t)


func _choose_attack(p: FlightMech, d: float) -> void:
	if d > 170.0 or not _los_to(p.aim_center()):
		state_t = 0.6
		return
	var pat: Array = ["rush", "gun", "rush"] if phase == 1 else ["rush", "vanish", "gun", "rush", "vanish"]
	var a: String = pat[pattern_i % pat.size()]
	pattern_i += 1
	match a:
		"rush":
			dashes_left = 1 if phase == 1 else 2
			_windup(p, windup_time * (0.85 if phase == 2 else 1.0))
		"vanish":
			_vanish(p)
		"gun":
			bursts_left = 3 if phase == 1 else 4
			burst_t = 0.4
			shots_left = 0
			_go(S.GUN, 0.0)


## Blink in behind you, then a short wind-up and a single dash.
func _vanish(p: FlightMech) -> void:
	var back := -p.velocity.normalized() if p.velocity.length() > 5.0 else p.global_basis.z
	var dest := p.global_position + back * 18.0 + Vector3.UP * 3.0
	var q := PhysicsRayQueryParameters3D.create(p.global_position, dest, Game.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		dest = (hit.position as Vector3) - (dest - p.global_position).normalized() * 3.0
	Game.flash(global_position, Color(1.0, 0.3, 0.25, 0.8), 4.0, 0.3)
	Game.beam(global_position, dest, Color(1.0, 0.3, 0.25, 0.5), 0.5, 0.25)
	global_position = dest
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	Game.flash(dest, Color(1.0, 0.3, 0.25, 0.8), 5.0, 0.3)
	dashes_left = 0
	_windup(p, vanish_windup)


func _orbit(p: FlightMech, dt: float, mult: float) -> void:
	flip_t -= dt
	if flip_t <= 0.0:
		flip_t = rng.randf_range(2.5, 5.0)
		strafe = -strafe
		alt = rng.randf_range(-4.0, 14.0)
		model.roll(strafe)
	var to := p.global_position - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var dirf := flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
	var desired := (dirf.cross(Vector3.UP) * strafe + dirf * clampf((flat.length() - orbit_range) * 0.04, -1.0, 1.0)).normalized() * orbit_speed * mult
	desired.y = clampf((p.global_position.y + alt - global_position.y) * 0.9, -20.0, 20.0)
	velocity = velocity.lerp(_leash(desired), 1.0 - exp(-3.0 * dt))
	_move()
	boosting = velocity.length() > 55.0
	_face(global_position + velocity.normalized() * 0.5 + to.normalized() * 0.5, dt, 6.0)


func _gun(p: FlightMech, dt: float) -> void:
	if shots_left > 0:
		shot_t -= dt
		threat = 0.8
		if shot_t <= 0.0:
			shot_t = 0.07
			shots_left -= 1
			var m := model.gun_muzzle()
			var lead := p.aim_center() + p.velocity * (m.distance_to(p.aim_center()) / shot_speed) * 0.8
			var dir := (lead - m).normalized()
			dir = (dir + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.04).normalized()
			Projectile.fire(get_tree().current_scene, m, dir * shot_speed, shot_damage, false, Color(1.0, 0.32, 0.75), 1.7, 0.0, 3.0)   # the rifle's pink beam
			model.gun_recoil()
		return
	burst_t -= dt * (1.0 / (1.0 + suppress))
	threat = clampf(1.0 - burst_t / 0.4, 0.0, 1.0) * 0.8 if burst_t < 0.4 else 0.0
	if burst_t <= 0.0:
		if bursts_left <= 0:
			_go(S.ORBIT, rng.randf_range(0.8, 1.6))
			return
		bursts_left -= 1
		shots_left = 5
		shot_t = 0.0
		burst_t = 0.9 if phase == 2 else 1.1
		Game.flash(model.gun_muzzle(), Color(1.0, 0.4, 0.78), 1.2, 0.1)


## It reads slow approaches: a melee dash under `evade_below` gets sidestepped.
func _check_evade(p: FlightMech, d: float) -> void:
	if state not in [S.ORBIT, S.GUN, S.INTRO] or evade_t > 0.0:
		return
	var c := p.combat
	if c.dash_t <= 0.0 or c.target != self or d > 24.0 or c.dash_speed >= evade_below:
		return
	evades += 1
	evade_t = evade_cd * (0.7 if phase == 2 else 1.0)
	var to := (p.global_position - global_position).normalized()
	var side := to.cross(Vector3.UP).normalized() * (1.0 if rng.randf() < 0.5 else -1.0)
	var dest := global_position + side * 14.0 + Vector3.UP * 2.0
	var q := PhysicsRayQueryParameters3D.create(global_position, dest, Game.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		dest = global_position - side * 14.0 + Vector3.UP * 2.0
	Game.flash(global_position, Color(1.0, 0.3, 0.25, 0.6), 3.0, 0.2)
	global_position = dest
	reset_physics_interpolation()
	velocity = side * 40.0
	model.roll(-side.dot(global_basis.x))
	c.break_combo()
	Game.style_event.emit("EVADED — come in faster", 0.0)
