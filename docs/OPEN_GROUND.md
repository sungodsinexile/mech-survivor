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

In the 3D view, cyan tiles trace the scan’s easiest clear route, green tiles are other clear floor, amber is close to a drop, red is blocked, and nothing is drawn where there is no floor. **None of this stops you driving the track.** Unlike a Gap, a hole here is never refused.

## How the lane is read

- Floor counts from 3 m above the lane to 15 m below it. Floor that climbs away from a low lane is followed, up to 15 m above it. So **the lane picks the level**: run it along the upper deck and the deck underneath is ignored.
- In legacy boundary mode, falling more than 16 m below the lane puts you back at the last checkpoint. World boundaries can override this (below).
- **Rivals stay inside the lane's width.** Make it as wide as the part you want them to use.
- You can leave the lane yourself. You only have to pass each gate within its width.

## Rivals

They read the floor once, before the start. They steer round what stands on it, keep off the edges, drop down steps, and hop short holes or drops. They take a hole the whole lane has to cross at whatever speed they arrive with, so give them a run at it. If a hole cannot be jumped, they will fall in it.

They can choose simple rails above floor or spanning a hole, provided the approach and exit have suitable ground and their frame can hop that high (about 4.4 m for Light, 1.9 m for Medium and 0.9 m for Heavy with the saved tuning), but they do not plan to ride something that moves. A rail that ends high in the air counts if it crosses a hole and every pace from about 200 km/h up lands on clear floor. Start a rail no more than 0.4 m above the deck and pilots can drive straight on without a hop. A crossing that only works by lift is for you, not for them. Every opponent driver works on open ground. The reactive drivers (B to E) plan their route once, right after the floor is read, which takes about two seconds on a course as long as Dry Dock.

## Checkpoints

By default, automatic checkpoints stop before open ground and resume on road. The start line needs road under it.

Enable **Hybrid checkpoints** in Track Lab to fill in around hand-placed gates. Dry Dock uses this setting. On A to B tracks with **World boundaries**, the race also scans open ground before driving. It looks for wide, straight, clear restarts and skips jump approaches and landings. These extra gates use the world crossing limits and have no painted frame. Select an open point to see their distances into that stretch. Check the floor scan after moving props or changing guide height.

Select a single road point and click **Add checkpoint here** to place a marker at the corresponding guide position. It stays there if you move the point later. Adjust the marker to cover all intended lines. A manually placed gate takes priority over nearby generated gates.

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

To check that every rival can finish a course, and see where the others stop:

```sh
godot --headless --fixed-fps 60 --path . -- --course=custom_Dry%20Dock --pack --racers=6 --rival-frames=medium --shared-tuning --seconds=280 --test=res://tests/course_completion_benchmark.gd
```

Run it for `light`, `medium` and `heavy`. A rail or jump that only one frame can reach shows up here.

## World-boundary courses (V2)

For a multilevel course, turn on **World boundaries** in Setup → Checkpoints & recovery.
The lane still guides progress and rivals, but falling below the lane no longer resets
a racer. Set **Reset below world Y** to your water/abyss elevation (absolute metres).
Use **Add reset volume** to place an invisible, non-solid box; move/rotate it in the
3D view and adjust its sizes in the selection panel. Crossings are swept, so fast
machines cannot skip thin boxes. This applies to player, AI, flight and grinding.
Existing layouts retain their previous lane-relative boundary until opted in.
Dry Dock opts in, using Y = -300.

World-boundary courses use directional, world-space race gates. **Gate extra
width / side**, **Gate depth below**, and **Gate height above** set the size for the
course's gates. The viewport draws their rectangular opening. Gates still count in
order and determine race validity, rank and sector timing. They do not dictate
where a racer can drive; they are not collision walls. Test section boundaries
retain their previous behavior.

### Authoring a drop onto a ship deck

1. Put the last approach point at the lip. Put the next point **where racers land**, several frames of travel down the deck. At 400 km/h a racer covers about 111 m each second. A point directly under a cliff can send the guide almost vertically downward. Track Lab flags open descents steeper than the floor scanner accepts.
2. For a measured jump use **Gap** from lip to landing. For a drivable ramp keep **Open ground** on and follow its surface. Place intermediate points at changes of slope. Keep the guide on the deck beneath overhead rails so rivals can scan a grounded route.
3. V2 road width accepts up to 1,000 m in the dock, Inspector and edge gizmo. Keep the guide only as wide as the useful racing corridor. A very large scan makes the grid coarser, and tight bends can narrow the compiled width. Select an open point to see scan resolution warnings, cyan route tiles and checkpoint fallback reports. The cyan path estimates clearance. The pilot also considers speed, rivals and rails.
4. On a world-boundary track select a **Checkpoint** and choose **Opening → Use marker position**. Move the marker to the deck at the base of the opening. Set width and reach above and below it to cover both routes. Yaw turns the opening relative to guide heading. The blue rectangle shows where forward crossings count. The nearest guide sample sets order. Check this order after moving a marker near stacked routes. With **Hybrid checkpoints** off, the first manual gate replaces all automatic ones.
5. Put checkpoints on settled floor after the landing. **Restart side** biases the fallback on open ground in metres from the guide, positive to the right. Orange marks the request. Select an open point to see the actual scanned fallback or a warning. The scan looks for clear floor up to 60 m back. If none exists, move the checkpoint before testing, since the default guide fallback may be airborne. A marker that excludes the ordinary driving line can still strand rivals. Test both routes in a pack.

Recovery uses a small per-racer history (5 samples/s, up to 50); only grounded,
non-grinding, upright positions on or near the lane in the currently credited race sector qualify.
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

## Scatter props on a deck or terrain

Select the road point where the guide enters the deck. In **Edit → Scatter layers → Add scatter → Mesh / kit**, choose a mesh or kit folder and an individual placement rule. Set **Surface** to **Open ground only** for the deck or **Road + open ground** for a layer crossing both surfaces. Existing layers default to **Built road**. Joined runs, swept barriers, fences and chevron boards remain on built road.

1. Start with **Centre** and **Decoration**. Choose **Stretches** to cover the deck, then **Generate scatter**. If you use edge placement, the edges follow the guide width. Narrow the guide or adjust the offset if the deck ends sooner.
2. The tool looks for static world collision from 3 m above the guide to 15 m below it. It aligns each base to the floor normal and applies **Vertical offset** along that normal. Keep the guide near the intended level on stacked decks. Unmarked static roofs can count as floor.
3. Missing floor, steep faces, moving supports, other scatter props, marked kit obstacles and unsupported base corners are skipped. The test samples the centre and four corners of the mesh bounds. Check long pieces visually for smaller holes or clipping between samples.
4. For **Box obstacle**, recheck the cyan route after placing the layer. The guide's nominal passing width can exceed the usable deck. Layers save fixed placements. After moving the deck, open **Edit layer → Rebuild scatter**. The previous layer's boxes are ignored in the support test. A failed rebuild leaves that layer intact.
