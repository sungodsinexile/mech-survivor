# Racer — living design brief

A hobby game about piloting a high-speed mecha at the edge of stability. It grew out of the mech-survivor and Tempo experiments. The prototype is deliberately made of boxy robots and greybox tracks: mechanics first, visuals later.

**Current question:** Can different frames reward different momentum-management strategies while remaining competitive under traffic, obstacles and pressure? Speed alone and solo lap times are not the game. The first editor-native track laboratory now enables the owner to construct and iterate on racing situations without changing code. See the [track designer workflow](docs/TRACK_DESIGNER.md).

## Design pillars

1. **Piloting, not stat dominance.** Skill comes from anticipating, controlling and recovering a machine with inertia, not purchasing a bigger performance rating. Slow is smooth; smooth is fast. A light frame should reward reactive correction; a heavy frame should reward commitment and momentum preservation. Both should remain worthwhile when piloted well.
2. **Difficulty with agency.** Make the machine demanding but readable. Players must retain an opportunity to recover through skill; losing control due to a canned spinout is not difficulty we want. Make smooth lines, good exits and deliberate thrust faster than wall-riding or button spam.
3. **Emergent interactions before scripted tricks.** Prefer physical steering, thrust, grip and resource interactions. Keep something that is genuinely fun even if it currently has an explicit input; understand why it works before attempting to replace it. The latest example is lateral thrust interacting with drift, steering, throttle, contact and shared charge. High-grip drift was a useful experiment, not the desired universal solution.
4. **The course is a volume, not just a line.** Width, obstacles, elevation and route choice should create problems the player can solve differently; grounded skating is the core, with meaningful aerial shortcuts. Use visible world geometry, understandable checkpoints and meaningful tradeoffs, not arbitrary restrictions. Camera must communicate trajectory and preserve sight of the road.
5. **Reactive, aggressive racing.** Other pilots and visible obstacles create line conflicts, overtakes, pressure, feints and opportunities. Speed is important, but a perfect solo racing line must not be the only skill: react to changing space, defend, commit, recover and improvise. Movement should enable these encounters before weapons do. Combat must reward timing, positioning or momentum management, not replace the race with a separate aiming game. AI uses the same physics and resource rules, without invisible speed or catch-up bonuses.
6. **Experiment before expanding.** Keep a tuning laboratory, controlled comparisons, version-controlled tuning snapshots, telemetry, small changes, regressions and playtest notes. Treat the developer's enthusiasm as a hypothesis, not evidence. Document how things work so the owner can understand and modify the code. Playtest with different people, then decide whether to retain, revise, or remove a mechanic.

## Visual direction

See [FRAMECROSS visual design guide](docs/VISUAL_DESIGN.md) for the machine fantasy, art-direction dos and don'ts, FC-01 concept lessons, and model/animation review criteria. Visual design remains provisional and must support the piloting and racing pillars above, not replace their validation.

## Current prototype and findings

| System | Status |
|---|---|
| Continuous hold-to-boost | Preferred by playtesters over repeated pulses; interacts enjoyably with drifting. Pulse remains a comparator. |
| Drift | High grip (reported 98/100 on Light) was fun on Technical, but became an automatic turn-radius multiplier. Momentum mode tests independent orientation instead: ordinary relative grip and explicit slip loss, while allowing thrust-assisted direction changes. Keep the original drift as an A/B option. |
| Recovery | Active steering recovery preferred over forced spinout. Collision still costs momentum. |
| Shared capacitor | Provisional default, because one bar communicates propulsion/protection clearly. Owner playtest found that lateral thrust made charge a maneuverability resource, not just straight-line speed: reserve energy to redirect momentum through corners, or fall back to ordinary driving when depleted. Pack snowballing and balance still need testing. |
| Chassis | Momentum presets test Heavy as a high-speed momentum machine: 100 m/s top speed, 19 m/s² launch acceleration, 2.0 capacitor units, 7 m/s² overspeed drag. Grip and yaw remain unchanged. Balance is provisional; compare human performance and traffic decisions, not just AI times. |
| Tracks | Technical, Speedway, Ridgeline, original aerial proving ground; unchanged comparators. Editor-authored Autocross laboratory and Autocross mix add flexible greybox layout experiments (see track designer guide). |
| Racing | Solo ghosts and five-mech packs. Expert AI plans lines, braking, boost and passing, and may request lateral thrust in clear passing lanes. High-grip legacy drift planning and Classic AI remain comparators. New orientation drift is not yet optimized by the AI. |
| Steering and shunts | Normal heading rotation softly saturates at the grip budget, but corrective steering remains unrestricted. Dedicated L1/R1 lateral thrust spends the same capacitor and preserves forward momentum initially. Owner playtest strongly favors retaining it: evasive movement, feints and deliberate line correction are useful, and coordinating shunt/drift/steering/throttle can retain more corner momentum than drifting alone or boosting into walls. Both are tunable; Legacy handling preserves original physics and saved tunes. |
| Air and camera | World-space spring chase camera and layered impact feedback improved the illusion of speed in playtest. Controller motor blend needs further hardware testing; grouped tuning and reduced-motion controls now available. Aerial velocity alignment and vertical racing challenges remain unresolved. |

### Development direction: design through experience

The in-Godot development engine is a first-class project deliverable. The owner should be able to change a variable or course, drive it immediately, save the version that works, and commit/push the reproducible data. Live tuning, the piloting lab and Git-trackable tuning snapshots support this loop; the Track Lab now adds rapid course authoring in the Godot editor.

- **Human finding:** lateral thrust changes the capacitor from primarily a speed reserve into a maneuverability reserve. Planning a turn now involves knowing whether there is enough charge for a shunt. Damage can remove advanced options without removing basic control. Protect that interaction while evaluating pack pressure and possible resource snowballing.
- **Open questions:** Heavy's human competitiveness, the accessibility of grip limits, and the relative value of ordinary lines versus shunt/drift-assisted cornering across geometry and traffic. One pilot's repeated laps on Technical are not a universal test. Current AI does not fully exploit the new techniques.
- **Track Lab first milestone:** Godot-native editable course scenes, feature presets (sweeper, chicane, crest, 3-cone slalom, Chicago-box-inspired gates), per-point width/bank/walls, solid blockers, validated checkpoints/reset locations, solo/pack and timed section tests. Authoring saves to `res://courses/`; ghosts are local and revision-isolated. The preset-generated mixed course passed both-frame Expert solo laps and the five-mech pack test. This validates the edit–save–race path, not human handling balance. Human comparisons of smooth vs shunt/drift strategies, depleted vs charged, and traffic are next. Branching and arbitrary aerial routes, general obstacle-aware AI, and detailed telemetry comparison remain deferred. See [designer guide](docs/TRACK_DESIGNER.md) and [original handoff](docs/TRACK_DESIGNER_HANDOFF.md).

Existing tracks remain unchanged comparison controls. Do not rebalance handling or add combat merely to fit an example course. The tool should enable the owner to design new experiments, not just come with agent-authored tracks.

### Camera feedback experiment

The mech moves first; the camera follows a unit-mass spring (acceleration = k × position error − b × camera velocity). It can overshoot after a landing or crash. The aiming direction and dynamic FOV retain the existing framing modes; a child pivot adds bounded roll and impact shake independent of spring motion. Road vibration increases with speed, drops during drifts and nearly disappears in the air; impacts have a separate pulse. No handling, grip, damage or resource rules change.

In **Tuning → Camera & vibration**, start with k = 160, b = 16, maximum lag = 14 m. Lower k makes the camera looser; higher b reduces rebound (critical damping is 2 × sqrt(k)). The Comfort group exposes base vertical FOV, speed FOV change, speed-based pullback, a master inertia/effects control and HUD speed-line opacity; zero the motion-related controls for a reduced-motion comparison. Position spring, framing, FOV timing and impact feedback remain individually tunable. Road rumble defaults to the fine motor only, with the heavy motor reserved for hits and a configurable motor blend. Tune one variable at a time using the lab's steering, wall and ramp scenarios. Save only after comparing road visibility and motion comfort on both frames. See [camera experiment](docs/CAMERA_FEEDBACK.md).

## Deferred ideas — not promised features

- **First combat experiment:** deliberate body checks using the now-implemented lateral thrust and existing contact physics; evaluate pack positioning, relative velocity, mass, risk and recovery before introducing targeted attacks. No auto-targeted impulse or stun.
- Drafting as a positional opportunity, possibly useful to chasing racers; test before adopting catch-up systems.
- More competitive behaviors (defending and deliberate aggression), only after reliable racing and passing.
- Weapons only if they create meaningful racing decisions: directional disruption, contesting a lane, or an opportunity to overtake. Guns, missiles, blades and shields are possible fantasies, not requirements. No weapons or pickups currently implemented.
- Modular frame/engine/armor/propulsion customization with tradeoffs, not straight upgrades. More aerial routes, detailed obstacles, camera/visual/audiovisual polish, and later level variety.

## Don'ts / lessons from failed designs

- Don't revive the armored-combat roguelike or Tempo's damage-to-speed loop just because the parts sound cool; those prototypes failed to produce the desired play experience.
- Don't reward drift activation/release or spam for free speed. Don't turn drift into an unconditional higher-grip mode. Don't confuse slippery, unintuitive handling with depth or overfit to one pilot and one track.
- Don't force comical spinouts, automatic recovery or penalties that remove meaningful agency; don't make depletion disable basic piloting.
- Don't turn boost into merely a straightaway win-more button or require repetitive presses. Test resource snowballing in a real pack before adding fixes.
- Don't copy power-up racing or an existing mecha combat game's mechanics unquestioningly. No blue-shell bandages, combat chores, or AI speed cheating.
- Don't let camera lag or shake obscure the road, turn a drift into a stronger continuous rumble, or confuse presentation improvements with physics changes.
- Don't implement all new ideas simultaneously, tune for one circuit alone, optimize for bot results instead of human enjoyment, or hide key behavior behind opaque code. No polish in place of evidence.

## How to play / develop

Godot 4.7 project; automated headless checks use Godot 4.8. Open project.godot. **Track Lab** dock → create a uniquely named course from the starter, edit RoadPoint nodes in the 3D editor, insert configurable feature presets, validate, then save/play a full race or section test. Save and commit the authored `courses/*.tscn` scene. See [Track Lab workflow](docs/TRACK_DESIGNER.md). Controller: R2 throttle, left stick steer, L2 brake (steer first then press for drift), X hop/jets, Square hold forward boost, L1/R1 lateral thrust (Momentum handling), Triangle hold reset, Start restart, Select menu. Keyboard W/A/D/S, Space, Q/E forward boost, Z/C lateral thrust, R, Enter and Esc. **Esc / Select menu:** Session selects race/lab, frame, course or lab scenario, race format, rival skill, restart and telemetry/ghost tools. Experiments selects handling, resource and boost comparators, plus lab recovery and air alignment. Tuning opens Frame physics (eight dropdown categories, live values, inactive-mode explanations, save/copy/undo/baseline), Camera & vibration (the existing grouped comfort and feedback controls), or Sound mixer (bus and individual sound categories). Visuals contains race style, Haze Ink palette/outlines and HUD controls. L1/R1 switches menu tabs; Back returns to the last menu tab; Esc closes the current panel and resumes. A lab camera change now lives only in Camera & vibration → Tracking & look. Development Save now writes complete, Git-trackable tuning snapshots to `res://tuning/` (one per frame/mode, plus camera); old local tunes can be imported without deleting them. Exported games save personal overrides locally. Undo restores the last loaded/saved snapshot; Factory defaults restores code values. Momentum and Legacy retain separate solo-ghost files; save per frame/mode before switching. See [tuning workflow](docs/TUNING_WORKFLOW.md). The lab adds a 60 m radius ring and alternating slalom gates with timed crossings. See [handling experiment](docs/HANDLING_EXPERIMENT.md).

See [AI experiment](docs/RACING_AI.md), [racing expansion](docs/RACING_EXPANSION.md), [resource comparison](docs/RESOURCE_EXPERIMENT.md), [Phase 1 follow-up](docs/PHASE1_PLAYTEST_FOLLOWUP.md), and [archived prototype reference](docs/PROTOTYPE_REFERENCE.md) for implementation details, old controls and tests. These are historical snapshots; this README is the current design source of truth. Update it after each substantive playtest/build with findings, deferred hypotheses and failures.
