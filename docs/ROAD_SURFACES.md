# Road surfaces

Two shaders that give the ground depth: a drone-laid track deck for built road, and worn concrete for everything around it. Looks only. Grip, collision, rivals and ghosts don't change.

**Status:** first version, not yet judged in play.

## Use it

**Track.** Select road points and open the Track Lab dock. **Surface** sets the road from each selected point to the next. **Whole track** sets every stretch left on *Same as track*. To damage a stretch, select its points and choose *Drone deck, wrecked*.

**Color.** *Color* repaints the selected stretch and *Track color* the rest. Grip panels, frame and underside follow it. Scuffs, dust, the center channel and the edge line don't. *Reset* goes back. The standard road can't be colored, so give it a surface first. The other colors are in the surface material.

**Thickness.** The road is a slab with sides, end caps and an underside, 1.5 m deep unless you change *Thickness*. 0 brings back the thin sheet. Leave room for it where track crosses over track. Machines still collide with the top alone, so one jumping from below passes through the slab.

**Scenery and ground.** Drag a preset from `res://materials/surfaces/` onto **Material Override**, as with the illustrated materials. Keep these on things that stay still.

| Preset | For |
|---|---|
| drone_deck | The normal track |
| drone_deck_wrecked | Stretches that earlier racers tore up |
| sluice_concrete | Dams, walls, poured floors |
| rough_ground | Terrain off the track |

To make another, duplicate one under a new name. Track decks need `track_deck.gdshader` to show up in the dock. Most settings have a tooltip.

## Settings to try first

| Setting | Does |
|---|---|
| Age | Cracks, chips and dirt together, from new to ruined |
| Relief | How strongly edges and pits catch the light. Zero is the old flat look |
| Calm At Speed | How much fine contrast fades by 400 km/h |
| Slab M, Turn Deg | Slab size, and turning the slabs to follow the road (concrete) |
| Coupling M | Distance between full-width bars (deck). Under 37 m they flicker at 400 km/h |
| Grit | Loose sand and gravel (concrete) |
| Underside Light | How bright the sides and underside are, as the sun never reaches them (deck) |
| Break Repeats | Turns and shifts the pattern at random in patches, so wide ground and big rocks don't look wallpapered. On in rough_ground, off in sluice_concrete. Costs more texture reads |

## Why the old floor looked flat

`illustrated.gdshader` paints anything within about 64° of the sun in one tone. That suits big shapes, but a floor can't show a bump. The new shaders keep those bands for the overall shape, then add a lit or shaded edge wherever the bumpy surface differs from the smooth one. The colored shadows carry the detail too, so shade doesn't erase it.

Joints come first. Cracks, chips and dirt all read one damage value that is strongest near them, so the damage looks connected.

## Flicker

Measured over one second at 400 km/h in Dry Dock, 640 x 360. The number is how many of 59 frame changes had more than a quarter of a third-by-third block swing in brightness together.

| | Old look | New, no fade | Fade 0.5 (default) | Fade 0.75 |
|---|---:|---:|---:|---:|
| Track | 1 | 49 | 30 | 9 |
| Sluice | 27 | 37 | 21 | 9 |

**The track flickers more than the plain road did.** At 0.75 the plates nearly vanish at speed. Choose by eye, and raise it before showing the game to other people. This is a rough check, not a certified photosensitivity test.

## Limits

- **Graphics card cost has not been measured.** Compare frame time in Dry Dock on the laptop with the surfaces on and off.
- The slab's outline is modeled. The channel, slots and girder bays are drawn on.
- Surfaces need a V2 Track Lab road. Mountain descent and the older courses keep theirs.
- Assigned surfaces stay visible with **Illustrated materials** off, and don't follow the palette.
- Concrete slabs line up with the world, not the road. Use **Turn Deg** where that shows.

## Where it lives

`shaders/surface/` holds the shaders, `tools/make_wear_textures.py` makes the two damage textures, and `scripts/track/track_road_mesh.gd` gives the road its metres. `SpeedRefs` hides its joints, patches and dashes where a road has its own surface, and tells the shaders how fast you are going.

```sh
godot --headless --fixed-fps 60 --path . -- --test=res://tests/road_surface_probe.gd
```
