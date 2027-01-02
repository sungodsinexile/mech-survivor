# Making things move

**Status:** slide and spin work, in Track Lab tracks and freeform worlds. This is step 1 of the [proposal](MOVING_OBJECTS_PROPOSAL.md). Rivals forecast it.

Movement is something you add to an object. Take it off and the object is ordinary scenery again.

## Use it

1. Select an object in the 3D view. A kit piece, a box obstacle, an assembly, or a group of things all work.
2. Press **Make it move** in the toolbar above the 3D view, or in Track Lab's Selected panel.
3. Drag the red handles. The two on the object set the ends of a slide. The two above them raise or lower an end.
4. Press **Preview** to watch a see-through copy. Your object stays where it is, so a preview is never saved by accident.
5. Drive it.

**Try it:** the second gantry magnet on "Shipyard Obstacle Avoidance Test", at about 950 m.

To move several things as one, put them under a Node3D and make that move. A Mover inside a moving group adds its own movement, so a slide can carry a spin.

## Settings

| Setting | What it does |
|---|---|
| Movement | **Slide** goes back and forth. **Spin** turns on the object's own origin. |
| Across the road | Track Lab only. Sets both ends so it crosses the nearest road from edge to edge. |
| Speed | How fast it slides once it is up to speed. |
| Wait at each end | A pause before it turns back. |
| Ease in and out | Time to get up to speed and slow down. 0 is abrupt, like a machine slamming. |
| One end, Other end | Distance from where the object stands. |
| Turning speed, Turns | How fast it spins, and which way it faces. |
| Starts at | Where in its movement it is when the race starts. 0 is one end, 0.5 the other. |

Track Lab also tells you how long it takes, how much road stays open, whether it ever shuts the road, and **whether machines simply fit underneath**. In a freeform world the same settings are in the Inspector, without that readout.

## What to expect in a race

- Movement runs on the race clock. It waits for the start, stops on pause and is the same every race. It keeps going from lap to lap, so on a circuit it is usually somewhere different each time.
- Driving into something that moves costs the same as hitting a wall.
- Something slow that reaches a parked machine pushes it aside and costs nothing.
- Lifts, moving floors and turntables carry a machine standing on them.
- A grind rail on a moving object can be ridden.
- A track with something moving starts new lap records and ghosts when you change the movement.

## Limits

- Rivals forecast moving objects from their timing and steer or brake for them. They do not plan to ride them. See [AI architecture](AI_ARCHITECTURE.md).
- Road, gates and terrain can't move.
- A slide faster than about 100 m/s, or a thin piece moving fast, may skip past a machine between two physics steps.
- Keep pieces with fine collision, such as `hulk`, slow. Moving one is not tested.

## Not built yet

Swing, following a path, laps and switches for doors, and damage from being hit while standing still. See the [proposal](MOVING_OBJECTS_PROPOSAL.md).

## For developers

- `scripts/world/mover.gd` is the whole behaviour. `pose_at(t, rest)` is a pure function of race time, which is what rivals should read when they learn this.
- `Course.register_movers()` finds them once. `Race` calls `move_things(run_t)` each tick.
- `addons/track_designer/mover_gizmo.gd` draws the handles. `TrackEdit.mover_report()` does the measuring.

```sh
godot --headless --fixed-fps 60 --path . -- --course=speedway --test=res://tests/mover_probe.gd
```

The editor side is covered by the Track Lab editor test in [the track guide](TRACK_DESIGNER.md).
