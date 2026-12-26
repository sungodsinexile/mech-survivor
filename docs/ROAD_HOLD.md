# Road hold

The mech follows the road like a body with weight. When a crest falls away faster than it can follow, it leaves the ground. This applies to you and every rival.

It replaces a floor snap that stuck the mech to any shape of road. To compare, use Esc, Experiments, **Road contact**. Changing it restarts the run.

## The three sliders

Esc, Tuning, Frame physics, **Road contact**. Each frame has its own values, and Save keeps them like any other tuning.

| Slider | Light | Medium | Heavy | What it does |
|---|---|---|---|---|
| Road hold | 10 | 30 | 60 | Pull onto the road, on top of gravity. Lower means gentler crests throw you |
| Suspension travel | 0.35 m | 0.35 m | 0.35 m | How far the road can drop before you count as airborne. Soaks up small bumps |
| Grip from road load | 0.5 | 0.5 | 0.5 | Dips press you down for more grip, crests go light. 0 turns it off |

Road hold is a number per frame because mass alone would not do it. Real gravity treats every weight alike.

Gravity counts too. Lowering a frame's gravity makes it leave the road sooner and stay up longer.

## Designing a crest

A crest throws a frame when its radius is tighter than speed squared / (gravity + road hold). At top speed with the December 23 tuning that is about 275 m for Light, 145 m for Medium and 130 m for Heavy. Slower entries need tighter crests, so a corner before a crest decides who flies.

## Test it

In the piloting laboratory, set Lab wing to Jumps and try the rollers, bumps and crests with each frame. The readout shows road hold, load and current grip. A load of 1 is a level road, 0 is floating, and above 1 is a dip pressing you down. Trial telemetry records `road_load` and `road_gap_m`.

Seconds in the air on each lane, full throttle, straight line:

| Lane | Light | Medium | Heavy |
|---|---|---|---|
| Rollers, small | 0.70 | 0.47 | 0 |
| Rollers, large | 1.72 | 1.35 | 0.53 |
| Crest, sharp | 1.57 | 1.27 | 1.02 |

## Not done yet

- Matched downhill landings can now preserve tangent momentum; hard impacts still lose speed. There is no rebound or post-landing grip penalty. See [slope momentum](SLOPE_MOMENTUM.md).
- Leaving the ground ends a drift, even for a short hop.
- Rivals plan as if they never leave the ground. They finish the current hilly courses, but have not raced on rollers.
- Solo bests and ghosts recorded with the floor snap are still shown. Clear them from the Session tab for a fair target.
