# Freeform world — first editable sandbox

This is the environment workstream's first executable slice. It supports solo A-to-B and the initial [guided-navigation prototype](FREEFORM_PHASE1.md) in Predictive pack mode.
Track Lab, which is still in active use, stock courses and AI policies remain available unchanged.
The new tool does not generate race geometry from a centerline.

## Open, edit, race

For large first-pass structures and continuous ramps/decks, use [Macro architecture kit](MACRO_KIT.md): drag scenes from `kits/macro/` into a world, or open `worlds/macro_works.tscn` and its race layout. Start with landmarks and larger spaces, then place the smaller scrapyard pieces where needed.

1. Open `worlds/freeform_yard.tscn` in the Godot editor. This is the actual
   editable environment: terrain plus ordinary instanceable scrapyard pieces.
2. Expand **Terrain**. Select any child stamp and move it, or change the
   operation/width/depth/blend/rise in the Inspector. Orange ellipse =
   hill/valley; cyan rectangle = plateau or slope. Move the marker in Y to
   change height. Rotate in Y to change orientation. Terrain updates after
   a short debounce.
3. Drag existing `.glb` kit parts from `kits/scrapyard_details/` under World/Kit
   (or anywhere in the world); ordinary Godot collision-bearing geometry
   works too. Save the world. See [kit guide](SCRAPYARD_KIT.md).
4. Open `layouts/freeform_yard.tscn`. The world is shown as a transient
   preview; edit the **world scene** for permanent geometry, not the preview.
   Move the layout markers to match. Reopen the layout after editing the
   world if its cached preview hasn't updated.
5. Select the **layout root** and use its Inspector **Playtest → Drive Track**
   (solo) or **Drive Pack** (Predictive rivals, using current racer count).
   Both save open scenes and immediately launch into the normal race. F6
   on the layout scene remains solo, and the Session menu still works.
   F8 stops editor play.
6. If spawn/reset validation blocks the drive, the game displays a persistent
   report listing exact marker paths, world coordinates, and the cause:
   missing/steep ground, wrong height, outside bounds, nearby grid marker,
   discontinuity or named world collider/headroom. Return to the editor,
   select the layout root, and click **Select Next Blocked Marker**. This
   selects the last playtest's marker; press F in the 3D viewport to frame
   it. For multiple problems, reselect the layout root and click again to
   cycle through them. The Output panel also records the full reason. Fix
   the marker or the world geometry, then drive again. The report is local
   to each layout and updates on every launch; it is not a live editor
   validation. Clearance remains conservative, including the space around
   the marker; ground sampling uses the highest traversable surface.

To make a new world, duplicate the world scene and edit it. Duplicate its
layout scene into `res://layouts/` (unique filename), assign the new world
PackedScene on the root, set a distinct display name and edit markers. Only
layout scenes at the top level of that folder are currently discovered.
Multiple layouts can reference one world. No race-specific node is needed
inside the world; arena/boss modes are future work, not implemented.

## Grindable routes

Drag `kits/macro/grind_rail.tscn` into the **world** scene. Its editable Path3D
curve and generated orange I-beam are saved as source data; extend/curve the
path instead of scaling the node. Rail guides register automatically on load,
including nested kit instances. No checkpoint or AI guide is required for the
rail itself. Keep existing gates and safe ground/deck resets and leave ordinary
colliders clear of the travel path. The generated beam is visual, not a narrow
collision mesh; nearby supports and obstacles are still physical. See
[Grinding Lab / world authoring](GRINDING_LAB.md) and the complete
`worlds/grinding_works.tscn` / `layouts/grinding_works.tscn` example.
Rivals share the same physics but do not choose rail routes intelligently yet.

## Terrain stamps

`FreeformTerrain` is an ordinary @tool Node3D. Its Size is X/Z extent in metres
around the terrain origin; cell size is desired sampling pitch (up to 256
cells per axis, so very large terrains automatically coarsen). Base height,
seed, relief and frequency define the deterministic noise surface. Relief 0
gives a flat base. Set Surface Material to a shared kit material or your own.

Add a child Marker3D with `terrain_stamp.gd`, or duplicate an existing stamp:

- **Hill / valley:** smooth elliptical bump; marker Y = signed height *added*
  at its center, fading to zero at the ellipse edge. Width/depth are full spans.
- **Flat pad:** marker Y = absolute height relative to terrain; rectangular
  level patch with smooth exterior Blend distance.
- **Slope:** marker Y = center height; Rise is the change from local +Z to -Z.
  Rectangular grade with exterior blending. Positive rise climbs forward.
- Stamps combine in scene-tree order. Translate and yaw them; do not scale or
  tilt individual markers. The terrain itself may be translated. Use simple
  gentle geometry and make slopes sufficiently long for high-speed traversal.

Mesh generated from the source and matching runtime triangle collision are
transient, not saved. Inspector properties and child transforms are saved
as text, and deterministically regenerated. Smooth visual normals do not
guarantee contact normals; lower cell size for detail within the mesh budget.
This is a heightfield, not a mesh sculpting package: overhangs/upper decks,
holes, walls, bridges and precise ramps should be modular meshes with their
own collision. No per-pixel material painting, brush/tool dock, or automatic
scatter yet; one material per terrain, editable stamps and ordinary scene
assembly are intentionally the minimum.

## Race layout contract (AI handoff)

Class files are in `scripts/world/`. Relevant to
[freeform navigation](FREEFORM_AI_HANDOFF.md):

- `FreeformLayout`: root identity transform required. `world` PackedScene
  instanced independently, `playable_bounds` world-space AABB, `guide_width`
  advisory only. `Start` Marker3D is actual player transform (local -Z forward,
  origin at spawn height, typically ~1 m above ground). Optional `Grid` group
  holds additional ordered Marker3D transforms for the future AI pack; they
  supply additional rivals and are clearance checked before GO. `Guidance`: ordered
  Marker3D children, arbitrary positions, no generated road. `Checkpoints`:
  ordered FreeformGate children, each with a child `Reset` Marker3D oriented
  forward on safe ground; `Finish` FreeformGate. Guide extends through
  start/finish and should be non-overlapping and roughly follow gate order.
- Each FreeformGate has width/height, local -Z crossing direction and a
  rectangular plane at local Z=0 (bottom Y=0, top Y=height). Gates count only
  if the swept world-space segment passes through correctly and in order.
  It is valid to be far from the guide and at another legal elevation.
- `FreeformCourse` extends Course solely for compatibility with the racer,
  camera, HUD and timing. It exposes `layout`, `world_root`, `gates`,
  `resets`, `start_transform`, `grid_transforms`, `revision`, `crossed_gate_volume(index,from,to)`.
  Guide sampled ~4 m; projection ignores height, progress is nonwrapped.
  Do not use guide positions as actual surface positions or infer physical
  collision from guide_width. Runtime racer collision uses the actual world.
  Off-course checks use playable_bounds, kill height its minimum Y.
  Start and checkpoint reset positions are explicit. Wrong-level progress
  checks rely on gates, not on the projected guide. Overlapping branches and
  comparable branch ranking remain the AI workstream's follow-up.
- FreeformCatalog discovers layouts, gives IDs `freeform_<filename>`, and
  hashes layout/world scene source for ghost separation and telemetry. Mesh
  asset or external resource edits aren't currently recursively hashed.
- Race and menu now permit Predictive freeform packs. The adapter caches collision-backed ground and clearance queries, validates active grid and reset transforms, and shares the existing directed gate validation between rivals and the player. Fast/Momentum-first remain unsupported on freeform worlds and are reported explicitly. The static ground surface must also be on collision layer 3 (bit value 4, in addition to world layer 1; FreeformTerrain sets it automatically). Keep obstacles/overhead geometry in separate world colliders. See [Phase 1 checkpoint](FREEFORM_PHASE1.md) for limitations and profiling results.

Bounds are a simple prototype AABB, not a detailed volume system. Gates
are visible thin cyan rectangles; signage and route HUD are not final.
Validate layout after edits, especially safe reset positions and widths.
Layout checks catch missing required nodes and out-of-order guide gates;
they do not prove a whole route is traversable or that every reset is safe.

## Verification

```sh
godot --headless --fixed-fps 60 --path . -- --course=freeform_freeform_yard --test=res://tests/freeform_world_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=freeform_freeform_yard --freeform-drive --test=res://tests/freeform_world_probe.gd
```

First probe checks collision rays, stamps, actual driving for 3 seconds,
ordered directed gates, wrong width/height/direction rejection, bounds and
authored reset. Second is a real throttle-only run through the example
world. F6 can be exercised by launching the layout directly with Godot.
Hands-on owner playtest determines whether the elevation/obstacle layout
is actually interesting, not just traversable.
