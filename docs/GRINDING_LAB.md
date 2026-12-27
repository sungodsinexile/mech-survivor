# Grinding Lab — authored rail traversal, first experiment

**Status:** playable solo movement prototype, not a race/AI feature. The goal is a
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

## Mechanics and implementation

- `scripts/world/grind_rail.gd`: reusable `GrindRail` (Path3D). Assign a Curve3D
  following the desired racer root/skate contact line (slightly above visual
  rail). Static, unit-scale paths only; gentle traversable curves/grades, not
  sharp corners or vertical loops. Each curve is baked into local points and
  station distances once on ready. Exported capture radius (1.0 m), minimum
  velocity alignment (0.45 cosine), and longitudinal entry speed (5 m/s) are
  initial authoring/test parameters, not final balance.
- The lab registers only its current lane's one or two rails with RacerMech.
  No global scene search, arbitrary geometry detection or changes to existing
  courses. A swept contact check considers the traveled root segment, rules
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
  first experiment. Actual world kit collision/rail authoring needs validation
  once we integrate it into freeform environments.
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

## Deferred

- AI mounting, grinding route choice, traffic/peer interactions, and graph
  traversal edge metadata. The world/layout must register rails deliberately;
  do not teach the existing narrow-support ground planner to treat them as
  regular roads. Retain the same capture, movement, resource and collision
  rules for future AI.
- Arbitrary mesh recognition, tricks, balancing, rail-only resource bonuses,
  dedicated combat, frame-specific grind tuning, production art/audio,
  and complex curve adhesion/centripetal speed limits. No new default frame
  tuning or existing race geometry changes.
