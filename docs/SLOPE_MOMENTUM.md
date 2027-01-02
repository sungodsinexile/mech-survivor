# Slope momentum — first handling experiment

The objective is to make the road's elevation and a pilot's touchdown trajectory
another source of speed, not to turn FRAMECROSS into a continuous airborne
skiing game. The main loop remains grounded skating, drift and vector thrust.
Slope momentum spends neither energy nor armor.

## Mechanics

- World gravity still acts in full in the air. On the road we apply a tunable
  fraction of gravity projected onto the actual collision floor. It acts
  downhill regardless of the nose or throttle; uphill motion loses speed and
  traversing a bank can pull the racer toward its low side.
- Road hold is adhesion, not thrust. Increased road hold does not generate
  additional downhill acceleration. Crests still launch racers based on the
  existing suspension/load model.
- Godot's grounded collision response can discard the vertical component of
  downhill travel. When already grounded, transport the existing tangent
  velocity onto the new floor normal at equal magnitude, only on floor-only
  contact. Wall/racer impulses, collisions and takeoffs still resolve normally.
- Base engine thrust still falls away at the same top speed. The flat-road
  boost cap is unchanged; the local downhill ceiling is described below. Downhill, overspeed drag increases gradually through a
  grade-dependent band instead of immediately fighting gravity at full strength.
  On level ground the existing overspeed drag returns; speed is not snapped to
  the base cap. Above the band drag is at least the downhill acceleration plus
  1 m/s², so a steady descent cannot accelerate indefinitely.
- A shallow touchdown down the face of a slope can retain the incoming
  tangential velocity that Godot would otherwise discard. It cannot exceed
  incoming total speed. Hard landings, flat touchdowns, uphill touchdowns,
  already-lost wall/racer collision momentum and sideways crash checks retain
  the old penalties. No unconditional landing reward or extra boost impulse.

## Tune and A/B compare

Esc → Tuning → Frame physics → **Slope momentum**. New sliders default to the
same values for all three frames; existing gravity and top speed still make
the result frame-dependent. Existing tuning snapshots inherit the defaults for
new fields; Save Frame or Save All writes them as usual.

| Slider | Initial value | Goal |
|---|---:|---|
| Slope gravity fraction | 0.80 | Moderate ground gravity, independent of air gravity/road hold. |
| Downhill overspeed band | 0.35 | Up to 35% base-speed range for gradual drag, proportional to grade; not a new hard top-speed cap. |
| Downhill landing retention | 1.0 | Preserve the incoming tangent on matched, non-hard landings. |

Set all three to zero for the legacy comparator. Do not use old solo ghosts as
a directly comparable pace benchmark on sloped courses unless their tuning
matches.

## Playtest

1. Piloting Lab → Jumps: **Hill / smooth**, **Rollers / large**, and
   **Drop / 15 m to downhill** versus **Drop / 15 m to flat**.
2. Hill Test and Mountain/Descent: compare a steering/throttle-only run to
   the same run with an intentionally chosen low-side line, a descent into
   the next corner or a timed touchdown; test whether the gained speed is
   actually useful before the next braking zone.
3. Speedway: flat-road control test; boost economy and handling should be
   unchanged. Repeat solo and in a pack.
4. Try the same course with all three frames and compare telemetry; no
   independent mass multiplier or frame rebalancing in this experiment.

Rivals share the real body controller; the predictive ground rollout also
includes slope acceleration and the same overspeed drag, and its speed-envelope
braking allowance accounts for downhill gravity. It still approximates
grounded travel; choosing airborne landing trajectories for maximum momentum
is a later AI experiment, not implemented here.

Race JSON schema 6 and Lab CSV append cumulative positive/negative tangent
speed changes from explicit gravity, extra tangent speed retained at matched
landings (all m/s), and sampled floor-normal Y. These are diagnostics, not
net speed gains after braking, grip, drag and boost.

## Automated result

`godot --headless --path . --fixed-fps 60 -- --test=res://tests/slope_momentum_probe.gd --shared-tuning`

Controlled Light-frame collision planes, three seconds at full throttle from
83 m/s, no boost: level stayed 83.00 m/s, 15° uphill settled to 73.30 m/s,
15° downhill reached 99.01 m/s and maintained contact for all 180 ticks.
The first pass (0.55/0.25) reached 92.57 m/s downhill; the owner found it too subtle. The
legacy slope comparator repeatedly lost ground contact on this isolated plane;
its final speed is therefore not a like-for-like grounded speed baseline.
A matched 15° downhill landing retained 71.50 m/s of 73.20 m/s incoming speed,
versus 62.79 m/s with retention disabled. A hard flat landing still lost speed.
These are controlled checks, not a claim of balanced race pace or fun.

The slope contact model also keeps the saved Light tune on the small bump,
gentle crest and small rollers, while allowing ramps and drops to launch.
Godot's automatic snap refuses to act during upward travel; hold mode now
checks snap on a lost ground contact before letting the existing suspension
model decide whether to detach. Explicit hops are excluded.

Focused geometry regression:
`godot --headless --fixed-fps 60 --path . res://tests/slope_crest_probe.tscn`.

The first full Descent quick probe completed all three frames without falls,
crashes or dead stops. Handling, telemetry export and Speedway predictive
checks passed. The Phase 2 opening-acceleration assertion failed both with the
new sliders enabled and all three set to zero; separate launch tuning is
outside the scope of this experiment.

## Downhill camera and collision follow-up

Playtesting exposed harsh vertical camera jitter and too little noticeable
momentum. The original isolated box plane did not reproduce the real mesh
failure: a single collision can report both a valid road face and its
oppositely oriented back face, even though the frame is separating from the
latter. The strict floor-only condition then skipped tangent transport, the
solver zeroed vertical velocity, and the following tick projected the shortened
vector back onto the plane. On a 20° descent this could repeatedly waste speed
and change camera slope pitch by ~0.34 in a tick.

The fix treats a near-opposite separating contact as benign only when the same
collider also has a support face. Genuine approaching ceilings, walls, and
racer contacts still block restoration. No collision layer, road geometry or
frame-specific stats are changed. The camera uses the supported travel angle
instead of the raw solver Y velocity, smooths pitch transitions, and filters
only the residual between predicted vertical motion and interpolated chassis
height (bounded to 35 cm). The original spring, impact shake, camera settings
and FOV system remain in place.

The owner also found the speed effect too subtle. The default slope strength is
now 0.80, the overspeed band 0.35; the band reaches full value at a grade of
about 11.5 degrees instead of 14.5. Flat drag and flat thrust ceilings are unchanged.
If a previous tune explicitly saved slope properties, it retains them: use
Frame physics → Slope momentum to set the new values.

Real-course regression:
`godot --headless --fixed-fps 60 --path . -- --course=descent --test=res://tests/slope_camera_probe.gd --shared-tuning`
checks sustained road contact, speed loss at mesh seams, camera pitch and
height changes and meaningful downhill speed gain on the actual stock mountain
mesh, using the saved player camera settings. In the controlled straight 20°
segment, the revised Light reached 368 km/h from a 299 km/h base speed after
settling and 150 ticks, with no ground detachments or per-tick speed losses.
Peak chase target height change relative to the chassis was 0.017 m and peak
camera aim angle step was 0.042°. This is a focused automated result; the
owner's visual playtest and race-feel assessment remain the deciding evidence.


## Hybrid thrust on descents

The earlier fixed boosted-speed ceiling could be lower than the speed already
earned by coasting/skating downhill, refusing both hybrid ignition and paid
sustain (and limiting conventional boost). The local boost ceiling is now the
original flat boosted speed plus the passive downhill equilibrium speed bonus:
the local overspeed band multiplied by downhill acceleration / end-of-band
drag. It depends on the actual direction of travel and floor, not current
speed, so repeated boost cannot ratchet the ceiling upward. Uphill, flat,
airborne and zero-slope-gravity cases retain their old propulsion limits;
existing overspeed is not clamped when leaving a descent.

Both the body controller and predictive AI use the same hybrid speed-room
calculation. The AI path speed envelope also uses the terrain-aware ceiling;
corner and crest limits still apply. Ignition cost, sustain burn, cooldown,
armor policy, passive downhill acceleration and camera settings are unchanged.

Run:
`godot --headless --fixed-fps 60 --path . -- --course=descent --test=res://tests/slope_boost_probe.gd --shared-tuning`

The live Light test on the actual 20-degree descent accelerated from 356 to
448 km/h in 30 physics ticks with one paid ignition and paid sustain (old
boost ceiling: 353 km/h). All three frames pass the isolated ignition,
sustain, conventional boost, correction, no-free-thrust and ceiling checks.
The revised top speed is a testable design choice, not a balanced race target.
