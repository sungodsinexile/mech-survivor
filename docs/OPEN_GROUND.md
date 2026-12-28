# Open ground: leave the road out and build your own

Draw some track, leave the road out for a stretch, build that part freely from kit pieces, then let the road start again wherever you like.

A stretch of **open ground** has no road. Track Lab keeps only the lane: points, curves and width, drawn as a teal outline. The lane is a guide for race progress, gates and rivals. Machines drive on whatever you place there.

## Make one

1. Tick **Draw open ground instead of road**, turn on **Draw road with clicks**, and click on decks, ramps or terrain you have placed. The lane lands on what you click. Untick it and keep clicking to start the road again.
2. Or press the **Open** piece, which adds a stretch of the length you set.
3. Or select any point and tick **Open ground (no road)**. This is the way on a circuit, and it turns existing road into open ground.

Build in either order: place the pieces first and click across them, or lay the lane first and build under it. Then press **Set lane on the floor** to bring the lane points down onto what you built. Points where road begins or ends never move by themselves.

## What the dock tells you

Select a point in the stretch. The dock reads the collision that is really there and updates as you move things:

- how much of it has floor
- the tightest way through, and where it is
- each hole on the easiest way through, and the speed a jump needs
- whether something blocks the whole lane

In the 3D view, green tiles are clear floor, amber is close to a drop, red is blocked, and nothing is drawn where there is no floor. **None of this stops you driving the track.** Unlike a Gap, a hole here is never refused.

## How the lane is read

- Floor counts from 3 m above the lane to 15 m below it. So **the lane picks the level**: run it along the upper deck and the deck underneath is ignored.
- Falling more than 16 m below the lane puts you back at the last checkpoint.
- **Rivals stay inside the lane's width.** Make it as wide as the part you want them to use.
- You can leave the lane yourself. You only have to pass each gate within its width.

## Rivals

They read the floor once, before the start. They steer round what stands on it, keep off the edges, drop down steps, and hop short holes or drops. They take a hole the whole lane has to cross at whatever speed they arrive with, so give them a run at it. If a hole cannot be jumped, they will fall in it.

They can choose simple rails that run above floor, as on road, but not rails that cross a hole, and they do not plan to ride something that moves. A crossing that only works by rail or lift is for you, not for them. Open ground always uses the Predictive pilot.

## Checkpoints

Automatic checkpoints stop 60 m short of open ground and carry on after it. For a long stretch, place your own: it shows as a frame to drive through, and a restart there finds the nearest clear floor. The start line has to be on road.

## Gap or open ground?

| | Gap (jump) | Open ground |
|---|---|---|
| For | One measured jump | Anything you build |
| Shape | Straight | Any shape, any number of points |
| Checked | Refused if it cannot be cleared | Described, never refused |
| In the race | Warning signs and pylons | Nothing added; the signs are up to you |

## For developers

- `TrackPoint.open_ground` is the only saved value. Tracks without it keep their fingerprint. On tracks with it, placed scenery is part of the fingerprint, because moving a deck changes the race.
- `scripts/track/lane_floor.gd` reads the floor with rays and a clearance shape every 2 m. The race and the dock use the same class. `AuthoredCourse.read_ground()` calls it on the first physics tick.
- `AuthoredCourse.surface_at`, `center`, `in_gap` and `respawn_xform` answer from it on open ground, and `PilotCorridor.floor_blocks` is what rivals ask.

```sh
godot --headless --path . -- --test=res://tests/open_ground_probe.gd --build
godot --headless --fixed-fps 60 --path . -- --course=custom__open_ground_probe --shared-tuning --test=res://tests/open_ground_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=custom__open_ground_probe --pack --racers=8 --shared-tuning --test=res://tests/open_ground_probe.gd
godot --headless --path . -- --test=res://tests/open_ground_probe.gd --build --clean
```

The editor side is covered by the Track Lab editor test in [the track guide](TRACK_DESIGNER.md).
