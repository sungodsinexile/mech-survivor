# Proposal: make any object move

**Status:** step 1, slide and spin, is built. See [Making things move](MOVING_OBJECTS.md). The rest is still a proposal. 27 Dec 2026.

## The idea

Movement is something you add to an object, not a special kind of obstacle. Place a crane magnet, container, wall or whole group of pieces as you do now. Then add a **Mover** to it and choose how it moves. Remove the Mover and it is ordinary scenery again.

The level designer decides what moves, where and why. The tool makes that quick to try.

## Using it

1. Select any object in Track Lab or a freeform world.
2. Press **Make it move**, or drop a Mover onto it.
3. Pick a movement and drag a handle in the 3D view to set where it goes.
4. Press **Preview** to watch it in the editor, without starting the game.

### How it moves

| Movement | Set by | Good for |
|---|---|---|
| Slide | Dragging the far end | Crane magnets, doors, lifts, barges |
| Swing | Pivot, direction and angle | Hanging hooks, cables, wrecking weights |
| Spin | Axis and speed | Fans, turntables, radar dishes |
| Follow a path | Drawing a curve | Trains, drones, vehicles |

All four share the same few settings: **speed**, **pause at each end**, **starting point in the cycle** and **ease in and out**.

### When it moves

| Trigger | What it does |
|---|---|
| Always | Keeps repeating for the whole race |
| From lap N, or the last lap | Moves once and stays there |
| Switch | Moves when a racer drives through, or shoots, a linked switch |

A door is just a Slide with a different trigger, so doors need no separate system.

### What a hit does

- **Push** shoves racers aside with no damage. This is close to how things behave today.
- **Hit** costs armor and speed based on how fast the two came together, like hitting a wall.

## Help while designing

- A faint copy at the far end, and an outline of everywhere the object will travel.
- A readout of the open road on each side, at its narrowest and widest.
- How long it takes to cross, next to how far away it can first be seen.
- Warnings, never blocks. For example, "this closes the whole road for 2 seconds".

## Example: the Shipyard magnet

Add a Slide to the second gantry magnet, at about 950 m.

| Setting | First guess |
|---|---|
| Travel | 40 m, across the 60 m road |
| Speed | 4 m/s, about 10 seconds each way |
| Height | Lower it 2 to 3 m, since mechs currently fit underneath |
| Trigger | Always |
| Hit | Costs armor |

These are starting points to change by feel, not a finished design.

## What the code allows now

- Both editors keep scenery and anything attached to it when a race loads, so one Mover should work in both.
- In a quick check, a box moving at 4 and 12 m/s pushed a parked mech along cleanly. **It did no damage**, because damage only counts the racer's own speed. "Hit" needs that changed.
- Movement should run on the race clock. That way it stops when the game is paused, starts the same way each race, and can be predicted by rivals and matched by ghosts.

## Limits to know about

- **Rivals assume nothing moves.** They map obstacles once and remember them. Until they learn to read a Mover's schedule, they may drive into moving things or avoid where something used to be.
- **Built road and terrain can't move**, only objects placed on or around them.
- Rails on a moving object, and standing on a moving object, have since been tested and work at slow speeds.

## Suggested order

1. **Slide and Spin, always on**, with the drag handle, preview and Push. Enough to try the magnet and lots of other ideas.
2. **Swing, paths and Hit.**
3. **Laps and switches**, which gives doors.
4. **Rivals read the schedule.** Needed before moving obstacles belong in a real pack race.

Each step can be used by itself, and you can stop after any of them.

## Decisions for the owner

1. Should a hit cost armor by default, or only push?
2. When a switch opens a door, does it stay open for the race, or close again after a while?
