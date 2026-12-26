# FRAMECROSS — Visual design guide

Living art-direction document • Initial concept exploration, December 2026

This guide records conclusions from the FC-01 / Team Backlot concept explorations. It complements the gameplay pillars in the [README](../README.md). The visual language is taking shape; the final chassis geometry is not settled. Do not mistake approved atmosphere for approved anatomy.

## 1. The fantasy

Setting, places, people and colour are in the [world guide](WORLD.md).

It is 219X. Millions of autonomous war machines were deployed by nations across the globe in a past war. Years later, underground racers salvage those machines and convert them into human-piloted racing armor capable of reaching 400 km/h. The machinery is both an expression of its owner and the only thing standing between that owner and the pavement.

**A racing machine with military ancestry, not a combat mech with racing stripes.**

Aim for the spirit of a homebuilt cafe racer, amateur autocross special and experimental aircraft: fast, loved, imperfect, mechanically understandable. It is neither a factory-fresh luxury supermachine nor a barely functioning post-apocalyptic heap.

Three questions for every design:

- What did this machine used to be?
- What has its owner changed, and why?
- What does it do differently when it is being piloted at speed?

## 2. Design language: dos and don'ts

| Area | Do | Don't |
| --- | --- | --- |
| Silhouette | Strong forward directionality, clear mass distribution and recognizable profiles, especially from behind. Preserve a meaningful mecha identity. | Default to an upright humanoid combat robot, or overcorrect into a literal fighter jet with legs. |
| Cockpit | Make the pilot's presence apparent through a compact integrated cockpit or sensor arrangement. Explore the headless configuration. | Automatically add a conventional robot face, elongated fighter nose or car headlights. Copying recognizable vehicle or mecha parts is not originality. |
| Propulsion | Treat engine placement, mounting, exhaust and thrust direction as defining features. Explore independently articulated nacelles and steering thrusters. | Add generic shoulder boxes or huge engines with no convincing attachment to the chassis. Don't assume all frames must use the FC-01's twin-engine layout. |
| Arms | Make them unmistakably mechanical, useful and proportionate. Explore compact industrial manipulators and robust forearms that can nest against the chassis in flight. | Tiny dangling human arms, organic hands, extra unintended limbs, or oversized combat gauntlets. Don't finalize the design before resolving their purpose and stowed position. |
| Legs and feet | Show convincing load paths, substantial joints, suspension, and specialized ground-contact or braking surfaces. Make the joints capable of folding into a compact flight pose. | Fragile exposed skeletons supporting implausibly heavy engines, massive boots or skis that have nowhere to tuck, or legs that simply trail in the airflow. |
| Aerodynamics | Integrate fairings, stabilizers, elevators, canards and airbrakes into the structure. Show believable hinges, clearance and visibly distinct deployed states. | Random fins used as shorthand for speed, large flat plates without a purpose, or diagrams where deployment arrows are the only visible change. |
| Materials | Contrast original military components with custom replacement bodywork, exposed frame, bare metal, painted panels and carbon composites where appropriate. | Uniform pristine sci-fi surfaces, ubiquitous glowing neon, excessive rust, or a machine that looks incapable of surviving a race. |
| Personalization | Use handmade brackets, removed mounting points, nonmatching panels, improvised but credible repairs, hand-painted numbers and owner-specific markings. | Rely on decals or dirt alone to convey conversion. Don't substitute random detail for the owner's mechanical decisions. |

Asymmetry is welcome when it tells a story; keep core structural and propulsion relationships coherent. Authenticity is about plausible construction and expressive function, not a requirement to simulate real aerospace engineering.

### Reference vocabulary

Draw construction ideas from grassroots racing, cafe racers and custom motorcycles, F1/open-wheel suspension, endurance prototypes, rally aero, experimental aircraft and industrial robotics. Armored Core 4/4A, Macross, Phantom Crash, Redout, podracers, early Fast & Furious tuner culture and Moebius helped establish the initial aesthetic. Use them to understand principles, never as designs to reproduce; do not pile all references into every prompt.

## 3. Form follows piloting

Visuals should reinforce the game's central fantasy: physically controlling a machine with inertia. Make its motion legible without requiring HUD explanation.

| State | Candidate visual behavior |
| --- | --- |
| Ground travel | Load-bearing legs, feet/skids or equivalent contact assemblies, meaningful suspension and weight transfer. |
| High-speed flight / acceleration | Compact tucked limbs, directional silhouette and aligned thrust; no dangling anatomy. |
| Drift / lateral correction | Asymmetric body posture, control-surface movement and/or visible corrective thrust. |
| Braking | Distinctly deployed airbrakes, altered posture and/or thrust vectoring. |
| Landing / impact | Visible suspension compression and recovery; communicate weight without compromising control. |
| Boost | Readable change in exhaust or propulsion behavior; avoid effects that hide opponents or the course. |

These are **art and animation hypotheses, not implemented physics or promised mechanics**. Begin with existing movement-state inputs where possible. Do not introduce simulated aerodynamics, elaborate transformations or new combat systems merely to justify a concept sketch.

Design the same chassis in ground, tucked-flight and braking configurations. Every part must have somewhere to go, including arms and feet. Check joint arcs, collisions between components and attachment continuity. No geometry appearing or vanishing between poses.

## 4. Design for the actual racing camera

The rear view is a primary design view, not an afterthought. A beautiful front three-quarter render is insufficient.

- Distinguish frames at racing distance by their silhouette, exhaust arrangement, body proportions and motion. Light and heavy frames should convey their different handling identities without becoming stereotypes or suggesting an automatic upgrade hierarchy.
- Check chase-camera framing with the current spring lag, dynamic FOV, turns, drifting and jumps. Wings, engines and exhaust effects must not obscure the road, checkpoints or competitors.
- Inspect moving silhouettes and ground clearance, not only stationary beauty shots.
- Support the principle that the player controls the machine and the camera follows it. Visual motion should help explain inertia, traction and recovery, not imply unrelated physics.

## 5. FC-01 / Team Backlot: what the explorations taught us

The first humanoid concept established a successful palette and personality: worn cream and olive military panels, red primer/paint, bare metal, graphite internals, amber cockpit, hand-painted Team Backlot lettering, number 07 and playful personal markings. It was comparatively easy to model, but looked like a conventional combat robot with engines attached.

The later Backlot Special established a much stronger racing silhouette: forward-biased headless cockpit, rearward propulsion, exposed suspension and articulated aerodynamic parts. It is the more promising direction, not a final design.

**Unresolved:** awkward undersized anthropomorphic arms (even inconsistent limb count in generated poses); legs and feet without a convincing tucked configuration; perceived structural fragility; overly literal aircraft cockpit; fins and deployment diagrams that do not demonstrate clear function; too much linkage detail; and a rear silhouette less distinctive than the side profile. The machine should also look structurally modified by an amateur, not merely painted and weathered.

Carry forward the materials and lived-in racing identity, not necessarily the exact shape, markings or geometry. Number 07, twin nacelles and the headless cockpit are FC-01 exploration choices, not mandatory features for the whole roster. Treat the starter as a lovable, modifiable, potentially competitive machine rather than a deliberately ugly disposable tutorial asset.

## 6. Asset constraints and concept workflow

Target seventh-generation console-era visual complexity: **provisional 15,000–30,000 polygons per complete mech**, with the face/triangle counting convention and final performance budget to be settled during blockout and profiling. Spend geometry on silhouette, articulation, engine openings and major structural components; simplify secondary links and vents; bake or texture small fasteners, seams, scratches and grime.

1. Generate several genuinely different grayscale concept silhouettes from the same brief. Compare side and rear three-quarter views without paint, effects or cinematic lighting.
2. Select the strongest mechanical ideas, not the prettiest render. Resolve ground, tucked-flight and braking poses without changing the underlying parts.
3. Reintroduce the established material language and individual owner's identity.
4. Produce consistent orthographic front, rear, left, right, top and bottom views, all at matching scale and neutral posture. Supplement with close-ups of actual joint/hinge mechanisms. AI sheets are concept references, not authoritative geometry or meshes.
5. Block out at game scale; check pivots, part clearances, rigging, collision/framing and chase-camera readability in motion before committing to detailed modeling.
6. Refine only after in-engine review. Reuse the tuning lab and incremental iteration; don't let art production displace validation of competitive racing.

Use image edits for paint, details or local refinements. When trying to rethink anatomy, proportions or propulsion, branch into fresh generations rather than repeatedly editing one image. Use an older render as a materials/art-direction reference only if its shape is what needs replacing. Record promising branches and failures here.

## 7. Concept review gate (before detailed modeling)

- [ ] Reads as a racer without paint, decals, exhaust flames or a racing background.
- [ ] Has a clear original silhouette, especially from the chase camera.
- [ ] Feels like salvaged military engineering converted by a specific human owner.
- [ ] Arms, legs, cockpit and propulsion have understandable purposes and mounts.
- [ ] Same geometry can occupy ground, tucked-flight and braking poses.
- [ ] Main structures look capable of carrying their loads; controls have visible motion and clearance.
- [ ] Surface detail and asymmetry are deliberate, not random noise.
- [ ] Plausible to block out, rig and render within the target budget.
- [ ] Silhouette, animation and effects preserve road visibility and communicate piloting.
- [ ] No new gameplay feature is assumed to exist simply because it appears in concept art.

Revise this guide as model blockouts and racing playtests reveal new constraints. The goal is a machine that looks like someone built it, someone loves it, and someone can learn to drive it well.

## Runtime art direction and outline comparison

The Visuals tab now offers **Prototype** (original materials) and **Haze Ink**
(the art direction). Haze Ink retains all palettes and has four outline
treatments: **Full Ink** (legacy normal/depth screen effect, Forward+ only),
**Selective** (existing racer shell outlines), **No Ink**, and **Hand Drawn**.
Removed visual experiments are no longer built or selectable; old shader assets
remain in the repository for reference. Existing named presets still load; an
unknown retired style falls back to Haze Ink. The committed BORA/Selective
defaults are unchanged.

Hand Drawn revisits the creator's
[original hand-drawn depth Sobel shader](https://godotshaders.com/shader/hand-drawn-depth-based-sobel-outline-for-compatibility-renderer-with-directional-shadow-support/).
It uses a single camera-attached transparent quad, five nearest-filtered
reverse-Z depth taps, and two optional small noise texture reads. A symmetric
second difference rejects the affine raw-depth gradient of a projected planar
road, even at a grazing angle. Depth is reconstructed once to control line
weight and a distance fade. The ink overlays the already-lit scene before the
transparent machine effects; it does not sample screen colour or normals or
render a second camera. Full Ink falls back to Hand Drawn on non-Forward+
renderers without overwriting the stored preference.

**Boost shake** is off by default, because it can cause motion sickness. It makes the outlines tremble under full boost near top speed. It needs both.
It follows the camera's FOV ramp, measured against how far up that ramp the current machine's
top speed reaches, so retuning the FOV cannot switch it off. It begins at 60% of that
(`STRAIN_FROM` in `racer_camera.gd`), is zero without boost, and fades at the camera's FOV
response. Its slider is its only strength control. It adds to the resting jitter and only
affects Hand Drawn.

All Hand Drawn controls apply immediately and save with Visuals defaults.
Start with threshold, near/far width and fade distance to keep the horizon
readable, then adjust jitter and opacity. The depth-only approach intentionally
misses some coplanar material/normal-only edges and cannot distinguish surfaces
missing from the opaque depth buffer. A fixed screen-space noise pattern
(jitter motion zero) still moves relative to the world. Compare at race speed
on hilly tracks, with a full pack and effects. Headless probes cover settings,
mode switching and kernel arithmetic, not rendered pixels or GPU frame time;
the laptop playtest is the visual/performance acceptance test.
