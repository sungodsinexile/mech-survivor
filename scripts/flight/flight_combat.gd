class_name FlightCombat
extends Node
## COMBAT v2 (Dec 19): you choose the move with the stick and buttons, and HOW
## YOU ARRIVE still shapes it. The user asked for depth like a fighting game; the
## last multi-button try failed because nothing asked you to choose, so this time
## the enemies do (shields block a jab but not a hook; the ace will read you).
##
##   ✕            JAB: fast, sticks you to the target; three in a row is a string
##   stick sideways + ✕   HOOK: curves round that side and hits from the flank
##                        (shields can't block it); knocks them across
##   (R1 / L1 + ✕ LAUNCHER / SPIKE: behind tuning.bumper_moves, off since the
##    Dec 19 playtest; rise into it / dive onto it still makes them)
##   hold ✕       HEAVY: charge, release; breaks guards, armor and shields;
##                slow to recover, so it's punishable
##   △            GRAB (spends tempo): catch it, swing it, throw it the way you
##                push the stick (into walls and other enemies)
##   L2 dodge     cancels any attack's recovery
##
## STRINGS (moves chained inside the combo window) get a finisher:
##   JAB JAB JAB = RUSH (a flurry, knocks back)   JAB JAB HOOK = TWIST (launches)
##   LAUNCHER, then the chase, then SPIKE = DRIVE (a bigger spike + shockwave)
##
## The rest still comes from how you arrive (no button needed):
##   COUNTER   right after a perfect dodge: a two-blade X-cut, the biggest hit.
##   VANISH    at an enemy you launched: blink to it and spike it (DBZ chase).
##   SPIN      out of a drift (or during one): a 360° slash, hits everything around you.
##   SLAM      diving onto it from above: spike it into the ground; a fast dive is a
##             METEOR (shockwave, shatters shields, goes through armor).
##   UPPERCUT  rising into it from below: launches it skyward.
##   RAM       head-on at boost speed: a flying kick you blast through, launching it
##             along your path (into walls: SPLAT; into other enemies: BOWLED).
##   PUNCH     anything else (slow, level): never launches, keeps it in front of you;
##             the mash.
##
## The HUD shows which move you'll get right now. Damage is impact speed, times tempo.
## L3 OVERDRIVE (meter full): blink through every enemy nearby.

const HOLD_T := 0.2           # held past this, ✕ becomes a HEAVY charge
const HEAVY_FULL := 0.9       # full charge after this long
const GRAB_COST := 12.0       # tempo the grab spends
const GRAB_HOLD := 0.45       # the swing before the throw
## strings: the route that ends in a finisher, and its name
const ROUTES := [
	[["punch", "punch", "punch"], "RUSH"],
	[["punch", "punch", "hook"], "TWIST"],
	[["uppercut", "vanish", "slam"], "DRIVE"],
	[["uppercut", "vanish", "meteor"], "DRIVE"],
]
const MOVE_COLORS := {
	"hook": Color(0.55, 1.0, 0.75), "heavy": Color(1.0, 0.35, 0.25), "grab": Color(0.95, 0.6, 1.0),
	"punch": Color(1.0, 0.85, 0.45), "spin": Color(0.45, 0.9, 1.0), "slam": Color(1.0, 0.5, 0.2),
	"meteor": Color(1.0, 0.45, 0.15), "uppercut": Color(1.0, 0.7, 0.35), "ram": Color(0.8, 1.0, 0.45),
	"counter": Color(0.7, 0.95, 1.0), "vanish": Color(0.6, 0.95, 1.0), "overdrive": Color(1.0, 0.85, 0.4),
}
const MOVE_NAMES := {
	"punch": "JAB", "spin": "SPIN", "slam": "SPIKE", "meteor": "METEOR", "uppercut": "LAUNCHER",
	"ram": "RAM", "counter": "COUNTER", "vanish": "VANISH", "hook": "HOOK", "heavy": "HEAVY", "grab": "GRAB",
}

var mech: FlightMech
var queue := 0                 # attack presses waiting
var move := ""
var target: Node3D = null
var dash_t := 0.0
## Speed when the current chain began (steady_chain experiment).
var chain_speed := 0.0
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
var overdrive_running := false
## What the current hit is (a MOVE_NAMES key, or "overdrive"): enemies read it
## (armor, shields, the ace's focus).
var hit_kind := ""
var bowled := 0
var move_counts := {}
## ✕ held (for the heavy)
var held := false
var held_t := 0.0
var next_heavy := -1.0        # >= 0: the queued attack is a heavy at this charge (0..1)
var hook_side := Vector3.ZERO
## the moves of the current combo, oldest first (strings read this)
var route: Array[String] = []
var finisher := ""
## the grab: "", "reach", "hold"
var grab_phase := ""
var grab_t := 0.0


func controlling() -> bool:
	return dash_t > 0.0 or overdrive_running or grab_phase != "" or (stick_t > 0.0 and _valid(target))


func focus_target() -> Node3D:
	if (dash_t > 0.0 or stick_t > 0.0) and _valid(target):
		return target
	return null


func press() -> void:
	if overdrive_running:
		return
	queue = mini(queue + 1, 2)


## ✕ down: a tap (released before HOLD_T) attacks on release; held longer, it
## charges a HEAVY that goes on release.
func press_down() -> void:
	held = true
	held_t = 0.0


func press_up() -> void:
	if not held:
		return
	held = false
	if held_t >= HOLD_T:
		next_heavy = clampf((held_t - HOLD_T) / (HEAVY_FULL - HOLD_T), 0.0, 1.0)
		queue = 1
	else:
		press()


func charging() -> bool:
	return held and held_t >= HOLD_T


func charge() -> float:
	return clampf((held_t - HOLD_T) / (HEAVY_FULL - HOLD_T), 0.0, 1.0) if charging() else 0.0


## Getting hit breaks your combo and cancels whatever you were doing.
func break_combo() -> void:
	queue = 0
	pending.clear()
	dash_t = 0.0
	stick_t = 0.0
	combo_n = 0
	combo_t = 0.0
	route.clear()
	held = false
	next_heavy = -1.0
	_grab_release(false)


## A boss weak point that's shut right now: never something to throw an attack at.
func _shut(e) -> bool:
	return e != null and e.has_method("open") and not e.open()


func _valid(e) -> bool:
	return e != null and is_instance_valid(e) and e.is_alive()


func physics(dt: float) -> void:
	recover_t = maxf(0.0, recover_t - dt)
	stick_t = maxf(0.0, stick_t - dt)
	combo_t = maxf(0.0, combo_t - dt)
	if combo_t <= 0.0:
		combo_n = 0
		momentum = 0.0
		route.clear()
	if held:
		var was := charging()
		held_t += dt
		if charging():
			if not was:
				Game.style_event.emit("HEAVY…", 0.0)
				Sfx.play("heavy_charge")
			if fmod(held_t, 0.12) < dt:
				Game.flash(mech.aim_center(), Color(1.0, 0.35 + 0.4 * charge(), 0.25), 1.5 + 2.5 * charge(), 0.1)
	if grab_phase != "":
		_grab(dt)
		return
	_pending(dt)
	if overdrive_running:
		return
	if mech.stun_t > 0.0:
		queue = 0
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
	if recover_t <= 0.0 and queue > 0:
		queue -= 1
		_start()


func _pick_target(rng: float) -> Node3D:
	if _valid(target) and combo_t > 0.0 and target.aim_center().distance_to(mech.aim_center()) < rng and not _shut(target):
		return target
	if _valid(mech.lock_target) and mech.lock_target.aim_center().distance_to(mech.aim_center()) < rng and not _shut(mech.lock_target):
		return mech.lock_target
	if _valid(mech.soft_target) and mech.soft_target.aim_center().distance_to(mech.aim_center()) < rng:
		return mech.soft_target
	return null


## The stick pushed sideways relative to the line to `t`: that side, or ZERO.
func lateral(t: Node3D) -> Vector3:
	if t == null:
		return Vector3.ZERO
	var w: Vector3 = mech.wish
	w.y = 0.0
	if w.length() < 0.35:
		return Vector3.ZERO
	var to: Vector3 = t.aim_center() - mech.aim_center()
	to.y = 0.0
	if to.length() < 0.5:
		return Vector3.ZERO
	to = to.normalized()
	var lat := w - to * w.dot(to)
	return lat.normalized() if lat.length() > 0.6 * w.length() else Vector3.ZERO


## Which move ✕ makes right now (the HUD shows this). `t` = who it would go at.
func read_context(t: Node3D) -> String:
	var tun := mech.tuning
	if next_heavy >= 0.0 or charging():
		return "heavy"
	if mech.counter_t > 0.0:
		return "counter"
	# chosen with the buttons (these win over the automatic chase, so the DRIVE
	# string's last hit can be a SPIKE right after the VANISH)
	if tun.bumper_moves and Input.is_action_pressed("descend"):
		var cl := mech.speed() if t == null else maxf(0.0, (mech.velocity - (t.get("velocity") as Vector3)).length())
		return "meteor" if cl >= tun.meteor_speed else "slam"
	if tun.bumper_moves and Input.is_action_pressed("ascend"):
		return "uppercut"
	if vanish_candidate() != null:
		return "vanish"
	if mech.drifting or mech.since_drift < tun.drift_attack_window:
		return "spin"
	if lateral(t) != Vector3.ZERO:
		return "hook"
	var dir: Vector3
	var closing: float
	if t != null:
		dir = (t.aim_center() - mech.aim_center()).normalized()
		closing = maxf(0.0, (mech.velocity - (t.get("velocity") as Vector3)).dot(dir))
	else:
		dir = mech.velocity.normalized() if mech.speed() > 3.0 else (mech.basis_vectors()[0] as Vector3)
		closing = mech.speed()
	if dir.y < -sin(deg_to_rad(tun.dive_angle)):
		return "meteor" if closing >= tun.meteor_speed else "slam"
	if dir.y > sin(deg_to_rad(tun.rise_angle)):
		return "uppercut"
	if closing >= tun.ram_speed:
		return "ram"
	return "punch"


## For the HUD: the move you'd get pressing ✕ right now, and at whom.
func preview() -> String:
	var t := _pick_target(mech.tuning.dash_range + mech.speed() * 0.35)
	return read_context(vanish_candidate() if vanish_candidate() != null else t)


func _start() -> void:
	var tun := mech.tuning
	var rng := tun.dash_range + mech.speed() * 0.35
	var t := _pick_target(rng)
	var m := read_context(t)
	if OS.get_environment("COMBAT_LOG") != "":
		print("  _start m=%s t=%s nh=%.2f asc=%s desc=%s wish=%s recover=%.2f" % [m, str(t), next_heavy, str(Input.is_action_pressed("ascend")), str(Input.is_action_pressed("descend")), str(mech.wish), recover_t])
	var heavy_charge := next_heavy
	next_heavy = -1.0
	if m == "vanish":
		_vanish(vanish_candidate())
		return
	if m == "hook":
		hook_side = lateral(t)
	if m == "heavy":
		_heavy_charge = maxf(heavy_charge, 0.0)
	if m == "counter":
		mech.counter_t = 0.0   # one counter per perfect dodge
	if t == null:
		# Swing at the air: still shows the move (and a spin still hits around you).
		_count(m)
		mech.model.attack(m)
		if m == "spin":
			_spin(mech.velocity.normalized() if mech.speed() > 3.0 else (mech.basis_vectors()[0] as Vector3), mech.speed(), null)
		var fwd: Vector3 = mech.basis_vectors()[0]
		mech.velocity += fwd * 6.0
		recover_t = tun.attack_recovery
		return
	target = t
	move = m
	var to: Vector3 = t.aim_center() - mech.aim_center()
	if to.length() <= tun.reach + t.hit_radius() and m != "hook":
		_execute(m, t, to.normalized())
	else:
		if combo_t <= 0.0 or not tun.steady_chain:
			chain_speed = mech.speed()
		dash_speed = maxf((chain_speed if tun.steady_chain else mech.speed()) + tun.dash_bonus, tun.dash_min_speed)
		if m == "counter":
			dash_speed = maxf(dash_speed, tun.boost_speed)   # a counter closes instantly
		dash_t = clampf(to.length() / dash_speed + (0.6 if m == "hook" else 0.3), 0.4, 2.5)
		Sfx.play("dash")


func _dash(dt: float) -> void:
	dash_t -= dt
	if not _valid(target):
		dash_t = 0.0
		return
	var to: Vector3 = target.aim_center() - mech.aim_center()
	var d: float = to.length()
	var dir: Vector3 = to / maxf(d, 0.01)
	if move == "hook" and hook_side != Vector3.ZERO:
		# swing round its flank first, then strike in from the side (shields face
		# you, so the hook lands where a jab is blocked)
		var flank: Vector3 = target.aim_center() + hook_side * (mech.tuning.reach * 0.8 + target.hit_radius())
		var tf := flank - mech.aim_center()
		if tf.length() > 2.0 and dash_t > 0.1:
			mech.velocity = tf.normalized() * maxf(dash_speed, 40.0) + ((target.get("velocity") as Vector3) if target.has_meta("carrier") else Vector3.ZERO)
			return
		_execute(move, target, dir)
		dash_t = 0.0
		return
	if target.has_meta("carrier"):
		# a weak point on the far side of the hull: climb over it, don't plough in
		var q := PhysicsRayQueryParameters3D.create(mech.aim_center(), target.aim_center(), Game.LAYER_WORLD)
		var hit := mech.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and target.get("cutter") != null and (hit["rid"] in target.cutter.body_rids()) and d > 6.0:
			dir = (dir + Vector3.UP * 1.1).normalized()
	mech.velocity = dir * dash_speed
	if target.has_meta("carrier"):
		# riding a moving boss: dash relative to it, so you close at dash speed
		mech.velocity += target.get("velocity") as Vector3
	if d <= mech.tuning.reach + target.hit_radius():
		dash_t = 0.0
		_execute(move, target, dir)
	elif dash_t <= 0.0:
		recover_t = mech.tuning.attack_recovery


func _count(m: String) -> void:
	move_counts[m] = int(move_counts.get(m, 0)) + 1
	last_move = m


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
	_count(m)
	var base := mech.strike_damage(eff)
	var fly := mech.velocity.normalized() if mech.speed() > 5.0 else dir
	var launch_v := tun.launch_speed + eff * tun.launch_per_speed
	var col: Color = MOVE_COLORS[m]
	var res := ""
	var keep_going := false
	hit_kind = m
	route.append(m)
	finisher = _finisher()
	var extra_recovery := 0.0
	match m:
		"hook":
			var side := hook_side if hook_side != Vector3.ZERO else dir.cross(Vector3.UP).normalized()
			var twist := finisher == "TWIST"
			var across := (-side * 0.8 + dir * 0.4 + Vector3.UP * (0.35 if twist else 0.1)).normalized()
			res = _apply(t, base * (1.5 if twist else 1.1), across * (launch_v if twist else 8.0 + eff * 0.1), twist, dir, col)
			Game.arc(t.aim_center(), -side, dir, 5.0, -1.3, 1.3, Color(col.r, col.g, col.b, 0.9), 0.25, 0.2)
		"heavy":
			var c := _heavy_charge
			res = _apply(t, base * (1.6 + 1.0 * c) + 20.0, (dir + Vector3.UP * 0.15).normalized() * launch_v * (0.9 + 0.5 * c), true, dir, col)
			Game.ring(t.aim_center() - dir * t.hit_radius(), 4.0 + 4.0 * c, Color(1.0, 0.4, 0.25, 0.9), 0.25, dir)
			Game.shake_at(t.aim_center(), 0.3 + 0.4 * c, 60.0)
			Game.hitstop(0.06 + 0.06 * c, 0.05)
			extra_recovery = 0.3   # punishable
		"punch":
			if finisher == "RUSH":
				# the string's finisher: a flurry, then it's knocked back
				res = _apply(t, base * 0.8, dir * 4.0, false, dir, col)
				for k in 3:
					pending.append([0.06 * (k + 1), t, 0.55, k == 2, "punch"])
				Game.ring(t.aim_center() - dir * t.hit_radius(), 4.5, Color(col.r, col.g, col.b, 0.9), 0.2, dir)
			else:
				res = _apply(t, base, dir * (5.0 + eff * 0.08), false, dir, col)
				Game.ring(t.aim_center() - dir * t.hit_radius(), 2.5, Color(col.r, col.g, col.b, 0.7), 0.12, dir)
		"spin":
			res = _spin(dir, eff, t)
		"slam", "meteor":
			var big := m == "meteor" or finisher == "DRIVE"
			var down := (Vector3.DOWN * 0.9 + fly * 0.35).normalized()
			res = _apply(t, base * (1.5 if big else 1.2) * (1.4 if finisher == "DRIVE" else 1.0), down * launch_v * (1.3 if big else 1.0), true, dir, col)
			var r := clampf(eff * 0.16, 8.0, 16.0) if big else 0.0
			if big:
				_shockwave(t.aim_center(), r, base * 0.7, m, t)
				Game.shake_at(t.aim_center(), 0.7, 80.0)
			Game.beam(t.aim_center() + Vector3.UP * 8.0, t.aim_center() - Vector3.UP * 4.0, Color(1.0, 0.6, 0.25, 0.8), 1.4 if big else 0.8, 0.2)
		"uppercut":
			var up := (Vector3.UP * 0.9 + fly * 0.2).normalized()
			res = _apply(t, base * 1.15, up * launch_v * 1.1, true, dir, col)
			Game.beam(t.aim_center() - Vector3.UP * 3.0, t.aim_center() + Vector3.UP * 9.0, Color(1.0, 0.75, 0.4, 0.7), 0.8, 0.2)
		"ram":
			res = _apply(t, base * 1.3, (fly + Vector3.UP * 0.12).normalized() * launch_v * 1.2, true, dir, col)
			keep_going = true
		"counter":
			res = _apply(t, base * 2.0 + 40.0, (dir + Vector3.UP * 0.2).normalized() * launch_v * 1.2, true, dir, col)
			var side := dir.cross(Vector3.UP)
			side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
			Game.arc(t.aim_center() - dir * 2.0, side + Vector3.UP, dir, 6.0, -1.2, 1.2, Color(0.75, 0.97, 1.0, 1.0), 0.35, 0.25)
			Game.arc(t.aim_center() - dir * 2.0, -side + Vector3.UP, dir, 6.0, -1.2, 1.2, Color(0.75, 0.97, 1.0, 1.0), 0.35, 0.25)
			Game.hitstop(0.1, 0.05)
	mech.model.attack(m)
	recover_t = tun.attack_recovery + extra_recovery
	if res != "clang" and res != "block" and m != "punch":
		Game.style_event.emit(MOVE_NAMES[m], 0.0)
	if finisher != "" and res != "clang" and res != "block":
		Game.style_event.emit(finisher + "!", 0.0)
		mech.add_tempo(8.0)
		route.clear()
	if res == "clang" or res == "block":
		mech.velocity = -dir * 16.0 + Vector3.UP * 3.0
		var msg := "CLANG — come in faster, or dive on it"
		if res == "block":
			msg = "BLOCKED — go around it, or dive on it fast"
		if t is Ace:
			msg = "CLASH!"
		Game.style_event.emit(msg, 0.0)
		combo_n = 0
		combo_t = 0.0
		route.clear()
		stick_t = 0.0
		recover_t = 0.3
		return
	if res == "kill":
		stick_t = 0.0   # the kill's speed boost / ricochet carries you on
		return
	if keep_going:
		# RAM: you blast through and keep most of your speed.
		stick_t = 0.0
		var rs := maxf(eff, mech.speed()) * 0.85
		if tun.steered_exit:
			var ex: Array = mech.exit_dir(mech.intent_dir(fly), rs)
			mech.velocity = (ex[0] as Vector3) * float(ex[1])
		else:
			mech.velocity = fly * rs
		return
	if _valid(t) and t.launched():
		stick_t = 0.0
		mech.velocity = dir * eff * 0.3
	else:
		stick_t = 0.35


var _heavy_charge := 0.0


## Did the last moves of the combo just finish a string?
func _finisher() -> String:
	for r in ROUTES:
		var seq: Array = r[0]
		if route.size() >= seq.size() and route.slice(route.size() - seq.size()) == seq:
			return String(r[1])
	return ""


## △: GRAB. Spends tempo; dash to it, catch it, swing it, throw it where the
## stick points (or at the nearest other enemy). Shields and guards don't stop it.
## A boss's weak point can't be carried off: you RIP at it instead.
func grab() -> void:
	if overdrive_running or grab_phase != "" or mech.stun_t > 0.0:
		return
	var tun := mech.tuning
	if mech.tempo < GRAB_COST:
		Game.style_event.emit("GRAB needs tempo — hit things first", 0.0)
		return
	var t := _pick_target(tun.dash_range + mech.speed() * 0.35)
	if t == null or _shut(t):
		Game.style_event.emit("GRAB: nothing in reach", 0.0)
		return
	mech.tempo -= GRAB_COST
	target = t
	grab_phase = "reach"
	grab_t = 1.2
	dash_speed = maxf(mech.speed() + tun.dash_bonus, tun.dash_min_speed)
	queue = 0
	Sfx.play("dash")


func _grab(dt: float) -> void:
	var tun := mech.tuning
	if not _valid(target):
		_grab_release(false)
		return
	grab_t -= dt
	var tv: Vector3 = target.get("velocity")
	var to: Vector3 = target.aim_center() - mech.aim_center()
	if grab_phase == "reach":
		mech.velocity = to.normalized() * dash_speed + (tv if target.has_meta("carrier") else Vector3.ZERO)
		if to.length() <= tun.reach + target.hit_radius():
			if target.has_meta("carrier") or target is Turret or target is Ace:
				# can't carry it off: tear at it
				hit_kind = "grab"
				_count("grab")
				_apply(target, mech.strike_damage(maxf(mech.speed(), 30.0)) * 1.5 + 30.0, Vector3.ZERO, false, to.normalized(), MOVE_COLORS["grab"])
				Game.style_event.emit("RIP", 0.0)
				mech.model.attack("grab")
				_grab_release(false)
				recover_t = tun.attack_recovery
				return
			grab_phase = "hold"
			grab_t = GRAB_HOLD
			Game.style_event.emit("GRAB", 0.0)
			Sfx.play("grab")
			mech.model.attack("grab")
			Game.flash(target.aim_center(), MOVE_COLORS["grab"], 3.0, 0.2)
		elif grab_t <= 0.0:
			_grab_release(false)
		return
	# hold: it's pinned in front of you while you swing round
	var fwd: Vector3 = mech.basis_vectors()[0]
	var spin_a := (1.0 - grab_t / GRAB_HOLD) * TAU
	var arm := fwd.rotated(Vector3.UP, spin_a)
	mech.velocity *= exp(-3.0 * dt)
	target.global_position = mech.aim_center() + arm * (mech.tuning.reach + target.hit_radius()) - (target.aim_center() - target.global_position)
	target.set("velocity", mech.velocity)
	target.set("knock_t", 0.2)
	if grab_t <= 0.0:
		_grab_release(true)


func _grab_release(throw: bool) -> void:
	if grab_phase == "":
		return
	grab_phase = ""
	if not throw or not _valid(target):
		return
	var tun := mech.tuning
	var dir: Vector3 = mech.wish.normalized() if mech.wish.length() > 0.3 else Vector3.ZERO
	if dir == Vector3.ZERO:
		var other := mech._nearest_enemy(target.global_position, 120.0, target)
		dir = (other.aim_center() - target.aim_center()).normalized() if other != null else (mech.basis_vectors()[0] as Vector3)
	hit_kind = "grab"
	_count("grab")
	route.append("grab")
	var res := _apply(target, mech.strike_damage(maxf(mech.speed(), 35.0)) * 1.2 + 20.0, (dir + Vector3.UP * 0.1).normalized() * (tun.launch_speed * 1.7 + 25.0), true, dir, MOVE_COLORS["grab"])
	if res != "block":
		Game.style_event.emit("THROW", 0.0)
		Sfx.play("throw")
	Game.beam(target.aim_center(), target.aim_center() + dir * 10.0, Color(0.95, 0.6, 1.0, 0.6), 0.8, 0.25)
	combo_t = tun.combo_window
	recover_t = tun.attack_recovery


## SPIN: everything within reach around you.
func _spin(dir: Vector3, eff: float, main_t: Node3D) -> String:
	var r := 9.0
	var base := mech.strike_damage(eff)
	var res := ""
	hit_kind = "spin"
	Sfx.play("spin")
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - mech.aim_center()
		if to.length() > r + e.hit_radius():
			continue
		var out := to.normalized() if to.length() > 0.1 else dir
		var rr := _apply(e, base * 0.9, out * (8.0 + eff * 0.12), false, out, MOVE_COLORS["spin"])
		if e == main_t:
			res = rr
	if main_t != null and res == "":
		res = _apply(main_t, base * 0.9, dir * 8.0, false, dir, MOVE_COLORS["spin"])
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	Game.arc(mech.aim_center(), dir, side, r, 0.0, TAU, Color(0.5, 0.95, 1.0, 0.9), 0.25, 0.22)
	return res


func _shockwave(center: Vector3, r: float, dmg: float, kind: String, skip: Node3D = null) -> void:
	hit_kind = kind
	Game.ring(center, r, Color(1.0, 0.55, 0.2, 0.9), 0.35)
	Game.ring(center, r * 0.6, Color(1.0, 0.85, 0.5, 0.9), 0.25, Vector3.UP)
	Game.flash(center, Color(1.0, 0.6, 0.3), r * 0.5, 0.3)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == skip or not e.is_alive():
			continue
		var to: Vector3 = e.aim_center() - center
		if to.length() < r + e.hit_radius():
			var out := (to.normalized() + Vector3.UP * 0.4).normalized()
			_apply(e, dmg, out * 30.0, true, out, MOVE_COLORS["slam"])
	hit_kind = kind


func vanish_candidate() -> Node3D:
	for e in [last_launched, mech.lock_target]:
		if e != null and is_instance_valid(e) and e.is_alive() and e.launched() and e.aim_center().distance_to(mech.aim_center()) < mech.tuning.vanish_range:
			return e
	return null


## Blink to an enemy you launched and spike it back the way it came (or down if it's high).
func _vanish(e: Node3D) -> void:
	var tun := mech.tuning
	hit_kind = "vanish"
	_count("vanish")
	# right after a LAUNCHER the chase is a CATCH: it hangs in the air for your spike
	var catch := route.size() > 0 and route[-1] == "uppercut"
	route.append("vanish")
	var old := mech.global_position
	var ev: Vector3 = e.get("velocity")
	var evd := ev.normalized() if ev.length() > 1.0 else Vector3.UP
	var dest := _safe_point(e.aim_center(), e.aim_center() + evd * 5.0 + Vector3.UP * 0.6)
	var high := _height_above_ground(e.aim_center()) > 10.0
	var dir := (Vector3.DOWN - evd * 0.35).normalized() if high else -evd
	mech.global_position = dest
	mech.reset_physics_interpolation()
	Game.flash(old, Color(0.5, 0.9, 1.0, 0.7), 3.0, 0.3)
	Game.beam(old, mech.global_position, Color(0.5, 0.9, 1.0, 0.5), 0.5, 0.25)
	Game.flash(mech.global_position, Color(0.6, 0.95, 1.0, 0.8), 4.0, 0.25)
	momentum = maxf(maxf(momentum, mech.speed()), tun.boost_speed * 0.8)
	combo_n += 1
	combo_t = tun.combo_window
	target = e
	var knock := dir * (tun.launch_speed + momentum * 0.6)
	if catch:
		dest = _safe_point(e.aim_center(), e.aim_center() + Vector3.UP * (tun.reach + e.hit_radius()) * 0.8)
		mech.global_position = dest
		knock = Vector3.UP * 3.0
	var res := _apply(e, mech.strike_damage(momentum) * (0.8 if catch else 1.3), knock, true, dir, MOVE_COLORS["vanish"])
	if catch:
		Game.style_event.emit("CATCH — now SPIKE (L1 + ✕)", 0.0)
	mech.model.attack("vanish")
	mech.velocity = -dir * 6.0
	recover_t = tun.attack_recovery
	stick_t = 0.0
	if res != "clang" and res != "block":
		Game.style_event.emit("VANISH", 0.0)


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
		Sfx.play("clang", e.aim_center(), 0.0, 400.0)
		return res
	Sfx.play("punch" if hit_kind in ["punch", "spin", ""] else "heavy")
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
		hit_kind = p[4]
		_apply(t, mech.strike_damage(momentum) * float(p[2]), dir * 4.0, p[3], dir, MOVE_COLORS.get(p[4], Color.WHITE))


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
	queue = 0
	dash_t = 0.0
	mech.iframes = 10.0
	mech.add_tempo(20.0, "OVERDRIVE")
	Sfx.play("overdrive")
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
		var m: String = ["punch", "ram", "slam", "spin", "uppercut", "counter"][i % 6]
		hit_kind = "overdrive"
		_apply(e, mech.strike_damage(momentum) * tun.ult_damage_mult, (dir + Vector3.UP * 0.2).normalized() * (tun.launch_speed + 40.0), true, dir, MOVE_COLORS[m])
		mech.model.attack(m)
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
