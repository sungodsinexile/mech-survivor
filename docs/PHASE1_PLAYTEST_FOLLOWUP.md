# Phase 1 — first playtest follow-up

**Historical experiment record:** the owner has selected Momentum with orientation drift, separate energy/armor with both recharges delayed by impact, held boost, centered HUD, and Predictive AI only. Enhanced contact is standard; blade + shove remains an active comparison. Old selector/setup commands below describe the historical build, not current behavior. Refer to the README for current controls.

User feedback: build runs without runtime errors; drifting mixed, recovery and
aerial alignment positive, camera and chassis differentiation mixed. Menu
could float offscreen, camera blocked by the tall mech, and the proving ground
did not demand enough tight cornering. This increment addresses those issues
without changing propulsion, drift, or recovery gameplay rules.

## 1. Development UI
- `scripts/ui/dev_menu.gd` anchors the menu 12 px from top/left with a bottom
  margin and a ScrollContainer with follow_focus. Keyboard/gamepad focus can
  scroll to the last option. Adds course selection and camera panel navigation.
- `scripts/ui/tuning_panel.gd` replaces the fixed tall scroll minimum with a
  viewport-height panel and focus-following scroll area.
- `scripts/race/race.gd` pauses race timer and vehicle physics when the dev
  menu or panel opens, matching the laboratory. Camera rendering continues.
- `scripts/ui/race_hud.gd` names the selected course and corrects obsolete
  drift-release boost help.

## 2. Camera tuning
`scripts/racer/camera_settings.gd` is a single settings object in Game.
`scripts/ui/camera_panel.gd` creates live sliders and a framing-mode selector.
Use Esc / Select → Camera tuning, then adjust values while the machine is still
visible. Save writes user://camera_tuning.cfg, Reset restores baseline, Copy
copies JSON for sharing. Unsaved changes persist in the running session and
apply to both frames and both courses. Saved values reload on launch. Tests
ignore saved settings. The lab telemetry metadata includes a full snapshot;
if settings change while paused, a fresh trial begins on resume.

Baseline low/high distance now 14 / 20 m (previous 9.5 / 14) and height 7.5 /
10 m (previous 3.6 / 4.6), to put more of the road above the boxy mech. These
are provisional starting values; no subjective rendering/playtesting was done.
Other sliders cover horizontal offset, aim height, look-ahead, low/high FOV,
FOV response, low/high yaw response, stock velocity blend, slope influence,
right-stick look range/height/response, and shake strength. The four framing
modes are available directly in the panel, shared between race and lab.
No wall/terrain occlusion solver or checkpoint look-ahead is implemented;
distance and height tuning is a first step, not a full camera overhaul.

## 3. Technical circuit
`scripts/course/technical_course.gd` extends Course without duplicating road/
collision generation. The base Course extracts shared sample frame calculation
and extra prop generation. The original layout is unchanged and selectable.

- 2,086 m closed circuit, 28 m road width, five distinct turns.
- 40 m centreline radius 90-degree right; 55 m radius 180-degree right hairpin.
- Tight left and two final right turns; 12 m smooth elevation crest on return
  straight. 100/50 m brake-distance boards and cross-road markings.
- Same banked trench mesh, collision rules, ghost, time-trial and checkpoint
  systems. Checkpoints every 85 m. Separate user://best_technical_{frame}.dat
  records; original records remain untouched.
- At 40 m radius, sqrt(grip * radius) is approximately 40 m/s (144 km/h)
  for stock Light (40 m/s² grip), far below top speed. This is only a simple
  idealized lateral-acceleration estimate, not an actual speed cap; banking,
  steering limits and drift affect the real result.
- This is a grounded cornering-focused circuit, not the final volumetric race
  design or an aerial route balancing test. Retain the existing chasm and
  mesa course plus the lab for those experiments. Brake boards/visual
  legibility still need a rendered human check.

## 4. Validation (Godot 4.8 headless)
- 32/32 lab checks each frame including 800×600 menu bounds, focus scrolling,
  camera panel bounds, live slider settings and telemetry resnapshot.
- 21/21 original race checks; original bot laps Light 1:15.95, Heavy 1:20.98.
- 6/6 technical checks: 2,086.3 m length, 90° and 180° samples, ghost namespace,
  two completed bot laps. Light 37.12 s (468 braking ticks), Heavy 39.02 s
  (415 ticks), no crashes/falls in either lap.
- No script errors in final headless runs. See the [known headless audio shutdown issue](HEADLESS_SHUTDOWN.md) for the later investigation. Godot 4.7 target and rendered camera/menu behavior still
  require human validation. Bots are not evidence of enjoyable cornering.

Commands:
```sh
godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test
godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test --heavy
godot --headless --fixed-fps 60 --path . -- --test=res://tests/racer_probe.gd
godot --headless --fixed-fps 60 --path . -- --technical --test=res://tests/technical_probe.gd
```

## Next playtest
First find a camera framing where the mech is not blocking the track; save
or copy configuration. Drive each frame on the technical circuit with the
same camera. Try a conservative braking line, a drift and a quick-boost
correction. Ask whether the difference is skill in anticipation versus
precision, not just speed. Recovery and air-alignment options remain lab-only
experiments until the preferred settings and tradeoffs are confirmed.
