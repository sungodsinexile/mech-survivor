class_name FlightTuning
extends Resource
## Every number that shapes flight, melee and tempo. Edit res://data/flight_tuning.tres
## or live with F1 (Save writes back to the .tres).

@export_group("Frame")
@export_range(100, 5000, 10) var ap_max := 1000.0

@export_group("Flight")
@export_range(1, 80, 0.5) var cruise_speed := 20.0
@export_range(5, 150, 0.5) var boost_speed := 48.0
@export_range(1, 200, 0.5) var accel := 45.0
@export_range(1, 200, 0.5) var boost_accel := 60.0
## Slowing down with no input.
@export_range(1, 200, 0.5) var decel := 30.0
## Speed above your current top (after a dash, a vanish, letting go of boost) bleeds off at this rate.
@export_range(1, 200, 0.5) var overspeed_decay := 14.0
## Turning rate (deg/s) when slow, and at full boost speed. In between it blends.
@export_range(30, 1440, 10) var turn_rate_slow := 540.0
@export_range(10, 720, 5) var turn_rate_fast := 150.0
## Asking for more than this angle off your heading brakes instead of turning.
@export_range(60, 180, 1) var brake_angle := 135.0
## At max tempo your top speed is multiplied by (1 + this).
@export_range(0, 2, 0.05) var tempo_speed_bonus := 0.5
## Body turns to face the camera (free) or the target (locked), deg/s.
@export_range(30, 1440, 10) var body_turn_speed := 720.0

@export_group("Dodge")
@export_range(0, 80, 0.5) var dodge_speed := 32.0
@export_range(0.05, 1, 0.01) var dodge_time := 0.28
@export_range(0, 1, 0.01) var dodge_iframes := 0.3
@export_range(0, 2, 0.01) var dodge_cooldown := 0.45

@export_group("Crash")
## Hitting a wall head-on faster than this (m/s) is a crash: lose speed and tempo.
@export_range(10, 150, 1) var crash_speed := 42.0

@export_group("Melee")
## Damage = (melee_base + melee_per_speed * max(0, closing speed - melee_free_speed)) * tempo multiplier.
## Closing speed = how fast you're moving into the target when the hit lands.
@export_range(0, 200, 1) var melee_base := 8.0
@export_range(0, 10, 0.05) var melee_per_speed := 2.2
@export_range(0, 60, 0.5) var melee_free_speed := 15.0
## How far the homing dash reaches (plus a bit more the faster you're going).
@export_range(2, 80, 0.5) var dash_range := 28.0
## The dash flies at your current speed + dash_bonus, never slower than dash_min_speed.
## Keep these low: the point is that YOUR speed is the damage.
@export_range(0, 150, 1) var dash_min_speed := 18.0
@export_range(0, 40, 0.5) var dash_bonus := 8.0
@export_range(1, 10, 0.1) var reach := 4.5
## Hits within this window chain; the 3rd hit launches.
@export_range(0.1, 2, 0.05) var combo_window := 0.7
## Any hit with closing speed above this launches regardless of combo.
@export_range(5, 150, 1) var launch_closing_speed := 42.0
@export_range(5, 150, 1) var launch_speed := 36.0
@export_range(0, 2, 0.05) var launch_per_speed := 0.45
@export_range(0, 0.3, 0.005) var hitstop_base := 0.04

@export_group("Vanish")
## Blink ahead of a launched enemy and spike it back the way it came (or into the ground).
@export_range(0, 100, 1) var vanish_cost := 25.0
@export_range(0, 100, 1) var vanish_min_tempo := 40.0

@export_group("Tempo")
## Tempo 0-100. Damage multiplier at max tempo is (1 + this).
@export_range(0, 4, 0.05) var tempo_damage_bonus := 1.5
@export_range(0, 60, 0.5) var tempo_decay := 10.0
@export_range(0, 5, 0.05) var tempo_decay_delay := 1.5
@export_range(0, 30, 0.5) var gain_speed := 4.0
@export_range(0, 30, 0.5) var gain_hit := 3.0
@export_range(0, 40, 0.5) var gain_kill := 8.0
@export_range(0, 40, 0.5) var gain_splat := 10.0
@export_range(0, 40, 0.5) var gain_close_call := 6.0
@export_range(0, 40, 0.5) var gain_perfect_dodge := 12.0
@export_range(0, 40, 0.5) var gain_skim := 8.0
@export_range(0, 40, 0.5) var gain_thread := 10.0
@export_range(0, 40, 0.5) var gain_vanish := 6.0
@export_range(0, 100, 1) var hit_penalty := 20.0
@export_range(0, 100, 1) var crash_penalty := 15.0
## Skimming: flying faster than this within skim_distance of a surface.
@export_range(5, 100, 1) var skim_speed := 30.0
@export_range(1, 15, 0.25) var skim_distance := 5.0

@export_group("Camera")
@export_range(0.01, 1, 0.005) var mouse_sensitivity := 0.12
@export_range(30, 720, 5) var stick_sensitivity := 220.0
@export_range(2, 30, 0.1) var cam_distance := 10.0
@export_range(-5, 15, 0.1) var cam_height := 2.6
@export_range(30, 120, 0.5) var fov := 72.0
@export_range(30, 140, 0.5) var fov_fast := 96.0
@export_range(1, 60, 0.5) var cam_follow := 14.0
## How fast the locked camera swings to frame the target.
@export_range(1, 40, 0.5) var lock_cam_speed := 9.0
