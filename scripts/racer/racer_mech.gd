class_name RacerMech
extends CharacterBody3D
## The skating mech (P1). Armored Core ground boost, as a racer:
##   R2 throttle (analog), left stick steer.
##   Grip: your velocity can only turn so fast (grip / speed). Steer harder than that
##   and you SLIDE, which scrubs speed. Light frames slide sooner.
##   L2: brake (and trail-brake into turns). To DRIFT, steer hard first and then press
##   L2: the body swings faster than you travel; release restores normal grip.
##   Drifting never grants a speed or direction impulse.
##   ✕: tap to hop; hold in the air for JUMP JETS, from the booster tank. Both energy and armor recharge slowly after an impact-free delay.
##   □: hold for sustained forward thrust.
##   L1/R1: paid lateral thrust, independent of steer.
##   Walls: brush one and you SCRAPE (speed lost); hit one too square and you CRASH:
##   keep only a fraction of your speed. Active recovery retains control; forced
##   recovery is a laboratory comparator.
##   Land too hard and it costs speed (cushion it with the jets).
##   △ hold: back on the track at the last checkpoint.

signal crashed
signal fell
signal destroyed

var tuning: FrameStats
var model: RacerModel
var rig: RacerCamera
var course: Course

# Opt-in through explicit authored rail registration. Empty on every existing race.
var grind_rails: Array[GrindRail] = []
var grind_rail: GrindRail
var grind_station := 0.0
var grind_direction := 1.0
var grind_cooldown := 0.0
var _last_grind_rail: GrindRail
var grind_mounts := 0
var grind_exit := ""
var grind_entry_speed := 0.0
var grind_exit_speed := 0.0
var grind_distance := 0.0
var _grind_spark_time := 0.0

# Active recovery is the default; forced recovery remains a lab comparator.
var active_recovery := true
var air_alignment_rate := 0.35 # radians/sec of automatic horizontal redirection

# Inputs (this frame).
var throttle_in := 0.0
var steer_in := 0.0
var brake_in := 0.0
var brake_pressed := false     # L2 went down this frame
var _brake_prev := 0.0
var jump_held := false
var jump_pressed := false
var boost_held := false
const boost_mode := "sustained"
var boosting := false
var _forward_boost_applied := false # actual delivered forward impulse, not merely the input
var side_in := 0.0
# Quantized racer-relative direction (stick Y down = reverse).
var vector_in := Vector2.ZERO
const VECTOR_DEADZONE := 0.35
var hybrid_kick_remaining := 0.0
var hybrid_kick_duration := 0.0
var hybrid_kick_peak := 0.0
var hybrid_kick_direction := Vector3.ZERO
var hybrid_sustain_direction := Vector3.ZERO
var hybrid_sustain_spent := 0.0
var _hybrid_held := false
var _hybrid_neutral_time := INF
var side_cd := 0.0
var side_remaining := 0.0
var side_direction := Vector3.ZERO
var side_accel := 0.0
var side_count := 0
var side_spent := 0.0
var yaw_requested := 0.0
var yaw_applied := 0.0
var grip_yaw_limit := 0.0
var slide_speed_lost := 0.0
var reset_held_t := 0.0
## A bot (tests) drives instead of the pad: an object with drive(mech) -> Dictionary.
var bot: Object = null
var locked := false        # countdown: no throttle yet
var is_rival := false
var pack_contact := false
var contact_hits := 0
var disruption_remaining := 0.0
var disruption_duration := 0.0
var disruption_floor := 1.0
var melee_cd := 0.0
var reflex_hits := 0
var _reflex_peers: Array[RacerMech] = []
var ranged_cd := 0.0
var ranged_presses := 0
var ranged_shots := 0
var ranged_hits := 0
var ranged_spent := 0.0
var ranged_ready_seconds := 0.0
var ranged_ready_windows := 0
var ranged_lock_acquisitions := 0
var ranged_lateral_delta_v := 0.0
var ranged_preview_target: RacerMech
var _ranged_was_ready := false
var _ai_aim_time := 0.0
var _ai_aim_peer: RacerMech
var shot_generation := 0
var melee_pressed := false
var melee_target: RacerMech
var melee_attempts := 0
var melee_presses := 0
var blade_attempts := 0
var blade_hits := 0
var blade_opportunities := 0
var blade_ready := false
# Preview uses the same selection logic as the attack, without committing.
var attack_preview_target: RacerMech
var attack_preview_move := ""
var attack_ready_windows := 0
var attack_ready_seconds := 0.0
var _attack_was_ready := false
var melee_hits := 0
var melee_spent := 0.0
var melee_event := ""
var melee_event_t := 0.0
var shunt_contacts := 0
var last_contact_closing := 0.0
var last_contact_delta_v := Vector3.ZERO
var _shunt_contact_direction := Vector3.ZERO
var _shunt_contact_tick := -1
var _contact_ticks := {} # other racer instance id -> last contact physics frame

# State.
var heading := Vector3.FORWARD
var grounded := false
var floor_n := Vector3.UP
var ride_rise := 0.0       # climb rate (m/s) of the slope being ridden; a takeoff keeps it
var ride_n := Vector3.UP   # that slope's normal
# Road hold (Game.road_mode "hold"): the body's own vertical motion against the road's.
var body_rise := 0.0       # the body's climb rate (m/s)
var road_gap := 0.0        # how far the road has dropped away beneath it (m)
var road_load := 1.0       # push on the road: 1 = level road, 0 = floating
var fuel := 0.0
# All resource quantities use the existing seconds-of-jet capacity.
# Armor and energy have separate reserves.
const resource_mode := "separate"
var pursuit_armor_lock := false
var armor_charge := 0.0
var armor_overboost := false
# A paid directional propulsion session stays committed until neutral input.
var propulsion_committed := false
var _opening_charge_pending := false
var propulsion_active_tick := false
var armor_boost_spent := 0.0
var deaths := 0
var race_recovering := false
var race_recovery_remaining := 0.0
var _recovery_layer := 0
var _recovery_mask := 0
var _destroyed := false
var _propulsion_release_required := false
var _side_held := false
var boost_spent := 0.0
var impact_spent := 0.0
var fuel_regained := 0.0
var armor_regained := 0.0
var resource_event := ""
var resource_event_t := 0.0
var boost_event := ""
var boost_event_t := 0.0
var impact_recharge_delay := 0.0
var jetting := false
var hold_t := 0.0
var hopped := false        # this airtime began with a ✕ hop
var drifting := false
var drift_t := 0.0 # duration for the drift audio envelope, not a reward
var drift_release_t := 0.0
var spin_t := 0.0
var air_t := 0.0
var slip := 0.0            # angle between where you face and where you go (rad)
var lean := 0.0
var progress_s := 0.0      # along the course (s), tracked with a hint
var wrong_way := false
var _scrape_msg_t := 0.0
var _on_wall := false
var pursuit_catchup := false
var brace_window := 0.0
var brace_cooldown := 0.0
var obstruction := preload("res://scripts/race/obstruction_response.gd").new()
var _land_vy := 0.0
var slope_speed_gained := 0.0 # cumulative positive delta-v from ground gravity (m/s)
var slope_speed_lost := 0.0
var landing_speed_retained := 0.0 # cumulative extra tangent speed over legacy collision result
var top_air := 0.0         # highest point above the road this airtime (tests)

# Counters (HUD, tests).
var crashes := 0
var scrapes := 0
var hard_landings := 0
var falls := 0
var max_height := 0.0


func _ready() -> void:
	if not is_rival:
		add_to_group("player")
	add_to_group("race_mech")
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.LAYER_WORLD | (Game.LAYER_PLAYER if pack_contact else 0)
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = FLOOR_SNAP
	floor_constant_speed = true
	floor_block_on_wall = false   # slide along walls (scrape), never stop dead in the corner
	# Godot wipes all horizontal speed when a grounded body "slides on a ceiling", and a seam
	# in a road mesh can report itself as one. That stopped mechs dead on open road.
	slide_on_ceiling = false
	max_slides = 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.3
	cap.height = 4.2
	cs.shape = cap
	cs.position = Vector3(0, 2.2, 0)
	add_child(cs)
	if tuning == null:
		tuning = TuningStore.runtime_preset(Game.frame_id)
	model = RacerModel.new()
	model.mech = self
	model.setup(tuning.frame_id)
	add_child(model)
	model.top_level = true
	model.moves.struck.connect(_on_melee_struck)
	if not is_rival:
		rig = RacerCamera.new()
		rig.player = self
		add_child(rig)
		var lines := SpeedLines.new()
		lines.player = self
		add_child(lines)
		var edge := OverboostEdge.new()
		edge.player = self
		add_child(edge)
		var marker := preload("res://scripts/ui/attack_target_marker.gd").new()
		marker.player = self
		add_child(marker)
	_refill_resources()


func _refill_resources() -> void:
	fuel = tuning.fuel_max
	armor_charge = tuning.armor_max
	armor_overboost = false
	propulsion_committed = false
	_opening_charge_pending = false
	propulsion_active_tick = false
	_destroyed = false
	_propulsion_release_required = false
	resource_event = ""
	resource_event_t = 0.0
	boost_event = ""
	boost_event_t = 0.0
	impact_recharge_delay = 0.0


func protection_charge() -> float:
	return armor_charge


## Return the fraction of the requested impact cost actually absorbed.
## The protection cannot restore velocity normal to a wall.
func _pay_impact(amount: float) -> float:
	if amount <= 0.0 or not is_alive():
		return 0.0
	impact_recharge_delay = tuning.resource_recharge_delay
	var paid := minf(protection_charge(), amount)
	armor_charge = maxf(0.0, armor_charge - paid)
	impact_spent += paid
	if paid > 0.0:
		resource_event = "IMPACT / ARMOR"
		resource_event_t = 0.8
	return paid / amount


## Standard energy-only debit for jump jets and melee.
func _pay_boost(amount: float, label: String) -> float:
	if amount <= 0.0 or not is_alive():
		return 0.0
	var paid := minf(fuel, amount)
	fuel -= paid
	boost_spent += paid
	if paid > 0.0:
		boost_event = label
		boost_event_t = 0.8
	return paid


## Directional propulsion consumes energy first, then armor at 1:1.
## Prepaid impulses must be affordable in full; sustained burns may pay partially.
func propulsion_threshold() -> float:
	return tuning.hybrid_ignition_cost if Game.boost_input_mode == "hybrid" else tuning.side_cost


func can_begin_propulsion() -> bool:
	return is_alive() and (not Game.armor_active_only or fuel >= propulsion_threshold())


func _propulsion_available() -> float:
	if not is_alive() or (Game.armor_active_only and not propulsion_committed and not can_begin_propulsion()):
		return 0.0
	return fuel + armor_charge


## Only initial grid/lab entry, never ordinary checkpoint or death recovery.
func prepare_opening_charge() -> void:
	if Game.start_energy_empty:
		fuel = 0.0
		_opening_charge_pending = true
		propulsion_committed = false


func _pay_propulsion(amount: float, label: String) -> float:
	if amount <= 0.0 or _propulsion_available() <= 0.0:
		return 0.0
	var energy_paid := _pay_boost(amount, label)
	var armor_paid := minf(armor_charge, maxf(0.0, amount - energy_paid))
	if armor_paid > 0.0:
		fuel = 0.0
		armor_charge = maxf(0.0, armor_charge - armor_paid)
		armor_overboost = true
		armor_boost_spent += armor_paid
		boost_spent += armor_paid
		boost_event = label
		boost_event_t = 0.8
	var total := energy_paid + armor_paid
	if total > 0.0:
		propulsion_committed = true
		propulsion_active_tick = true
	return total


func _boost_requested() -> bool:
	return boost_held or not vector_in.is_zero_approx() or absf(side_in) > 0.5 or _side_held


## Dispatch death at a safe physics boundary, not inside a collision callback.
## The same signal covers wall, racer, melee and boost depletion.
func _finish_destruction() -> void:
	if _destroyed or armor_charge > 0.0:
		return
	if grinding():
		_leave_grind("destroyed")
	_destroyed = true
	deaths += 1
	# Reuse the existing impact burst; no custom explosion animation/audio yet.
	MachineFx.of(self).crash(global_position + Vector3.UP * 2.0, Vector3.UP, velocity, false, model.mat_shell.albedo_color, global_position.y)
	velocity = Vector3.ZERO
	boosting = false
	jetting = false
	armor_overboost = false
	_cancel_side()
	_cancel_hybrid()
	_cancel_melee()
	destroyed.emit()
	# After respawn, require a fresh propulsion input instead of immediately
	# restarting a held boost with the replacement frame's full reserves.
	_propulsion_release_required = true


## Race-only dead interval. Lab resets stay instant. The race clock runs,
## propulsion cannot be used, and the wreck is no longer a collidable blocker.
func begin_race_recovery(seconds: float) -> void:
	race_recovering=true
	race_recovery_remaining=maxf(0.0,seconds)
	_recovery_layer=collision_layer
	_recovery_mask=collision_mask
	collision_layer=0
	collision_mask=0
	locked=true
	throttle_in=0.0
	brake_in=0.0
	steer_in=0.0
	boost_held=false
	vector_in=Vector2.ZERO
	side_in=0.0
	jump_held=false
	jump_pressed=false
	grounded=false
	model.visible=false
	set_physics_process(false)


func tick_race_recovery(dt: float) -> bool:
	race_recovery_remaining=maxf(0.0,race_recovery_remaining-dt)
	return race_recovery_remaining<=0.0


func end_race_recovery() -> void:
	if not race_recovering: return
	race_recovering=false
	race_recovery_remaining=0.0
	collision_layer=_recovery_layer
	collision_mask=_recovery_mask
	model.visible=true
	locked=false


func _recharge_resources(dt: float) -> void:
	if not is_alive():
		return
	var wants_boost := _boost_requested()
	if not wants_boost:
		armor_overboost = false
		propulsion_committed = false
	if _opening_charge_pending:
		if locked:
			return # countdown never precharges an empty grid
		_opening_charge_pending = false
	impact_recharge_delay = maxf(0.0, impact_recharge_delay - dt)
	if impact_recharge_delay > 0.0:
		return
	# No trickle-fed thrust: once empty, hold at zero until propulsion is released.
	# Armor-backed boosting spends armor only, even if thrust is temporarily capped.
	# A denied, uncommitted request must be able to recharge even when held.
	var empty_held := fuel <= 0.0 and (wants_boost or jump_held)
	var denied := Game.armor_active_only and not propulsion_committed and not can_begin_propulsion()
	if not armor_overboost and (not empty_held or denied):
		var active := (wants_boost and propulsion_committed) or propulsion_active_tick
		var rate_scale := Game.boost_recharge_scale if active else 1.0
		var amount := minf(tuning.energy_recharge_rate, 0.9) * dt * rate_scale
		var before := fuel
		fuel = minf(tuning.fuel_max, fuel + amount)
		fuel_regained += fuel - before
	if not armor_overboost and not pursuit_armor_lock:
		var before := armor_charge
		armor_charge = minf(tuning.armor_max, armor_charge + minf(tuning.armor_recharge_rate, 0.9) * dt)
		armor_regained += armor_charge - before


## Called by the tuning panel when a value changes.
func _recalc() -> void:
	fuel = minf(fuel, tuning.fuel_max)
	armor_charge = minf(armor_charge, tuning.armor_max)


func speed() -> float:
	return velocity.length()


func kmh() -> float:
	return velocity.length() * 3.6


func take_pursuit_fire(fraction: float, explosive: bool) -> void:
	if not is_alive() or race_recovering or fraction <= 0.0: return
	_pay_impact(tuning.armor_max*fraction)
	if rig: rig.add_shake(0.33 if explosive else 0.045)
	_finish_destruction()

## Pushed bodily by something far heavier. Never fatal by itself.
func take_shove(push: Vector3, fraction: float) -> void:
	if not is_alive() or race_recovering: return
	_pay_impact(minf(tuning.armor_max*fraction,armor_charge*0.8))
	velocity += push
	if rig: rig.add_shake(0.3+fraction*2.5,push*0.5)

func take_ram(fraction: float, forward: Vector3) -> void:
	if not is_alive() or race_recovering: return
	_pay_impact(tuning.armor_max * fraction)
	_disrupt(6.0,tuning)
	velocity += forward*12.0
	if rig: rig.add_shake(0.6,forward*10.0)
	_finish_destruction()

## A scripted halt preserves gate credit, armor, fuel and cooldowns.
func stop_for_reveal(direction: Vector3) -> void:
	velocity = Vector3.ZERO
	heading = direction.slide(Vector3.UP).normalized()
	throttle_in = 0.0
	brake_in = 1.0
	steer_in = 0.0
	drifting = false
	boosting = false
	boost_held = false
	jetting = false
	vector_in = Vector2.ZERO
	propulsion_committed = false
	propulsion_active_tick = false
	armor_overboost = false
	_cancel_side()
	_cancel_hybrid()
	_hybrid_held = false
	_hybrid_neutral_time = INF
	obstruction.reset()


func place_at(xf: Transform3D, spd := 0.0, refill := true) -> void:
	obstruction.reset()
	brace_window = 0.0
	brace_cooldown = 0.0
	grind_rail = null
	_last_grind_rail = null
	grind_station = 0.0
	grind_cooldown = 0.0
	grind_mounts = 0
	grind_exit = ""
	grind_entry_speed = 0.0
	grind_exit_speed = 0.0
	grind_distance = 0.0
	_grind_spark_time = 0.0
	global_transform = Transform3D(Basis.IDENTITY, xf.origin)
	heading = -xf.basis.z
	heading = Vector3(heading.x, heading.y, heading.z).normalized()
	velocity = heading * spd
	ride_rise = 0.0
	ride_n = Vector3.UP
	_settle_on_road()
	spin_t = 0.0
	drifting = false
	jetting = false
	boosting = false
	propulsion_committed = false
	propulsion_active_tick = false
	armor_overboost = false
	_opening_charge_pending = false
	if refill:
		_refill_resources()
	_cancel_side()
	_cancel_hybrid()
	_hybrid_held = false
	_hybrid_neutral_time = INF
	_cancel_melee()
	melee_cd = 0.0
	ranged_cd = 0.0
	disruption_remaining = 0.0
	disruption_duration = 0.0
	disruption_floor = 1.0
	_shunt_contact_direction = Vector3.ZERO
	_shunt_contact_tick = -1
	side_cd = 0.0
	yaw_applied = 0.0
	yaw_requested = 0.0
	grip_yaw_limit = 0.0
	if course != null:
		progress_s = course.nearest_s(xf.origin)
	reset_physics_interpolation()
	if model != null:
		model._invalidate_pose_lod()
		model.reset_physics_interpolation()
	if rig != null:
		rig.reset_lab_camera()


# --- input -----------------------------------------------------------------------
func _read_input() -> void:
	var prev_jump := jump_held
	side_in = 0.0
	_side_held = false
	vector_in = Vector2.ZERO
	melee_pressed = false
	if bot != null:
		var d: Dictionary = bot.call("drive", self)
		throttle_in = float(d.get("throttle", 0.0))
		steer_in = float(d.get("steer", 0.0))
		brake_in = float(d.get("brake", 0.0))
		jump_held = bool(d.get("jump", false))
		boost_held = bool(d.get("boost", false))
		side_in = clampf(float(d.get("side", 0.0)), -1.0, 1.0)
		if Game.boost_input_mode == "hybrid":
			# Same eight sectors, ignition and sustain path as the human stick.
			vector_in = quantize_vector(d.get("vector", Vector2(side_in, 0.0) if absf(side_in)>0.5 else (Vector2.UP if boost_held else Vector2.ZERO)))
			boost_held = vector_in != Vector2.ZERO
			side_in = 0.0
		melee_pressed = bool(d.get("melee", false))
		jump_pressed = jump_held and not prev_jump
	elif Game.ui_open:
		throttle_in = 0.0
		steer_in = 0.0
		brake_in = 0.0
		jump_held = false
		jump_pressed = false
		boost_held = false
	else:
		throttle_in = Input.get_action_strength("throttle")
		steer_in = Input.get_axis("steer_left", "steer_right")
		brake_in = Input.get_action_strength("brake")
		jump_held = Input.is_action_pressed("jump")
		jump_pressed = Input.is_action_just_pressed("jump")
		melee_pressed = Input.is_action_just_pressed("fire" if Game.ranged_enabled and Game.boost_input_mode != "buttons" else "melee")
		if Game.boost_input_mode != "buttons":
			# R2 still works; pushing the left stick up also requests throttle.
			throttle_in = maxf(throttle_in, Input.get_action_strength("vector_throttle"))
			vector_in = quantize_vector(Input.get_vector("vector_left", "vector_right", "vector_forward", "vector_back", VECTOR_DEADZONE))
			boost_held = vector_in != Vector2.ZERO if Game.boost_input_mode == "hybrid" else vector_in == Vector2.UP
		else:
			boost_held = Input.is_action_pressed("quick_boost")
			side_in = float(Input.is_action_just_pressed("side_boost_right")) - float(Input.is_action_just_pressed("side_boost_left"))
			_side_held = Input.is_action_pressed("side_boost_left") or Input.is_action_pressed("side_boost_right")
		if Input.is_action_pressed("reset"):
			reset_held_t += get_physics_process_delta_time()
		else:
			reset_held_t = 0.0
	if _propulsion_release_required:
		if not _boost_requested() and not jump_held:
			_propulsion_release_required = false
		else:
			boost_held = false
			vector_in = Vector2.ZERO
			side_in = 0.0
			_side_held = false
			jump_pressed = false
			jump_held = false
	brake_pressed = brake_in > 0.5 and _brake_prev <= 0.5
	_brake_prev = brake_in
	if locked:
		melee_pressed = false
		_side_held = false
		side_in = 0.0
		vector_in = Vector2.ZERO
		throttle_in = 0.0
		boost_held = false
		jump_pressed = false
		jump_held = false


## Input.get_vector has already applied the radial deadzone. Snap the remaining
## direction to a 45-degree sector; magnitude does not multiply the thrust.
static func quantize_vector(stick: Vector2) -> Vector2:
	if stick.is_zero_approx():
		return Vector2.ZERO
	var octant := roundi(stick.angle() / (PI / 4.0))
	var direction := Vector2.RIGHT.rotated(octant * PI / 4.0)
	return Vector2(snappedf(direction.x, 0.01), snappedf(direction.y, 0.01)).normalized()


const FLOOR_SNAP := 1.6


# --- the loop --------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if not is_alive():
		_finish_destruction()
		return
	var profiling := Game.ai_profile
	var tick := Time.get_ticks_usec() if profiling else 0
	_read_input()
	brace_window = 0.18 if jump_pressed else maxf(0.0,brace_window-dt)
	brace_cooldown = maxf(0.0,brace_cooldown-dt)
	if pursuit_catchup and is_rival and not locked and not _propulsion_release_required and grounded and not grinding() and spin_t <= 0.0:
		if throttle_in > 0.9 and brake_in < 0.01 and absf(steer_in) < 0.15 and fuel > tuning.fuel_max * 0.35 and vector_in == Vector2.ZERO and not jump_held:
			boost_held = true
			if Game.boost_input_mode == "hybrid": vector_in = Vector2.UP
	if is_rival and bot != null and course is AuthoredCourse and course.uses_world_bounds() and not _propulsion_release_required:
		obstruction.assist(self,dt)
	grind_cooldown = maxf(0.0, grind_cooldown - dt)
	if grinding():
		if jump_pressed:
			_leave_grind("jump")
			velocity += floor_n * tuning.jump_speed
			hopped = true
			Sfx.race_audio.body(self, "jump")
		else:
			# Rail contact supplies lateral force, not free steering. Forward and
			# reverse propulsion still use the normal paid boost implementation.
			side_in = 0.0
			_side_held = false
			if vector_in.x != 0.0:
				vector_in = Vector2(0, signf(vector_in.y))
				boost_held = vector_in != Vector2.ZERO
	propulsion_active_tick = false
	if not _boost_requested() or locked or spin_t > 0.0:
		propulsion_committed = false
	if profiling:
		Game.race_profile.add("inputs",Time.get_ticks_usec()-tick)
		tick=Time.get_ticks_usec()
	melee_cd = maxf(0.0, melee_cd - dt)
	melee_event_t = maxf(0.0, melee_event_t - dt)
	disruption_remaining = maxf(0.0, disruption_remaining - dt)
	if model.moves.current == "" and is_instance_valid(melee_target):
		melee_target = null
		_melee_feedback("ATTACK CANCELLED")
	# Reflex contact is resolved immediately; the animation expresses the hit.
	# Manual blade and forward fire remain independent experiments.
	ranged_cd = maxf(0.0, ranged_cd - dt)
	if Game.contact_mode == "reflexive":
		_try_reflex_shove()
	if not is_rival:
		_refresh_attack_preview(dt)
	if Game.ranged_enabled and (not is_rival or Game.ai_ranged_enabled):
		_update_ranged_preview(dt)
	else:
		ranged_preview_target = null
		_ranged_was_ready = false
		_ai_aim_time = 0.0
		_ai_aim_peer = null
	if melee_pressed:
		if Game.ranged_enabled:
			ranged_presses += 1
			_try_ranged()
		else:
			melee_presses += 1
			_try_melee()
	side_cd = maxf(0.0, side_cd - dt)
	var hybrid := Game.boost_input_mode == "hybrid"
	if spin_t > 0.0 or locked:
		_cancel_side()
		_cancel_hybrid()
	elif hybrid:
		_hybrid_input(dt)
	elif absf(side_in) > 0.5:
		_start_side(signf(side_in))
	elif vector_in != Vector2.ZERO and vector_in != Vector2.UP:
		# Holding a sector repeats only when the existing cooldown and energy allow.
		_start_vector(vector_in)
	_scrape_msg_t = maxf(0.0, _scrape_msg_t - dt)
	resource_event_t = maxf(0.0, resource_event_t - dt)
	if resource_event_t <= 0.0:
		resource_event = ""
	boost_event_t = maxf(0.0, boost_event_t - dt)
	if boost_event_t <= 0.0:
		boost_event = ""
	if spin_t > 0.0:
		spin_t -= dt
		if spin_t <= 0.0 and course != null:
			heading = course.forward(progress_s)   # pointed back down the course
	# Snapping would drag a mech that has just taken off back to the road.
	floor_snap_length = FLOOR_SNAP if grounded or not _holding() else 0.0
	if grinding():
		_grind_drive(dt)
	elif grounded:
		_ground(dt)
	else:
		_air(dt)
	var was_boosting := boosting
	boosting = false
	_forward_boost_applied = false
	_shunt_contact_direction = hybrid_kick_direction if hybrid_kick_remaining > 0.0 else (side_direction if side_remaining > 0.0 else Vector3.ZERO)
	_shunt_contact_tick = Engine.get_physics_frames()
	if spin_t <= 0.0 and not locked:
		if hybrid:
			_apply_hybrid(dt)
		elif boost_held and (vector_in == Vector2.ZERO or side_remaining <= 0.0):
			_sustain_boost(dt, was_boosting)
	_apply_side(dt)
	if Game.boost_speed_mode == "resource" and grounded and spin_t <= 0.0:
		_apply_resource_overspeed_drag(dt)
	if not is_alive():
		_finish_destruction()
		return
	var pre_v := velocity
	if profiling:
		Game.race_profile.add("body",Time.get_ticks_usec()-tick)
		tick=Time.get_ticks_usec()
	var was_grinding := grinding()
	var old_position := global_position
	if was_grinding:
		_move_grind(dt)
	else:
		move_and_slide()
	if profiling:
		Game.race_profile.add("collision",Time.get_ticks_usec()-tick)
		tick=Time.get_ticks_usec()
	if not was_grinding:
		_after_move(pre_v, dt)
		if not grind_rails.is_empty() and not locked and not jump_pressed and spin_t <= 0.0 and is_alive():
			_try_grind(old_position)
	if not is_alive():
		_finish_destruction()
		return
	_recharge_resources(dt)
	if profiling:
		Game.race_profile.add("body",Time.get_ticks_usec()-tick)
		tick=Time.get_ticks_usec()
	_track(dt)
	if course!=null and is_alive():
		var mapped_out := (course as AuthoredCourse).out_of_bounds(old_position,global_position) if course is AuthoredCourse and course.uses_world_bounds() else global_position.y<course.kill_y(progress_s)
		if mapped_out:
			falls+=1
			fell.emit()
			return
	if profiling:
		Game.race_profile.add("tracking",Time.get_ticks_usec()-tick)
		tick=Time.get_ticks_usec()
	_orient_model(dt)
	if profiling: Game.race_profile.add("body",Time.get_ticks_usec()-tick)
	if reset_held_t > 0.6:
		reset_held_t = 0.0
		fell.emit()


func grinding() -> bool:
	return is_instance_valid(grind_rail)


func _try_grind(from: Vector3) -> void:
	var best := INF
	var chosen: GrindRail
	var contact := {}
	for rail in grind_rails:
		if not is_instance_valid(rail) or (rail == _last_grind_rail and grind_cooldown > 0.0):
			continue
		var hit := rail.capture(from, global_position, velocity)
		if not hit.is_empty() and float(hit.error) < best:
			var correction := rail.point_at(hit.station) - global_position
			# Bounded magnetic capture may not pass through a solid obstacle.
			if correction.length_squared() > 0.000001 and test_move(global_transform, correction):
				continue
			best = hit.error
			chosen = rail
			contact = hit
	if chosen == null:
		return
	grind_rail = chosen
	grind_station = contact.station
	grind_direction = contact.direction
	grind_entry_speed = speed()
	grind_mounts += 1
	grind_exit = ""
	heading = chosen.tangent_at(grind_station) * grind_direction
	# Retain incoming longitudinal momentum; no bonus and no fixed rail speed.
	velocity = heading * maxf(0.0, velocity.dot(heading))
	global_position = chosen.point_at(grind_station)
	floor_n = chosen.normal_at(grind_station)
	grounded = true
	jetting = false
	drifting = false
	hopped = false
	hold_t = 0.0
	air_t = 0.0
	_on_wall = false
	road_gap = 0.0
	road_load = 1.0
	floor_snap_length = 0.0
	if not is_rival:
		Game.style_event.emit("GRIND", 0.0)


func _grind_drive(dt: float) -> void:
	var t := tuning
	heading = grind_rail.tangent_at(grind_station) * grind_direction
	floor_n = grind_rail.normal_at(grind_station)
	floor_snap_length = 0.0
	var spd := maxf(0.0, velocity.dot(heading))
	if throttle_in > 0.01 and spd < t.top_speed:
		var accel := t.accel * maxf(0.0, 1.0 - pow(spd / t.top_speed, t.accel_falloff))
		spd += accel * throttle_in * dt
	if spd > t.top_speed and Game.boost_speed_mode != "resource":
		spd = move_toward(spd, t.top_speed, t.ground_overspeed_drag(heading * spd, floor_n) * dt)
	if throttle_in < 0.05:
		spd = move_toward(spd, 0.0, t.coast_drag * dt)
	if brake_in > 0.05:
		spd = move_toward(spd, 0.0, t.brake * brake_in * dt)
	var before := spd
	if not locked:
		spd = maxf(0.0, spd + t.slope_acceleration(floor_n).dot(heading) * dt)
	slope_speed_gained += maxf(0.0, spd - before)
	slope_speed_lost += maxf(0.0, before - spd)
	velocity = heading * spd
	yaw_requested = 0.0
	yaw_applied = 0.0
	grip_yaw_limit = 0.0
	slip = 0.0
	drifting = false
	jetting = false


func _leave_grind(reason: String) -> void:
	grind_exit_speed = speed()
	grind_exit = reason
	if grinding():
		_last_grind_rail = grind_rail
	grind_rail = null
	grind_cooldown = 0.28
	grounded = false
	floor_snap_length = 0.0
	road_gap = 0.0
	ride_rise = 0.0
	body_rise = 0.0
	air_t = 0.0
	top_air = 0.0
	hold_t = 0.0
	hopped = false


func _move_grind(dt: float) -> void:
	var rail := grind_rail
	var spd := maxf(0.0, velocity.dot(heading))
	var requested := grind_station + spd * dt * grind_direction
	var next := clampf(requested, 0.0, rail.length_m())
	var destination := rail.point_at(next)
	# Use the normal body collision shape for the constrained travel, never
	# teleport through props. A hit breaks attachment and uses ordinary impact.
	velocity = heading * spd
	var hit := move_and_collide(destination - global_position)
	if hit != null:
		_grind_collision(hit)
		return
	grind_distance += absf(next - grind_station)
	grind_station = next
	heading = rail.tangent_at(next) * grind_direction
	floor_n = rail.normal_at(next)
	velocity = heading * spd
	body_rise = velocity.y
	ride_rise = velocity.y
	_grind_spark_time -= dt
	if _grind_spark_time <= 0.0 and spd > 8.0:
		_grind_spark_time = 0.07
		MachineFx.of(self).sparks(global_position, -heading + Vector3.UP * 0.25, 3, 10.0, 0.5, global_position.y - 0.4)
	if (grind_direction > 0.0 and requested >= rail.length_m()) or (grind_direction < 0.0 and requested <= 0.0):
		_leave_grind("end")
		# Carry any remaining travel in this tick along the release tangent.
		var remainder := absf(requested - next)
		if remainder > 0.0:
			hit = move_and_collide(heading * remainder)
			if hit != null:
				_grind_collision(hit)


const BRACE_ARC := deg_to_rad(75.0)

## Keep the original rebound when it fits. Intersect the road cone with the
## frame's forward half-plane so drifting into a wall can't whip the camera around.
func _brace_release(kick: Vector3, outward: Vector3) -> Vector3:
	var forward := course.forward(progress_s).slide(Vector3.UP).normalized()
	var facing := heading.slide(Vector3.UP).normalized()
	if forward.is_zero_approx(): forward = facing
	var limit_left := BRACE_ARC
	var limit_right := -BRACE_ARC
	if facing.dot(forward) > 0.0:
		var yaw := forward.signed_angle_to(facing,Vector3.UP)
		limit_left = minf(limit_left,yaw + PI * 0.5)
		limit_right = maxf(limit_right,yaw - PI * 0.5)
	var angle := forward.signed_angle_to(kick,Vector3.UP)
	var release := forward.rotated(Vector3.UP,clampf(angle,limit_right,limit_left))
	if release.dot(outward) < 0.0:
		# Near a square hit the other side may be the only way out.
		var left := forward.rotated(Vector3.UP,limit_left)
		var right := forward.rotated(Vector3.UP,limit_right)
		release = left if left.dot(outward) > right.dot(outward) else right
		if release.dot(outward) < -0.00001:
			# A perpendicular wall blocks the entire cone. Pop up without
			# driving back into the face or choosing a random side.
			heading = forward
			return Vector3.ZERO
	heading = release
	return release * kick.length()


## Experimental defensive use of jump. The kick redirects existing momentum.
func _try_brace(incoming: Vector3, normal: Vector3) -> bool:
	if not course is AuthoredCourse or not course.data.wall_brace or is_rival: return false
	if locked or spin_t > 0.0 or brace_cooldown > 0.0 or (not jump_held and brace_window <= 0.0): return false
	var outward := Vector3(normal.x,0,normal.z).normalized()
	var planar := Vector3(incoming.x,0,incoming.z)
	if -planar.dot(outward) < 8.0: return false
	var timed := brace_window > 0.0
	var kick := planar.slide(outward) + outward * minf(42.0 if timed else 28.0,-planar.dot(outward)*(0.9 if timed else 0.6))
	velocity = _brace_release(kick.limit_length(planar.length() * (0.94 if timed else 0.68)),outward)
	velocity.y = maxf(incoming.y,tuning.jump_speed * (0.9 if timed else 0.6))
	grounded = false
	hopped = true
	drifting = false
	hold_t = 0.0
	air_t = 0.0
	top_air = 0.0
	floor_snap_length = 0.0
	brace_window = 0.0
	brace_cooldown = 0.55
	Game.style_event.emit("WALL KICK" if timed else "BRACE",0.0)
	Sfx.race_audio.body(self,"jump")
	return true


# At race speeds a shallow drift can exceed the inward-speed threshold.
# Use actual travel, independent of the nose angle and vertical suspension speed.
func _wall_crash(incoming: Vector3, normal: Vector3) -> bool:
	if -incoming.dot(normal) < tuning.crash_speed:
		return false
	if absf(normal.y) > 0.6 or tuning.crash_angle_deg <= 0.0:
		return true
	var planar := Vector2(incoming.x, incoming.z)
	var inward := -planar.dot(Vector2(normal.x, normal.z).normalized())
	return inward >= planar.length() * sin(deg_to_rad(tuning.crash_angle_deg))


# A grounded slide can lose its whole tangent in the solver. Only recover
# motion common to the floor and one wall. Never undo a pack hit or a corner.
func _recover_scrape_tangent(incoming: Vector3, wall: Vector3) -> void:
	var axis := floor_n.cross(wall).normalized()
	var along := incoming.dot(axis)
	if absf(along) < 1.0 or absf(velocity.dot(axis)) >= 0.5 * absf(along):
		return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		for j in hit.get_collision_count():
			if hit.get_collider(j) is RacerMech:
				return
			var n := hit.get_normal(j)
			if n.dot(wall) < 0.999 and n.dot(floor_n) < 0.999:
				return
	velocity = axis * along


func _grind_collision(hit: KinematicCollision3D) -> void:
	var pre := velocity
	var normal := hit.get_normal()
	_leave_grind("blocked")
	var into := -pre.dot(normal)
	if _wall_crash(pre, normal):
		_crash(hit.get_position(), normal, pre, true)
	else:
		velocity = pre.slide(normal)
		if absf(normal.y) <= 0.6 and into > 2.0:
			# Same first-contact scrape charge and speed loss as normal skating.
			var severity := clampf(into / tuning.crash_speed, 0.0, 1.0)
			var covered := _pay_impact(tuning.impact_charge_cost * severity)
			velocity *= 1.0 - tuning.scrape_loss * severity * (1.0 - tuning.armor_cushion * covered)
			scrapes += 1
			Sfx.race_audio.wall(self, hit.get_position(), severity)
			if rig != null:
				rig.add_shake(0.12 + severity * 0.18, -normal * into * 0.5)


func _ground(dt: float) -> void:
	var t := tuning
	var n := floor_n
	heading = (heading - n * heading.dot(n)).normalized()
	var vn := n * velocity.dot(n)
	var vt := velocity - vn
	# Contact cancels inward normal motion; keep it out of next tick's
	# tangent transport. Godot can leave it in velocity on uphill faces.
	if t.slope_gravity_scale > 0.0:
		vn = Vector3.ZERO
	var spd := vt.length()
	if spin_t > 0.0:
		yaw_requested = 0.0
		yaw_applied = 0.0
		grip_yaw_limit = 0.0
		# Spun out: no control, sliding to a near stop.
		vt = vt.move_toward(Vector3.ZERO, 22.0 * dt)
		velocity = vt + vn - n * 2.0
		drifting = false
		return
	# Drift: PRESS L2 while already steering hard, at speed. (Holding L2 first and then
	# turning is trail-braking, and stays a brake.) Ends when you let go of L2 or the stick.
	var want_drift := brake_pressed and absf(steer_in) > 0.5 and spd > t.drift_min_speed
	if want_drift and not drifting:
		drifting = true
		drift_t = 0.0
		drift_release_t = 0.0
	elif drifting:
		if brake_in < 0.5 or spd < t.drift_min_speed * 0.6:
			drifting = false
		elif absf(steer_in) < 0.3:
			drift_release_t += dt
			if drift_release_t > 0.25:
				drifting = false
		else:
			drift_release_t = 0.0
	# Steering: turn rate falls with speed.
	var f := vt.dot(heading)
	var turn := lerpf(t.turn_low, t.turn_high, clampf(absf(f) / t.top_speed, 0.0, 1.0))
	if drifting:
		turn = t.drift_turn
		drift_t += dt
	# Saturate only requests that increase slip; a correction back toward travel
	# always retains full steering authority. Orientation drift bypasses saturation.
	yaw_requested = -steer_in * turn
	grip_yaw_limit = _effective_grip() / maxf(spd, 1.0)
	var target_yaw := yaw_requested
	if not drifting and spd > 1.0:
		var error := heading.signed_angle_to(vt.normalized(), n)
		if target_yaw * error <= 0.0 or absf(error) < 0.01:
			var excess := maxf(0.0, absf(target_yaw) - grip_yaw_limit)
			target_yaw -= signf(target_yaw) * excess * t.steer_saturation
	yaw_applied = move_toward(yaw_applied, target_yaw, t.yaw_accel * dt) if t.yaw_accel > 0.0 else target_yaw
	heading = heading.rotated(n, yaw_applied * dt).normalized()
	# Throttle pushes along where you face; brake and drag slow you along where you go.
	if throttle_in > 0.01 and f < t.top_speed:
		var a := t.accel * maxf(0.0, 1.0 - pow(maxf(f, 0.0) / t.top_speed, t.accel_falloff))
		vt += heading * a * throttle_in * dt
	if spd > t.top_speed and Game.boost_speed_mode != "resource":
		vt = vt.move_toward(vt.normalized() * t.top_speed, t.ground_overspeed_drag(vt, n) * dt)
	if throttle_in < 0.05:
		vt = vt.move_toward(Vector3.ZERO, t.coast_drag * dt)
	if brake_in > 0.05 and not drifting:
		vt = vt.move_toward(Vector3.ZERO, t.brake * brake_in * dt)
	# Apply actual surface-tangent gravity, independent of steering, throttle and road hold.
	# This affects uphill and across-slope travel too, before normal grip corrects the line.
	var before_slope := vt.length()
	if not locked:
		vt += t.slope_acceleration(n) * dt
	var slope_delta := vt.length() - before_slope
	slope_speed_gained += maxf(slope_delta, 0.0)
	slope_speed_lost += maxf(-slope_delta, 0.0)
	# Grip: velocity turns toward where you face, but only so fast (a = v * omega).
	spd = vt.length()
	if spd > 0.5:
		var grip := _effective_grip()
		var dir := vt / spd
		var want := heading if dir.dot(heading) > -0.2 else -heading   # rolling backwards is allowed
		slip = dir.angle_to(want)
		var max_turn := grip / maxf(spd, 1.0) * dt
		if slip > 0.0001:
			var axis := dir.cross(want)
			if axis.length() > 0.0001:
				dir = dir.rotated(axis.normalized(), minf(slip, max_turn))
		slip = dir.angle_to(want)
		# Sliding scrubs speed.
		var scrub_factor := t.power_slide_scrub if drifting else 1.0
		var scrub := t.slide_scrub * spd * sin(minf(slip, PI * 0.5)) * dt * scrub_factor
		slide_speed_lost += minf(spd, scrub)
		spd = maxf(spd - scrub, 0.0)
		vt = dir * spd
	else:
		slip = 0.0
	velocity = vt + vn
	# In the new model the tangent part was applied above; only the normal
	# component is needed here for collision contact. Never count gravity twice.
	var gravity_step := Vector3.DOWN * t.gravity * dt
	velocity += gravity_step if t.slope_gravity_scale <= 0.0 else gravity_step - gravity_step.slide(n)
	# Jump.
	if jump_pressed:
		if _holding():
			velocity.y = body_rise   # hop off the road you are on, up or down a slope
			floor_snap_length = 0.0
		else:
			velocity.y = maxf(velocity.y, ride_rise)   # keep a ramp's rise
		velocity += n * t.jump_speed
		grounded = false
		air_t = 0.0
		hold_t = 0.0
		top_air = 0.0
		hopped = true
		Sfx.race_audio.body(self, "jump")
	jetting = false


func _air(dt: float) -> void:
	var t := tuning
	air_t += dt
	hold_t = hold_t + dt if jump_held else 0.0
	# After a ✕ hop, jets wait 0.12 s of holding (so a tap is just a hop). Off a lip or
	# a ramp, holding ✕ lights them at once.
	jetting = jump_held and fuel > 0.0 and (hold_t > 0.12 or not hopped) and spin_t <= 0.0
	velocity += Vector3.DOWN * t.gravity * dt
	if jetting:
		var paid := _pay_boost(dt, "JETS")
		jetting = paid > 0.0
		var burn := paid
		velocity += Vector3.UP * t.jet_lift * burn
		velocity += Vector3(heading.x, 0, heading.z).normalized() * t.jet_push * throttle_in * burn
	# Air steering: the body turns, momentum follows a little.
	heading = Vector3(heading.x, 0.0, heading.z).normalized()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var turn := lerpf(t.turn_low, t.turn_high, clampf(flat.length() / t.top_speed, 0.0, 1.0)) * t.air_turn
	yaw_requested = -steer_in * turn
	yaw_applied = yaw_requested
	grip_yaw_limit = air_alignment_rate
	heading = heading.rotated(Vector3.UP, yaw_applied * dt).normalized()
	if spin_t <= 0.0 and flat.length() > 1.0 and air_alignment_rate > 0.0:
		var fdir := flat.normalized()
		var ang := fdir.signed_angle_to(heading, Vector3.UP)
		fdir = fdir.rotated(Vector3.UP, clampf(ang, -air_alignment_rate * dt, air_alignment_rate * dt))
		flat = fdir * flat.length()
		velocity = Vector3(flat.x, velocity.y, flat.z)
	drifting = false
	if course != null:
		top_air = maxf(top_air, global_position.y - course.center(progress_s).y)


## In resource mode, defer overspeed resistance until the actual paid thrust
## is known. Empty/blocked boost cannot bypass it; lateral/reverse thrust
## still has normal drag. Preserve the floor-normal component.
func _apply_resource_overspeed_drag(dt: float) -> void:
	if _forward_boost_applied: return
	var tangent := velocity.slide(floor_n)
	if tangent.length() <= tuning.top_speed: return
	var slowed := tangent.move_toward(tangent.normalized()*tuning.top_speed, tuning.ground_overspeed_drag(tangent,floor_n)*dt)
	velocity += slowed-tangent


## Continuous forward thrust, not autorepeated dash impulses. Pay for exactly the
## amount of thrust that fits both the speed limit and the remaining reserve.
func _sustain_boost(dt: float, was_boosting := false) -> void:
	var t := tuning
	if t.sustain_accel <= 0.0 or dt <= 0.0:
		return
	var dir := heading if grounded else Vector3(heading.x, 0, heading.z).normalized()
	var n := floor_n if grounded else Vector3.UP
	var travel := velocity.slide(n)
	var cap := t.boost_speed_ceiling(travel if not travel.is_zero_approx() else dir, n)
	var room := t.hybrid_speed_room(velocity, dir, n) if Game.boost_speed_mode == "resource" else maxf(0.0, cap - velocity.dot(dir))
	if room <= 0.0001: # avoid float32 phantom burn at the cap
		return
	var burn_time := minf(dt, room / t.sustain_accel)
	if burn_time <= 0.0:
		return
	var paid := _pay_propulsion(burn_time * t.sustain_burn, "BOOST")
	if paid <= 0.0:
		return
	velocity += dir * t.sustain_accel * paid / t.sustain_burn
	boosting = true
	_forward_boost_applied = true
	if not was_boosting:
		Sfx.race_audio.thrust(self, Vector2.UP, dir, true)


## Effective alignment budget, shared by physics and the telemetry readout.
func _effective_grip() -> float:
	var g := tuning.grip
	if drifting:
		g = tuning.grip * tuning.power_slide_grip
	if side_remaining > 0.0 or (hybrid_kick_remaining > 0.0 and absf(hybrid_kick_direction.dot(heading.cross(floor_n))) > 0.1) or (Game.boost_input_mode == "hybrid" and absf(vector_in.x) > 0.1 and _propulsion_available() > 0.0 and tuning.hybrid_sustain_accel > 0.0):
		g *= tuning.side_grip_factor
	if grounded and _holding():
		g *= lerpf(1.0, clampf(road_load, 0.0, 1.8), tuning.load_grip)
	if disruption_remaining > 0.0:
		g *= lerpf(1.0, disruption_floor, disruption_remaining / maxf(disruption_duration, 0.001))
	return g


## Dedicated lateral thrust: prepaid, fixed world-space direction, finite impulse.
## A press never reorients the chassis or teleports it. Both players and bots use this.
func _start_side(side: float) -> bool:
	if absf(side) < 0.5:
		return false
	return _start_vector(Vector2(signf(side), 0.0))


## The same prepaid impulse for all non-forward stick sectors. Resolve against
## the chassis, not the camera or the current travel vector; lock direction on fire.
func _start_vector(direction: Vector2) -> bool:
	if locked or spin_t > 0.0 or side_cd > 0.0 or side_remaining > 0.0:
		return false
	if Game.armor_active_only and fuel < tuning.side_cost:
		return false # discrete impulse is a new ignition, not sustained reserve
	if _propulsion_available() < tuning.side_cost and not is_rival:
		Sfx.play("action_denied")
	if tuning.side_delta_v <= 0.0 or tuning.side_duration <= 0.0 or _propulsion_available() < tuning.side_cost or direction.is_zero_approx():
		return false
	var impulse := _world_vector(direction)
	if impulse.length_squared() < 0.5:
		return false
	side_direction = impulse
	side_spent += _pay_propulsion(tuning.side_cost, "LATERAL THRUST" if is_zero_approx(direction.y) else "VECTOR THRUST")
	side_remaining = tuning.side_duration
	side_accel = tuning.side_delta_v / tuning.side_duration
	side_cd = maxf(tuning.side_cooldown, tuning.side_duration)
	side_count += 1
	Sfx.race_audio.thrust(self, direction, side_direction)
	if not is_rival:
		var label := "SHUNT LEFT" if direction.x < 0.0 else "SHUNT RIGHT"
		if not is_zero_approx(direction.y):
			label = "VECTOR " + ("FORWARD" if direction.y < 0.0 else "BACK")
			if not is_zero_approx(direction.x):
				label += " LEFT" if direction.x < 0.0 else " RIGHT"
		Game.style_event.emit(label, 0.0)
	MachineFx.of(self).blast(global_position + Vector3.UP * 2.4 - side_direction * 1.4, -side_direction, model.mat_glow.albedo_color, 1.25, velocity * 0.85)
	return true


## Chassis-relative vector on the road plane (horizontal while airborne).
func _world_vector(direction: Vector2) -> Vector3:
	var n := floor_n if grounded else Vector3.UP
	var forward := heading.slide(n).normalized()
	var right := forward.cross(n).normalized()
	return (right * direction.x - forward * direction.y).normalized()


## Hybrid ignition is a fresh neutral-to-active gesture, not a sector transition.
## A denied ignition is never queued: holding during cooldown gives sustain only.
func _hybrid_input(dt: float) -> void:
	if vector_in == Vector2.ZERO:
		_hybrid_held = false
		_hybrid_neutral_time += dt
		return
	if not _hybrid_held and _hybrid_neutral_time >= tuning.hybrid_rearm_time:
		_try_hybrid_ignition(vector_in)
	_hybrid_held = true
	_hybrid_neutral_time = 0.0


func _try_hybrid_ignition(direction: Vector2) -> bool:
	var t := tuning
	if locked or spin_t > 0.0 or side_cd > 0.0 or hybrid_kick_remaining > 0.0:
		return false
	if Game.armor_active_only and not can_begin_propulsion():
		return false
	if _propulsion_available() < t.hybrid_ignition_cost and not is_rival:
		Sfx.play("action_denied")
	if t.hybrid_kick_accel <= 0.0 or t.hybrid_falloff <= 0.0 or _propulsion_available() < t.hybrid_ignition_cost:
		return false
	var dir := _world_vector(direction)
	if dir.is_zero_approx() or _hybrid_speed_room(dir) <= 0.0001:
		return false
	hybrid_kick_direction = dir
	hybrid_kick_duration = t.hybrid_falloff
	hybrid_kick_remaining = hybrid_kick_duration
	hybrid_kick_peak = t.hybrid_kick_accel
	side_cd = maxf(t.hybrid_ignition_cooldown, hybrid_kick_duration)
	side_count += 1
	side_spent += _pay_propulsion(t.hybrid_ignition_cost, "VECTOR IGNITION")
	Sfx.race_audio.thrust(self, direction, dir)
	if not is_rival:
		Game.style_event.emit("VECTOR IGNITION", 0.0)
	MachineFx.of(self).blast(global_position + Vector3.UP * 2.4 - dir * 1.4, -dir, model.mat_glow.albedo_color, 1.25, velocity * 0.85)
	return true


## The shared terrain-relative paid-thrust ceiling.
func _hybrid_speed_room(dir: Vector3) -> float:
	return tuning.hybrid_speed_room(velocity, dir, floor_n if grounded else Vector3.UP)

func _apply_hybrid(dt: float) -> void:
	hybrid_sustain_direction = Vector3.ZERO
	if dt <= 0.0:
		return
	var t := tuning
	var n := floor_n if grounded else Vector3.UP
	# The prepaid kick finishes even after a flick. Its direction cannot be redirected
	# by sector changes; only the sustained thrust follows the current stick.
	if hybrid_kick_remaining > 0.0:
		propulsion_active_tick = true
		var burn := minf(dt, hybrid_kick_remaining)
		var end := hybrid_kick_remaining - burn
		var dv := hybrid_kick_peak * burn * (hybrid_kick_remaining + end) / (2.0 * hybrid_kick_duration)
		var dir := hybrid_kick_direction.slide(n).normalized()
		dv = minf(dv, _hybrid_speed_room(dir))
		velocity += dir * dv
		boosting = dv > 0.0
		_forward_boost_applied = dv > 0.0 and dir.dot(heading) > 0.25
		hybrid_kick_remaining = end
		if end <= 0.000001:
			hybrid_kick_remaining = 0.0
			hybrid_kick_direction = Vector3.ZERO
	if vector_in == Vector2.ZERO or t.hybrid_sustain_accel <= 0.0 or t.hybrid_sustain_burn <= 0.0:
		return
	var direction := _world_vector(vector_in)
	var burn_time := minf(dt, _hybrid_speed_room(direction) / t.hybrid_sustain_accel)
	var paid := _pay_propulsion(burn_time * t.hybrid_sustain_burn, "VECTOR SUSTAIN")
	if paid <= 0.0:
		return
	velocity += direction * t.hybrid_sustain_accel * paid / t.hybrid_sustain_burn
	hybrid_sustain_spent += paid
	hybrid_sustain_direction = direction
	boosting = true
	_forward_boost_applied = _forward_boost_applied or direction.dot(heading) > 0.25


func _cancel_hybrid() -> void:
	hybrid_kick_remaining = 0.0
	hybrid_kick_direction = Vector3.ZERO
	hybrid_sustain_direction = Vector3.ZERO


func hybrid_ignition_ready() -> bool:
	return side_cd <= 0.0 and hybrid_kick_remaining <= 0.0 and not _hybrid_held and _hybrid_neutral_time >= tuning.hybrid_rearm_time


func hybrid_visual_direction() -> Vector3:
	return hybrid_sustain_direction if not hybrid_sustain_direction.is_zero_approx() else hybrid_kick_direction


func _apply_side(dt: float) -> void:
	if side_remaining <= 0.0:
		return
	propulsion_active_tick = true
	var burn := minf(dt, side_remaining)
	velocity += side_direction * side_accel * burn
	side_remaining -= burn
	if side_remaining <= 0.00001:
		_cancel_side()


func _cancel_side() -> void:
	side_remaining = 0.0
	side_accel = 0.0
	side_direction = Vector3.ZERO


## Read the slope under the mech's centre and remember how fast it is climbing.
## Returns true when a climb has just run out: the centre is past the lip.
##
## Why not use the floor normal or the last tick's movement? The collision capsule is
## round. For one tick it can hang on the lip with the edge as its "floor", and that
## edge can read as flat. About 1 takeoff in 25 lost its lift that way.
func _past_lip() -> bool:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var space := get_world_3d().direct_space_state
	# The second ray, slightly ahead, keeps a hairline seam between pieces from counting.
	for ahead: float in [0.0, 0.5]:
		var from := global_position + flat.normalized() * ahead + Vector3.UP
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.2, Game.LAYER_WORLD))
		if hit.is_empty():
			continue
		var n: Vector3 = hit.normal
		if n.y > 0.6:   # a road, not the side of something
			ride_rise = _rise_on(n)
			ride_n = n
		return false
	return ride_rise > 1.0


## Climb rate when travelling at the current level speed along a slope.
func _rise_on(n: Vector3) -> float:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if tuning.slope_gravity_scale > 0.0 and n.y > 0.6:
		return -flat.dot(n) / n.y
	return flat.slide(n).normalized().y * flat.length()


func _holding() -> bool:
	return Game.road_mode == "hold"


func _settle_on_road() -> void:
	body_rise = ride_rise
	road_gap = 0.0
	road_load = 1.0


## Follow the road like a body with weight, not a sticker. Each tick the body carries
## on along the slope it was riding while gravity + road hold pull it down. If the road
## drops away faster than that, a gap opens; past the suspension travel you are flying.
## Returns true at that moment. Call after _past_lip(), which reads the new slope.
func _thrown(was_n: Vector3, dt: float) -> bool:
	var pull := (tuning.gravity + tuning.road_hold) * dt
	if road_gap <= 0.0:
		# Measured on the old slope at the new speed: braking, crashing or turning on a
		# hill changes your climb rate too, but that is not the road falling away.
		body_rise = _rise_on(was_n)
	body_rise -= pull
	road_gap += (body_rise - ride_rise) * dt
	var push := 0.0
	if road_gap <= 0.0:
		push = (ride_rise - body_rise) / pull
		body_rise = ride_rise
		road_gap = 0.0
	road_load = lerpf(road_load, push, 1.0 - exp(-dt / 0.06))
	return road_gap > tuning.suspension_travel


func _after_move(pre_v: Vector3, dt: float) -> void:
	var t := tuning
	var was := grounded
	grounded = is_on_floor()
	# Godot refuses automatic floor snap while moving upward, even at a tiny
	# crest. In hold mode let the suspension model decide whether a former
	# ground contact really detaches; explicit hops have already cleared was.
	if was and not grounded and t.slope_gravity_scale > 0.0 and _holding() and not hopped:
		apply_floor_snap()
		grounded = is_on_floor()
	if grounded:
		var previous_floor := floor_n
		floor_n = get_floor_normal()
		# Godot zeroes downward velocity on floor contact. The missing Y is
		# part of downhill travel, not a collision loss. Transport the old
		# tangent to the new floor without increasing its magnitude, but never
		# undo a real wall/racer impact or a takeoff.
		if was and t.slope_gravity_scale > 0.0 and (previous_floor.y < 0.99999 or floor_n.y < 0.99999) and _floor_only_landing(pre_v):
			var tangent := pre_v.slide(previous_floor)
			var axis := previous_floor.cross(floor_n)
			if axis.length_squared() > 0.00000001:
				tangent = tangent.rotated(axis.normalized(), previous_floor.angle_to(floor_n))
			velocity = tangent.slide(floor_n)
		if not was:
			_landed(pre_v)
		var was_n := ride_n
		if _past_lip():
			grounded = false
		elif _holding():
			if not was:
				_settle_on_road()
			elif _thrown(was_n, dt):
				grounded = false
	if not grounded:
		if was and not hopped and _holding():
			velocity.y = body_rise    # carry on exactly as the body was moving
		elif was and ride_rise > velocity.y:
			velocity.y = ride_rise    # off a lip: you leave at the slope's climb rate
		ride_rise = 0.0
		if was and not hopped:
			air_t = 0.0
			top_air = 0.0
		floor_n = floor_n.lerp(Vector3.UP, 1.0 - exp(-4.0 * dt)).normalized()
	# Walls (and rocks): scrape or crash, by how square you hit. A scrape costs speed
	# once as you touch, then a steady grind while you stay on the wall.
	var touching := false
	var charged_contact := false
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		# A slide can report several contacts (e.g. floor + wall). Index zero
		# may be the floor, masking a real impact. Use the strongest wall contact.
		var contact := -1
		var into := 2.0
		for j in c.get_collision_count():
			var normal := c.get_normal(j)
			var other := c.get_collider(j) as RacerMech
			if other != null:
				_racer_contact(other, normal, pre_v)
				continue
			var approach := -pre_v.dot(normal)
			if absf(normal.y) <= 0.6 and approach > into:
				contact = j
				into = approach
		if contact < 0:
			continue
		var wn := c.get_normal(contact)
		if _try_brace(pre_v,wn):
			_on_wall = false
			return
		if spin_t <= 0.0 and _wall_crash(pre_v, wn):
			model.hit_steel = MachineFx.of(self).surface(c.get_collider(contact)) == "steel"
			_crash(c.get_position(contact), wn, pre_v, true)
			_on_wall = true
			return
		if spin_t <= 0.0:
			touching = true
			if was and grounded and not charged_contact:
				_recover_scrape_tangent(pre_v, wn)
			if not _on_wall and not charged_contact:
				var severity := clampf(into / t.crash_speed, 0.0, 1.0)
				var covered := _pay_impact(t.impact_charge_cost * severity)
				var loss := t.scrape_loss * severity * (1.0 - t.armor_cushion * covered)
				velocity *= 1.0 - loss
				scrapes += 1
				Sfx.race_audio.wall(self, c.get_position(contact), severity)
				if rig != null:
					rig.add_shake(0.12 + severity * 0.18, -wn * into * 0.5)
			elif not charged_contact:
				# Sustained contact is still slow even with available armor.
				_pay_impact(t.grind_charge_cost * dt)
				velocity = velocity.move_toward(Vector3.ZERO, t.scrape_grind * dt)
			charged_contact = true
			MachineFx.of(self).scrape(self, c.get_position(contact), wn, pre_v, into, c.get_collider(contact), global_position.y)
			if _scrape_msg_t <= 0.0:
				_scrape_msg_t = 1.2
				if not is_rival:
					Game.style_event.emit("SCRAPE", 0.0)
					Sfx.play("scrape", c.get_position(contact))
			# Nudge the nose off the wall so you don't grind into it.
			var along := (heading - wn * heading.dot(wn)).normalized()
			if heading.dot(wn) < 0.0 and along.length() > 0.1:
				heading = heading.slerp(along, 0.5).normalized()
	_on_wall = touching
	# Map-out is checked after motion (including grind travel) and updated progress.


## Modest symmetric normal impulse and relative-speed-based contact cost.
## No wall spinout, no directed attack, and no repeated charge every physics tick.
func _racer_contact(other: RacerMech, normal: Vector3, pre_v: Vector3) -> void:
	if not is_alive() or not other.is_alive() or not pack_contact or not other.pack_contact:
		return
	var n := Vector3(normal.x, 0.0, normal.z).normalized()
	var closing := -(pre_v - other.velocity).dot(n)
	var tick := Engine.get_physics_frames()
	if closing < 2.0 or tick - int(_contact_ticks.get(other.get_instance_id(), -1000)) < 12:
		return
	_contact_ticks[other.get_instance_id()] = tick
	other._contact_ticks[get_instance_id()] = tick
	var self_shunt := _shunt_contact_direction.dot(-n) > 0.5
	var other_shunt := other.side_direction.dot(n) > 0.5 or other.hybrid_kick_direction.dot(n) > 0.5 or (other._shunt_contact_tick == tick and other._shunt_contact_direction.dot(n) > 0.5)
	var inv_a := 1.0 / tuning.mass
	var inv_b := 1.0 / other.tuning.mass
	var impulse_scale := (tuning.contact_impulse_scale + other.tuning.contact_impulse_scale) * 0.5
	var impulse := 1.10 * closing / (inv_a + inv_b) * impulse_scale
	var normal_after := pre_v.dot(n) + impulse * inv_a
	velocity += n * (normal_after - velocity.dot(n))
	other.velocity -= n * impulse * inv_b
	Sfx.race_audio.contact(self, other, closing, self_shunt or other_shunt)
	for mech in [self, other]:
		mech.contact_hits += 1
		var shunting: bool = self_shunt if mech == self else other_shunt
		if shunting:
			mech.shunt_contacts += 1
		mech.last_contact_closing = closing
		mech.last_contact_delta_v = n * impulse * inv_a if mech == self else -n * impulse * inv_b
		mech._disrupt(mech.last_contact_delta_v.length(), other.tuning if mech == self else tuning)
		var severity: float = minf(closing / mech.tuning.crash_speed, 2.0)
		mech._pay_impact(mech.tuning.impact_charge_cost * severity * 0.5)
		if not mech.is_rival:
			mech.rig.add_shake(clampf(severity * 0.35, 0.15, 0.65), -n * impulse * inv_a if mech == self else n * impulse * inv_b)
			Game.style_event.emit("BODY CHECK" if shunting else "CONTACT", 0.0)


## Deliberate exaggeration: forward momentum is scrubbed and grip gradually
## returns. Never changes heading, steering input, or spin_t. Source tuning
## controls outgoing effects; delta-v already accounts for mass.
func _disrupt(delta_v: float, source: FrameStats) -> void:
	var severity := clampf(delta_v / 8.0, 0.0, 1.0)
	var forward := maxf(velocity.dot(heading), 0.0)
	velocity -= heading * forward * source.contact_scrub * severity
	var duration := source.contact_recovery * severity
	var grip_floor := lerpf(1.0, source.contact_grip_floor, severity)
	if duration > 0.0:
		var current := lerpf(1.0, disruption_floor, disruption_remaining / maxf(disruption_duration, 0.001)) if disruption_remaining > 0.0 else 1.0
		disruption_floor = minf(current, grip_floor)
		disruption_duration = maxf(disruption_remaining, duration)
		disruption_remaining = disruption_duration


func _melee_feedback(label: String) -> void:
	melee_event = label
	melee_event_t = 0.8
	if not is_rival:
		Game.style_event.emit(label, 0.0)


## One button, no auto-lunge. Forward intercept predicts where the rival
## will be on extension; ordinary shove retains its original side geometry.
func _blade_target() -> RacerMech:
	var target: RacerMech = null
	var best := INF
	var right := heading.cross(floor_n).normalized()
	var delay := model.moves.strike_delay("blade")
	for node in get_tree().get_nodes_in_group("race_mech"):
		var peer := node as RacerMech
		if not _eligible_melee_peer(peer):
			continue
		var offset := peer.global_position - global_position
		var predicted := offset + (peer.velocity - velocity) * delay
		if offset.dot(heading) <= 2.6 or not _blade_envelope(predicted, right):
			continue
		if not _melee_clear(global_position + Vector3.UP * 2.2, peer.global_position + Vector3.UP * 2.2):
			continue
		var score := predicted.length_squared()
		if score < best or (is_equal_approx(score, best) and target != null and peer.get_instance_id() < target.get_instance_id()):
			best = score
			target = peer
	return target


func _eligible_melee_peer(peer: RacerMech) -> bool:
	return is_instance_valid(peer) and peer.is_alive() and peer != self and peer.pack_contact and not peer.locked and peer.is_physics_processing()


func _blade_envelope(offset: Vector3, right: Vector3) -> bool:
	var forward := offset.dot(heading)
	return forward >= 2.6 and forward <= tuning.blade_reach and absf(offset.dot(right)) <= tuning.blade_width and absf(offset.dot(floor_n)) <= 1.2


func _can_seek_melee() -> bool:
	return is_alive() and Game.contact_mode == "blade" and pack_contact and not locked and spin_t <= 0.0 and grounded and not Game.ui_open and is_physics_processing()


func _can_start_melee() -> bool:
	return _can_seek_melee() and melee_cd <= 0.0 and model.moves.current == ""


func _melee_cost(move: String) -> float:
	return tuning.blade_cost if move == "blade" else tuning.melee_cost


func _shove_target(exclude: Array[RacerMech] = []) -> RacerMech:
	var target: RacerMech = null
	var best := tuning.melee_range
	var right := heading.cross(floor_n).normalized()
	for node in get_tree().get_nodes_in_group("race_mech"):
		var peer := node as RacerMech
		if not _eligible_melee_peer(peer) or peer in exclude:
			continue
		var offset := peer.global_position - global_position
		var distance := offset.length()
		if distance > best or absf(offset.dot(right)) < 0.5 or absf(offset.dot(heading)) > 2.6 or absf(offset.y) > 1.2:
			continue
		if not _melee_clear(global_position + Vector3.UP * 2.2, peer.global_position + Vector3.UP * 2.2):
			continue
		if target == null or distance < best or (is_equal_approx(distance, best) and peer.get_instance_id() < target.get_instance_id()):
			target = peer
			best = distance
	return target


## Blade takes precedence over shove, just as before. Geometry is evaluated
## only on physics ticks. A marker is a read-only preview, not a reservation.
func _select_melee_candidate() -> Dictionary:
	var target := _blade_target()
	if target != null:
		return {"target": target, "move": "blade"}
	target = _shove_target()
	return {"target": target, "move": "shove" if target != null else ""}


func _refresh_attack_preview(dt: float) -> void:
	if _can_seek_melee() and not Game.ranged_enabled:
		var candidate := _select_melee_candidate()
		attack_preview_target = candidate.target
		attack_preview_move = candidate.move
	else:
		attack_preview_target = null
		attack_preview_move = ""
	var blade_available := attack_preview_move == "blade"
	if blade_available and not blade_ready:
		blade_opportunities += 1
	blade_ready = blade_available
	var attack_ready := ready_attack_target() != null
	if attack_ready:
		if not _attack_was_ready:
			attack_ready_windows += 1
		attack_ready_seconds += dt
	_attack_was_ready = attack_ready


## UI can check gating without running a physics-space query during rendering.
func ready_attack_target() -> RacerMech:
	if Game.ranged_enabled or not _can_start_melee() or not _eligible_melee_peer(attack_preview_target) or fuel < _melee_cost(attack_preview_move):
		return null
	return attack_preview_target


func _try_melee() -> bool:
	if not _can_start_melee():
		return false
	var candidate := _select_melee_candidate()
	var target: RacerMech = candidate.target
	var move: String = candidate.move
	if target == null:
		_melee_feedback("NO MELEE TARGET")
		if not is_rival:
			Sfx.play("attack_denied")
		return false
	var cost := _melee_cost(move)
	if fuel < cost:
		_melee_feedback("MELEE ENERGY LOW")
		if not is_rival:
			Sfx.play("action_denied")
		return false
	var right := heading.cross(floor_n).normalized()
	var offset := target.global_position - global_position
	if move == "blade":
		offset += (target.velocity - velocity) * model.moves.strike_delay(move)
	var side := "R" if offset.dot(right) >= 0.0 else "L"
	if not model.do_move(move, target, side):
		return false
	melee_target = target
	melee_attempts += 1
	if move == "blade":
		blade_attempts += 1
	melee_spent += _pay_boost(cost, "MELEE")
	melee_cd = tuning.melee_cooldown
	Sfx.race_audio.body(self, "blade_swing" if move == "blade" else "shove_start")
	_melee_feedback("BLADE INTERCEPT" if move == "blade" else "SHOVE")
	return true


func _melee_clear(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _on_melee_struck(move: String, side: String, point: Vector3) -> void:
	var target := melee_target
	melee_target = null # one resolution even if a second signal arrives
	if move not in ["shove", "blade"] or not is_instance_valid(target) or Game.contact_mode != "blade" or locked or spin_t > 0.0 or Game.ui_open or not is_physics_processing() or not grounded:
		return
	var offset := target.global_position - global_position
	var right := heading.cross(floor_n).normalized()
	var sx := 1.0 if side == "R" else -1.0
	var nearest := target.global_position + Vector3.UP * clampf(point.y - target.global_position.y, 1.4, 3.0)
	var blade := move == "blade"
	var in_reach := _blade_envelope(offset, right) if blade else (offset.dot(right) * sx > 0.0 and point.distance_to(nearest) <= 1.55)
	if blade and offset.dot(right) * sx < -0.5:
		in_reach = false # crossing to the other side can evade the committed strike
	if not _eligible_melee_peer(target) or not in_reach or not _melee_clear(global_position + Vector3.UP * 2.2, nearest) or (blade and not _melee_clear(point, nearest)):
		_melee_feedback("BLADE MISSED" if blade else "SHOVE MISSED")
		return
	# Forward attack opens a lane, rather than braking an obstacle directly in front.
	var n := right * sx if blade else Vector3(offset.x, 0.0, offset.z).normalized()
	_apply_melee_impact(target, n, nearest if blade else point, blade, tuning.blade_recoil if blade else 1.0)


func _apply_melee_impact(target: RacerMech, n: Vector3, point: Vector3, blade: bool, recoil: float) -> void:
	var inv_a := 1.0 / tuning.mass
	var inv_b := 1.0 / target.tuning.mass
	var impulse := 2.0 * (tuning.blade_impulse if blade else tuning.melee_impulse) / (inv_a + inv_b)
	velocity -= n * impulse * inv_a * recoil
	target.velocity += n * impulse * inv_b
	target._disrupt(impulse * inv_b, tuning)
	target._pay_impact(target.tuning.impact_charge_cost * minf(impulse * inv_b / 8.0, 2.0) * 0.5)
	melee_hits += 1
	if blade:
		blade_hits += 1
	_melee_feedback("BLADE HIT" if blade else "SHOVE HIT")
	target._melee_feedback("INTERCEPTED" if blade else "SHOVED")
	if rig != null:
		rig.add_shake(0.35, -n * impulse * inv_a * recoil)
	if target.rig != null:
		target.rig.add_shake(0.45, n * impulse * inv_b)
	MachineFx.of(self).hit(point, n, clampf(impulse * inv_b / 12.0, 0.3, 1.0), Color(0.4, 0.85, 1.0) if blade else model.mat_glow.albedo_color, global_position.y)
	Sfx.play("blade_hit" if blade else "shove_hit", point)


## Side-by-side contact is a positioning reward, not a hidden energy tax.
## One shove per proximity encounter. The real impulse is immediate, even if
## the reaching hand's expressive animation takes longer than the encounter.
func _try_reflex_shove() -> bool:
	if Game.contact_mode != "reflexive" or not is_alive() or not pack_contact or locked or spin_t > 0.0 or not grounded or Game.ui_open or not is_physics_processing():
		return false
	for i in range(_reflex_peers.size() - 1, -1, -1):
		var prior := _reflex_peers[i]
		if not _eligible_melee_peer(prior) or global_position.distance_to(prior.global_position) > tuning.melee_range + 1.5:
			_reflex_peers.remove_at(i)
	if melee_cd > 0.0 or model.moves.current != "" or speed() < 15.0:
		return false
	var target := _shove_target(_reflex_peers)
	if target == null:
		return false
	var right := heading.cross(floor_n).normalized()
	var sign_side := signf((target.global_position - global_position).dot(right))
	if not model.do_move("shove", target, "R" if sign_side > 0.0 else "L"):
		return false
	_reflex_peers.append(target)
	melee_cd = tuning.melee_cooldown
	melee_attempts += 1
	reflex_hits += 1
	Sfx.race_audio.body(self, "shove_start")
	_apply_melee_impact(target, right * sign_side, target.global_position + Vector3.UP * 2.2, false, tuning.reflex_recoil)
	return true


func ranged_origin() -> Vector3:
	return global_position + Vector3.UP * 2.2


func ranged_direction() -> Vector3:
	return heading.normalized()


func ranged_can_fire() -> bool:
	return Game.ranged_enabled and (not is_rival or Game.ai_ranged_enabled) and is_alive() and pack_contact and not locked and spin_t <= 0.0 and not Game.ui_open and is_physics_processing() and ranged_cd <= 0.0 and fuel >= tuning.ranged_cost


## Read-only prediction of a straight projectile intercept. No aim assist,
## targeting changes, or guarantee of a hit on a moving opponent.
func _ranged_candidate() -> RacerMech:
	if Game.ranged_mode != "precision":
		return _acquire_forward_target()
	var origin := ranged_origin()
	var dir := ranged_direction()
	var best := tuning.ranged_reach / tuning.ranged_speed
	var target: RacerMech
	for node in get_tree().get_nodes_in_group("race_mech"):
		var peer := node as RacerMech
		if not _eligible_melee_peer(peer):
			continue
		var offset := peer.ranged_origin() - origin
		if offset.dot(dir) <= 2.6 or offset.length() > tuning.ranged_reach * 1.5:
			continue
		var closing := tuning.ranged_speed - peer.velocity.dot(dir)
		if closing <= 0.0:
			continue
		var flight := offset.dot(dir) / closing
		if flight > best:
			continue
		var future := offset + peer.velocity * flight - dir * tuning.ranged_speed * flight
		if future.length() > 1.3 or not _melee_clear(origin, origin + dir * tuning.ranged_speed * flight):
			continue
		best = flight
		target = peer
	return target


## Predict a single straight shot against a moving point. Shared acquisition
## can later drive other weapon profiles without requiring steering changes.
func _intercept_direction(peer: RacerMech) -> Vector3:
	var offset := peer.ranged_origin() - ranged_origin()
	var velocity_target := peer.velocity
	var projectile_speed := tuning.ranged_speed
	var a := velocity_target.length_squared() - projectile_speed * projectile_speed
	var b := 2.0 * offset.dot(velocity_target)
	var c := offset.length_squared()
	var flight := INF
	if absf(a) < 0.001:
		if b < -0.001:
			flight = -c / b
	else:
		var discriminant := b * b - 4.0 * a * c
		if discriminant >= 0.0:
			var root := sqrt(discriminant)
			for t: float in [(-b - root) / (2.0 * a), (-b + root) / (2.0 * a)]:
				if t > 0.0:
					flight = minf(flight, t)
	if not is_finite(flight) or flight <= 0.0 or flight * projectile_speed > tuning.ranged_reach:
		return Vector3.ZERO
	var intercept := offset + velocity_target * flight
	var dir := intercept.normalized()
	if dir.dot(ranged_direction()) <= 0.0 or not _melee_clear(ranged_origin(), ranged_origin() + intercept):
		return Vector3.ZERO
	return dir


## Current target geometry, not the camera. Retention is slightly wider than
## acquisition to keep markers readable, but no rear locks or wall locks.
func _forward_target_valid(peer: RacerMech, retaining: bool = false) -> bool:
	if not _eligible_melee_peer(peer):
		return false
	var offset := peer.ranged_origin() - ranged_origin()
	if offset.length_squared() > tuning.ranged_reach * tuning.ranged_reach or offset.dot(ranged_direction()) <= 2.6:
		return false
	var angle := tuning.ranged_lock_angle + (5.0 if retaining else 0.0)
	if offset.normalized().dot(ranged_direction()) < cos(deg_to_rad(angle)):
		return false
	if not _melee_clear(ranged_origin(), peer.ranged_origin()):
		return false
	return _intercept_direction(peer) != Vector3.ZERO


func _acquire_forward_target() -> RacerMech:
	if _forward_target_valid(ranged_preview_target, true):
		return ranged_preview_target
	var target: RacerMech = null
	var best := INF
	var dir := ranged_direction()
	var origin := ranged_origin()
	for node in get_tree().get_nodes_in_group("race_mech"):
		var peer := node as RacerMech
		if not _forward_target_valid(peer):
			continue
		var offset := peer.ranged_origin() - origin
		# Favor opponents contesting our line over nearer but peripheral ones.
		var score := (1.0 - offset.normalized().dot(dir)) * 3.0 + offset.length() / tuning.ranged_reach
		if score < best or (is_equal_approx(score, best) and target != null and peer.get_instance_id() < target.get_instance_id()):
			best = score
			target = peer
	return target


func ready_ranged_target() -> RacerMech:
	return ranged_preview_target if ranged_can_fire() and _eligible_melee_peer(ranged_preview_target) else null


func _update_ranged_preview(dt: float) -> void:
	# AI uses the same cue as a human, with a reaction time and a small energy
	# reserve rather than perfect frame-by-frame trigger execution.
	var prior := ranged_preview_target
	ranged_preview_target = _ranged_candidate() if ranged_can_fire() else null
	var shot_ready := ranged_preview_target != null
	if shot_ready:
		ranged_ready_seconds += dt
		if not _ranged_was_ready:
			ranged_ready_windows += 1
		if Game.ranged_mode != "precision" and (not _ranged_was_ready or ranged_preview_target != prior):
			ranged_lock_acquisitions += 1
			if not is_rival:
				Sfx.play("attack_ready")
	_ranged_was_ready = shot_ready
	if not is_rival or not Game.ai_ranged_enabled:
		return
	if not shot_ready or fuel < tuning.ranged_cost + propulsion_threshold() or brake_in > 0.05:
		_ai_aim_time = 0.0
		_ai_aim_peer = null
		return
	if ranged_preview_target != _ai_aim_peer:
		_ai_aim_peer = ranged_preview_target
		_ai_aim_time = 0.0
	_ai_aim_time += dt
	if _ai_aim_time >= 0.20:
		_try_ranged()
		_ai_aim_time = 0.0
		_ai_aim_peer = null


func _try_ranged() -> bool:
	if not ranged_can_fire():
		if not is_rival and Game.ranged_enabled and pack_contact and not locked and not Game.ui_open:
			_melee_feedback("PULSE ENERGY LOW" if fuel < tuning.ranged_cost else "PULSE NOT READY")
			Sfx.play("action_denied")
		return false
	var direction := ranged_direction()
	var shove_direction := heading.cross(floor_n).normalized()
	var concussive := Game.ranged_mode == "concussive"
	if Game.ranged_mode != "precision":
		# Commit only to a still-valid lock, never auto-fire at a different
		# target when an old lock vanishes. No charge for a denied request.
		var target := ready_ranged_target()
		if not _forward_target_valid(target, true):
			if not is_rival:
				_melee_feedback("NO TARGET LOCK")
				Sfx.play("action_denied")
			return false
		direction = _intercept_direction(target)
		if direction == Vector3.ZERO:
			return false
		if (target.global_position - global_position).dot(shove_direction) < -0.05:
			shove_direction = -shove_direction
	ranged_spent += _pay_boost(tuning.ranged_cost, "RANGED")
	ranged_shots += 1
	ranged_cd = tuning.ranged_cooldown
	var pulse := preload("res://scripts/racer/ranged_pulse.gd").new()
	pulse.setup(self, direction, concussive, shove_direction)
	add_child(pulse)
	pulse.global_position = ranged_origin()
	var color := Color(1.0, 0.62, 0.22) if concussive else Color(0.35, 0.9, 1.0)
	MachineFx.of(self).blast(ranged_origin(), direction, color, 1.3 if concussive else 0.6, velocity)
	Sfx.play("dash", ranged_origin(), -1.0 if concussive else -5.0, 0.85 if concussive else 1.4)
	if concussive and rig != null:
		rig.add_shake(0.23, -direction * 3.0)
	_melee_feedback("SHELL FIRED" if concussive else "PULSE FIRED")
	return true


func resolve_ranged_hit(target: RacerMech, at: Vector3, strength: float, damage: float, lateral_impulse := Vector3.ZERO, concussion := false) -> void:
	if not _eligible_melee_peer(target):
		return
	var mass_factor := 1.0 / maxf(target.tuning.mass, 0.3)
	# Scrub speed and temporarily compromise grip; never force a spin or
	# accelerate a rival from behind. Tunable strength and damage are separate.
	# The explosion opens a lane by imparting actual side velocity, while
	# retaining the familiar recoverable grip loss. Project onto the target's
	# local lateral axis so a rear hit never gives the rival forward speed.
	var lateral := target.heading.cross(target.floor_n).normalized()
	var side_sign := -1.0 if lateral_impulse.dot(lateral) < 0.0 else 1.0
	var sideways := lateral * lateral_impulse.length() * side_sign * mass_factor
	target._disrupt(strength * mass_factor, tuning)
	target.velocity += sideways
	ranged_lateral_delta_v += sideways.length()
	target._pay_impact(damage * mass_factor)
	ranged_hits += 1
	_melee_feedback("SHELL HIT" if concussion else "PULSE HIT")
	target._melee_feedback("CONCUSSION" if concussion else "PULSE IMPACT")
	if target.rig != null:
		target.rig.add_shake(0.65 if concussion else 0.45, sideways - target.heading * strength * mass_factor)
	if not concussion:
		MachineFx.of(self).hit(at, -target.heading, 0.75, Color(0.35, 0.9, 1.0), target.global_position.y)
		Sfx.play("clang", at)


func _cancel_melee() -> void:
	shot_generation += 1
	_reflex_peers.clear()
	ranged_preview_target = null
	_ranged_was_ready = false
	_ai_aim_time = 0.0
	_ai_aim_peer = null
	melee_target = null
	attack_preview_target = null
	attack_preview_move = ""
	_attack_was_ready = false
	if model != null:
		model.moves.reset()


func _floor_only_landing(pre_v: Vector3) -> bool:
	var floor_threshold := cos(floor_max_angle)
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		for j in collision.get_collision_count():
			var normal := collision.get_normal(j)
			if collision.get_collider(j) is RacerMech:
				return false
			if normal.y >= floor_threshold:
				continue
			# Trimesh edges sometimes report the back face of the SAME road
			# alongside its floor face, even while moving away from it. It
			# is not a ceiling impact and must not zero downhill momentum.
			# Search only for a suspicious back face, not on every ground tick.
			if normal.dot(floor_n) < -0.99 and pre_v.dot(normal) >= -0.02 and _has_support_contact(collision.get_collider_id(j), floor_threshold):
				continue
			return false
	return true


func _has_support_contact(collider_id: int, floor_threshold: float) -> bool:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		for j in collision.get_collision_count():
			if collision.get_collider_id(j) == collider_id and collision.get_normal(j).y >= floor_threshold:
				return true
	return false


func _landed(pre_v: Vector3) -> void:
	var t := tuning
	var down := -pre_v.dot(floor_n)
	_land_vy = down
	# A matched downhill landing is a continuation of the flight path, not
	# a horizontal reset. Restore only the physical tangent component, never
	# a normal impact or a wall/racer collision that happened on the same tick.
	if t.slope_landing_transfer > 0.0 and down >= 0.0 and down <= t.hard_land:
		var tangent := pre_v.slide(floor_n)
		var landing_flat := Vector3(pre_v.x, 0.0, pre_v.z)
		if landing_flat.length() > 1.0 and tangent.y < -0.1 and pre_v.y < 0.0 and tangent.dot(landing_flat) > 0.0 and _floor_only_landing(pre_v):
			var old := velocity.slide(floor_n)
			if tangent.length() > old.length():
				velocity = old.lerp(tangent, t.slope_landing_transfer)
				landing_speed_retained += maxf(0.0, velocity.length() - old.length())
	jetting = false
	hopped = false
	if down > t.hard_land:
		hard_landings += 1
		velocity *= 1.0 - t.land_loss
		model.impact_land()
		if rig != null:
			rig.add_shake(clampf(down / maxf(t.hard_land, 1.0) * 0.35 * sqrt(t.mass), 0.3, 1.0), -floor_n * down)
		var heavy := t.mass > 1.5
		if not is_rival:
			Game.style_event.emit("STOMP" if heavy else "HARD LANDING", 0.0)
		model.land_dust(floor_n, pre_v, clampf(down / maxf(t.hard_land, 1.0) * sqrt(t.mass) * 0.8, 0.6, 1.8))
		Sfx.race_audio.body(self, "land_hard")
	elif air_t > 0.5:
		model.land_dust(floor_n, pre_v, 0.35)
		if not is_rival:
			Game.style_event.emit("CLEAN LANDING", 0.0)
		Sfx.race_audio.body(self, "land")
	# Landing badly sideways spins you out.
	var flat := pre_v - floor_n * pre_v.dot(floor_n)
	if flat.length() > 30.0 and rad_to_deg(flat.normalized().angle_to(heading)) > 70.0:
		_crash(global_position, -flat.normalized(), pre_v)


func _crash(at: Vector3, wn: Vector3, pre_v: Vector3, wall := false) -> void:
	var t := tuning
	crashes += 1
	var spd := pre_v.length()
	var along := pre_v - wn * pre_v.dot(wn)
	var dir := along.normalized() if along.length() > 1.0 else wn
	velocity = dir * spd * t.crash_keep + wn * 6.0
	if wall:
		var severity := maxf(0.0, -pre_v.dot(wn)) / t.crash_speed
		var covered := _pay_impact(t.impact_charge_cost * severity)
		# Keep additional tangential momentum only; a head-on crash still stops you.
		var keep := lerpf(t.crash_keep, 1.0, t.armor_cushion * covered)
		velocity = along * keep + wn * 6.0
	_cancel_side()
	_cancel_hybrid()
	_cancel_melee()
	yaw_applied = 0.0
	spin_t = 0.0 if active_recovery else t.spin_time
	drifting = false
	jetting = false
	if rig != null:
		rig.add_shake(clampf(spd / maxf(t.crash_speed, 1.0) * 0.45, 0.45, 1.0), pre_v - velocity)
	MachineFx.of(self).crash(at, wn, pre_v, model.hit_steel, model.mat_shell.albedo_color, global_position.y)
	if not is_rival:
		Game.style_event.emit("CRASH", 0.0)
		Sfx.play("crash", at)
	else:
		Sfx.play("rival_crash", at)
	crashed.emit()


func _track(_dt: float) -> void:
	if course == null:
		return
	progress_s = course.nearest_s(global_position, progress_s)
	var fwd := course.forward(progress_s)
	var flat := Vector3(velocity.x, 0, velocity.z)
	wrong_way = flat.length() > 12.0 and flat.normalized().dot(Vector3(fwd.x, 0, fwd.z).normalized()) < -0.4
	max_height = maxf(max_height, global_position.y - course.center(progress_s).y)


func _orient_model(dt: float) -> void:
	var up := floor_n if grounded else floor_n.lerp(Vector3.UP, 0.5).normalized()
	var fwd := (heading - up * heading.dot(up)).normalized()
	if fwd.length() < 0.1:
		fwd = Vector3.FORWARD
	# Lean into the turn (and the slide).
	var spd := speed()
	var want_lean := 0.0 if grinding() else -steer_in * clampf(spd / 60.0, 0.0, 1.0) * (0.55 if drifting else 0.32)
	lean = lerpf(lean, want_lean, 1.0 - exp(-6.0 * dt))
	var b := Basis.looking_at(fwd, up)
	b = b.rotated(fwd, lean)
	if spin_t > 0.0:
		var k := 1.0 - spin_t / tuning.spin_time
		b = b.rotated(up, k * TAU * 1.25)
	model.global_transform = Transform3D(b, global_position)


func is_alive() -> bool:
	return not _destroyed and armor_charge > 0.0


func aim_center() -> Vector3:
	return global_position + Vector3.UP * 2.2


## Reset only scenario state; preserve the selected frame, tuning and experiments.
func reset_lab_state(xf: Transform3D, spd: float, on_ground: bool) -> void:
	place_at(xf, spd)
	grounded = on_ground
	floor_n = Vector3.UP

	drift_t = 0.0
	air_t = 0.0
	hold_t = 0.0
	hopped = false
	drift_release_t = 0.0
	_brake_prev = 0.0
	brake_pressed = false
	reset_held_t = 0.0
	jump_held = false
	jump_pressed = false
	boost_held = false
	boosting = false
	throttle_in = 0.0
	steer_in = 0.0
	brake_in = 0.0
	_on_wall = false
	_scrape_msg_t = 0.0
	_land_vy = 0.0
	slope_speed_gained = 0.0
	slope_speed_lost = 0.0
	landing_speed_retained = 0.0
	slip = 0.0
	lean = 0.0
	boost_spent = 0.0
	armor_boost_spent = 0.0
	deaths = 0
	_contact_ticks.clear()
	contact_hits = 0
	melee_attempts = 0
	reflex_hits = 0
	ranged_presses = 0
	ranged_shots = 0
	ranged_hits = 0
	ranged_spent = 0.0
	ranged_ready_seconds = 0.0
	ranged_ready_windows = 0
	ranged_lock_acquisitions = 0
	ranged_lateral_delta_v = 0.0
	ranged_cd = 0.0
	melee_presses = 0
	blade_attempts = 0
	blade_hits = 0
	blade_opportunities = 0
	blade_ready = false
	attack_ready_windows = 0
	attack_ready_seconds = 0.0
	melee_hits = 0
	melee_spent = 0.0
	melee_event = ""
	melee_event_t = 0.0
	shunt_contacts = 0
	last_contact_closing = 0.0
	last_contact_delta_v = Vector3.ZERO
	side_count = 0
	side_spent = 0.0
	hybrid_sustain_spent = 0.0
	slide_speed_lost = 0.0
	side_in = 0.0
	vector_in = Vector2.ZERO
	impact_spent = 0.0
	fuel_regained = 0.0
	armor_regained = 0.0
	crashes = 0
	scrapes = 0
	hard_landings = 0
	falls = 0
	max_height = 0.0
	top_air = 0.0
	_orient_model(0.0)
	model.reset_physics_interpolation()
	if rig != null:
		rig.reset_lab_camera()
