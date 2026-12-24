# The descent

A race from a summit to the sea. One run, no laps, so it tests reading the road ahead rather than memory. It is a standalone experiment and does not use the track builder.

## Drive it

Esc, Session, Course: **Mountain descent (A to B)**. Choose **Pack race / A to B** as the race format, set the starting grid (2–16 total machines), then start the session. Begin with five to eight machines; larger fields have not been performance-tested on the owner's laptop.

The clock stops at the arch by the shore, after all checkpoints. The HUD shows the distance left and your position in the pack; the result shows your finishing position and time. As on circuits, the session stops when the player finishes. Rivals can recover from falls at their last valid checkpoint. The same physics and piloting policy apply; there is no catch-up or extra thrust.

Solo mode remains available. Your best solo run and its ghost are saved per frame; pack runs do not overwrite them.

## What is on it

12.6 km and 2.2 km down, about two proving grounds long. In order: the cliff, rollers, a first gap, esses, a mogul field, a tight hook, three ledges, a blind crest in a corner, a ravine, a washboard, the sea cliff and a run along the shore.

| Drop | Fall at full throttle | Time in the air |
|---|---|---|
| The cliff | 290 to 340 m | 4.2 to 5.1 s |
| The ravine | 75 to 90 m | 2.6 to 3.1 s |
| The sea cliff | 180 to 190 m | 3.3 to 3.8 s |

## Reading the road

- **Three, two, one lit bars** beside the road, 80 m apart, then tall pylons and a lit edge: a gap or a drop.
- **Arrows** on the outside of a corner point the way it turns.
- **Dark bands** mark the top of every roller and mogul.
- **Low barrier**: that side falls away, and you can be thrown over it. **High wall**: it does not.

Falling, or standing on the mountain beside the road for half a second, puts you back at the last checkpoint. Checkpoints sit far enough before each gap for the slowest frame to clear it from a standstill.

## Change it

Edit `SECTIONS` at the top of `scripts/course/descent_course.gd`. Each row is a stretch of road or a gap, from top to bottom, and the comment above explains every setting. The mountain, signs, checkpoints and barriers rebuild themselves around it.

After a change, run this. It drives the course with all three frames and restarts from every checkpoint.

`godot --headless --fixed-fps 60 --path . -- --course=descent --test=res://tests/descent_probe.gd --shared-tuning`

Add `--quick` to skip the restarts, or `--boost` to check the longest jumps.

For a full pack (the automated player waits so every rival can finish):

`godot --headless --fixed-fps 60 --path . -- --course=descent --pack --racers=8 --shared-tuning --test=res://tests/descent_pack_probe.gd`

Add `--finish-only` to check terminal progress, ranking, checkpoint skipping and recovery without driving the whole descent. Five- and eight-machine full runs completed all 44 checkpoints for every entrant, with no falls or resets. A sixteen-machine launch passed; a full sixteen-machine descent and actual laptop frame rates remain untested.

## Added to the game for this

- A course can have a `finish_s`, which makes it point to point.
- In falls longer than about a second the camera tips down, so you can see where you will land. Hops keep the level view.
- **A dead-stop bug, fixed everywhere.** Mechs could lose all their speed on open road, with no wall and no crash. Godot wipes horizontal speed when a grounded body "slides on a ceiling", and a seam in a road mesh can report itself as one. It was rare on the circuits and common on this course.

## Not settled

- The planner recognizes authored gaps, rather than braking for their artificial vertical step. It uses existing airborne heading control; it does not yet predict a complete flight and landing trajectory. Track Lab A to B courses can also run packs, but have no gaps.
- Slopes do not add speed. Only the throttle, boost and drag do, so downhill is as fast as level road.
- A landing keeps your forward speed and throws away the fall, however well you match the slope.
