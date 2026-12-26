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
- Base engine thrust still falls away at the same top speed, and the boost cap
  is unchanged. Downhill, overspeed drag increases gradually through a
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
| Slope gravity fraction | 0.55 | Moderate ground gravity, independent of air gravity/road hold. |
| Downhill overspeed band | 0.25 | Up to 25% base-speed range for gradual drag, proportional to grade; not a new hard top-speed cap. |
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
83 m/s, no boost: level stayed 83.00 m/s, 15° uphill settled to 76.36 m/s,
15° downhill reached 92.57 m/s and maintained contact for all 180 ticks. The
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
