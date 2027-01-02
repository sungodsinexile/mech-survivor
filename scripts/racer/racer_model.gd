class_name RacerModel
extends Node3D
## A racer's body: machine and pilot, posed entirely from code. Looks only; RacerMech owns
## the driving and sets this node's transform each tick (heading, floor normal, lean).
## Light wears art/frame_c.glb, Medium frame_a.glb, Heavy frame_b.glb. Poses, colours and
## weight for all three are in RigFrames. How it fits together: docs/FRAME_RIG.md.
##
##   1. _stance()   what the racer is doing      -> targets
##   2. _react()    inertia, bumps, landings     -> pushes targets around
##      _follow()   loose arms, aiming thrusters -> what makes A, B and C move differently
##   3. moves       shove / kick / spin          -> borrow a limb
##   4. _ground()   ray under each skate         -> feet meet the road
##   5. _solve()    LimbIK                       -> places every part
##
## The machine is solved first. The pilot is solved second, holding on to it.
## Limb lengths are measured from the object origins in the .glb.

const SIDES: Array[String] = ["L", "R"]
const FOLLOW_RANGE := 90.0
const EMBER := Color(1.0, 0.36, 0.08)      # burning armor, the same orange as metal on metal

var mech: Node3D
var frame_id := "light"
var ghost := false
var still := false         ## a tuning preview: standing in place, so no dust, sparks or tracks
var cfg: Dictionary = RigFrames.of("light")
var cur := "coast"         ## stance in use
var moves := RigMoves.new()
var targets := RigTargets.new()
var arm_reach := 0.0
var leg_reach := 0.0
var _pilot_arm := 0.0
var _pilot_leg := 0.0
## Worst errors this tick, for tests and for checking a new model's proportions.
var debug := {}

var mat_shell: StandardMaterial3D
var mat_dark: StandardMaterial3D
var mat_trim: StandardMaterial3D      # race_pack recolours this and the glow per rival
var mat_glow: StandardMaterial3D
var mat_metal: StandardMaterial3D
var mat_suit: StandardMaterial3D
var mat_stripe: StandardMaterial3D

var _part: Dictionary[String, Node3D] = {}          # name -> Node3D
var _rest: Dictionary[String, Vector3] = {}         # name -> origin as modelled
var _now: Dictionary[String, Transform3D] = {}      # name -> Transform3D this tick
var _spr := {}             # name -> [value, velocity]
var _seg := {}             # limb -> [upper length, lower length, two rest frames]
var _limb_cache: Dictionary[String, LimbIK.Pose] = {}
var _cache_enabled := false
var _exact_limbs := false
var ik_cache_hits := 0
var ik_solves := 0
# Distant pose LOD: two completed poses, blended at the physics tick rate.
const POSE_LOD_RANGE := 90.0
const HIDDEN_POSE_INTERVAL := 6  # 10 Hz at 60 physics ticks; camera reentry is immediate.
var _lod_pose: Dictionary[String, Transform3D] = {}
var _lod_targets: RigTargets
var _lod_ground_y := {}
var _lod_ground_n := {}
var _lod_stance := ""
var _lod_sample_due := true
var ik_pose_skipped := false
# The director owns visibility and the look-ahead margin. An active strike
# always wakes the rig since RigMoves emits its gameplay contact from apply().
var reduced_presentation := false
var presentation_asleep := false
var _hidden_ticks := 0
var _hidden_stance := ""
var _own := 0.0            # 0..1, different for every racer, so a pack never strides in step
static var _made := 0
var _ground_y := {"L": 0.0, "R": 0.0}
var _ground_n := {"L": Vector3.UP, "R": Vector3.UP}
var _grounded := true
var _prev_v := Vector3.ZERO
var _phase := 0.0
var hit_steel := false     ## last wall struck was metal (chooses crash dust)
var _bob := 0.0
var _ankle_h := 0.4        # ankle above the road, as modelled
var _blade: MeshInstance3D
var _main_flames: Array[MeshInstance3D] = []
var _heel_flames: Array[MeshInstance3D] = []
var _thrust := 0.0         # what the engines are showing, eased
var _ignite := 0.0         # 1 the instant boost lights, gone in a quarter second
var _was_boost := false
var _burn := 0.0           ## 0 to 1: armor is paying for this thrust. Rivals show it too
var _burn_clock := 0.0
var _was_jet := false
var _foot_at := {}         # last two positions of each skate, on the ground
var _dust_due := {"L": 0.0, "R": 0.0}
var _under := {"L": "none", "R": "none"}      # what each skate is on


# ------------------------------------------------------------------ building
func setup(id: String, as_ghost := false) -> void:
	frame_id = id
	ghost = as_ghost
	cfg = RigFrames.of(id)
	_made += 1
	_own = fposmod(_made * 0.618, 1.0)
	_phase = _own * TAU
	var c: Dictionary = cfg["colors"]
	mat_shell = Game.standard_mat(c["shell"], 0.2, 0.55)
	mat_metal = Game.standard_mat(c["metal"], 0.3, 0.55)
	mat_dark = Game.standard_mat(Color(0.12, 0.12, 0.14), 0.3, 0.6)
	mat_trim = Game.standard_mat(c["trim"], 0.2, 0.5)
	mat_suit = Game.standard_mat(c["suit"], 0.0, 0.75)
	mat_stripe = Game.standard_mat(c["stripe"], 0.0, 0.7)
	mat_glow = Game.glow_mat(c["glow"], 3.0)
	# Roles survive live paint edits. Keep the source materials for the rig and FX.
	mat_shell.set_meta("illustrated", "lacquer")
	mat_metal.set_meta("illustrated", "alloy")
	mat_dark.set_meta("illustrated", "machinery")
	mat_trim.set_meta("illustrated", "lacquer")
	mat_stripe.set_meta("illustrated", "lacquer")
	mat_suit.set_meta("illustrated", "suit")
	if ghost:
		for m: StandardMaterial3D in [mat_shell, mat_metal, mat_dark, mat_trim, mat_suit, mat_stripe, mat_glow]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.55, 0.8, 1.0, 0.28)
			m.emission_enabled = false
		set_meta("no_style", true)
	_build()
	Game.rig_settings.changed.connect(func(changed_id: String):
		if changed_id == frame_id:
			_refresh_looks())


## Poses and springs are read every tick. These are the few numbers that are not.
func _refresh_looks() -> void:
	_limb_cache.clear()
	_invalidate_pose_lod()
	moves.time_scale = cfg["move_time"]
	for f in _main_flames:
		f.set_meta("radius", float(cfg["flame"]) * float(f.get_meta("size")))
	for f in _heel_flames:
		f.set_meta("radius", cfg["heel_flame"])
	if ghost:
		return
	var c: Dictionary = cfg["colors"]
	var mats := {"shell": mat_shell, "metal": mat_metal, "suit": mat_suit, "stripe": mat_stripe, "trim": mat_trim, "glow": mat_glow}
	var altered: Array[Material] = []
	for key: String in mats:
		# A rival's trim and glow are its own colour, given by race_pack.
		if key in ["trim", "glow"] and mech is RacerMech and mech.is_rival:
			continue
		var m: StandardMaterial3D = mats[key]
		if m.albedo_color != c[key]:
			m.albedo_color = c[key]
			if m.emission_enabled:
				m.emission = c[key]
			altered.append(m)
	if not altered.is_empty():
		get_tree().call_group("style_director", "restyle", self, altered)


func _build() -> void:
	var root: Node3D = (load(cfg["scene"]) as PackedScene).instantiate()
	add_child(root)
	for n in root.find_children("*", "Node3D", true, false):
		_part[String(n.name)] = n
		if n is MeshInstance3D:
			_paint(n)
	# Every joint's modelled position, in the racer's space.
	for key: String in _part:
		var p := Vector3.ZERO
		var n: Node = _part[key]
		while n != self and n is Node3D:
			p = (n as Node3D).transform * p
			n = n.get_parent()
		_rest[key] = p
	arm_reach = _len("upperarm_R", "forearm_R") + _len("forearm_R", "claw_R")
	leg_reach = _len("thigh_R", "shin_R") + _len("shin_R", "skate_R")
	_pilot_leg = _len("pilot_thigh_R", "pilot_shin_R") + _len("pilot_shin_R", "pilot_foot_R")
	_pilot_arm = _len("pilot_upperarm_R", "pilot_forearm_R") + _len("pilot_forearm_R", "pilot_hand_R")
	_ankle_h = _rest["skate_R"].y
	moves.time_scale = cfg["move_time"]
	for n: String in ["nozzle", "nozzle_L", "nozzle_R", "booster_nozzle_L", "booster_nozzle_R"]:
		if _part.has(n):
			var small := 0.74 if n.begins_with("booster") else 1.0
			var f := _flame(_part[n], Vector3.ZERO, float(cfg["flame"]) * small)
			f.set_meta("size", small)
			_main_flames.append(f)
	for s in SIDES:
		_heel_flames.append(_flame(_part["heel_" + s], Vector3.ZERO, cfg["heel_flame"]))


## One drawn flame. Length and shape are set every tick in _effects.
func _flame(parent: Node3D, p: Vector3, r: float) -> MeshInstance3D:
	var fm := MeshInstance3D.new()
	fm.mesh = MachineFx.flame_mesh()
	fm.material_override = MachineFx.exhaust_material()
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fm.custom_aabb = AABB(Vector3(-4, -4, -1), Vector3(8, 8, 14))
	fm.position = p
	fm.set_meta("no_style", true)
	fm.set_meta("radius", r)
	fm.set_instance_shader_parameter("seed", randf())
	parent.add_child(fm)
	return fm


## The material name given in Blender picks the shared in-game material. It has to be an
## override because that is what StyleDirector restyles and race_pack recolours.
func _paint(mi: MeshInstance3D) -> void:
	var src := mi.mesh.surface_get_material(0)
	var mats := {"shell": mat_shell, "metal": mat_metal, "dark": mat_dark, "trim": mat_trim,
		"suit": mat_suit, "stripe": mat_stripe, "glow": mat_glow}
	mi.material_override = mats.get(src.resource_name if src != null else "", mat_shell)
	if ghost:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("no_style", true)


func _len(a: String, b: String) -> float:
	return _rest[a].distance_to(_rest[b])


# ------------------------------------------------------------------ public
## Start a move. side "" picks the side the target is on.
func do_move(move: String, target: Node3D = null, side := "") -> bool:
	if side == "":
		side = "R"
		if target != null:
			side = "R" if (global_transform.affine_inverse() * target.global_position).x >= 0.0 else "L"
	return moves.start(move, side, target)


## A hard landing (RacerMech calls this).
func impact_land() -> void:
	_invalidate_pose_lod()
	_kick("hips", Vector3(0, -float(cfg["body"]["land_hard"]), 0))
	moves.cancel()


## Test keys for the rig: J shove, K kick, L spin, at the nearest racer within 9 m.
## Looks only: no velocity, damage or charge changes.
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if ghost or mech == null or bool(mech.get("is_rival")) or k == null or not k.pressed or k.echo or Game.ui_open:
		return
	if k.keycode in [KEY_J, KEY_K, KEY_L] and Game.contact_mode != "blade":
		var near: Node3D = null
		for m: Node3D in get_tree().get_nodes_in_group("race_mech"):
			var d := global_position.distance_to(m.global_position)
			if m != mech and d < 9.0 and (near == null or d < global_position.distance_to(near.global_position)):
				near = m
		do_move({KEY_J: "shove", KEY_K: "kick", KEY_L: "spin"}[k.keycode], near)


## Dust or sparks thrown up by a landing. power about 0.3 (light) to 1.8 (a stomp).
func land_dust(normal: Vector3, velocity: Vector3, power: float) -> void:
	if ghost or not is_inside_tree() or _can_sleep():
		return
	var fx := MachineFx.of(self)
	var hit := _ray(Vector3(0, 1.0, 0), Vector3(0, -2.5, 0))
	fx.land(mech.global_position, normal, velocity, power, fx.surface(hit["collider"]) if not hit.is_empty() else "dust")


func shoulder_now(s: String) -> Vector3:
	return _now["chest"] * (_rest["upperarm_" + s] - _rest["chest"]) if _now.has("chest") else _rest["upperarm_" + s]


func hip_now(s: String) -> Vector3:
	return _now["pelvis"] * (_rest["thigh_" + s] - _rest["pelvis"]) if _now.has("pelvis") else _rest["thigh_" + s]


func stop_at_wall(from: Vector3, to: Vector3) -> Vector3:
	if ghost or not is_inside_tree():
		return to
	var hit := _ray(from, to + (to - from).normalized() * 0.35)
	if hit.is_empty():
		return to
	var d := maxf(from.distance_to(global_transform.affine_inverse() * (hit["position"] as Vector3)) - 0.35, 0.4)
	return from + (to - from).normalized() * minf(d, from.distance_to(to))


# ------------------------------------------------------------------ each tick
func _can_sleep() -> bool:
	return reduced_presentation and mech is RacerMech and mech.is_rival and not ghost and not still and moves.current == ""


func _wake_rig(st: Dictionary) -> void:
	# The old pose might be kilometres away. Rebuild from current state without
	# a phantom landing, a skate trail back to the last point or a false ignition.
	_spr.clear()
	_limb_cache.clear()
	_invalidate_pose_lod()
	_prev_v = st["v"]
	_grounded = st["grounded"]
	_was_boost = st["boost"]
	_thrust = 1.0 if _was_boost else 0.0
	_ignite = 0.0
	_burn = 0.0
	for s in SIDES:
		_under[s] = "none"
		_dust_due[s] = 0.0


func _physics_process(dt: float) -> void:
	var profiling := Game.ai_profile
	var tick := Time.get_ticks_usec() if profiling else 0
	if _can_sleep():
		if not presentation_asleep:
			presentation_asleep = true
			_foot_at.clear()
			for f in _main_flames: f.hide()
			for f in _heel_flames: f.hide()
			if is_instance_valid(_blade): _blade.hide()
			ik_pose_skipped = true
			ik_solves = 0
			ik_cache_hits = 0
		if profiling: Game.race_profile.add("rig",Time.get_ticks_usec()-tick)
		return
	var st := _read_mech()
	if presentation_asleep: _wake_rig(st)
	var tg := _stance(st, dt)
	_react(tg, st, dt)
	_place_body(tg)          # so moves know where the shoulders and hips are
	if st["name"] == "spin":
		moves.cancel()
	# Paused races/lab trials must not consume a gameplay strike. Bench previews still run.
	var move_dt := 0.0 if mech is RacerMech and (Game.ui_open or not mech.is_physics_processing()) else dt
	moves.apply(tg, self, move_dt)
	_ground(tg, dt)
	var pose_start := Time.get_ticks_usec() if profiling else 0
	_pose(tg, st)
	if profiling: Game.race_profile.add("pose", Time.get_ticks_usec() - pose_start)
	_update_blade()
	targets = tg
	_effects(st)
	if presentation_asleep:
		presentation_asleep = false
		reset_physics_interpolation()
	if profiling: Game.race_profile.add("rig",Time.get_ticks_usec()-tick)


## Temporary powered blade, attached to the solved wrist. The visible reach
## follows the experimental envelope rather than changing the arm proportions.
func _update_blade() -> void:
	if moves.current != "blade" or moves.t < float(RigMoves.MOVES["blade"][0]) or moves.t > 0.23:
		if is_instance_valid(_blade):
			_blade.hide()
		return
	if not is_instance_valid(_blade):
		_blade = MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size = Vector3(0.22, 0.10, 1.0)
		_blade.mesh = shape
		_blade.material_override = Game.glow_mat(Color(0.4, 0.85, 1.0), 4.0)
		_blade.set_meta("no_style", true)
		_blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_blade)
	var hand := _now["claw_" + moves.side].origin as Vector3
	var reach: float = mech.tuning.blade_reach if mech is RacerMech else 7.5
	var width: float = mech.tuning.blade_width if mech is RacerMech else 3.0
	var tip := Vector3(0.0, hand.y, -reach)
	if is_instance_valid(moves.aim_at):
		var aim := to_local(moves.aim_at.global_position + Vector3.UP * 2.2)
		tip.x = clampf(aim.x, -width, width)
		tip.y = aim.y
		tip.z = -clampf(-aim.z, 2.6, reach)
	# Extend at least forward, not backward toward the wrist if the rival escapes.
	tip.z = minf(tip.z, hand.z - 0.3)
	tip = stop_at_wall(hand, tip)
	var segment := tip - hand
	if segment.length() < 0.01:
		_blade.hide()
		return
	_blade.show()
	_blade.transform = Transform3D(Basis.looking_at(segment.normalized(), Vector3.UP).scaled_local(Vector3(1, 1, segment.length())), (hand + tip) * 0.5)


func _read_mech() -> Dictionary:
	var m := mech
	if m == null or not is_instance_valid(m):
		return {"name": "coast", "grounded": true, "speed": 0.0, "throttle": 0.0, "steer": 0.0, "slip": 0.0, "shunt": 0.0, "v": Vector3.ZERO, "boost": false, "jet": false}
	var v: Vector3 = m.get("velocity")
	var on_floor := bool(m.get("grounded"))
	var jet := bool(m.get("jetting"))
	var boost := bool(m.get("boosting"))
	var drifting := bool(m.get("drifting"))
	var throttle := float(m.get("throttle_in"))
	var on_rail: bool = m is RacerMech and m.grinding()
	var n := "coast"
	if float(m.get("spin_t")) > 0.0: n = "spin"
	elif on_rail: n = "coast"
	elif not on_floor: n = "jet" if jet else "air"
	elif drifting: n = "drift"
	elif float(m.get("brake_in")) > 0.3: n = "brake"
	elif boost: n = "boost"
	elif throttle > 0.2: n = "skate"
	var side_push: Vector3 = m.get("side_direction")
	if m is RacerMech:
		var hybrid_direction := (m as RacerMech).hybrid_visual_direction()
		if not hybrid_direction.is_zero_approx():
			side_push = hybrid_direction
			# The main rear flames should not fire for pure lateral/reverse thrust.
			boost = boost and hybrid_direction.dot((m as RacerMech).heading) > 0.5
	return {"name": n, "grounded": on_floor, "speed": v.length(), "throttle": throttle, "steer": float(m.get("steer_in")),
		"grinding": on_rail, "slip": float(m.get("slip")), "shunt": global_basis.x.normalized().dot(side_push), "v": v, "boost": boost, "jet": jet}


## 1. The pose for what the racer is doing. Every number is chased by a spring, so changing
## stance is always a movement and never a cut.
func _stance(st: Dictionary, dt: float) -> RigTargets:
	var p: Dictionary = _tucked(cfg["stances"], st)
	var tg := RigTargets.new()
	cur = st["name"]
	var b: Dictionary = cfg["body"]
	tg.hips = _rest["pelvis"] + _chase("hips", p["hips"], b["hips_hz"], b["hips_damp"], dt)
	tg.pitch = _chase("pitch", p["pitch"], b["lean_hz"], b["lean_damp"], dt)
	tg.fins = _chase("fins", p["fins"], b["fins_hz"], b["fins_damp"], dt)
	tg.engine = _chase("engine", p["engine"], b["engine_hz"], b["engine_damp"], dt)
	var up: float = _chase("planted", 1.0 if st["grounded"] else 0.0, 6.0, 1.0, dt)
	var toe: float = _chase("toe", p["toe"], 4.0, 0.9, dt)
	# Skating stride: a slow alternating push that flattens out as speed takes over.
	var push := 0.0
	if st["name"] == "skate":
		push = 1.0 - float(b["stride_fade"]) * clampf(float(st["speed"]) / 90.0, 0.0, 1.0)
	push = _chase("push", push, 2.5, 1.0, dt)
	push *= float(cfg["stride"])
	_phase += dt * (float(b["stride_rate"]) * float(cfg["pace"]) + float(st["speed"]) * 0.02)
	for s in SIDES:
		var sx := 1.0 if s == "R" else -1.0
		var f: Vector3 = p["f" + s]
		var wave := sin(_phase) * sx * push
		var foot_target := Vector3(f.x * sx, f.y, f.z)
		if st.get("grinding", false):
			foot_target = Vector3(0.17 * sx, 0.0, 0.6 * sx)
		f = _chase("foot" + s, foot_target, b["foot_hz"], b["foot_damp"], dt)
		f += Vector3(sx * maxf(wave, 0.0) * float(b["stride_out"]), 0.0, wave * float(b["stride_fwd"]))
		tg.foot[s] = f + Vector3(0, _ankle_h, 0)
		tg.planted[s] = clampf(up, 0.0, 1.0)
		tg.toe[s] = toe
		var h: Vector3 = p["h" + s]
		h = _chase("hand" + s, Vector3(h.x * sx, h.y, h.z), b["hand_hz"], b["hand_damp"], dt)
		tg.hand[s] = h + Vector3(0, 0, -wave * float(b["stride_arms"]))       # chest space until _place_body
	return tg


## At racing speed a machine keeps most of its boost crouch when boost stops. Standing up into the
## wind the instant thrust ended made it look as if the speed had gone too.
func _tucked(stances: Dictionary, st: Dictionary) -> Dictionary:
	var p: Dictionary = stances[st["name"]]
	if not st["name"] in ["skate", "coast"] or st.get("grinding", false):
		return p
	var keep := SpeedSense.tuck(st["speed"])
	if keep <= 0.0:
		return p
	var low: Dictionary = stances["boost"]
	var out := p.duplicate()
	for key: String in ["hips", "pitch", "hR", "hL", "fins", "engine"]:
		out[key] = lerp(p[key], low[key], keep)
	return out


## 2. The body has weight. It lags behind acceleration, sinks into landings, leans to steer.
func _react(tg: RigTargets, st: Dictionary, dt: float) -> void:
	var b: Dictionary = cfg["body"]
	var v: Vector3 = st["v"]
	var local := global_basis.orthonormalized().inverse()
	var acc := local * ((v - _prev_v) / maxf(dt, 0.0001))
	if acc.length() > 600.0:
		acc = Vector3.ZERO                                 # respawn or teleport, not a real push
	if st["grounded"] and not _grounded:
		var down := maxf(0.0, -(local * _prev_v).y)
		_kick("hips", Vector3(0, -minf(down * float(b["land_sink"]), b["land_max"]), 0))
	_grounded = st["grounded"]
	_prev_v = v
	var lag: Vector3 = _chase("lag", (-acc * float(b["lag"]) * float(cfg["sway"])).limit_length(b["lag_max"]), b["lag_hz"], b["lag_damp"], dt)
	tg.hips += Vector3(lag.x, lag.y * 0.5, lag.z)
	tg.pitch += lag.z * -0.5
	tg.roll += lag.x * 0.5
	var steer: float = _chase("steer", st["steer"], b["steer_hz"], b["steer_damp"], dt)
	tg.twist += steer * float(b["steer_twist"])
	tg.hips.x += steer * float(b["steer_shift"])
	tg.fins += absf(steer) * float(b["steer_fins"])
	tg.split = steer * float(b["steer_split"])
	if _burn > 0.0:
		tg.fins += _burn * Game.fx_settings.number("burn_vents") * (0.45 + 0.1 * sin(_burn_clock * TAU * 7.0))
	# Paid side thrust: the outside leg pushes off, so a dodge reads before it happens.
	var shunt: float = _chase("shunt", st["shunt"], b["shunt_hz"], b["shunt_damp"], dt)
	if absf(shunt) > 0.02:
		var leg_s := "L" if shunt > 0.0 else "R"
		tg.foot[leg_s].x -= shunt * float(b["shunt_push"])
		tg.hips += Vector3(shunt * float(b["shunt_shift"]), -absf(shunt) * float(b["shunt_dip"]), 0)
		tg.roll += shunt * float(b["shunt_roll"])
		tg.split += shunt * float(b["shunt_split"])
	tg.hips.y = maxf(tg.hips.y, _ankle_h + leg_reach * 0.44)
	_follow(tg, st, acc, steer, shunt, dt)


## 2b. Arms that swing and thrusters that aim. All the numbers are in RigFrames, "follow".
## It only offsets the hands and turns the thrusters. The body stays where _react put it, and
## this runs before moves, so a strike still lands exactly where it did.
func _follow(tg: RigTargets, st: Dictionary, acc: Vector3, steer: float, shunt: float, dt: float) -> void:
	var f: Dictionary = cfg["follow"]
	# Beyond this an arm is under 2 pixels wide. Hold the last pose instead of working it out.
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var far := cam != null and cam.global_position.distance_squared_to(global_position) > FOLLOW_RANGE * FOLLOW_RANGE
	if not far:
		if st["boost"] and not _was_boost:
			_kick("thrL", Vector3(f["kick_tilt"], 0, f["kick_push"]))
			_kick("thrR", Vector3(f["kick_tilt"], 0, f["kick_push"]))
			_kick("armL", f["kick_arms"])
			_kick("armR", f["kick_arms"])
		_bob += dt
	var swing := (-acc * float(f["swing"])).limit_length(f["swing_max"])
	var fast := clampf(float(st["speed"]) / 80.0, 0.0, 1.0)
	var turn := clampf(steer + shunt * 0.7, -1.0, 1.0)
	for s in SIDES:
		var sx := 1.0 if s == "R" else -1.0
		var arm_key := "arm" + s
		var thr_key := "thr" + s
		if not far:
			# Each arm has a job in a turn: one on the inside of it, one on the outside.
			var into := turn * sx
			var pose: Vector3 = (f["inside"] as Vector3) * into if into > 0.0 else (f["outside"] as Vector3) * -into
			var goal := Vector3(pose.x * sx + swing.x, pose.y + swing.y, pose.z + swing.z)
			_spring(arm_key, goal, f["arm_hz"], f["arm_damp"], dt)
			# x tilt, y yaw (exhaust to the outside, so the push is into the corner), z slide along the mount.
			# The two sides run at slightly different speeds, so a pair never looks like one part.
			var aim := Vector3(-absf(turn) * 0.05, -steer * float(f["aim"]) - shunt * float(f["aim_shunt"])
				+ sx * lerpf(f["splay"], 0.0, _thrust), 0.0)
			_spring(thr_key, aim, float(f["thr_hz"]) * (1.0 + 0.09 * sx), f["thr_damp"], dt)
		if not _spr.has(arm_key):
			continue
		var arm: Array = _spr[arm_key]
		var off: Vector3 = arm[0]
		off.x = sx * maxf(sx * off.x, -0.12)               # never into the pilot
		off.y += sin(_bob * float(f["buffet_hz"]) * TAU + sx + _own * TAU) * float(f["buffet"]) * fast
		tg.hand[s] += off
		tg.wrist[s] = ((arm[1] as Vector3) * float(f["wrist"])).limit_length(0.7)
		tg.thruster[s] = _spr[thr_key][0]



## Pelvis and chest, and hands from chest space into the racer's space.
func _place_body(tg: RigTargets) -> void:
	_place_core(tg)
	var chest: Transform3D = _now["chest"]
	for s in SIDES:
		tg.hand[s] = chest * (_rest["claw_" + s] - _rest["chest"] + tg.hand[s])


func _place_core(tg: RigTargets) -> void:
	var pel := Basis.from_euler(Vector3(-tg.pitch * 0.35, -tg.twist * 0.5, -tg.roll * 0.4))
	var che := Basis.from_euler(Vector3(-tg.pitch, -tg.twist, -tg.roll))
	_now["pelvis"] = Transform3D(pel, tg.hips)
	_now["chest"] = Transform3D(che, tg.hips + pel * (_rest["chest"] - _rest["pelvis"]))


## 4. Look for road under each skate. This is what makes one leg bend on a bank or a kerb.
func _ground(tg: RigTargets, dt: float) -> void:
	var turn := Basis(Vector3.UP, tg.yaw)
	# Distant rivals need their full pose and attack clock, but not 60 Hz
	# per-foot world raycasts. Hold the previous visual correction between
	# staggered 20 Hz samples. Near racers, active attacks and P1 stay full rate.
	var sample_ground := true
	if not presentation_asleep and Game.rig_ray_lod and mech is RacerMech and mech.is_rival and moves.current=="":
		var cam := get_viewport().get_camera_3d()
		if cam!=null and cam.global_position.distance_squared_to(global_position)>140.0*140.0:
			sample_ground = (Engine.get_physics_frames()+get_instance_id())%3==0
	for s in SIDES:
		var y := 0.0
		var n := Vector3.UP
		if tg.planted[s] > 0.01 and mech != null and not ghost and not sample_ground:
			y = _ground_y[s]
			n = _ground_n[s]
		elif tg.planted[s] > 0.01 and mech != null and not ghost and not (mech is RacerMech and mech.grinding()):
			var at := turn * (tg.foot[s] as Vector3)
			var hit := _ray(Vector3(at.x, 1.7, at.z), Vector3(at.x, -1.3, at.z))
			if not hit.is_empty():
				_under[s] = MachineFx.of(self).surface(hit["collider"])
				y = clampf((global_transform.affine_inverse() * (hit["position"] as Vector3)).y, -0.7, 0.9)
				n = turn.inverse() * (global_basis.orthonormalized().inverse() * (hit["normal"] as Vector3))
				if n.y < 0.5:
					n = Vector3.UP
		var k := 1.0 if presentation_asleep else 1.0 - exp(-45.0 * dt)
		_ground_y[s] = lerpf(_ground_y[s], y, k)
		_ground_n[s] = (_ground_n[s] as Vector3).lerp(n.normalized(), k).normalized()
		tg.foot[s].y += _ground_y[s] * tg.planted[s]
	# If a planted skate is out of reach, sit lower rather than lift it off the road.
	for i in 3:
		var drop := 0.0
		for s in SIDES:
			if tg.planted[s] > 0.5:
				var over := hip_now(s).distance_to(tg.foot[s]) - leg_reach * 0.985
				drop = maxf(drop, over * float(tg.planted[s]))
		if drop <= 0.0:
			break
		tg.hips.y -= drop * 1.15
		_place_core(tg)


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(global_transform * a, global_transform * b, Game.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q)


# ------------------------------------------------------------------ 5. placing parts
func _invalidate_pose_lod() -> void:
	_hidden_ticks = 0
	_hidden_stance = ""
	if _lod_targets == null:
		return
	_lod_pose.clear()
	_lod_targets = null
	_lod_sample_due = true


func _pose(tg: RigTargets, st: Dictionary) -> void:
	var far := false
	var hidden := false
	if not presentation_asleep and Game.rig_pose_cache and mech is RacerMech and mech.is_rival and not ghost and not still and moves.current == "" and st["name"] != "spin":
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var offset := global_position - cam.global_position
			far = offset.length_squared() > POSE_LOD_RANGE * POSE_LOD_RANGE
			# The whole rig is behind the camera plane, with more than a
			# machine's length of margin. Never classify a near-plane edge as hidden.
			hidden = cam.global_basis.z.dot(offset) > 8.0
	if hidden:
		_sample_hidden_pose(tg, st)
		return
	# Re-entry must use current targets, not interpolate from a hidden pose.
	if _hidden_stance != "":
		_invalidate_pose_lod()
		_solve(tg, st)
		return
	# A gameplay strike is evaluated separately every tick; never delay its visual
	# limb or recovery. Nearby visible racers stay full rate.
	if not far:
		_invalidate_pose_lod()
		_solve(tg, st)
		return
	_sample_distant_pose(tg, st)


func _sample_hidden_pose(tg: RigTargets, st: Dictionary) -> void:
	if _hidden_stance != st["name"] or _hidden_ticks >= HIDDEN_POSE_INTERVAL - 1:
		_invalidate_pose_lod()
		_solve(tg, st)
		_hidden_stance = st["name"]
		return
	# No node writes or limb solving on invisible ticks. Stance springs, weapon
	# clocks and world contact queries still run; the next visible pose is fresh.
	_hidden_ticks += 1
	ik_pose_skipped = true
	ik_solves = 0
	ik_cache_hits = 0


func _sample_distant_pose(tg: RigTargets, st: Dictionary) -> void:
	ik_pose_skipped = false
	# Only interpolate across small target changes. An abrupt pose or road change
	# is solved immediately. Ground queries themselves are unaffected.
	var stable: bool = _lod_targets != null and _lod_stance == st["name"]
	if stable:
		stable = tg.hips.distance_squared_to(_lod_targets.hips) < 0.12 * 0.12
		stable = stable and absf(tg.pitch - _lod_targets.pitch) < 0.10 and absf(tg.roll - _lod_targets.roll) < 0.10
		stable = stable and absf(tg.twist - _lod_targets.twist) < 0.10 and absf(tg.yaw - _lod_targets.yaw) < 0.10
		for side in SIDES:
			stable = stable and (tg.foot[side] as Vector3).distance_squared_to(_lod_targets.foot[side]) < 0.10 * 0.10
			stable = stable and (tg.hand[side] as Vector3).distance_squared_to(_lod_targets.hand[side]) < 0.18 * 0.18
			stable = stable and absf(tg.planted[side] - _lod_targets.planted[side]) < 0.05
			stable = stable and absf(_ground_y[side] - _lod_ground_y[side]) < 0.025
			stable = stable and (_ground_n[side] as Vector3).distance_squared_to(_lod_ground_n[side]) < 0.04 * 0.04
	if stable and not _lod_sample_due:
		# Finish the interpolation started last tick, without solving any limbs.
		_apply_pose(_lod_pose, _lod_targets.yaw)
		_lod_sample_due = true
		ik_pose_skipped = true
		ik_solves = 0
		ik_cache_hits = 0
		return
	_solve(tg, st, false)
	if stable:
		# Sample at 30 Hz, display intermediate poses at 60 Hz. Interpolate the
		# full transform (including telescoping links), not the world chassis.
		var turn := Transform3D(Basis(Vector3.UP, tg.yaw), Vector3.ZERO)
		for key: String in _now:
			_part[key].transform = turn * _lod_pose[key].interpolate_with(_now[key], 0.5)
	else:
		_apply_pose(_now, tg.yaw)
	_lod_pose = _now.duplicate()
	_lod_targets = tg
	_lod_stance = st["name"]
	_lod_ground_y = _ground_y.duplicate()
	_lod_ground_n = _ground_n.duplicate()
	_lod_sample_due = false


func _apply_pose(pose: Dictionary[String, Transform3D], yaw: float) -> void:
	var turn := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	for key: String in pose:
		_part[key].transform = turn * pose[key]


func _solve(tg: RigTargets, st: Dictionary, apply := true) -> void:
	# Keep all attack and recovery ticks exact; movement and contact logic never change.
	if _cache_enabled != Game.rig_pose_cache:
		_limb_cache.clear()
	_cache_enabled = Game.rig_pose_cache
	_exact_limbs = moves.current != "" or st["name"] == "spin"
	ik_cache_hits = 0
	ik_solves = 0
	ik_pose_skipped = false
	_place_core(tg)
	debug = {"foot_miss": 0.0, "pilot_foot_miss": 0.0, "pilot_hand_miss": 0.0, "shock_min": 9.0, "shock_max": 0.0, "strut_max": 0.0}
	var pelvis: Transform3D = _now["pelvis"]
	var chest: Transform3D = _now["chest"]
	var chest_inverse := chest.affine_inverse()
	var elbow: Vector3 = cfg["follow"]["elbow"]
	var body_set: Dictionary = cfg["body"]
	var knee: Vector3 = body_set["knee"]
	var pilot_knee: Vector3 = body_set["pilot_knee"]
	var pilot_elbow: Vector3 = body_set["pilot_elbow"]
	# Thrusters stay level while the body leans. A machine has whichever of these its .glb has.
	var level := Vector3(-tg.pitch * float(body_set["level_tilt"]) + tg.engine, -tg.twist * float(body_set["level_yaw"]), -tg.roll * float(body_set["level_roll"]))
	if _part.has("engine"):
		_now["engine"] = _thruster(level, tg.thruster["R"], chest * (_rest["engine"] - _rest["chest"]))
	for s in SIDES:
		var tilt := level + Vector3(tg.split if s == "L" else -tg.split, 0, 0)
		for on: String in ["engine_", "booster_", "pod_"]:
			if _part.has(on + s):
				var body := "pelvis" if on == "pod_" else "chest"
				# Hip pods steer the other way to the boosters by the neck: B turns itself like a tug.
				var give: Vector3 = tg.thruster[s]
				if on == "pod_":
					give = Vector3(give.x, -give.y * 0.6, give.z)
				_now[on + s] = _thruster(tilt, give, _now[body] * (_rest[on + s] - _rest[body]))
	# The pilot keeps their eyes level and looks into the turn.
	var look := Basis.from_euler(Vector3(-0.12 - tg.pitch * 0.15, -tg.twist - float(st["steer"]) * float(body_set["pilot_look"]), 0))
	_now["pilot_head"] = Transform3D(look, chest * (_rest["pilot_head"] - _rest["chest"]))
	for s in SIDES:
		var sx := 1.0 if s == "R" else -1.0
		var thigh_k := "thigh_" + s
		var shin_k := "shin_" + s
		var skate_k := "skate_" + s
		var forearm_k := "forearm_" + s
		var claw_k := "claw_" + s
		var pilot_foot_k := "pilot_foot_" + s
		var pilot_hand_k := "pilot_hand_" + s
		# Airbrakes ride on the engine if there is one, otherwise on the shoulders.
		if _part.has("fin_" + s):
			var on := "engine" if _part.has("engine") else ("engine_" + s if _part.has("engine_" + s) else "chest")
			var ax: Vector3 = cfg["fin_axis"]
			var fin := Basis(Vector3(ax.x * sx, ax.y, ax.z).normalized(), sx * tg.fins * 0.95)
			_now["fin_" + s] = _now[on] * Transform3D(fin, _rest["fin_" + s] - _rest[on])

		# Machine leg. Knee forward and a little out.
		_limb([thigh_k, shin_k, skate_k], hip_now(s), tg.foot[s], Vector3(sx * knee.x, knee.y, knee.z))
		if tg.planted[s] > 0.5:
			debug["foot_miss"] = maxf(debug["foot_miss"], _now[skate_k].origin.distance_to(tg.foot[s]))
		var n: Vector3 = _ground_n[s]
		var flat := Basis(Quaternion(Vector3.UP, n)).orthonormalized()
		var loose := Basis.from_euler(Vector3(-float(tg.toe[s]), 0, sx * float(tg.sole[s])))
		var skate_b := loose.slerp(flat, clampf(tg.planted[s], 0.0, 1.0)).orthonormalized()
		_now[skate_k] = Transform3D(skate_b, _now[skate_k].origin)

		# Machine arm. Elbow back and out.
		_limb(["upperarm_" + s, forearm_k, claw_k], shoulder_now(s), tg.hand[s], chest.basis * Vector3(elbow.x * sx, elbow.y, elbow.z))
		var w: Vector3 = tg.wrist[s]                       # the claw trails the arm
		_now[claw_k] = Transform3D((_now[forearm_k].basis * Basis.from_euler(Vector3(w.y - w.z, w.x, 0))).orthonormalized(), _now[claw_k].origin)

		# Shock between thigh and skate: two halves that aim at each other, coil stretched.
		var top := _on(thigh_k, "shock_top_" + s)
		var bot := _on(skate_k, "shock_bottom_" + s)
		var r: Vector3 = _rest["shock_bottom_" + s] - _rest["shock_top_" + s]
		var shock_basis := LimbIK.stretch(r, bot - top, false)
		_now["shock_body_" + s] = Transform3D(shock_basis, top)
		_now["shock_rod_" + s] = Transform3D(shock_basis, bot)
		if _part.has("shock_coil_" + s):
			_now["shock_coil_" + s] = Transform3D(LimbIK.stretch(r, bot - top, true), top)
		var ratio := top.distance_to(bot) / r.length()
		debug["shock_min"] = minf(debug["shock_min"], ratio)
		debug["shock_max"] = maxf(debug["shock_max"], ratio)

		# Pilot leg: foot stands in the stirrup. The stirrup rides on the shin, and slides
		# toward the pilot on its strut when the machine's longer leg out-reaches theirs.
		var mount := _on(shin_k, "strut_at_" + s)
		var stir := _on(shin_k, "stirrup_at_" + s)
		var sole := pelvis.basis.slerp(_now[skate_k].basis, 0.6 if tg.planted[s] > 0.5 else 0.3).orthonormalized()
		var foot_up := sole * (_rest[pilot_foot_k] - _rest["stirrup_" + s])
		var phip := pelvis * (_rest["pilot_thigh_" + s] - _rest["pelvis"])
		var pleg := _pilot_leg
		var ankle := phip + (stir + foot_up - phip).limit_length(pleg * 0.985)
		stir = ankle - foot_up
		_now["stirrup_" + s] = Transform3D(sole, stir)
		_now["strut_" + s] = Transform3D(LimbIK.stretch(_rest["stirrup_at_" + s] - _rest["strut_at_" + s], stir - mount, true), mount)
		debug["strut_max"] = maxf(debug["strut_max"], stir.distance_to(mount))
		_limb(["pilot_thigh_" + s, "pilot_shin_" + s, pilot_foot_k], phip, ankle, pelvis.basis * Vector3(sx * pilot_knee.x, pilot_knee.y, pilot_knee.z))
		debug["pilot_foot_miss"] = maxf(debug["pilot_foot_miss"], _now[pilot_foot_k].origin.distance_to(ankle))
		_now[pilot_foot_k] = Transform3D(sole, _now[pilot_foot_k].origin)

		# Pilot arm: the grip moves about half as far as the machine's arm, like a power
		# assist, so the pilot can always hold on however far the machine reaches.
		var lever := _on(forearm_k, "lever_at_" + s)
		var rest_lever: Vector3 = _rest["lever_at_" + s]
		var pull := chest_inverse * lever - (rest_lever - _rest["chest"])
		var grip: Vector3 = _rest[pilot_hand_k] - _rest["chest"] + pull * float(body_set["pilot_grip"])
		grip.x = sx * maxf(sx * grip.x, 0.34)
		var psh := chest * (_rest["pilot_upperarm_" + s] - _rest["chest"])
		grip = psh + (chest * grip - psh).limit_length(_pilot_arm * 0.96)
		_limb(["pilot_upperarm_" + s, "pilot_forearm_" + s, pilot_hand_k], psh, grip, chest.basis * Vector3(sx * pilot_elbow.x, pilot_elbow.y, pilot_elbow.z))
		debug["pilot_hand_miss"] = maxf(debug["pilot_hand_miss"], _now[pilot_hand_k].origin.distance_to(grip))
		_now[pilot_hand_k] = Transform3D(_now["pilot_forearm_" + s].basis, _now[pilot_hand_k].origin)
		var hold := _now[pilot_hand_k].origin
		_now["link_" + s] = Transform3D(LimbIK.stretch(rest_lever - _rest[pilot_hand_k], lever - hold, true), hold)

	if apply:
		_apply_pose(_now, tg.yaw)


func _thruster(level: Vector3, give: Vector3, at: Vector3) -> Transform3D:
	var b := Basis.from_euler(level + Vector3(give.x, give.y, 0))
	return Transform3D(b, at + b.z * give.z)


## parts = [upper, lower, end]. What never changes about a limb is worked out once.
func _limb(parts: Array, root: Vector3, target: Vector3, pole: Vector3) -> void:
	var key: String = parts[0]
	if not _seg.has(key):
		var r0: Vector3 = _rest[key]
		var r1: Vector3 = _rest[parts[1]]
		var r2: Vector3 = _rest[parts[2]]
		var rest_axis := LimbIK.hinge(r0, r2, r1 - r0)
		_seg[key] = [r0.distance_to(r1), r1.distance_to(r2),
			LimbIK._frame(r1 - r0, rest_axis).transposed(), LimbIK._frame(r2 - r1, rest_axis).transposed()]
	var g: Array = _seg[key]
	if _cache_enabled:
		var pose: LimbIK.Pose = _limb_cache.get(key)
		if pose == null:
			pose = LimbIK.Pose.new()
			_limb_cache[key] = pose
		# Relative targets make chassis translation free. The tiny deadband bounds
		# final socket error; the existing stance springs interpolate pose goals.
		var offset := target - root
		if not _exact_limbs and pose.matches(offset, pole):
			ik_cache_hits += 1
		else:
			pose.update(offset, pole, g[0], g[1], g[2], g[3])
			ik_solves += 1
		_now[key] = Transform3D(pose.upper, root)
		_now[parts[1]] = Transform3D(pose.lower, root + pose.joint)
		_now[parts[2]] = Transform3D(Basis.IDENTITY, root + pose.end)
		return
	ik_solves += 1
	var res := LimbIK.solve(root, target, pole, g[0], g[1])
	var axis := LimbIK.hinge(root, res[1], pole)
	_now[key] = Transform3D(LimbIK._frame(res[0] - root, axis) * (g[2] as Basis), root)
	_now[parts[1]] = Transform3D(LimbIK._frame(res[1] - res[0], axis) * (g[3] as Basis), res[0])
	_now[parts[2]] = Transform3D(Basis.IDENTITY, res[1])


## A socket's position now, given the part it is bolted to.
func _on(part: String, socket: String) -> Vector3:
	return _now[part] * (_rest[socket] - _rest[part])


# ------------------------------------------------------------------ springs
## Chase a value with a spring. hz = how quick, damp below 1 = overshoots a little.
func _chase(key: String, goal: Variant, hz: float, damp: float, dt: float) -> Variant:
	return _spring(key, goal, hz * float(cfg["pace"]), damp * float(cfg["damp"]), dt)


## The same spring without the machine's pace and damp: hz and damp are exactly what you type.
func _spring(key: String, goal: Variant, hz: float, damp: float, dt: float) -> Variant:
	if not _spr.has(key):
		_spr[key] = [goal, goal * 0.0]
	var s: Array = _spr[key]
	# Past this a 60 Hz spring blows up, and sliders can multiply their way there.
	var w := minf(TAU * hz, 1.8 * (sqrt(damp * damp + 1.0) - damp) / dt)
	s[1] += ((goal - s[0]) * w * w - s[1] * 2.0 * damp * w) * dt
	s[0] += s[1] * dt
	return s[0]


func _kick(key: String, velocity: Vector3) -> void:
	if _spr.has(key):
		_spr[key][1] += velocity


# ------------------------------------------------------------------ flames and sparks
func _effects(st: Dictionary) -> void:
	var dt := get_physics_process_delta_time()
	var jet: bool = st["jet"]
	var boost: bool = st["boost"]
	var push := clampf(float(st["throttle"]), 0.0, 1.0)
	var color := mat_glow.albedo_color
	mat_glow.emission_energy_multiplier = 3.0 + push * 3.0 + (3.0 if boost else 0.0) + (4.0 if jet else 0.0)
	if boost:
		if not _was_boost:
			_ignite = 1.0
		_ignite = maxf(0.0, _ignite - dt * 4.0)
		_thrust = lerpf(_thrust, 1.0, 1.0 - exp(-14.0 * dt))
	else:
		# A held input is not combustion. No paid thrust = no overboost flame.
		_ignite = 0.0
		_thrust = 0.0
	var paying := boost and mech is RacerMech and SpeedSense.burning(mech)
	_burn = move_toward(_burn, 1.0, dt * 8.0) if paying else 0.0
	_burn_clock = fposmod(_burn_clock + dt, 100.0) if paying else 0.0

	# Flames. Each machine has its own: C a needle, A a matched pair, B square and sooty.
	var length: float = (0.5 + push * 1.3) + float(cfg["flame_boost"]) * _thrust + (1.4 if jet else 0.0) + _ignite * 1.6
	var local_v := global_basis.orthonormalized().inverse() * (st["v"] as Vector3)
	var drag := Vector2(-local_v.x, -local_v.y).limit_length(40.0) * 0.022
	var drive := maxf(_thrust, 0.6 if jet else 0.0)
	var ragged := _burn * Game.fx_settings.number("burn_flame")
	if ragged > 0.0:
		# Clean energy burns in a long ringed cone. Armor burns short, wide, uneven and orange.
		var t := _burn_clock + _own * 7.0
		length *= lerpf(1.0, 0.72 + 0.16 * sin(t * 47.0) * sin(t * 31.0 + 1.3), ragged)
		drive *= 1.0 - 0.9 * ragged
		color = color.lerp(EMBER, 0.85 * ragged)
	for f in _main_flames:
		var size := float(f.get_meta("size"))
		f.visible = push > 0.05 or boost or jet
		_set_flame(f, color, length * size, float(f.get_meta("radius")) * (0.85 + 0.2 * _thrust + 0.5 * _ignite + 0.15 * ragged), drive, drag * length * 0.35, cfg["flame_square"])
	for f in _heel_flames:
		var l := (0.2 + push * 0.5 + _thrust * 0.7) if st["grounded"] else (1.7 if jet else 0.0)
		f.visible = l > 0.05
		_set_flame(f, color, l, float(f.get_meta("radius")), 0.0, Vector2.ZERO, cfg["flame_square"])

	if not ghost and not still and mech != null and is_inside_tree():
		_ground_effects(st, dt, color)
	_was_boost = boost
	_was_jet = jet


func _set_flame(f: MeshInstance3D, color: Color, reach: float, fat: float, drive: float, bend: Vector2, square: float) -> void:
	f.set_instance_shader_parameter("tint", Color(color, 1.0))
	f.set_instance_shader_parameter("reach", reach)
	f.set_instance_shader_parameter("fat", fat)
	f.set_instance_shader_parameter("drive", drive)
	f.set_instance_shader_parameter("bend", bend)
	f.set_instance_shader_parameter("square", square)


## Dust, sparks and tracks from the skates. What comes up depends on what is underneath.
func _ground_effects(st: Dictionary, _dt: float, color: Color) -> void:
	var fx := MachineFx.of(self)
	var v: Vector3 = st["v"]
	var speed: float = st["speed"]
	var up := global_basis.y.normalized()
	if _ignite >= 1.0 and not _main_flames.is_empty():
		for f in _main_flames:
			fx.blast(f.global_position, f.global_basis.z.normalized(), color, float(f.get_meta("radius")) * 3.0, v * 0.75)
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(global_position) > MachineFx.DUST_RANGE:
		_foot_at.clear()
		return

	# B burns dirty.
	var soot: float = cfg["soot"]
	if soot > 0.0 and _thrust > 0.4 and Engine.get_physics_frames() % 6 == 0:
		var f: MeshInstance3D = _main_flames.pick_random()
		fx.some_puff(f.global_position + f.global_basis.z.normalized() * 4.0, v * 0.35 + up * 4.0, 0.75 * soot, 0.45, Color(0.42, 0.39, 0.4), MachineFx.SOOT)

	# Burning armor: hot metal and dark smoke out of the nozzles, whatever the machine.
	var ragged := _burn * Game.fx_settings.number("burn_flame")
	if ragged > 0.3 and not _main_flames.is_empty() and Engine.get_physics_frames() % 4 == 0:
		var f: MeshInstance3D = _main_flames[(Engine.get_physics_frames() >> 2) % _main_flames.size()]
		var back := f.global_basis.z.normalized()
		fx.sparks(f.global_position + back * 0.6, (back + up * 0.15).normalized(), roundi(4.0 * ragged), 16.0, 0.3, global_position.y, 0.05)
		if Engine.get_physics_frames() % 12 == 0:
			fx.some_puff(f.global_position + back * 3.0, v * 0.35 + up * 3.0, 0.6, 0.4, Color(0.3, 0.27, 0.27), MachineFx.SOOT)

	# Jets blow the ground about when there is some just below.
	if st["jet"] and Engine.get_physics_frames() % 2 == 0:
		var hit := _ray(Vector3(0, 0.5, 0), Vector3(0, -9.0, 0))
		if not hit.is_empty() and fx.surface(hit["collider"]) != "steel":
			var close := 1.0 - clampf(global_position.distance_to(hit["position"]) / 9.0, 0.0, 1.0)
			var out := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			fx.some_puff((hit["position"] as Vector3) + out + up * 0.4, out * 14.0 + v * 0.5, 0.8 + close, 0.5, fx.dust_for(fx.surface(hit["collider"])), MachineFx.BURST)

	if not st["grounded"]:
		_foot_at.clear()
		return
	var fast := smoothstep(14.0, 85.0, speed)
	var sliding := clampf(absf(float(st["slip"])) * 1.6, 0.0, 1.0) if speed > 12.0 else 0.0
	if st["name"] == "drift":
		sliding = maxf(sliding, 0.6)
	var braking := 1.0 if st["name"] == "brake" and speed > 12.0 else 0.0
	var extra := Game.fx_settings.number("dust_slide")
	var rival := bool(mech.get("is_rival"))
	var share := fx.amount(MachineFx.DUST) * (Game.fx_settings.number("dust_rivals") if rival else 1.0)
	var work := clampf(fast * 0.45 + (sliding * 0.7 + braking * 0.6) * extra + _thrust * 0.25, 0.0, 1.5) * float(cfg["dust"])
	var side := up.cross(-global_basis.z.normalized()).normalized()        # left
	for s in SIDES:
		if targets.planted[s] < 0.7:
			_foot_at.erase(s)
			continue
		var skate := _part["skate_" + s]
		var at := skate.global_transform * Vector3(0, -_ankle_h, 0.35)
		if not _foot_at.has(s):
			_foot_at[s] = [at, at]
			continue
		# The model is drawn up to a tick behind the physics, so work one step back.
		var a: Vector3 = _foot_at[s][0]
		var b: Vector3 = _foot_at[s][1]
		_foot_at[s] = [b, at]
		var step := a.distance_to(b)
		if step > 12.0:
			continue
		var out := side * (1.0 if s == "L" else -1.0)
		var kind: String = _under[s]
		if kind == "steel":
			# Skates on plate: a steady hiss of sparks.
			if speed > 10.0 and randf() < 0.6 + work:
				fx.sparks(b + up * 0.08, (-v.normalized() * 0.2 + v.normalized() * 0.55 + out * 0.25 + up * 0.2).normalized(), 1 + int(work * 4.0), speed * 0.6, 0.2, b.y, 0.05)
			continue
		if kind == "none":
			continue
		if speed > 8.0:
			fx.track(a, b, up, 0.34 + sliding * 0.5 + braking * 0.2, 0.35 + sliding * 0.6 + braking * 0.5)
		# Dust by distance travelled, so the trail is even at any speed.
		_dust_due[s] += step * (0.25 + work) / 1.15 * fast * share
		var n := mini(int(_dust_due[s]), 8)
		_dust_due[s] -= n
		_dust_due[s] = minf(_dust_due[s], 1.0)
		for i in n:
			var p := a.lerp(b, (i + randf()) / n)
			var throw := v * lerpf(0.42, 0.7, braking) + out * randf_range(1.5, 5.0) * (1.0 + sliding) + up * randf_range(1.0, 3.0)
			if sliding > 0.2:
				throw += side * signf(side.dot(v)) * 7.0 * sliding           # fans to the outside of the slide
			fx.puff(p + up * 0.3, throw, lerpf(0.6, 1.6, clampf(work, 0.0, 1.0)), lerpf(0.38, 0.75, clampf(work, 0.0, 1.0)), fx.dust_for(kind), MachineFx.DUST, rival)
