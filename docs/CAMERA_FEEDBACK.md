# Camera feedback — piloting lab experiment

## Rig

```
Player (CharacterBody3D)
└─ ChaseRig (Node3D, top_level, render-frame spring)
   └─ FeedbackPivot (local translation, pitch/yaw and roll)
      └─ ChaseCamera (Camera3D; dynamic FOV and existing style effects)
```

The root's equilibrium is the existing speed-dependent chase position, including
framing mode, right-stick orbit, slope follow and height. The root follows the
interpolated player pose, using semi-implicit Euler substeps of at most 1/240 s
on a unit-mass spring (F = -kx - bv, x = camera position minus equilibrium).
The moving equilibrium is interpolated across those substeps. The lag is bounded
by the tuning value and 75% of chase distance, with existing road clearance
retained. Spawn/respawn and scenario reset discard old spring velocity and shake.
Large render hitches (>0.25 s) reseed the spring. A stiffness or max lag of zero
restores direct positional follow. This does not add a geometry collision solver.

Landing, walls and racer contact inject bounded world-space camera velocity in the
incoming momentum direction, plus decaying smooth oscillation on the child pivot.
Bank is a small roll from lateral spring error, so only cornering tilts the view. These effects do
not change the target, position solver or physics of the mech.

Road vibration uses horizontal speed relative to chassis top speed; drift retains
a configurable fraction and airtime retains 10%. Smooth transitions avoid abrupt
motor changes. Separate impact vibration can temporarily override the road feel.
Only the local player's last used (or sole connected) controller receives motor
updates. Commands refresh only after a meaningful amplitude change or periodic watchdog; menu, countdown, finished trial, bot driving,
focus loss and scene exit stop output. The watchdog command expires even if the
game stops updating. Road rumble defaults to the fine (weak) motor only; the
heavy motor is reserved for impact pulses, with adjustable road motor blend.
Godot's standard joypad API exposes amplitudes and duration, not Hz. Controller
driver/motor response still needs hardware playtesting.

## Tuning and playtest

Use Esc/Select → Camera & vibration in either race or lab. Seven groups separate
common comfort options from advanced calibration. Settings save, reset, copy and
export together. Existing saved absolute high FOV migrates to a signed FOV change,
preserving the previous rest and full-speed endpoints. Other old settings retain
their values; new settings receive defaults.

**Comfort:** base vertical FOV (40–110°), signed speed FOV change (0 = fixed),
speed-based pullback (0 = fixed distance/height) and camera inertia & effects
(0 = direct positional follow with no impact spring kick, visual shake or roll).
For reduced motion, these can each go to zero independently. Automatic direction
tracking, manual looking and slope tracking still work; vibration is independent.

**Interactions and intentional limits:**
- FOV uses one function for spawn/reset and running. Previously hidden 90–360 km/h
  ramp is now tunable (start and positive width); final vertical FOV is clamped
  to 40–120° for readability. Zero change bypasses smoothing; timing sliders are
  disabled until a change is requested.
- Speed pullback scales the interpolation between low/high distance and height.
  It does not change spring lag or yaw tracking. Fast endpoints are inactive at
  zero pullback. Framing responds relative to chassis top speed; FOV uses absolute
  speed so both frames feel consistent at the same speed.
- Tracking blends facing/travel, except below 8 m/s (travel direction is noisy),
  and holds its direction through forced spinout. Custom blend is active only
  in its own mode; yaw smoothing controls rotation, spring controls position.
  Manual look has its own response, then shares the positional spring. These
  stacked responses are intentional, but too much smoothing can feel sluggish.
- Stiffness and damping are related; critical damping is 2 × sqrt(k). A higher
  damping value reduces rebound but increases steady-speed following lag. The
  menu displays critical damping; zero k or lag selects direct follow. Kick and
  damping are inactive without a spring. The lag cap is also limited to 75% of
  target distance to avoid crossing the mech; the comfort master scales the cap.
- Slope tracking adjusts position and aim; the road clearance clamp (1.5 m) can
  override height. The 80 m/s impact-impulse cap, 0.25 s hitch reset, 240 Hz
  integration cap, near/far planes and clearance guard are implementation safety
  limits, not hidden player preference controls. No geometry collision solver.
- Impact inertia moves the root; shake is a local visual oscillation; bank
  tilts with lateral spring error. They are additive but distinct.
  Shake frequency affects visuals only. Setting the comfort master to zero
  disables all three without disabling vibration. Bank vanishes with direct
  position follow.
- Road vibration and impacts have separate strengths. Road motor blend chooses
  fine vs heavy motor; drift retained and airtime attenuation affect road feel
  only, not discrete impact pulses. No controller Hz control is promised. The
  motor refresh interval and watchdog are transport details, not tuning sliders.

Try the fine motor first with your controller; if it barely responds, vary road
motor blend to verify it supports both channels. Compare fixed FOV and reduced
motion against saved settings. Test at 30/60/120 fps if available, on both frames.

- Standing start: look for a short delay without persistent excessive distance.
- High-speed steering/drift: road remains readable, roll stays subtle, road rumble
  fades while drifting and returns on regained grip.
- Wall/ramp: momentum carries the camera past equilibrium and settles without a
  second hard snap; harder impacts should feel more substantial.
- Reset, open menu, disconnect gamepad, restart: no stale momentum/rumble.
- Run a normal race on tight and open courses; check grades, jumps, right-stick orbit,
  reverse headings and walls. No new camera obstacle avoidance in this build.

Headless checks:
```sh
godot --headless --fixed-fps 60 --path . -- --test=res://tests/camera_probe.gd
godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test
```
Physical controller vibration and subjective motion comfort need human playtesting.

**Do not add a constant sway tied to speed.** One existed, rocked the horizon twice a second,
ran on while paused and caused motion sickness. All camera and screen motion stops with the menu open.

**Boost FOV kick** widens the view briefly when boost lights and is gone in half a second.
It never tilts or shakes, and it cannot repeat until boost has been off for 0.35 s.
