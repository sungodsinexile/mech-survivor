class_name FlightTuning
extends Resource
## Every number that shapes flight, combat and tempo. Edit res://data/flight_tuning.tres
## or live with F1 / Select (Save writes back to the .tres).

@export_group("Frame")
@export_range(100, 5000, 10) var ap_max := 1000.0

@export_group("Flight")
## Stick pushed a little: cruise. Past boost_threshold: boost. No button needed.
@export_range(1, 120, 0.5) var cruise_speed := 30.0
@export_range(5, 250, 0.5) var boost_speed := 80.0
@export_range(0.1, 1.0, 0.01) var boost_threshold := 0.6
@export_range(0.0, 0.5, 0.01) var stick_deadzone := 0.15
@export_range(1, 300, 0.5) var accel := 75.0
## Letting go of the stick: coast down at this rate.
@export_range(1, 300, 0.5) var coast_decel := 30.0
## Holding L2 with the stick centered: hard brake.
@export_range(1, 400, 1) var brake_decel := 140.0
## Speed above your current top (kills, drift boosts, letting off) bleeds off at this rate.
@export_range(1, 200, 0.5) var overspeed_decay := 9.0
## Turning rate (deg/s) at cruise and at full boost speed. In between it blends.
@export_range(30, 1440, 10) var turn_rate_slow := 360.0
@export_range(10, 720, 5) var turn_rate_fast := 120.0
@export_range(60, 180, 1) var brake_angle := 140.0
## At max tempo your top speed is multiplied by (1 + this).
@export_range(0, 2, 0.05) var tempo_speed_bonus := 0.6
@export_range(30, 1440, 10) var body_turn_speed := 900.0

@export_group("Dodge, drift, brake (L2)")
@export_range(0, 120, 0.5) var dodge_speed := 35.0
@export_range(0.05, 1, 0.01) var dodge_time := 0.25
@export_range(0, 1, 0.01) var dodge_iframes := 0.3
@export_range(0, 2, 0.01) var dodge_cooldown := 0.3
## Hold L2 this long to drift (with stick) or brake (stick centered).
@export_range(0, 0.5, 0.01) var drift_hold := 0.15
## While drifting your body swings toward the stick this fast (deg/s)...
@export_range(60, 1440, 10) var drift_turn_rate := 480.0
## ...while your momentum follows only this fast: you slide.
@export_range(0, 360, 5) var drift_grip := 45.0
@export_range(0, 100, 0.5) var drift_drag := 6.0
## Releasing a drift fires you along your new heading, +this much speed per 90° you turned
## (max 1.5×). Drifting in a straight line gives nothing, so it can't be spammed for free speed.
@export_range(0, 100, 0.5) var drift_boost := 28.0
@export_range(0, 90, 1) var drift_min_angle := 25.0

@export_group("Crash")
## Hitting a wall with more than this much speed INTO it (m/s) is a crash. Glancing hits just slide.
@export_range(10, 200, 1) var crash_speed := 55.0
@export_range(0, 1, 0.05) var crash_keep_speed := 0.45
@export_range(0, 1, 0.01) var crash_stun := 0.2

@export_group("Getting hit")
## A hit staggers you (no control) and knocks the speed out of you: keep only this fraction.
@export_range(0, 1.5, 0.01) var hit_stun := 0.4
@export_range(0, 1, 0.05) var hit_keep_speed := 0.25
@export_range(0, 60, 1) var hit_knockback := 14.0

@export_group("Perfect dodge / witch time")
## Dodging through an attack (shot, charge, bash) slows every enemy and enemy shot.
@export_range(0, 6, 0.1) var witch_time := 2.5
@export_range(0.05, 1, 0.01) var witch_slow := 0.25
@export_range(0, 10, 0.1) var witch_cooldown := 1.0

@export_group("Soft lock")
## Attacks go to the best on-screen enemy in the direction you push the stick (camera
## direction if centered) within this range. R3 hard lock overrides it.
@export_range(10, 200, 1) var soft_lock_range := 70.0
## How much distance counts against angle when picking (degrees per meter).
@export_range(0, 5, 0.05) var soft_lock_distance_weight := 0.6

@export_group("Kill boost")
## Killing an enemy adds speed: its max HP × this (m/s), capped.
@export_range(0, 1, 0.01) var kill_boost_per_hp := 0.12
@export_range(0, 100, 1) var kill_boost_max := 32.0
## When locked on, a kill swings your heading this fraction toward the next enemy (0-1).
@export_range(0, 1, 0.05) var kill_retarget_turn := 0.4
@export_range(10, 300, 5) var kill_retarget_range := 110.0

@export_group("Melee")
## Damage = (melee_base + melee_per_speed × max(0, impact speed − melee_free_speed)) × tempo × move.
## Impact speed is your closing speed, or the momentum you entered the combo with
## (decaying per hit), whichever is higher: so mashing after a fast entry still hits hard.
@export_range(0, 200, 1) var melee_base := 10.0
@export_range(0, 10, 0.05) var melee_per_speed := 1.6
@export_range(0, 60, 0.5) var melee_free_speed := 15.0
@export_range(0, 1, 0.01) var momentum_keep_per_hit := 0.88
@export_range(2, 120, 0.5) var dash_range := 50.0
@export_range(0, 150, 1) var dash_min_speed := 26.0
@export_range(0, 60, 0.5) var dash_bonus := 10.0
@export_range(1, 12, 0.1) var reach := 4.5
@export_range(0.1, 2, 0.05) var combo_window := 0.9
## Time between mashed attacks (s). Lower = faster button mashing.
@export_range(0.02, 0.5, 0.01) var attack_recovery := 0.13
@export_range(5, 200, 1) var launch_speed := 40.0
@export_range(0, 2, 0.05) var launch_per_speed := 0.5
@export_range(0, 0.3, 0.005) var hitstop_base := 0.03

@export_group("Tiers")
## Tempo at or above these makes every attack stronger (same job, bigger).
@export_range(0, 100, 1) var tier2_tempo := 40.0
@export_range(0, 100, 1) var tier3_tempo := 80.0

@export_group("Energy + heavy attacks (hold a face button)")
## Tap a face button = free light attack. Hold it = heavy attack, which costs EN.
## EN refills slowly while enemies are close, fast once you're clear of them (and
## faster the faster you fly), and kills / perfect dodges refund some: so you dive
## in, spend, peel off to vent and build speed, and come back in.
@export_range(10, 300, 1) var en_max := 100.0
## How long you hold a face button before it becomes the heavy version (s).
@export_range(0.08, 0.6, 0.01) var hold_time := 0.22
@export_range(0, 100, 1) var cost_vanish := 35.0
@export_range(0, 100, 1) var cost_wave := 35.0
@export_range(0, 100, 1) var cost_meteor := 40.0
@export_range(0, 100, 1) var cost_tornado := 35.0
## EN per second with an enemy within en_clear_distance, and with none.
@export_range(0, 60, 0.5) var en_regen_near := 5.0
@export_range(0, 120, 0.5) var en_regen_clear := 30.0
@export_range(5, 150, 1) var en_clear_distance := 40.0
## Extra EN per second at boost speed (scales with your speed).
@export_range(0, 60, 0.5) var en_regen_speed := 10.0
@export_range(0, 60, 0.5) var en_per_kill := 12.0
@export_range(0, 60, 0.5) var en_per_perfect_dodge := 20.0
## ✕ hold VANISH: blink range.
@export_range(10, 200, 1) var vanish_range := 90.0
## ○ KICK: you kick off the enemy, rebounding at this fraction of your entry speed
## (at least kickoff_min) back and up: your way out.
@export_range(0, 1.5, 0.05) var kickoff_speed := 0.6
@export_range(0, 100, 1) var kickoff_min := 30.0
## □ hold BLADE WAVE reach and half-angle.
@export_range(10, 200, 1) var wave_range := 70.0
@export_range(2, 60, 1) var wave_cone := 20.0
## △ hold METEOR shockwave radius, and how long a shattered shield stays down.
@export_range(2, 40, 0.5) var meteor_radius := 14.0
@export_range(0.5, 15, 0.5) var shatter_time := 5.0

@export_group("Machine gun (R2)")
@export_range(0.01, 1, 0.005) var gun_interval := 0.07
@export_range(0, 50, 0.5) var gun_damage := 3.0
@export_range(20, 800, 5) var gun_speed := 320.0
@export_range(0, 10, 0.1) var gun_spread := 1.5
@export_range(10, 400, 5) var gun_range := 160.0
## The gun can't kill: it wears enemies down to this fraction of HP, leaving them BROKEN.
## A broken enemy's next melee hit always launches and does ×broken_bonus damage.
@export_range(0, 1, 0.01) var gun_floor := 0.12
@export_range(1, 4, 0.05) var broken_bonus := 1.5

@export_group("Overdrive (L3)")
## Meter gained per point of melee damage dealt, per kill, per splat.
@export_range(0, 1, 0.005) var ult_per_damage := 0.05
@export_range(0, 50, 0.5) var ult_per_kill := 5.0
@export_range(0, 50, 0.5) var ult_per_splat := 4.0
@export_range(10, 400, 5) var ult_range := 140.0
@export_range(1, 20, 1) var ult_max_targets := 10
@export_range(0.5, 10, 0.1) var ult_damage_mult := 3.0

@export_group("Tempo")
## Tempo 0-100. Damage multiplier at max tempo is (1 + this).
@export_range(0, 4, 0.05) var tempo_damage_bonus := 1.5
@export_range(0, 60, 0.5) var tempo_decay := 8.0
@export_range(0, 5, 0.05) var tempo_decay_delay := 1.5
@export_range(0, 30, 0.5) var gain_speed := 3.0
@export_range(0, 30, 0.5) var gain_hit := 2.0
@export_range(0, 40, 0.5) var gain_kill := 7.0
@export_range(0, 40, 0.5) var gain_splat := 9.0
@export_range(0, 40, 0.5) var gain_close_call := 5.0
@export_range(0, 40, 0.5) var gain_perfect_dodge := 10.0
@export_range(0, 40, 0.5) var gain_skim := 7.0
@export_range(0, 40, 0.5) var gain_thread := 9.0
@export_range(0, 40, 0.5) var gain_drift := 6.0
@export_range(0, 100, 1) var hit_penalty := 18.0
@export_range(0, 100, 1) var crash_penalty := 12.0
@export_range(5, 200, 1) var skim_speed := 45.0
@export_range(1, 20, 0.25) var skim_distance := 7.0

@export_group("Camera")
@export_range(0.01, 1, 0.005) var mouse_sensitivity := 0.12
@export_range(30, 720, 5) var stick_sensitivity := 200.0
@export_range(2, 30, 0.1) var cam_distance := 11.0
@export_range(-5, 15, 0.1) var cam_height := 2.8
@export_range(30, 120, 0.5) var fov := 72.0
@export_range(30, 140, 0.5) var fov_fast := 100.0
@export_range(1, 60, 0.5) var cam_follow := 16.0
@export_range(1, 40, 0.5) var lock_cam_speed := 8.0
## When you're not touching the camera stick, it swings behind your flight path.
@export_range(0, 20, 0.1) var cam_auto_follow := 3.0
@export_range(0, 3, 0.05) var cam_auto_delay := 0.5
