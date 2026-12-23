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

@export_group("Drift")
## Hold L2 and steer: the body swings faster than you travel.
@export_range(0.2, 6, 0.05) var drift_turn := 2.1
@export_range(1, 100, 0.5) var drift_grip := 11.0
@export_range(0, 80, 1) var drift_min_speed := 28.0

## Momentum-only A/B comparator: turn off to use the original absolute drift grip and scrub.
@export var orientation_drift := true
## Orientation drift uses normal grip times this factor, NOT legacy drift_grip.
@export_range(0.1, 1, 0.05) var power_slide_grip := 0.8
## Relative slide scrub in momentum mode; 1 = same loss as normal skating.
@export_range(0.25, 2, 0.05) var power_slide_scrub := 1.0

@export_group("Booster (jets + quick boost)")
## Seconds of jet thrust in a full tank.
@export_range(0.1, 6, 0.05) var fuel_max := 2.4
## Tank refill per second while on the ground.
@export_range(0, 4, 0.05) var fuel_refill := 1.0
## ✕ tap: hop speed (m/s up).
@export_range(0, 30, 0.5) var jump_speed := 10.0
## Hold ✕ in the air: upward thrust (gravity is below).
@export_range(0, 120, 1) var jet_lift := 44.0
## Forward push while jetting with the throttle held (m/s²).
@export_range(0, 40, 0.5) var jet_push := 6.0
## Steering in the air, as a fraction of on the ground.
@export_range(0, 1.5, 0.05) var air_turn := 0.45
@export_range(5, 80, 0.5) var gravity := 30.0
## □: sidestep (or forward) dash speed.
@export_range(0, 80, 1) var qb_speed := 32.0
## What a quick boost costs from the tank (seconds of jet).
@export_range(0, 2, 0.05) var qb_cost := 0.5
@export_range(0.1, 3, 0.05) var qb_cooldown := 0.8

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
## Capacitor units paid on activation; no refund if interrupted.
@export_range(0.05, 2, 0.05) var side_cost := 0.35
@export_range(0.1, 3, 0.05) var side_cooldown := 0.8
## Grip during the shunt relative to ordinary grip; returns immediately after thrust.
@export_range(0.1, 1, 0.05) var side_grip_factor := 0.35

@export_group("Resource experiment")
## Fraction of capacity regenerated per second (separate and shared modes).
@export_range(0, 0.3, 0.005) var resource_recharge := 0.06
## Seconds of clean driving before the experiment can regenerate after an impact.
@export_range(0, 4, 0.05) var resource_recharge_delay := 0.75
## Fraction of capacity spent on a wall impact at crash_speed.
@export_range(0, 1, 0.01) var impact_cost := 0.22
## Maximum extra collision loss absorbed by charged armor (not normal momentum).
@export_range(0, 0.9, 0.05) var armor_cushion := 0.5
## Fraction of capacity per second spent when grinding against a wall.
@export_range(0, 0.3, 0.01) var grind_cost := 0.04

@export_group("Weight")
## Into-the-wall speed that wrecks you (below it you scrape along).
@export_range(5, 80, 1) var crash_speed := 24.0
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
## Contextual shove: prepaid capacitor charge; a miss does not refund it.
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


static func preset(id: String) -> FrameStats:
	var f := FrameStats.new()
	f.frame_id = id
	if id == "heavy":
		f.top_speed = 92.0
		f.accel = 17.0
		f.accel_falloff = 2.3
		f.coast_drag = 4.0
		f.brake = 42.0
		f.turn_low = 1.5
		f.turn_high = 0.55
		f.grip = 50.0
		f.slide_scrub = 0.3
		f.drift_turn = 1.6
		f.drift_grip = 18.0
		f.fuel_max = 1.15
		f.fuel_refill = 0.7
		f.jump_speed = 7.0
		f.jet_lift = 42.0
		f.jet_push = 4.0
		f.air_turn = 0.3
		f.gravity = 34.0
		f.qb_speed = 24.0
		f.qb_cost = 0.4
		f.qb_cooldown = 1.0
		f.crash_speed = 34.0
		f.scrape_loss = 0.06
		f.scrape_grind = 9.0
		f.crash_keep = 0.4
		f.spin_time = 0.75
		f.hard_land = 32.0
		f.land_loss = 0.05
		f.mass = 2.2
		if Game.handling_mode == "momentum":
			f.top_speed = 100.0
			f.accel = 19.0
			f.fuel_max = 2.0
			f.overspeed_drag = 7.0
			f.side_delta_v = 14.0
	return f


func display_name() -> String:
	return frame_id.to_upper()
