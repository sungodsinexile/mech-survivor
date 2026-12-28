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
- In legacy boundary mode, falling more than 16 m below the lane puts you back at the last checkpoint. World boundaries can override this (below).
- **Rivals stay inside the lane's width.** Make it as wide as the part you want them to use.
- You can leave the lane yourself. You only have to pass each gate within its width.

## Rivals

They read the floor once, before the start. They steer round what stands on it, keep off the edges, drop down steps, and hop short holes or drops. They take a hole the whole lane has to cross at whatever speed they arrive with, so give them a run at it. If a hole cannot be jumped, they will fall in it.

They can choose simple rails above floor or spanning a hole, provided the approach and exit have suitable ground, but they do not plan to ride something that moves. A crossing that only works by lift is for you, not for them. Open ground always uses the Predictive pilot.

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

## World-boundary courses (V2)

For a multilevel course, turn on **World boundaries** in Track Lab → Track settings.
The lane still guides progress and rivals, but falling below the lane no longer resets
a racer. Set **Reset below world Y** to your water/abyss elevation (absolute metres).
Use **Add reset volume** to place an invisible, non-solid box; move/rotate it in the
3D view and adjust its sizes in the selection panel. Crossings are swept, so fast
machines cannot skip thin boxes. This applies to player, AI, flight and grinding.
Existing layouts retain their previous lane-relative boundary until opted in.
Dry Dock opts in, using Y = -293, approximately the top of its water mesh.

World-boundary courses use directional, world-space race gates. **Gate extra
width / side**, **Gate depth below**, and **Gate height above** set the size for the
course's gates. The viewport draws their rectangular opening. Gates still count in
order and determine race validity, rank and sector timing. They do not dictate
where a racer can drive; they are not collision walls. Test section boundaries
retain their previous behavior.

Recovery uses a small per-racer history (5 samples/s, up to 50); only grounded,
non-grinding, upright positions in the currently credited race sector qualify.
On reset, the newest candidate with clear stable floor and body clearance is used,
otherwise the existing checkpoint/grid recovery applies. An AI that missed a gate
still goes back to its last credited gate. No gate credit is created by a reset.
Moving surfaces and dangerous edges are rejected when selecting a recovery pose.

Simple stationary rail opportunities can cross holes, with grounded approach and
safe exit/landing, and receive a routing benefit for bypassing a hole. On world
boundary courses their interior can also leave the lane provided the rail advances
through the reference route, crosses required gates legally and avoids reset boxes.
These are still conservative, forward-aligned rails; arbitrary branched routes,
moving platforms, rail-to-rail transfers and complex off-road entry/exit planning
remain future work. The open-ground lane scan still has its original height window
for AI route planning (3 m above, 15 m below); world boundaries do not magically
make AI discover other decks outside that window. Set the guide on the intended
surface, especially at drops.

Regression fixture (generates a temporary course; delete after testing):

```sh
godot --headless --path . -- --test=res://tests/world_recovery_probe.gd --build
godot --headless --fixed-fps 60 --path . -- --course=custom__world_recovery_probe --shared-tuning --test=res://tests/world_recovery_probe.gd
```
