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
Wobble is a small roll based on lateral spring error and speed. These effects do
not change the target, position solver or physics of the mech.

Road vibration uses horizontal speed relative to chassis top speed; drift retains
a configurable fraction and airtime retains 10%. Smooth transitions avoid abrupt
motor changes. Separate impact vibration can temporarily override the road feel.
Only the local player's last used (or sole connected) controller receives motor
updates. Pulses expire automatically; menu, countdown, finished trial, bot driving,
focus loss and scene exit stop output. Hardware support varies by controller.

## Tuning and playtest

Use Esc/Select → Camera tuning in either race or lab. The new fields save, reset,
copy and export alongside the existing camera configuration. Older saved settings
receive defaults for new fields. Compare direct follow (k=0, impact kick=0, shake=0,
wobble=0) with spring follow; vibration can be disabled independently using both
strength sliders. Test at 30/60/120 fps if available, on light and heavy frames.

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
