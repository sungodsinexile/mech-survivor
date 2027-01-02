# Track Lab — making tracks

Track Lab makes closed circuits, A to B races and test roads. Use the **Track Lab** dock and 3D view for road editing, the Scene tree for scenery groups and the Inspector for terrain. See the live [README](../README.md) and [separate movement and AI findings](TRACK_LAB_FINDINGS.md).

## Make a track

1. Open the dock with the **Track Lab** button above the 3D view.
2. Press **New**, type a name, pick a type and press **Create track**. You get a small track that already drives. "Folder/name" puts it in a subfolder.
3. Add road from **Build → Build road**, or drag the numbered points.
4. Press **Drive**. F8 returns to the editor.

| Type | What it is |
|---|---|
| Closed circuit | The road loops back to its start. Three-lap races, solo or with rivals. |
| A to B race | The road has two ends. One run from start to finish, solo or with rivals. |
| Test road | An open strip for trying one feature. Solo only, no finish and no records. |

Change the type at any time under **Setup → Course**. The road stays where it is. **Copy of the open track** in the New track list makes a variant to experiment on.

## Direct a Moment

V2 courses support an opening before countdown and one-shot cuts along the road. Both use a **RaceMoment** resource for settings and a **PackedScene** for staging. Examples live under `res://cinematics/`. The game still owns race time, the player, enemies, HUD, skip and handoff.

### First shot in Dry Dock

1. Open **Setup → Opening cinematic → Preview opening**. An empty slot previews the flyby without assigning it. Enable rivals to see the grid. Enter or Start skips to the normal countdown. F8 stops the test.
2. Choose **Copy** beside the opening slot and save the course. This assigns a new .tres and .tscn under cinematics. Undo restores the old assignment and keeps the files. **Edit scene** opens the assigned scene, or the shared sample if the slot is empty. Copy before changing shared assets.
3. From the **course tab**, click **Edit scene**. Keep Track Lab visible in the cinematic tab. Click **Select AnimationPlayer**, choose **play** and scrub. The dock monitor follows the current shot. Click **Select shot camera**, then press **F** over the 3D view to frame it. Key position, rotation and FOV. Return to **Select AnimationPlayer** for the next cut.
4. The sample pans over RoadPoint69, dives at RoadPoint82, shows the finish and looks back at the grid. On the scene root, edit **Anchors** to map each pivot to a different point by its exact node name, or use `@finish`. Moving a point moves its shot. Update the mapping if you rename a point. A missing anchor warns and leaves the pivot local.
5. Save the cinematic. Return to the course and use **Preview opening** for the actual racers, captions, effects and race lighting. **Drive** includes the opening only once assigned. Section tests and **Drive from point** bypass it.

**Where did the scenery go?** The FileSystem opens a reusable cinematic by itself. Opening the course in another tab does not link them. Use **Edit scene** on the track to load or refresh its temporary backdrop, including unsaved layout edits. This works even if the cinematic is already open. The backdrop is aligned to the current shot, so scrub to a camera's cut before editing it. Only the active camera's surroundings are positioned for preview. The snapshot includes visible meshes, the generated road and directional light. It stays out of the saved cinematic. For open ground or a moving player the preview origin is an estimate based on the road guide.

### Key a lighting change

1. Select Dry Dock **RoadPoint69 → Edit → Checkpoint & race cue → Edit scene**. Enter through Track Lab to load the preview scenery and a temporary copy of the course lighting.
2. Select the **interloper** root. In **Environment**, set the target sun elevation and turn, color, energy, ambient fill, mist, sky, exposure or contrast. Sun Turn is an offset from the incoming light direction. The reveal shares its scene with other encounters. Use **Copy** before making timing or palette edits that should be unique to another course.
3. Select **AnimationPlayer → play**. Scrub the **Lighting Mix** track. Zero restores the incoming look, one reaches the target. Dry Dock holds the first 0.95 s, blends to dusk by 6 s and holds through release. Keep the final key at one to leave dusk in place. For a flash, key back to zero. Use ordinary continuous value tracks on the root, with looping interpolation off. The other Environment fields can be keyed too.
4. Save and use **Preview moment** at the entry. Drive through the exit to judge the low sun over water. The covered highway supplies the darkness. The jump uses the same light with a clear sightline. Tune Sun Turn if the road changes.

**Animate Lighting** on the assigned RaceMoment enables the effect. Only Dry Dock's three_waves resource opts in by default. Turn it off to compare, then reopen **Edit scene** to refresh the captured preview. Course lighting stays untouched on disk. The effect needs course lights and a WorldEnvironment. Enable volumetric fog and color adjustment there first. Sky colors target the illustrated sky's back_color_top and back_color_bottom uniforms. Time-of-day changes do not run continuously while driving.

Skipping samples the final lighting keys without firing animation events. Retrying a pursuit retains the look. A section start reconstructs the opening and preceding lighting changes in road order. **From here** on the cue includes its end state. **Preview moment** starts before it.

### On the road

Select a single point and expand **Edit → Checkpoint & race cue**. For an independent scene, leave **Race cue** at **None** and assign a Moment, or use **Copy** to start from the flyby. For a pursuit, select **Interloper enters** and pair it with **Escape**. An empty entry slot uses the shared Interloper. Use **Copy** for local changes. Click the assigned resource to tune skipping, braking, release text and music. **Preview moment** saves the course and starts a solo test at the cue without the approach. A clear spawn is required. For real braking speed and airborne behavior, drive in from an earlier point.

Standalone scenes pause the field and preserve velocity unless **Emergency brake** is enabled. They play once per race on forward crossing outside active pursuits. Leave space for a grounded trigger and avoid overlapping cues. Pursuits always brake for their reveal. **Silence music** pauses the playlist for the cut. **Chase music** optionally takes over until Escape. Use a looping stream on the Music bus. With no replacement, the playlist resumes on release.

### Scene conventions

- Keep the stage script on the Node3D root, with an AnimationPlayer child named **AnimationPlayer** and a non-looping **play** animation. Its length sets the handoff. Keep an initial valid **Shot** on the root. Key **Shot** as a discrete camera path relative to the root, e.g. `Vista/Glide`. Key **Dialogue** with a blank string to clear a caption.
- The root is the player at the cut, facing local −Z. +X is right, +Y is up. Anchored pivots instead use the road center and tangent. Animate their children, leaving the pivots free for placement.
- **@wall** as an anchor puts a pivot beside the nearest tall wall, a little behind the player and facing them. If there is none it uses open ground. Track Lab cannot preview the real spot, so judge those shots with **Preview moment**.
- **Boss reveal** on the root drives the Interloper's part. Put **Enemy** under an anchored pivot, then key **Boss Pose**, **Boss Shade**, **Gunfire**, **Boss Event** and **Title**. Children of a node named **Props** are thrown about on `slam`. A camera named **Orbit** swings between the live chase view (Orbit 0) and over the shoulder (Orbit 1). End on 0 for a handoff with no cut. **Skid** is how far P1 slides first.
- **Speaker** is an optional Marker3D for the racer double. Key visibility, position, rotation and the root's slide speed. The double boosts away at release. **Enemy** positions the Interloper during a pursuit. The chase director takes over on release. These markers have no race physics.
- **Copy** separates the embedded animation. External assets such as meshes, sounds and external animation libraries stay shared. Save changes in the cinematic tab before previewing.

## Stage a highway pursuit

On an open V2 road, select one road point at a time in Track Lab.

1. Give the player a clear run out of the last technical corner. Set **Race cue → Interloper enters** on the point where the highway opens.
2. Set **Race cue → Escape** on a later point before the drop. An unmatched cue produces a warning and no chase. The pair follows those points when you reshape the road.
3. Save and **Drive** with rivals. For a short iteration, drive from a point before the entry. On Dry Dock, start from RoadPoint68 to see the cutaway at RoadPoint69. Starting inside the interval skips directly to pursuit.
4. Compare coasting with overboost. Watch whether the player chooses to flee and can still read the next car or post as the camera pulls back. Leave a clear sightline on the left for the reveal.

With the default resource, the first forward crossing pauses the race clock and rival physics for a 7.5 second reveal, once P1 is on the ground. P1 skids to a stop, the camera swings over the shoulder to the boss parked by the nearest wall, he wakes, rears up, fires over P1 and slams down, and the camera swings back to the chase view. **Enter / Start** skips to **RUN!**, which returns control immediately. There is no second countdown. Nothing in the reveal does damage. Crossing the same cue again after a reset does not replay the cutaway. If P1 is in the air, grinding or spinning at entry, the director waits up to 120 m for a safe stop, then continues the chase without interrupting the maneuver.

The single sealed pursuer uses scripted ram contacts and stays outside the race standings. It stays on the ground, closes as forward speed falls and drops back at speed. It starts on the left flank and the camera eases back to normal over the final 4% of the interval. See **Frame the boss** below. Rivals more than 80 m behind on the same straight can request forward boost on a clear, nearly straight run. Race exports include `pursuit_start`, `pursuit_release` (when a cutaway plays), and `pursuit_end` with time and station.

### Frame the boss

The camera pulls back and up on its own, just far enough to hold the boss as well as your racer. Near you, all of it stays in shot. Further behind, part of it does. Your racer stays in the middle. These are in the **Pursuit** group of the entry Moment:

- **Distance Multiplier** and **Extra Height** set the closest view. The camera only moves out from there. 1 is the normal distance at speed. Neither has an upper limit, type any number. They used to be scaled down by Camera inertia & effects. Now you get the number you set.
- **Furthest Camera** is how far it may pull back. Higher shows more of the boss, lower keeps your racer bigger.
- **Far Share** is how much of the boss stays in shot at its furthest.
- **Separation** is clear road between you and its near side when it is alongside, blades included.
- **Near Gap** and **Far Gap** are how far behind you it sits when you are slow and fast. Negative puts it ahead. This changes the picture most: every metre behind you pushes the camera back about a metre.
- **Lineup Distance** (Ramming group) is the furthest it drops back to line up a ram. It does not change when it reaches you or how fast it is going.
- **Keep Boss In Shot** off gives you a fixed camera again.

### How it drives

The Interloper is not attached to your racer. It has its own speed and weight, and picks a new move every couple of seconds: alongside, out wide, ahead and looking back at you, across in front of you, behind your shoulder, or a **sideswipe**. So a boost leaves it behind and hard braking makes it overshoot. It steers round **ram target** wrecks and holes in the road, folding its blades for a tight gap, and never sits between you and the camera for long.

- **Restlessness** (Driving group) is how much it moves about. 0 stays beside you.
- **Swipe Chance** and **Swipe Damage** control the sideswipe. It raises its blades for 0.7 s first. A hit shoves you sideways and can't finish you.
- Steer into it and you shove each other. Crowd it into a wreck and that counts as a counter.
- **Turn round and it turns too.** It brakes, swings about and chases you back, with its guns and rams working that way as well. It stops where the chase began. Drive off that end and you restart the chase with its damage kept. If it destroys you, its damage resets as before.

**Impact Punch** (Ramming group) is the ink flash, freeze and slow motion when it hits a wreck. 0 keeps only the explosion. Each of the first four wrecks also takes a piece off it. The code is in `scripts/race/interloper_rig.gd` and `wreck_blast.gd`.

### Direct a ramming encounter

Select the **Interloper enters** point and use **Preview moment**. Skip the reveal with Enter or Start. For the first test, accelerate down the highway. During **TARGETING** it drops back to your shoulder, shuts, and paints a yellow lane that follows you and ends at the wreck it would hit. **DODGE!** turns the lane red and fixes it. Leave the lane. It swerves in from the side and goes straight down it. The camera pulls back to keep it in shot. A small sideways swing is scaled by Camera inertia & effects. You can escape at the jump with zero counters.

- **Use the cars.** Leave the entry Moment empty for the default or enable **Ramming → Use Ram Targets** on your own copy. Mark individual vehicles between entry and Escape. No intermediate cues are needed. At entry the director reads each visible vehicle once and plans a pass **Counter Lead** metres before its near face (45 m by default, 90 m on Dry Dock). Cars just after a bend are left out, because the boss needs about 500 m of straight road to line up. This assumes stationary vehicles. Move a car and restart the preview to retime it.
- **Spacing.** The attacker keeps the full warning and skips cars that arrive too soon after recovery. Faster runs can therefore see fewer charges. If you want a particular car to get an attack, leave room before it or use explicit Ram points. The attacker tracks the player, so the pilot must still bait the attack and dodge.
- **Fallback.** If no reachable car is found or Use Ram Targets is off, **Charge Beats** are fractions of the entry-to-Escape distance. For example, 0.35 means 35% along that stretch. The default fallback is 35%, 54%, 73% and 92%. Marked vehicles still count for impacts in manual and fallback modes.
- **Write your own script.** Select an intermediate road point and choose **Race cue → Ram**. The first explicit cue replaces the entire default list for that pursuit. Add one point per intended intercept. Aim for about 400–500 m between cues at full speed. The director anticipates contact from current speed, shortening the tracking phase when necessary. A missed or already passed cue is skipped. Acceleration, braking and recovery shift the actual crossing.
- **Set up a counter.** Select individual car roots or Track Lab blockers, together if desired. Under **Edit**, check **Interloper ram target** and save. Place a car about 40–60 m beyond the intended intercept, leaving an open lane alongside. Line up with the car while targeted and dodge on commitment. Each pass can score one counter. A car needs a visible MeshInstance3D or a mesh child. An entire combined street or MultiMesh scatter layer is unsuitable. The tag adds no player collision. The ram checks a swept segment against mesh bounds that turn with the car, widened by **Counter Margin**. Once past you it drifts up to 14 m to hit the car square. Cars stay intact.
- **Tune.** Copy the entry Moment for a local variant. Open the resource's **Ramming** group for timing, relative closing speed in m/s, damage fraction, recovery, default beats and counter threshold. Disable charges for a presentation-only pursuit. Defaults give 1.1 s tracking, about 0.6 s from lock to contact, and 35% maximum armor damage, halved on a graze. Armor recharge pauses during the threat. Energy and armor-powered boost still work. Two counters disable the machine. **Hit Width** is how much of the painted 16 m lane really hurts. Dry Dock uses 1.9 s tracking, 1.2 s to dodge, 10 m hit width and five counters. The attack never targets rivals.
- **Failure.** Destruction during the threat restores the player's entry position, resources and checkpoint history after the regular recovery delay. The cutaway stays skipped. Time and rivals continue. Section starts inside the chase use their own entry state.
- **Race log.** Look for ram_skipped, ram_tracking, ram_commit, ram_hit, ram_miss, ram_counter and ram_disabled. Run the scripted trajectory probe with `godot --headless --fixed-fps 60 -- --course=custom_Dry%20Dock --test=res://tests/ram_probe.gd`. Add `--fast` for 600 km/h.


### Read the pursuit in Track Lab

The road preview labels entry points in orange, Escape in green, Ram in pink and standalone moments in purple. The plan and height maps ring the same points in those colors. The first Escape closes the pursuit.

**Flank** sets the starting side. See **How it drives** for what the Interloper does between attacks.

In **Sound Board → Combat**, adjust `interloper_missiles` (double chirp at launch), `interloper_track` (rising buzz while lining up) and `interloper_dodge` (sharp lock signal). These play on the Cockpit bus so distance from the camera does not mask the warning.

### Stage the weapons before a charge

Dry Dock currently assigns `res://cinematics/three_waves.tres` at RoadPoint69. Use **Preview moment** to try the fight. Despite its filename, this resource uses automatic vehicle timing and five counters to disable. In **Ramming**, set **Boss Name** and **Hits to Disable** together. Each counter removes one bar segment. For a fixed three-wave comparison on a copy, clear **Use Ram Targets** and set the threshold to at most three. Its fallback intercepts are at 31%, 61% and 91%. Explicit Ram points take priority.

With automatic targets, the director can repeat the gun and missile sequence after a short pause when the next vehicle is far away. At high speed the director shortens the cannon burst or skips missiles to leave time to line up the ram. The cannon trails a fast racer. Amber rings mark fixed missile impacts, so change lanes once they appear. Each volley can deal damage once (10% of maximum armor by default). Weapons go quiet for tracking and the charge.

- In the entry Moment under **Weapons**, clear **Weapons Enabled** to practice charges alone. An empty **Assault** uses `res://cinematics/standard_assault.tres`.
- On an explicit **Ram** point, use **Lead-in** to assign a local AssaultPattern. Zero burst seconds omits the gun. Zero missiles omits the salvo.
- Look for `cannon_fire`, `missile_volley` and `missile_hit` in the race log. Run `godot --headless --fixed-fps 60 -- --course=custom_Dry%20Dock --test=res://tests/assault_probe.gd --three` for the scripted three-wave run. Omit `--three` for the four-beat fallback or add `--fast` for 600 km/h. Use `res://tests/target_timing_probe.gd` instead for automatic vehicle timing on Dry Dock.

## Recover from scenery

On tracks using **World boundaries**, hold throttle while pinned to recover automatically after roughly 1.8 seconds. Coasting and braking do not request a reset. Recovery looks for a supported, unoccupied position at least 12 m back in the current checkpoint interval, then falls back to the checkpoint. Section tests restart at section entry. Rivals probe scenery, try steering and sideways thrust, then look for another clear approach behind the obstruction. Look for `trapped` reset events in the race export.

**Setup → Course → Wall brace** is an optional V2 experiment. Hold jump through impact to rebound. Press jump in the final 0.18 seconds before contact for a stronger kick. The release stays within 75° of the road direction on either side. When the wall blocks the whole available arc, the frame pops up facing downtrack. No input leaves normal wall impacts in place. Compare the same corner with this disabled before deciding whether to keep it.

## Speed up large course saves and loads

Save the course under `res://courses/`, then choose **Setup → Scene maintenance → Optimize scene**.
Save again with **Ctrl+S** and commit both the `.tscn` and its sibling `<course>_collision/` folder.
Keep the course in text format so Track Lab can discover it and Git can show layout edits.

The button writes large embedded concave collision shapes to binary `.res` files and verifies
their triangles before swapping references. Shared shapes stay shared. Already external shapes
are skipped, so run it again only after adding more embedded collision. Undo restores the scene
references and leaves the files on disk for redo. Keep files referenced by any course.

## Rework an existing V2 layout

### Make room for an encounter

1. Select the first point **after** the stretch you want to lengthen. Ctrl-select any scenery groups, gates, blockers or reset volumes that should move with it in the Scene tree. Choose direct children of the track root, leaving unrelated landmarks alone.
2. In **Edit → Insert or move points → Move / rotate section…**, choose the final point in **Through**. One selected point defaults to the rest of the road. Selecting two uses the entire range between them, in scene order. Circuit ranges stop at the last point without wrapping.
3. Set relative X/Y/Z distances in metres and an optional Y turn in degrees about the first point. Enable **Include selected scenery / markers** if wanted. **Apply section move** is one undo step. Check both connecting bends afterwards. Rebuild any affected scatter layers, which store fixed placements.
4. Select the point before the newly opened space. Set the count beside **Insert after selected** and insert 1–16 points. One inserts at the midpoint. Intervals divide the curve parameter, so actual distances can vary. The road may smooth itself again. Open stretches stay open. Gaps need a road shape before subdivision.
5. Drive from the preceding bend. At 400 km/h, 1,100 m buys about ten seconds. Test the approach before adding scenery.

### Estimate how long a section plays

Open **Test → Speed preview → Show seconds ahead in 3D** and set a speed (default 400 km/h). Pick a point for the distance, time and elevation change to its neighbour. Shift-select more points to measure from the first to the last in road order. Pink marks show where 1, 2, 3 and 5 seconds of travel would take you from the first point. They stop at the guide end or one lap. This assumes constant speed along the guide, including through open ground and jumps. Verify the actual racing line in Drive Track. The preview stays out of saved scenes.

### Shape land around the road

Select a road point, then **Build → Build road → Add terrain region**. A separate 1 km square is centered on that point. This leaves imported landscapes untouched. Hide or move overlapping scenery and disable its collision on a test copy if needed. A region is a new surface, not a modifier for a Blender mesh.

- In the Inspector, set **Size**, **Base Height**, **Relief**, **Surface Material** and optional grayscale **Heightmap**. Black adds zero and white adds **Height Range**. Use position and Y rotation. Keep node scale at one and the region upright.
- Add **TerrainStamp** children for hills, flat pads and slopes. These apply in child order after the heightmap. The final road fit follows the compiled built road, including width, elevation and banking.
- **Cut only** lowers intruding hills and preserves valleys beneath bridges. **Cut and fill** also raises low ground. **Independent** ignores the road. Settings apply per region. Open ground and gaps have no road fit. Use separate geometry for tunnels and stacked routes.
- **Clearance** lowers the bed below the racing surface. **Shoulder** extends the bed beyond the edge by at least a cell diagonal. **Falloff** blends to the landform. Inspect steep banks and abrupt transitions. Reduce **Cell Size** or increase clearance if terrain pokes through. Each axis tops out at 256 cells. Use smaller regions for detail. Adjacent regions do not automatically stitch.
- Editor and race collision use the generated grid. The scene saves the inputs. Move the road away and the underlying terrain returns.

### Test a turn

**Edit → Scatter layers → Add scatter → Source → Chevron boards**. Pick the outside edge and set **Point to** manually in the direction of travel. Try 6 m height, 30 m spacing and a vertical offset above the barrier. These fixed-colour signs have no collision. Use **Rebuild scatter** after moving the road.

## Dress a road with scatter

Select one V2 road point and open **Edit → Scatter layers → Add scatter**. **Stretches** counts outgoing segments from that point. Under **Source**, choose a generated profile or **Mesh / kit**. For imported props, choose **Mesh** for a single imported OBJ or **Kit folder** for a seeded mix of meshes directly inside a project folder. Use the optional name filter to include any matching term, such as `post,box`. Press **Generate scatter** and save the course. Each layer is a single undoable edit.

| Try this with the Dry Dock kit | Placement | Settings |
|---|---|---|
| Speed cues on the freeway | Both edges | `res://kits/dry_dock`, filter `post`, spacing 28 m, density 85%, structural steel, decoration |
| Repeating wall | Joined left or right | `highway_wall_side.obj`, stained concrete, decoration. Reverse the facing if necessary. |
| Reaction test | Random across road | `small_box.obj`, spacing 65 m, density 60%, safety paint, box obstacle |

Spacing divides the run into approximately equal slots. Density sets the target count, rounded to the nearest object with a minimum of one. At 1% over 480 m, spacing of 1 m targets five objects, and 2 m targets two. Rejected sites are retried elsewhere. Solid props check actual clearance to others in this layer. The dock reports when it cannot reach the target. Change Seed for another arrangement. **Right offset** is signed relative to travel. Zero puts edge props directly on the boundary. For clearance outside both edges, create separate left and right layers with negative and positive offsets respectively. Height follows the road normal. **Original** keeps mesh materials. Other finishes override every surface.

**Manage layers.** Select a road point to see **Scatter layers** covering its outgoing stretch. Select the layout root for the complete list. Use **Edit layer → Rebuild scatter** to replace just that layer, **Back to road point** to add another, or **Delete layer** to remove one. Undo restores a deleted layer. Existing **Scatter_…** nodes in the Scene tree still work.

**Rebuild listed layers** appears below a list of two or more layers. Select the root for all layers or a point for the layers spanning that stretch. The button reruns their recipes with the current geometry, kit contents and collision. A failed recipe leaves all original layers in place. Undo once to restore the group. A valid layer can still have fewer objects than requested. Check clearance between overlapping layers after rebuilding. Splitting a stretch with **Insert after selected** expands crossing recipes to keep their former endpoint. It does not move existing placements until you rebuild.

**Procedural walls.** The **Highway barrier** and **Three-rail fence** sources sweep original cross-sections along the generated road edges, including curves, changes in width and banked climbs. Neither needs a model file. Adjust Side, Profile height, Thickness, Outward offset, Vertical offset and the fence post interval. Try a 1.2 m concrete barrier, then add a steel fence with 1.2 m vertical offset on the same stretch. Both are visual. Set the road point wall heights separately for gameplay collision. Existing imported props remain in the course until you replace or remove their layers.

**Rebuilding.** Saved poses and mesh references stay fixed during races and when the folder changes. Rebuild after moving points or changing asset dimensions. Keep the source point name stable. Pivots can move because the layer places the bottom centre of each mesh's bounds. Joined runs automatically align the longer horizontal axis, then fit each panel between adjacent anchors. Very tight curves can open the outer corners of thick panels.

**Decoration** has no collision. **Box obstacle** creates one solid oriented box per prop and uses the existing kit obstacle system for rival avoidance. Use solid, compact meshes. An arch or gantry would block the opening. The generator skips sites near start, finish and checkpoint stations for solids and checks basic passing width. It cannot guarantee a route around overlapping layers or hand-placed objects. Test with a pack. Joined walls are decorative. Use road wall height for continuous barriers.

For individual mesh props, **Surface** defaults to **Built road**. Pick **Road + open ground** or **Open ground only** to place props on static deck or terrain collision. See [Open ground](OPEN_GROUND.md) for guide height and support requirements. Gaps are always skipped. Joined runs and procedural profiles need a built road. Each mesh layer supports up to 256 placed objects. Split longer runs, lower density or increase spacing. Swept profiles follow the road mesh sampling independently of that limit. Folders support imported OBJ and Mesh resources, including mesh .tres and .res files. Packed scenes are excluded.

## Find a tool

**Open**, **New** and **Drive** stay above the scrolling area. Drive changes to **Race** with rivals enabled. Click the status line to review warnings. Each tab remembers its own scroll position. Leaving Build cancels click placement.

| Goal | Where to go |
| --- | --- |
| Change width, bank, walls or slope | Edit → select one or more road points |
| Move, split or insert points | Edit → Position or Insert or move points |
| Choose a curve, gap or guide over scenery | Edit → Curve & open ground |
| Add a gate or cinematic cue at a point | Edit → Checkpoint & race cue |
| Dress a stretch or change a material | Edit → Scatter layers or Surface & color |
| Look at the whole route | Edit → Map & elevation. Drag on the plan to move a point or on the profile to raise it. |
| Extend a road | Build → Build road. Set Piece dimensions before adding a piece. Middle insertions move everything downstream. |
| Add an obstacle or gate | Build → Obstacles and gates → Place with a click. Esc stops placement. |
| Try a corner | Select one point and press From here. Set Point speed in Test. |
| Set the grid or check a run | Test → Playtest, Problems, Speed preview or Test section settings |
| Change rules, recoveries, opening shot or save performance | Setup → Course, Checkpoints & recovery, Opening cinematic or Scene maintenance |

When adding tools, keep only fixed-height actions above the scroll area. Add controls to the existing task group. Keep diagnostics, help and previews inside the scroll. Run the editor and moment probes at 1024 × 600 after layout changes.

Toggle **Points** in the top row of Track Lab to show numbered road dots and race cues in 3D. Click a dot to select it. Turn **Points** off to hide the overlay and stop Track Lab picking road points while moving scenery. It starts off each editor session. Scene tree and map selection still work. The two red handles drag the road's width. Everything can be undone.

### Labels and saved names

The dock uses plain labels. Saved property names have not changed, so older courses still open.

| In the dock | Saved as |
|---|---|
| Bank | `bank_deg`, positive lowers the right edge |
| Left / Right wall height | `left_wall`, `right_wall` |
| Slope, Slope amount | `custom_grade`, `grade_percent` |
| Shape | `segment_mode` |
| Open ground (no road) | `open_ground` |
| Turns, Turn angle | `arc_angle_deg`, positive is left |
| Track type | `closed_circuit`, `race_to_finish` |
| Round off sharp corners | `round_sharp_joins` |

### A to B races

Without markers, the start sits 40 m in and the finish 160 m before the end, which leaves room to stop. Place a **Start line** or **Finish line** to choose the spots. Automatic checkpoints run between them; placing one yourself replaces them all. In a race, falls restart at the last checkpoint. Rivals use the same pilot as on circuits.

### Gaps and cliffs

The **Gap** piece adds a 60 m ramp, a hole and a 150 m landing. **Gap width**, **Gap drop** and **Ramp angle** set its size; a big drop with a level ramp is a cliff. Any stretch becomes a gap if you set its Shape to **Gap (jump)**: this point is the lip, the next is the landing, and **Slope amount** at the lip is the ramp.

- The dock and the orange label in the 3D view give the **speed needed at the lip**. The orange line is a flight that only just makes it. The white line is a flight at 338 km/h, the slowest frame's factory top speed, so keep the landing long enough for that.
- A gap that cannot be cleared stops the track being driven, and one that needs close to top speed is a warning. The figures use the strongest gravity of the three frames and assume no jets. `JUMP_GRAVITY` and `JUMP_TOP_SPEED` in `track_geometry.gd` hold them; change them if you retune the frames.
- Automatic checkpoints keep out of the run-up, the hole and the first 60 m of the landing, so a restart can always make the jump. You get a warning if you place one there yourself.
- In the race, three, two and one lit bars count down to the lip, which has tall pylons and a lit edge, as on the descent.
- Rivals jump gaps at whatever speed the road gives them. They do not plan a flight, so give them a straight run-up.

### Open ground

A stretch where Track Lab lays no road and you build what machines drive on. The road picks up again wherever you put the next point. See [Open ground](OPEN_GROUND.md).

### Sharp corners

Where two stretches meet at more than about 5°, a wide road folds over itself and cannot be built. **Round off sharp corners** replaces the kink with a curve of at least 60 m radius where there is room, so the road passes slightly inside that point. New tracks have it on. It is off on older ones, because turning it on changes their geometry and starts new ghosts. It does not help a curve that is itself tighter than the road is wide: widen the curve or narrow the road.

A corner tighter than half the road's width no longer rejects the track. The road squeezes narrower there, to no less than 12 m, and the Problems list says where and by how much. Widen the turn or narrow the road to get rid of it. If something else is still wrong, the road is drawn in red instead of disappearing, and cannot be driven until it is fixed. Tracks in the old V1 format do not squeeze, but still draw in red.

### Older tracks

V1 tracks open and drive as before, but the building tools need **Upgrade this track**. The road can shift slightly, so copy it first if you want the original.

## Control the actual geometry

This section explains how the road is computed. Road points are in driving order in the scene tree. Keep the layout root at identity. V2 independently constructs horizontal alignment from XZ, vertical profile from Y and grades, and width/banking/walls from cross-section properties.

| Shape | Definition |
|---|---|
| Smooth (auto) | Centripetal Catmull-Rom in XZ; neighboring positions influence tangents. |
| Straight | Exact horizontal line to the next marker. |
| Exact arc | Signed sweep in degrees and chord between endpoints determine the radius. Positive rotates about Godot +Y. |
| Gap (jump) | No road. Straight from the lip to the landing; distance across it is measured level. |
| Drag handles | Bezier. Editable outgoing handle at this marker and incoming handle at next marker; Vector2 coordinates are layout X and Z offsets in metres. |

For an **exact radius and angle**, set Shape to **Exact arc** and type **Turn radius** and **Turn angle**. The arc continues the direction of the road before it and moves the next point to fit; its height stays. On an open road, **Move the rest of the road too** keeps everything after the turn in shape.

For elevation, move marker Y independently from XZ. Automatic grades use monotone cubic Hermite slopes along horizontal path distance (flat at crests and valleys). Set **Slope** to **Set by hand** for an explicit gradient (metres climbed per 100 m). This grade is shared by incoming and outgoing vertical spans. A longer transition at the same height difference is a gentler crest; grade alone is not a measure of vertical curvature. Set adjacent endpoints and matching custom grades for a constant grade. For a ramp and landing, use a gap.

Cross-section width, signed bank and wall heights are smoothly interpolated along each V2 segment. Zero wall means no collision barrier. V2 allows narrow roads, wide pads, and banking far beyond the old ±15° limit. Extreme geometry may not be traversable with current movement; that is a valid experiment. This remains an upright swept road, not a vertical-loop/wall-riding surface editor.

**Add to this stretch** splits the road after a point without changing its route, or bends it into a sweeper, chicane or crest. The results are ordinary points, not linked modules. Blockers are upright solid shapes; adjust them on a twisting road as needed.

Any other node under the layout root, such as [scrapyard kit](SCRAPYARD_KIT.md) pieces, is kept as scenery when the course runs. Kit pieces with **Obstacle** on are treated as blockers when they stand on the road.

## Run a reproducible experiment

- Closed circuits support ordinary solo/pack races and isolated solo sections. **Start / finish** and **Checkpoint + reset** are optional markers; automatic timing gates remain available. Grid/reset clearance is evaluated separately by session format.
- Test roads always run solo sections. Without explicit section markers, start and end default to a short distance inside each end. Add a Section start or end marker to override. Closed section tests require a start marker and can infer an end.
- Under **Test → Test section settings**, set **Section start speed** and **Section start boost** (0–1). The countdown releases the mech at that entry speed and charge. A section reset returns to the same initial condition and continues the timer; Start/Enter restarts the entire session. Section tests do not write lap ghosts.
- **Drive** and **Drive test section** save first. F6 opens the configured mode; test roads always use section mode. In-game Session → Course lists saved scenes. A requested unsupported pack falls back to solo if valid, or a valid section if available; otherwise the session reports why it cannot start. Open sections disable race-format switching.
- Press F8 to return to editor, revise, save and try again.

The diagnostics panel distinguishes malformed geometry (red) from session restrictions and advisories (yellow). A narrow road that cannot accommodate the standard pack grid may still be a useful solo experiment. Pack sessions default to five machines; Session → Starting grid size enables up to 16 total. Extra rows are checked at runtime against width, blocker clearance, checkpoint and row separation; if fewer fit, the menu disables larger fields and reports the reduced count. The existing pack/reset validation remains in force. Select markers beneath a diagnostic and press F in the viewport. Steep grades and near-overlaps are advisories in V2, but real folded/inverted road edges and undefined frames cannot compile. Overlapping routes still have ambiguous projection; do not treat that advisory as support for branching or overpasses.

### Included experiments

- `lab_v2_open_pad.tscn`: wide, wall-free open pad, central island, rolling start at 144 km/h and half charge.
- `lab_v2_descent.tscn`: exact 180 m radius downhill quarter-circle, 35° exit bank, open edges, 250 km/h rolling start. Geometry experiment, not a claim that the current ground contact or AI can handle it.
- `lab_v2_loop.tscn`: V2 version of the oval comparator with a banked sweeper. V1 oval remains unchanged.

Design your own experiments: flat radius comparison, tighter hairpins, increasing/decreasing radii, crests, compression zones, banked descents, narrow exits and slaloms. Compare identical tuning and entry conditions before changing handling.

## Geometry and queries

`TrackPathV2` evaluates XZ alignment separately from Y and cross-section, then uses reference stations at approximately 0.75 m of true 3D distance. `TrackRoadMesh` coalesces longitudinal spans on easy geometry and subdivides when edge/center chord deviation or frame-angle changes exceed tolerances (2.5 cm sampled chord error, 0.035 rad angular threshold, max span 12 m, and across-road subdivisions at ≤3 m). A single indexed road surface has smooth visual normals and matching triangle collision without the old independent longitudinal collision chunks. Walls and edge strips have separate meshes. These are approximation tolerances, not a mathematical bound on arbitrary authored geometry; very sharp turns or custom profiles can still produce physical faceting. Runtime continuous surface queries approximate the reference geometry, not individual collision triangle normals.

`AuthoredCourse` adapts the reference stations to existing race/movement APIs. V2 interpolates frames and projection to centerline segments and exposes `surface_at(s,lateral)`, `surface_normal(s,lateral)`, `horizontal_curvature(s)` and `vertical_curvature(s)`. Open queries clamp instead of wrapping. Existing AI still consumes the old course interface; the V2 compiler does not alter RacerMech, frame presets, tuning resources, or rival policy. Centerline projection remains a single-route approximation. This is not full spatial navigation.

Turn on **Show surface direction** under Setup → Course for cyan reference normal guides in the preview. Preview geometry is transient. True contact normals must be measured from physics; visual smoothing is not evidence of collision smoothness.

V2 caps are operational safeguards: 512 source markers, 60,000 dense/reference sample budget, 1.5 million road vertices, finite nondegenerate geometry and a nonvertical alignment frame. Very large experiments may need splitting. Bank is limited to below ±90°; width and wall values must be positive/nonnegative and within compiler safety bounds. No hard maximum rideable grade.

## Save, share and test

The authored scene is source-only text anywhere under `res://courses/`, subfolders included. Generated meshes, preview, ghosts and local launch preferences are not committed. Its filename is a stable course ID. V2 source profiles and compiler revision participate in the fingerprint, isolating records from V1. Use a different filename to compare different versions.

```sh
git add courses/my_test.tscn
git commit -m "Prototype banked downhill test"
git push origin feature/piloting-lab
```

Headless Godot 4.8 probes:

```sh
godot --headless --fixed-fps 60 --path . -- --course=custom_autocross_lab --test=res://tests/track_designer_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_lab_v2_open_pad --test=res://tests/track_v2_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_lab_v2_descent --test=res://tests/track_v2_surface_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_lab_v2_loop --test=res://tests/handling_laps.gd
```

Track Lab operations, the dock inside the editor, and an authored A to B race:

```sh
godot --headless --path . -- --test=res://tests/track_edit_probe.gd
cp courses/autocross_lab.tscn courses/_editor_probe_x.tscn
godot --headless --editor --path . res://courses/_editor_probe_x.tscn -- --track-editor-probe
rm courses/_editor_probe_x.tscn
godot --headless --path . -- --test=res://tests/a_to_b_probe.gd --build
godot --headless --fixed-fps 60 --path . -- --course=custom__track_probe_ab --pack --racers=8 --shared-tuning --test=res://tests/a_to_b_probe.gd
# The same race over two jumps and a cliff, and real flights against the printed speeds
godot --headless --path . -- --test=res://tests/a_to_b_probe.gd --build --gaps
godot --headless --fixed-fps 60 --path . -- --course=custom__track_probe_ab --shared-tuning --test=res://tests/gap_probe.gd
godot --headless --path . -- --test=res://tests/a_to_b_probe.gd --build --clean
```

See [findings](TRACK_LAB_FINDINGS.md) for separate follow-ups. Do not tune movement to fix road geometry; do not change physics merely to make an AI benchmark pass. Production spatial authoring (branches, overpasses, independent surfaces, intentional wall rides, aerial routes, art assets) remains deferred. Open pads use one wide continuous surface and timing gates, not a generalized route graph or competition-autocross gate rules.

### V2 verification results (headless, 4.8)
- V1 authoring/compiler compatibility probe: zero failures. Real editor probe: zero failures, including V2 upgrade, exact radius/angle edit and undo, ordinary insert/undo/redo, source-only save and marker-linked diagnostics.
- Open V2 pad: 20 checks passed (including clamped endpoints, interpolated projection, indexed surface, five static collision samples, profile/arc independence, source roundtrip, 12 m solo-only circuit validation, rolling start and actual movement). The test driver starts 20 m to one side of the island and completes in 4.18 s without falls; not an obstacle avoidance benchmark.
- V2 banked descent: 270 physics rays across the left/center/right surface hit successfully; maximum measured deviation from the intended reference surface 0.022 m, minimum dot product of collision and reference normals 0.9997. Static geometry validation only, not descent handling validation.
- V2 sweeper circuit: unchanged Expert driver solo laps 24.70 s Light / 23.57 s Heavy, no crashes/falls; five-mech pack probe and stock Technical pack each passed with all rivals finishing three laps. This does not validate the reported tight open-edge corner or resolve AI reliability. Factory/default test tuning, not a human balance comparison.
- See the [known headless audio shutdown issue](HEADLESS_SHUTDOWN.md); the separate dummy-renderer editor thumbnail warning remains. Rendered editor performance, actual human feel, controller hardware and the owner's particular problematic oval are unverified.


## World-scale course reuse (future authoring direction)

- Reusable biome/location scenes own permanent landscape, buildings and distant
  landmarks. A race layout owns the route, checkpoints, near-track decorations,
  temporary barriers and drone-placed track equipment.
- Create several genuinely different courses within the same large environment.
  A visible distant landmark in one race can become part of a later route.
- The fiction is underground crews setting up temporary races at abandoned
  locations using drones. Make the temporary additions visually distinct from
  the permanent landscape, and avoid redundant copies of large scenery.
- Explore the terrain and traversal possibilities of each biome (including
  potential shipyard water sections). These are future authoring/traversal
  goals, not current features. Preserve existing Track Lab workflows until
  movement and AI have been validated; version and freeze benchmark layouts
  during A/B testing.
