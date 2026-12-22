# Track laboratory — editor workflow

This is the first **developer** track authoring loop, not a shipped player level editor. It uses standard Godot 3D editing, editable greybox scene nodes and short autocross-inspired feature presets. No new handling, frame balance, combat or tuning changes.

## Make a new experiment

1. Open the Godot project. The **Track Lab** dock is enabled in Project → Project Settings → Plugins (enable FRAMECROSS Track Lab if it is disabled). To reveal it, click **Track Lab** in the 3D viewport toolbar, or **Project → Tools → Open FRAMECROSS Track Lab**. The dock defaults to the upper-right area. If neither shortcut appears, restart Godot after pulling and check the Output panel for plugin errors. Open `res://courses/autocross_lab.tscn` with **Open starter**, or type a unique filename such as `shunt_hairpin_a` in the dock and choose **New course from starter**. The original four circuits are still separate, unchanged controls.
2. In the scene tree, select a **RoadXX** / **RoadPoint** node. Use the normal move gizmo (or Inspector → Transform → Position) to move it. The order of road point children is the driving order, automatically closing from the final point to the first; reorder them in the tree to change the order. Use F to frame a selected point and Godot's top/front/perspective views. Keep the root at identity; do not rotate/scale the entire course.
3. Select **Insert road point** in Track Lab and click **Insert selected feature** to insert between the selected point and the next one. The new point uses interpolated road settings. Each road point exposes road width (full width, metres), signed bank in degrees, left/right wall heights (zero = open edge), and XYZ position (metres). Width, bank and walls interpolate between points. Elevation is Y; curves are smooth centripetal Catmull-Rom splines. There is no automatic steering assist.
4. Select one point and choose a feature from the dropdown. Set lateral offset (signed metres relative to travel), crest height and blocker diameter/width as relevant. The feature occupies the span to the next point; use a longer span for higher-speed features. The preset produces ordinary editable nodes: move each, adjust sizes/width or delete/reorder them in the tree later. Preserve the starter as a comparator; Save As under another filename to duplicate the current experiment. Editor undo/redo works for preset insertions and native edits.
5. The preview refreshes after edits (roughly twice per second). Blue spheres mark control points, green start, cyan checkpoints, purple section markers, orange obstacles. Select source nodes in the scene tree, not generated surfaces. **Validate / regenerate** gives length, checkpoint and obstacle counts, errors and warnings. The root's configuration warnings show the same messages. Diagnostics show the actual scene-tree marker names, for example **Road08 → Road09 (1446 m)**. Click **Select markers (F to frame)** beneath a message, then hover the 3D viewport and press F to frame the selected nodes. Distances are supplemental, measured along the road from its first point. Select an individual marker in the tree to adjust it. Yellow advisory warnings do not block play; red errors indicate unsupported geometry or invalid race setup. Editing invalid drafts is allowed; play buttons block launch only on errors. A direct runtime selection of a file with errors reports them and returns to the proving ground.

### Feature presets

| Preset | What it creates | What to change |
|---|---|---|
| Insert road point | One midpoint | Position, width, bank, walls |
| Sweeper | Two points offset to one side of the span | Offset and span length; smaller offset/longer span makes a shallower bend |
| Chicane | Three alternating/central points | Signed offset, spacing and road width |
| Crest | Three points with raised middle | Height and spacing; try with open edges or low walls |
| 3-cone slalom | Three alternating solid cylindrical blockers | Offset, diameter and separation; not decorative cones |
| Chicago box | Offset entry/exit pairs around a central rectangular island | Offset, block dimensions, lane width; inspired by autocross, not an exact competition-standard cone layout |
| Blocker | One editable box | Size and yaw; position is bottom centre, keep scale at 1 |
| Start / checkpoint / section markers | One marker midway along selected span | Move its position along the desired road feature |

The preset is an initial arrangement, not a linked procedural module. Change individual nodes afterward. A preset generated on a chord can require adjustment on a curved/sloping span; the validator catches obvious bad placements. To remove a preset, undo insertion or select and delete its nodes. To remove a course, delete its scene in Godot's FileSystem (Git can restore it); this never modifies stock courses.

## Race markers and repeatable playtests

- One start/finish marker (the first road point is the default). Full five-mech grid occupies the next 26 m, so leave an unobstructed straight of at least that length plus approach/clearance.
- No checkpoint markers means automatic checkpoints at roughly the root's spacing (60–250 m); they may shift up to 40 m to avoid narrow or blocked reset areas. Add explicit **Checkpoint + reset** markers to take control of all checkpoint placements. They are sorted by forward distance from start, must be separated by at least 40 m, and must have ≥24 m road width and sufficient clear space for centre/±6 m reset lanes. Reset location is the marker's projected centreline; a marker's lateral offset does not move the timing gate or spawn lane. Blue bars represent full road-width timing gates, not physical barriers. Custom tracks use forward crossing of the next gate within the road width and a 30 m height envelope; missed/out-of-bounds/wrong-way gates don't advance the lap. This is still sampled progress rather than a general spatial route graph.
- **Section start** and **Section end** define an isolated solo test; an absent end defaults to 250 m or half a lap, whichever is shorter. Put the start well upstream of a feature to establish approach speed. Test starts at rest; end freezes the timer and shows exit speed, remaining charge, shunt and crash counts. Start/Enter restarts with the same start; hold reset returns to the start with normal resource reset rules. No full-lap best time or ghost is read/written. Section tests do not yet support packs.
- Press **Save and play full race** or **Save and play section** in the dock. Both save the authored scene first. The launch mode is a one-shot local preference, not a course modification. F6 on a saved authored scene launches the full race by default (root `section_on_f6` can explicitly change that default). Use F8/Stop to return to the editor; revise and repeat. F5 remains the ordinary game.
- In the game: Esc/Select → Session → Course lists the four original tracks plus saved course scenes. Select Solo time trial or 4 rivals / 3 laps, Light or Heavy, and difficulty as usual. **Test section (solo)** / **Return to full race** appears when a section start exists. Save physics tuning before changing scene, as before. Both player and racers use the existing tuning store.
- A useful first experiment: compare **Autocross laboratory** (wide sweepers, width changes, a crest, clean road) and **Autocross mix** (the same starter with chicane and alternating solid blockers, generated using the same preset factory). Try both frames on the section at the slalom, first conventionally, then deliberate steering/throttle/shunts. Use full packs for pressure/line conflicts. Observe whether there are meaningful choices when depleted; don't retune between comparisons.

## Save and share

Inherited scenes and Save As copies are both supported. Save them directly in the project’s courses folder (not a subfolder); the game selector shows both the display name and the filename. Change Display Name on the root Inspector if desired.

The authored scene is a normal text `.tscn` under `res://courses/`; the filename stem (URI-encoded where necessary) is the stable course ID (e.g. `custom_shunt_hairpin_a`). Change the root's **Display Name** freely without changing the ID. Use a new filename for a deliberate duplicate. Renaming the file changes identity. The root stores only source/authoring settings, never generated road meshes, AI lines, collisions, editor preview, best times or telemetry. Godot's usual scene serialization and the deterministic compiler make repeat saves stable; a geometry/feature/settings fingerprint (compiler version included) isolates ghosts by revision. Active race ghost identity is pinned to the loaded geometry, even if the editor saves a new revision while a race runs. Stock ghost names are unchanged. Section launch preferences and records are local.

```sh
git status
git add courses/shunt_hairpin_a.tscn
git commit -m "Prototype shunt hairpin with slalom approach"
git push origin feature/piloting-lab
```

On a fresh checkout, import the project and select the saved course. No manually copying generated meshes or GDScript values. Keep experimental tuning snapshots separate unless intentionally comparing a changed tune.

## Architecture and known scope

- `TrackPoint`, `TrackBlocker`, `TrackMarker` and `TrackLayout` are editor-native authoring nodes. `TrackPresets` expands editable node sequences. The Track Lab EditorPlugin handles native undo/redo, new file creation, validation, and save/play commands.
- `TrackGeometry` is a deterministic compiler for closure, sampled frames, widths, walls, checkpoints and physical primitive obstacles. The editor and runtime use the same mesh/shape generation. `AuthoredCourse` adapts the results to the existing `Course` queries and chunked mesh/collision creation. It does not alter stock geometry. `TrackCatalog` discovers source scenes, and the existing session menu/race/pack systems handle launching and scoring. Increment `TrackGeometry.VERSION` if future generator changes invalidate previous authored ghosts.
- Geometry validation is conservative: 4–160 points, ≥12 m point spacing, 300–12000 m loop, 18–160 m width, ±15° bank, 0–40 m walls, checks for undefined vertical/degenerate road frames, folded edges and near-self-intersections, checkpoint separation, obstacle placement and grid/reset clearance. **Steep grades (above roughly 39%) are advisory only**, reporting the steepest sample per affected road-point pair; steep and even unrideable ramps may still be generated and tested. Existing skating physics are unchanged (surfaces steeper than the current 48° floor-angle threshold may be treated as walls or cause loss of ground contact). Conservative AI passing-lane warnings are also advisory; a blocked grid/reset remains an error. Not a guarantee of drivability; inspect visually and playtest. The road is a generated slab surface; there is no off-road terrain generator. Zero wall leaves an open edge and a fall reset; no invisible lane confinement.
- AI uses existing ordinary steering/throttle/brake/boost/shunt inputs. For custom courses, the racing line and Classic lateral target consider conservative obstacle exclusion bands; the Expert passing target is also clamped away from nearby blockers. It is not a global obstacle route planner, does not understand a competition cone course's intended gates, and can choose an inefficient route or collide in traffic. A legal grounded route should remain available. Do not judge frame balance from AI results.
- Closed, non-intersecting circuits only; optional crest jumps use existing air physics. Arbitrary branching roads, overpasses, off-road areas, continuous alternative aerial shortcuts, separate reset lane markers and a dedicated telemetry comparison panel remain future work. Section starts are standing, not configurable rolling starts. Presets are flexible point/obstacle arrangements, not exact circular-arc CAD pieces or a finished assets library.
- This is an internal development feature. Exported game packaging is not the target; if exporting, include course scenes and their dependencies explicitly where needed.

## Future scope and milestone boundary

**Owner decision:** stop expanding the initial Track Lab here. It already supports a wide range of conventional circuit styles and situations for tuning the driving feel. Use it to build and iterate on experiments: sweeper entries, linked corners, narrowing lanes and slaloms, crests, steep ramps and recovery situations. Compare both frames and solo/pack behavior without treating any individual course as the balance target. Fix usability or correctness issues that obstruct this loop, but do not turn it into a full production-level designer yet.

Revisit comprehensive level authoring only after the driving mechanics and visual style are locked down. Future creative possibilities include:

| Ambition | Design intent / prerequisite to investigate later |
|---|---|
| Branching and rejoining routes | Real choices between routes, with fair lap validation and progress/rank tracking across alternatives. |
| Grade-separated paths and intersections | Overpasses, underpasses and overlapping routes; spatial identity rather than assuming one road at each horizontal position. |
| Vertical and aerial shortcuts | Meaningful takeoff, flight and landing decisions, including tradeoffs in charge, momentum, execution and risk versus a viable grounded route. |
| Intentional wall-riding and non-horizontal surfaces | Deliberately authored traversal features with readable entry, adhesion and exit behavior; not exploiting ordinary collision walls to corner for free. |
| Wider connected racing spaces | More freely authored traversable volumes, obstacles and alternate approaches, informed by the eventual art direction and geometry scale. |

These are future design goals, not supported features or a settled technical specification. Before extending the tool, use small traversal experiments to validate mechanics, camera readability and visual language; then revisit geometry representation, route-aware checkpoints/progress, safe resets and spawn sites, and AI planning together. Preserve the existing simple circuits as comparison controls and keep the edit–playtest–save–commit workflow. A finished asset library or player-facing track builder is not a current requirement.

## Verification (Godot 4.8 headless)

Automated tests do not establish human driving feel, controller readability, rendered viewport performance or final AI competitiveness.

```sh
# Authoring/compiler, steep-grade advisory and marker mapping, stable resave, reload, geometry fingerprint, checkpoint rules and reset
godot --headless --fixed-fps 60 --path . -- --course=custom_autocross_lab --test=res://tests/track_designer_probe.gd
# Real editor plugin: temp copy only, actual selection (including grade diagnostics), insert, Undo, Redo, editor save
cp courses/autocross_lab.tscn courses/_editor_probe_temp.tscn
godot --headless --editor --path . res://courses/_editor_probe_temp.tscn -- --track-editor-probe
rm courses/_editor_probe_temp.tscn
# Two chassis solo and pack with presets; isolated section
godot --headless --fixed-fps 60 --path . -- --course=custom_autocross_mix --test=res://tests/handling_laps.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_autocross_mix --pack --test=res://tests/pack_probe.gd
godot --headless --fixed-fps 60 --path . -- --course=custom_autocross_mix --section --test=res://tests/section_probe.gd
# Repeat with --shared-tuning and/or --heavy where relevant.
```

The example mix was saved from the preset factory (not hand-coded track geometry). Real editor-dock insertion, undo/redo and source-only save verified on an isolated copy. The factory-default mixed course recorded Expert solo laps of 26.03 s Light and 24.85 s Heavy, both crash/scrape-free; all four rivals finished three laps in the mixed pack with 0–2 crashes each. The committed-tuning Heavy player pack also finished with all four rivals completing three laps. The controlled stock Technical pack, Legacy movement, menu, handling, lab and tuning-workflow regressions also passed. Existing Godot shutdown resource leak warnings remain; the dummy headless renderer emitted a thumbnail warning on editor save but the scene saved correctly. Human playtesting of the editor and course feel is still needed.
