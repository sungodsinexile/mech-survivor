class_name FrameStats
extends Resource
## A frame's driving numbers. Every one is live in the Esc menu → Frame tuning.
## Two presets so far (the user's archetypes, Dec 20):
##   LIGHT: accelerates fast, turns in sharp, floats on its jets, but it's twitchy
##          (less grip: steer too hard and it slides), and a wall hurts it more.
##   HEAVY: slow to get its mass up to speed, planted grip but slow to turn in
##          (it runs wide), short jets, shrugs off scrapes. (Slams come with P2.)
## Speeds are m/s (x3.6 for km/h).

@export var frame_id := "light"

@export_group("Speed")
## Top speed on the road at full throttle.
@export_range(30, 200, 1) var top_speed := 94.0
## Acceleration from a standstill (m/s²).
@export_range(1, 120, 0.5) var accel := 40.0
## How long the pull lasts toward top speed: higher keeps pulling hard near the top.
@export_range(0.3, 5, 0.05) var accel_falloff := 1.3
## Slowing when you let go of the throttle (m/s²).
@export_range(0, 40, 0.5) var coast_drag := 6.0
## L2 brake (m/s²).
@export_range(5, 150, 1) var brake := 50.0

## Deceleration above base top speed (m/s²); unchanged from the old fixed value.
@export_range(0, 40, 0.5) var overspeed_drag := 9.0

@export_group("Steering")
## Turn rate at walking pace (rad/s).
@export_range(0.2, 6, 0.05) var turn_low := 2.6
## Turn rate at top speed (rad/s): lower = harder to hold a line at speed.
@export_range(0.1, 4, 0.05) var turn_high := 1.0
## Sideways grip (m/s²). Low grip slides: twitchy, on the edge.
@export_range(5, 200, 1) var grip := 40.0
## Speed lost per m/s of slide, per second.
@export_range(0, 3, 0.05) var slide_scrub := 0.45

## Fraction of steering above the available grip that is suppressed (normal skating only).
@export_range(0, 1, 0.05) var steer_saturation := 0.65
## Rate at which yaw velocity changes (rad/s²); zero retains instant response.
@export_range(0, 30, 0.5) var yaw_accel := 0.0

@export_group("Road contact")
## How hard the frame is pulled onto the road, on top of gravity (m/s²). A crest that
## falls away faster than gravity + hold can follow throws you. Mass alone would not do
## this: real gravity treats every weight alike, so it is a number per frame.
@export_range(0, 200, 1) var road_hold := 30.0
## How far the road may drop out from under you before you count as airborne (m).
## Soaks up small bumps.
@export_range(0, 1.5, 0.05) var suspension_travel := 0.35
## How much road load changes grip: 0 = never, 1 = fully (dips grip, crests slip).
@export_range(0, 1, 0.05) var load_grip := 0.5

@export_group("Slope momentum")
## Fraction of air gravity applied tangentially to the road. Zero restores legacy ground handling.
@export_range(0, 1, 0.05) var slope_gravity_scale := 0.80
## Downhill overspeed drag ramps up across this fraction of base speed (scaled by grade).
@export_range(0, 0.5, 0.01) var slope_speed_band := 0.35
## Preserve the incoming tangent velocity when matching a descending landing. Zero restores legacy landing.
@export_range(0, 1, 0.05) var slope_landing_transfer := 1.0

@export_group("Drift")
## Hold L2 and steer: the body swings faster than you travel.
@export_range(0.2, 6, 0.05) var drift_turn := 2.1
@export_range(0, 80, 1) var drift_min_speed := 28.0

## Orientation drift uses normal grip times this factor.
@export_range(0.1, 1, 0.05) var power_slide_grip := 0.8
## Relative slide scrub; 1 = same loss as normal skating.
@export_range(0.25, 2, 0.05) var power_slide_scrub := 1.0

@export_group("Booster (jets)")
## Seconds of jet thrust in a full tank.
@export_range(0.1, 6, 0.05) var fuel_max := 2.4
## ✕ tap: hop speed (m/s up).
@export_range(0, 30, 0.5) var jump_speed := 10.0
## Hold ✕ in the air: upward thrust (gravity is below).
@export_range(0, 120, 1) var jet_lift := 44.0
## Forward push while jetting with the throttle held (m/s²).
@export_range(0, 40, 0.5) var jet_push := 6.0
## Steering in the air, as a fraction of on the ground.
@export_range(0, 1.5, 0.05) var air_turn := 0.45
@export_range(5, 80, 0.5) var gravity := 30.0

@export_group("Sustained boost")
## Extra forward acceleration applied while the boost button is held (m/s²).
@export_range(0, 100, 0.5) var sustain_accel := 40.0
## Seconds-of-jet capacity burned per second of full boost.
@export_range(0.1, 3, 0.05) var sustain_burn := 1.0
## Upper forward speed while using sustained thrust, relative to top_speed.
@export_range(1.0, 1.6, 0.01) var sustain_speed_factor := 1.18

@export_group("Lateral thrust")
## Total sideways velocity added by a full shunt (m/s), before grip acts.
@export_range(0, 45, 0.5) var side_delta_v := 18.0
## Duration over which the impulse is delivered.
@export_range(0.06, 0.5, 0.01) var side_duration := 0.18
## Energy units paid on activation; no refund if interrupted.
@export_range(0.05, 2, 0.05) var side_cost := 0.35
@export_range(0.1, 3, 0.05) var side_cooldown := 0.8
## Grip during the shunt relative to ordinary grip; returns immediately after thrust.
@export_range(0.1, 1, 0.05) var side_grip_factor := 0.35

@export_group("Hybrid vectoring")
## Extra initial acceleration, on top of held thrust, linearly decaying to zero.
@export_range(0, 240, 1) var hybrid_kick_accel := 120.0
@export_range(0.03, 0.6, 0.01) var hybrid_falloff := 0.18
@export_range(0, 120, 0.5) var hybrid_sustain_accel := 40.0
@export_range(0.05, 2, 0.05) var hybrid_ignition_cost := 0.30
@export_range(0.1, 3, 0.05) var hybrid_sustain_burn := 1.0
@export_range(0.2, 3, 0.05) var hybrid_ignition_cooldown := 0.8
## How long the stick must remain neutral before a fresh ignition is eligible.
@export_range(0.05, 0.5, 0.01) var hybrid_rearm_time := 0.12

@export_group("Resources")
## Independent armor reserve (same charge units as energy).
@export_range(0.1, 6, 0.05) var armor_max := 1.2
## Absolute charge regenerated per second, independent of capacity.
@export_range(0, 0.9, 0.005) var energy_recharge_rate := 0.15
## Armor recharge uses the same units, but can be tuned separately.
@export_range(0, 0.9, 0.005) var armor_recharge_rate := 0.15
## Seconds of clean driving before either pool can regenerate after an impact.
@export_range(0, 4, 0.05) var resource_recharge_delay := 0.75
## Absolute armor charge spent on a wall impact at crash_speed.
@export_range(0, 3, 0.001) var impact_charge_cost := 0.528
## Maximum extra collision loss absorbed by charged armor (not normal momentum).
@export_range(0, 0.9, 0.05) var armor_cushion := 0.5
## Absolute armor charge per second spent when grinding against a wall.
@export_range(0, 1.8, 0.001) var grind_charge_cost := 0.096

@export_group("Weight")
## Minimum speed into the wall for a crash.
@export_range(5, 80, 1) var crash_speed := 24.0
## Minimum approach angle from the wall, measured in plan view. Zero restores speed-only crashes.
@export_range(0, 80, 1) var crash_angle_deg := 45.0
## A scrape right at the crash threshold costs this fraction of your speed.
@export_range(0, 0.6, 0.01) var scrape_loss := 0.14
## Grinding along a wall slows you this much (m/s²).
@export_range(0, 80, 1) var scrape_grind := 18.0
## Speed you keep after a crash.
@export_range(0, 1, 0.01) var crash_keep := 0.25
## Seconds spun out after a crash.
@export_range(0.1, 3, 0.05) var spin_time := 0.9
## Landing this fast (m/s down) is a hard landing...
@export_range(5, 80, 1) var hard_land := 22.0
## ...and costs this fraction of your speed.
@export_range(0, 0.6, 0.01) var land_loss := 0.18
## Heavier frames bump others further (P2) and are pushed less.
@export_range(0.3, 5, 0.05) var mass := 1.0

@export_group("Combat experiment")
## Relative multiplier on the pair impulse (average of both frames).
@export_range(1, 4, 0.05) var contact_impulse_scale := 1.8
## Forward motion lost at a nominal 8 m/s impact delta-v.
@export_range(0, 0.45, 0.01) var contact_scrub := 0.14
## Lowest grip fraction inflicted at full severity; steering remains available.
@export_range(0.15, 1, 0.05) var contact_grip_floor := 0.35
@export_range(0, 2, 0.05) var contact_recovery := 0.65
## Contextual shove: prepaid energy; a miss does not refund it.
@export_range(0.05, 2, 0.05) var melee_cost := 0.35
## Initial search distance; the actual limb must reach the target at strike time.
@export_range(2.6, 6, 0.1) var melee_range := 4.2
## Equal-mass shove velocity transfer (m/s), mass scales both participants.
@export_range(1, 30, 0.5) var melee_impulse := 12.0
@export_range(0.4, 3, 0.05) var melee_cooldown := 0.8
## Forward blade envelope, measured from frame center at strike time.
@export_range(3.5, 12, 0.25) var blade_reach := 7.5
@export_range(1, 5, 0.25) var blade_width := 3.0
@export_range(0.05, 2, 0.05) var blade_cost := 0.45
## Equal-mass lateral transfer; blade actuator recoil is deliberately reduced.
@export_range(1, 30, 0.5) var blade_impulse := 16.0
@export_range(0, 1, 0.05) var blade_recoil := 0.25
## Reflex shove uses existing side reach, impulse and cooldown, with reduced recoil.
@export_range(0, 1, 0.05) var reflex_recoil := 0.35
## Forward projectile experiments. All spend energy only.
@export_range(0.05, 2, 0.05) var ranged_cost := 0.55
@export_range(20, 200, 5) var ranged_reach := 120.0
@export_range(150, 600, 25) var ranged_speed := 350.0
@export_range(0.3, 4, 0.1) var ranged_cooldown := 1.2
@export_range(1, 30, 0.5) var ranged_disruption := 12.0
@export_range(0, 1.5, 0.05) var ranged_damage := 0.35
## Forward lock-on half-angle (degrees), with 5 degrees of retention hysteresis.
@export_range(5, 45, 1) var ranged_lock_angle := 22.0
## Actual lateral velocity imparted to a unit-mass frame, not the capped grip debuff.
@export_range(0, 40, 0.5) var ranged_knockback := 20.0


static func preset(id: String) -> FrameStats:
	var f := FrameStats.new()
	f.frame_id = id
	if id == "light":
		f.road_hold = 10.0
	if id == "medium":
		f.armor_max = 2.4
	if id == "heavy":
		f.armor_max = 3.6
		f.impact_charge_cost = 0.44
		f.grind_charge_cost = 0.08
		f.accel_falloff = 2.3
		f.coast_drag = 4.0
		f.brake = 42.0
		f.turn_low = 1.5
		f.turn_high = 0.55
		f.grip = 50.0
		f.slide_scrub = 0.3
		f.drift_turn = 1.6
		f.jump_speed = 7.0
		f.jet_lift = 42.0
		f.jet_push = 4.0
		f.air_turn = 0.3
		f.gravity = 34.0
		f.road_hold = 60.0
		f.crash_speed = 34.0
		f.scrape_loss = 0.06
		f.scrape_grind = 9.0
		f.crash_keep = 0.4
		f.spin_time = 0.75
		f.hard_land = 32.0
		f.land_loss = 0.05
		f.mass = 2.2
		f.top_speed = 100.0
		f.accel = 19.0
		f.fuel_max = 2.0
		f.overspeed_drag = 7.0
		f.side_delta_v = 14.0
		f.hybrid_kick_accel = 100.0
		f.hybrid_sustain_accel = 35.0
	return f


func display_name() -> String:
	return frame_id.to_upper()


## Shared by real skating and the predictive pilots' approximate ground rollout.
## This is gravity, not road hold: increasing adhesion cannot create downhill thrust.
func slope_acceleration(n: Vector3) -> Vector3:
	return (Vector3.DOWN * gravity * slope_gravity_scale).slide(n)


## Keep the flat-road boost economy unchanged. On a downhill line only, ramp
## overspeed drag in over a grade-dependent band, with enough drag at its end
## to prevent steep slopes from providing unbounded passive acceleration.
func ground_overspeed_drag(v: Vector3, n: Vector3) -> float:
	var speed := v.length()
	if speed <= top_speed:
		return 0.0
	var downhill := slope_acceleration(n).dot(v / speed)
	if downhill <= 0.0 or slope_speed_band <= 0.0 or gravity <= 0.0:
		return overspeed_drag
	var grade := clampf(-v.y / speed, 0.0, 1.0)
	var band := top_speed * slope_speed_band * minf(1.0, grade * 5.0)
	if band < 0.001:
		return overspeed_drag
	var friction := maxf(overspeed_drag, downhill + 1.0)
	return friction * clampf((speed - top_speed) / band, 0.0, 1.0)


## The passive downhill equilibrium bonus from the same drag law, not a
## rolling target based on current speed. Flat/uphill/air retain the old cap.
const RESOURCE_SAFETY_FACTOR := 2.0 # generous experimental paid-thrust ceiling, not cruise speed

func boost_speed_ceiling(travel: Vector3, n: Vector3) -> float:
	if Game.boost_speed_mode == "resource":
		return top_speed * RESOURCE_SAFETY_FACTOR
	var cap := top_speed * sustain_speed_factor
	var dir := travel.slide(n).normalized()
	var downhill := slope_acceleration(n).dot(dir)
	if downhill <= 0.0 or slope_speed_band <= 0.0 or gravity <= 0.0:
		return cap
	var grade := clampf(-dir.y, 0.0, 1.0)
	var band := top_speed * slope_speed_band * minf(1.0, grade * 5.0)
	if band < 0.001:
		return cap
	return cap + band * downhill / maxf(overspeed_drag, downhill + 1.0)


## Directional room for paid vector thrust. Never erase earned overspeed;
## braking/correction remains available above the local ceiling.
func hybrid_speed_room(velocity: Vector3, direction: Vector3, n: Vector3) -> float:
	var v := velocity.slide(n)
	var d := direction.slide(n).normalized()
	if d.is_zero_approx():
		return 0.0
	var cap := maxf(boost_speed_ceiling(v if not v.is_zero_approx() else d, n), v.length())
	var along := v.dot(d)
	var room := maxf(0.0, -along + sqrt(maxf(0.0, along * along + cap * cap - v.length_squared())))
	# Avoid phantom burn from float32 rounding at a ceiling.
	return room if room > 0.0001 else 0.0
