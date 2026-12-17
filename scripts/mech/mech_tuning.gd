class_name MechTuning
extends Resource
## Every number that shapes how the mech moves. Edit res://data/mech_tuning.tres
## in the Inspector, or live in-game with the F1 panel (its Save button writes
## back to the .tres). Parts multiply some of these (see Loot.PART_ARCHETYPES).

@export_group("Frame")
@export_range(200, 5000, 10) var ap_max := 1600.0
## Total weight of weapons + parts you can carry before speed suffers.
@export_range(20, 200, 1) var load_capacity := 60.0
## How hard overweight hurts: speed multiplier = 1 - overweight_fraction * this.
@export_range(0, 4, 0.05) var overweight_penalty := 1.5

@export_group("Walk")
@export_range(1, 30, 0.1) var walk_speed := 9.0
@export_range(1, 150, 0.5) var walk_accel := 30.0
@export_range(1, 150, 0.5) var walk_decel := 40.0
## How fast the body turns to face the camera direction (deg/s).
@export_range(30, 1440, 10) var body_turn_speed := 540.0

@export_group("Ground boost")
## Off = Shift toggles boost on/off instead of holding it.
@export var boost_hold_to_boost := true
@export_range(5, 80, 0.5) var boost_speed := 26.0
@export_range(1, 200, 0.5) var boost_accel := 38.0
## Instant speed burst when boost engages (the Armored Core "kick").
@export_range(0, 40, 0.5) var boost_kick := 12.0
## How fast a boosting mech can carve its direction (deg/s). Lower = more drift.
@export_range(20, 720, 5) var boost_turn_rate := 170.0
## Asking to go more than this far off your current heading brakes instead of carving.
@export_range(60, 180, 1) var boost_brake_angle := 120.0
## Deceleration from boost speed back to walk speed after releasing boost (the skid).
@export_range(1, 150, 0.5) var boost_release_decel := 20.0
@export_range(0, 60, 0.5) var boost_en_drain := 6.0
@export_range(0, 40, 0.5) var boost_start_en_cost := 4.0

@export_group("Jump")
@export_range(5, 80, 0.5) var gravity := 32.0
@export_range(0, 40, 0.1) var jump_velocity := 12.0
@export_range(0, 60, 0.5) var air_accel := 12.0
@export_range(10, 150, 1) var max_fall_speed := 55.0
@export_range(0, 0.4, 0.01) var coyote_time := 0.1
@export_range(0, 0.4, 0.01) var jump_buffer := 0.12

@export_group("Jump boost")
## Hold jump this long after a ground jump before thrusters fire. In the air, pressing jump fires them at once.
@export_range(0, 0.6, 0.01) var jump_boost_delay := 0.16
## Upward thrust (gravity still applies, so net lift = this - gravity).
@export_range(0, 200, 1) var jump_boost_accel := 62.0
@export_range(0, 50, 0.5) var jump_boost_max_rise := 12.0
## Total thruster time per flight. Refills when you land and let go of jump.
@export_range(0.1, 8, 0.05) var jump_boost_max_time := 1.6
@export_range(0, 120, 0.5) var jump_boost_en_drain := 40.0
## Holding boost in the air: horizontal thrust.
@export_range(0, 80, 0.5) var air_boost_speed := 21.0
@export_range(0, 150, 0.5) var air_boost_accel := 26.0

@export_group("Landing")
## Falling faster than this (m/s) causes a hard landing stagger.
@export_range(5, 80, 0.5) var hard_landing_speed := 30.0
@export_range(0, 1.5, 0.01) var hard_landing_stun := 0.3

@export_group("Energy")
@export_range(10, 500, 1) var en_max := 100.0
@export_range(0, 200, 0.5) var en_regen := 42.0
@export_range(0, 3, 0.05) var en_regen_delay := 0.5
## After running dry, boost is locked until EN refills to this fraction.
@export_range(0, 1, 0.01) var overheat_recover_frac := 0.4
@export_range(0, 5, 0.05) var overheat_regen_delay := 1.4

@export_group("Camera")
@export_range(0.01, 1, 0.005) var mouse_sensitivity := 0.12
@export_range(30, 720, 5) var stick_sensitivity := 200.0
@export_range(2, 25, 0.1) var cam_distance := 10.5
@export_range(0, 10, 0.05) var cam_height := 6.2
@export_range(-5, 5, 0.05) var cam_shoulder := 0.8
@export_range(30, 120, 0.5) var fov := 70.0
@export_range(30, 130, 0.5) var boost_fov := 82.0
## Higher = camera sticks tighter to the mech. Lower = more speed-lag.
@export_range(1, 60, 0.5) var cam_follow_lag := 16.0
## Soft lock: enemies within this many degrees of the crosshair get targeted (with lead).
@export_range(0, 20, 0.25) var aim_assist_deg := 5.0
