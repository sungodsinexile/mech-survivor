# Grinding Lab — authored rail traversal, first experiment

**Status:** validated lab prototype, authored freeform-world traversal and Track Lab rail traversal. AI route selection is not implemented. The goal is a
forgiving, momentum-preserving contact grind with no balance meter, trick score,
dedicated grind input, free boost or energy reward. Keep the existing frame tuning.

## Playtest

In the game open **Esc → Session → Environment: Piloting laboratory →
Lab wing: Grinding**, select a scenario and frame, then launch. Tab cycles
within Grinding; Enter/Start resets. The existing **Entry speed** choices
(As designed, Slow 60%, Frame top speed) also apply. Use regular throttle,
brake, boost and jump. Approach an orange rail along its length; the feet/root
are magnetically attached when close enough. Press jump to leave at any point,
including when stopped. Release jump after mounting from a hop, then press it
again to dismount. Boost normally in either longitudinal direction; lateral
vector inputs only take effect after the jump or natural exit. No new button.
A rail's end releases the machine along the final tangent without adding a hop.

| Scenario | Test |
|---|---|
| Straight / low | Drive onto it, compare holding throttle, coasting, braking and jumping off. |
| Hop onto elevated rail | Time a hop before the raised rail. Passing underneath will not attach. |
| Downhill | Start on a deck and carry momentum onto the descending beam. |
| Sweeping curve | Let the rail steer the machine around a long curve. |
| Elevated exit / landing | Ride the high rail to its slight rising lip; recover on ground or jump early. |
| Parallel transfer | Ride the main rail, jump, then use right-stick thrust to cross to the second rail. |

With the saved Empty starting energy experiment, allow enough time to charge
before attempting a boost-assisted transfer, or switch the existing experiment
to full starting energy for an isolated technique test. A failed approach is
not automatically saved: ordinary skating, flight and collisions continue.


## Place rails in a real level

The editable example is **Grinding Works — rail yard** in the Session course
selector (solo recommended). Alternatively open `layouts/grinding_works.tscn`
and press F6 or use **Playtest → Drive Track** on the layout root. Edit
`worlds/grinding_works.tscn`, not the layout's temporary world preview.

- Drive straight from the start to the orange ground rail. It gently sweeps
  right into the existing Long Ramp and elevated deck.
- Continue onto the main elevated rail over the container yard, or jump and
  thrust across to the parallel high rail.
- The left ground lane is a legal alternative through the same broad gates.
  This is a traversal test, not a balanced shortcut/time comparison.

### Drop a rail into your own world

1. Drag `res://kits/macro/grind_rail.tscn` into the actual world scene
   (e.g. `worlds/freeform_yard.tscn`) or a Track Lab course under `courses/`
   (e.g. `courses/shipyard obstacle avoidance test.tscn`). The default is a 100 m
   orange I-beam in local -Z, sitting just above the ground.
2. Move and rotate the root to the intended position. Keep it and all ancestors
   at unit scale. To change length/slope/shape, select the Path3D root, use the
   standard Godot path-point/handle editing tools, and edit its Curve3D.
   If editing a resource shared by multiple instances, use **Make Unique**
   on the Curve property first; the prefab is configured local-to-scene.
   Alternatively duplicate the prefab scene, edit its curve there, then instance
   the customized scene. The generated mesh follows the curve automatically.
3. Adjust capture radius, min alignment and min entry speed in the rail
   Inspector only if needed. Beam Preview provides width, depth and color
   controls; disable Generate Beam to align a bare contact path over an existing
   visible pipe or girder. The centerline defines the racer root/feet position,
   so keep it slightly above the surface and leave body/headroom clearance.
4. Add ordinary solid supports and nearby geometry as desired. The generated
   beam is a visual contact guide, not a narrow collision mesh (the same as
   the lab). The racer still collides with the rest of the world. For a real
   collision-bearing beam, keep the guide above its collision top and validate
   the approach; no arbitrary mesh detection or collision exceptions.
5. Save the world/course and use **Drive Track** on its layout or Track Lab root,
   or launch the course in the Session menu. Rails are automatically registered
   after the runtime course is built, even inside nested kit scenes; no track or layout marker is needed
   for each rail. Keep the rail and exit inside playable bounds and make
   sure the route crosses all required gates. Do not place spawn or reset
   markers on narrow rails: use the existing ground/deck markers.

### Auto Smooth for freestanding rails

The prefab is already a Path3D. Select its root, add/move a few Curve3D
control points using the normal Godot path editing tools, then choose:

- **Curve Shape → Auto Smooth Off (default):** use the authored curve exactly,
  including straight segments and any manual Bezier in/out handles. Use this
  for architecture-aligned rails or precisely shaped hand-authored splines.
- **Auto Smooth On:** compute aligned Bezier handles through the authored
  control points automatically, including changes of elevation. **Smooth
  Strength** controls the handle length (lower = tighter, higher = broader
  transitions). Two points still make a straight line.

The original points and manual handles are not rewritten or multiplied.
The derived Curve3D is transient and is rebuilt from the points whenever the
curve or smoothing settings change. The generated I-beam, baked capture
segments, tangent/arc-length travel and exit all use that same derived curve.
The native Godot path gizmo still shows the original editable control curve;
use the generated beam to inspect the actual smoothed shape (temporarily
enable Generate Beam if authoring a bare contact path). Toggle Auto Smooth
off to return to the original geometry without undoing any point edits.

A smooth spline is not a collision-avoidance algorithm. It can bow away
from the straight segments between points; inspect clearances, entry/exit
alignment and the intended landings. Use well-spaced points and avoid
near-vertical segments, tight hairpins or exact reversals. Keep auto-smoothing
off when a rail must precisely follow straight architectural steel or a
collider. No existing authored rail has been automatically changed.

Headless regression: add `--smooth-rails` to the Grinding Works
`grind_world_probe.gd` invocation to enable the option on the two traversed
world rails for that test only. The probe also compares the sharp vs smoothed
heading change, verifies control/handle preservation, edit/toggle behavior,
straight two-point rails, capture and matching beam geometry.

Rails are static during play, and sharp corners or near-vertical loops are
not supported. Generated preview children are transient, not saved as geometry.
A scaled or invalid rail is ignored with a warning. Editing a rail instance
in the world changes the normal world revision; edits to separate external kit
resources have the existing nonrecursive revision limitation.

**Pack mode:** rivals are registered with the same movement/capture rules,
but do not intentionally choose or mount the rail route. Pack traversal and
rail-specific contact behavior are not yet validated; start with solo.
Race JSON schema 9 appends the rail state/path, mount count, station, distance,
entry/exit speeds and exit reason, preserving previous columns.

## Mechanics and implementation

- `scripts/world/grind_rail.gd`: reusable `GrindRail` (Path3D). Assign a Curve3D
  following the desired racer root/skate contact line (slightly above visual
  rail). Static, unit-scale paths only; gentle traversable curves/grades, not
  sharp corners or vertical loops. Each curve is baked into local points and
  station distances once on ready. Exported capture radius (1.0 m), minimum
  velocity alignment (0.45 cosine), and longitudinal entry speed (5 m/s) are
  initial authoring/test parameters, not final balance.
- The lab registers only its current lane's one or two rails with RacerMech.
  All races collect explicitly authored GrindRail descendants once after the
  runtime course is assembled (including Track Lab scenery and freeform worlds),
  then share the list with all racers. No per-tick scene search or arbitrary
  geometry detection; courses without rails retain their normal physics. A swept contact check considers the traveled root segment, rules
  out approaches too far below a beam or too transverse, and tests the small
  capture correction against solid geometry. Entry preserves the velocity
  component along the rail; sideways/downward momentum is discarded, never
  converted into free forward velocity. Rails can be mounted in either
  direction if approached along the tangent.
- Travel follows arc distance using the existing frame's throttle/drag/brake,
  slope acceleration and shared paid hybrid/sustained boost functions. Curve
  direction changes constrain velocity without changing its magnitude.
  The normal physical body is swept for each step; contact with an obstacle
  ejects it with ordinary impact/slide feedback. Forward/reverse thrust remains
  paid; no free rotation, speed setpoint or energy refill. Reverse thrust can
  brake to zero, not reverse direction while attached. Jump releases with the
  existing hop impulse and normal air/jet controls. A short same-rail cooldown
  avoids instant reattachment, and other rails remain eligible.
- `scripts/lab/grind_wing.gd`: isolated graybox fixtures. Orange rail meshes
  deliberately use the authored contact path as support, not physical narrow
  beam colliders. Decks, landing geometry and raised supports are solid.
  This avoids narrow collision seams competing with the constraint in this
  first experiment. The world rail kit retains that same separation of visible beam and support.
  Use ordinary solid geometry for nearby obstacles and foundations.
- The shared rig blends to a narrow tandem coast stance, uses rail orientation,
  and emits existing sparks. No new sound or production animations.
- The lab readout exposes grind state, mount count, distance and last release
  speed/reason. Lab CSV appends grind state, mounts, station, distance, entry
  speed, release speed and reason; preexisting columns are unchanged.

## Validation

Godot 4.8 headless from the repo root:

```sh
godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --grind-test --shared-tuning
godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test
godot --headless --fixed-fps 60 --path . -- --pack --course=speedway --test=res://tests/boost_economy_probe.gd
```

The grind probe checks all three frame entries, attachment, manual jumps,
re-attachment protection and momentum; natural exits on straight, downhill,
curve and high rail; hop mounting; swept contact and reject cases; paid thrust;
a physical jump + lateral boost transfer; a real blocking collider; reset and
wing menu wrap. It fills fuel for isolated paid-boost/transfer checks, without
altering saved energy settings. Other lab and race tests must still work.
Recorded: 38/38 grind checks with saved tuning, 220/220 general lab checks
with factory tuning, and 16/16 Speedway boost economy checks. Godot reported
shutdown cleanup warnings on some runs after the assertions completed.
The separate saved-tuning Mountain slope/boost probe also reports two failures
(descent above old ceiling and grounded without impact). Both reproduce on
parent commit 048e292 with identical before/after boost speeds; no slope
handling changes are included here.
Headless checks do not establish visual quality, fun, the best capture radius,
or competitive route value. Owner playtest is the next decision point.

### World integration checks (Godot 4.8)

```sh
godot --headless --fixed-fps 60 --path . res://layouts/grinding_works.tscn -- --shared-tuning --test=res://tests/grind_world_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=freeform_grinding_works --ground-line --shared-tuning --test=res://tests/grind_world_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=freeform_grinding_works --pack --shared-tuning --test=res://tests/grind_world_probe.gd
```

The direct layout launch completed the authored rail route from the start in
12.42 s, two mounts, ~524 m grinding, zero crashes and falls. The left ground
control (starts on the alternate lane) completed in 12.32 s with no mounts,
crashes or falls. Both pass all three gates and finish; times are illustrative,
not an equal-start racing benchmark. The probe also verifies independent
prefab curves, regenerated beam meshes, rejection of scaled rails, telemetry
and shared pack registration (not pack race completion). Existing lab grind and Speedway boost telemetry probes pass. The older
Freeform Yard probe has 23 passing checks and two terrain assertions failing
identically on parent f7913d1, and the existing SecondGate/Reset marker is
reported 5 m above sampled terrain on both revisions. No existing yard
geometry or reset markers were changed. Headless
editor load succeeds; visual and human feel validation remains with playtest.

## Deferred

- AI intentional mounting, grinding route choice, traffic/peer interactions, and graph
  traversal edge metadata. Player and rivals share rail registration and traversal;
  they do not yet plan rail shortcuts.
  Do not teach the existing narrow-support ground planner to treat them as
  regular roads. Retain the same capture, movement, resource and collision
  rules for future AI.
- Arbitrary mesh recognition, tricks, balancing, rail-only resource bonuses,
  dedicated combat, frame-specific grind tuning, production art/audio,
  and complex curve adhesion/centripetal speed limits. No new default frame
  tuning or existing race geometry changes.

### Track Lab registration regression

Track Lab courses adopt scenery from their authored course scenes; previously
only the freeform adapter registered rails. Discovery now happens on the shared
course interface after the scene is assembled. Shipyard's authored rail works
without changing its transform, curve, capture radius or the physics tuning.

```sh
godot --headless --fixed-fps 60 --path . -- --course=custom_shipyard%20obstacle%20avoidance%20test --shared-tuning --test=res://tests/grind_track_probe.gd
```

Add `--pack` to verify rival registration. The solo probe initializes a nearby
aligned approach at 40 m/s, then uses normal throttle and physics; it is not a
full-lap time comparison or validation of the human approach from the grid.
The existing authored-course checkpoint and ghost-revision rules are unchanged.
