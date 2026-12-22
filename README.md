# Racer — living design brief

A hobby game about piloting a high-speed mecha at the edge of stability. It grew out of the mech-survivor and Tempo experiments. The prototype is deliberately made of boxy robots and greybox tracks: mechanics first, visuals later.

**Current question:** Is competitive racing itself fun enough to sustain a game? Better opponents are the immediate priority. Combat, customization and content should build on the answer, not obscure it.

## Design pillars

1. **Piloting, not stat dominance.** Skill comes from anticipating, controlling and recovering a machine with inertia, not purchasing a bigger performance rating. Slow is smooth; smooth is fast. A light frame should reward reactive correction; a heavy frame should reward commitment and momentum preservation. Both should remain worthwhile when piloted well.
2. **Difficulty with agency.** Make the machine demanding but readable. Players must retain an opportunity to recover through skill; losing control due to a canned spinout is not difficulty we want. Make smooth lines, good exits and deliberate thrust faster than wall-riding or button spam.
3. **Emergent interactions before scripted tricks.** Prefer physical steering, thrust, grip and resource interactions. Keep something that is genuinely fun even if it currently has an explicit input; understand why it works before attempting to replace it. High-grip drift plus sustained boost is a promising example.
4. **The course is a volume, not just a line.** Width, elevation and route choice should create problems the player can solve differently. Use visible world geometry, understandable checkpoints and meaningful tradeoffs, not arbitrary restrictions. Camera must communicate trajectory and preserve sight of the road.
5. **Competition through racing.** Other pilots create line conflicts, overtakes, pressure and opportunities. Combat should contest racing space and reward timing, positioning or momentum management, not replace racing with a separate fighting or aiming game. AI must use the same vehicle physics and resource rules, without invisible speed or catch-up bonuses.
6. **Experiment before expanding.** Keep a tuning laboratory, controlled comparisons, telemetry, small changes, regressions and playtest notes. Treat the developer's enthusiasm as a hypothesis, not evidence. Document how things work so the owner can understand and modify the code. Playtest with different people, then decide whether to retain, revise, or remove a mechanic.

## Visual direction

See [FRAMECROSS visual design guide](docs/VISUAL_DESIGN.md) for the machine fantasy, art-direction dos and don'ts, FC-01 concept lessons, and model/animation review criteria. Visual design remains provisional and must support the piloting and racing pillars above, not replace their validation.

## Current prototype and findings

| System | Status |
|---|---|
| Continuous hold-to-boost | Preferred by playtesters over repeated pulses; interacts enjoyably with drifting. Pulse remains a comparator. |
| Drift | High drift grip was a major local tuning improvement. Deliberate drifting beat boost-spam/wall-riding by 1.7 seconds in one reported comparison. Exact saved grip has not been incorporated into repo defaults. |
| Recovery | Active steering recovery preferred over forced spinout. Collision still costs momentum. |
| Shared capacitor | Provisional default, because one bar communicates propulsion/protection clearly. Solo testing did not establish a meaningful strategy difference from separate pools; pack testing needed. |
| Chassis | Light is currently dominant. Heavy needs a legitimate racing niche beyond forgiveness of mistakes; rebalance after AI comparisons (top speed, capacity, overspeed drag first). |
| Tracks | Technical, Speedway, Ridgeline, original aerial proving ground; deliberately different geometry and demands. |
| Racing | Solo ghosts and five-mech pack races. First opponents improved enjoyment and line decisions, but humans easily beat them. Racing AI now plans a line, braking envelope, eligible high-grip drift, boost and passing; Classic retained as comparator. |
| Air and camera | World-space spring chase camera and layered impact feedback improved the illusion of speed in playtest. Controller motor blend needs further hardware testing; grouped tuning and reduced-motion controls now available. Aerial velocity alignment and vertical racing challenges remain unresolved. |

### Camera feedback experiment

The mech moves first; the camera follows a unit-mass spring (acceleration = k × position error − b × camera velocity). It can overshoot after a landing or crash. The aiming direction and dynamic FOV retain the existing framing modes; a child pivot adds bounded roll and impact shake independent of spring motion. Road vibration increases with speed, drops during drifts and nearly disappears in the air; impacts have a separate pulse. No handling, grip, damage or resource rules change.

In **Camera tuning**, start with k = 160, b = 16, maximum lag = 14 m. Lower k makes the camera looser; higher b reduces rebound (critical damping is 2 × sqrt(k)). The Comfort group exposes base vertical FOV, speed FOV change, speed-based pullback, a master inertia/effects control and HUD speed-line opacity; zero the motion-related controls for a reduced-motion comparison. Position spring, framing, FOV timing and impact feedback remain individually tunable. Road rumble defaults to the fine motor only, with the heavy motor reserved for hits and a configurable motor blend. Tune one variable at a time using the lab's steering, wall and ramp scenarios. Save only after comparing road visibility and motion comfort on both frames. See [camera experiment](docs/CAMERA_FEEDBACK.md).

## Deferred ideas — not promised features

- **First combat experiment:** player-controlled lateral thrust/body check; real contact, relative velocity and mass, energy cost, risk to one's own line, active recovery. No auto-targeted impulse or stun. Environment and timing should determine usefulness.
- Drafting as a positional opportunity, possibly useful to chasing racers; test before adopting catch-up systems.
- More competitive behaviors (defending and deliberate aggression), only after reliable racing and passing.
- Weapons only if they create meaningful racing decisions: directional disruption, contesting a lane, or an opportunity to overtake. Guns, missiles, blades and shields are possible fantasies, not requirements. No weapons or pickups currently implemented.
- Modular frame/engine/armor/propulsion customization with tradeoffs, not straight upgrades. More aerial routes, detailed obstacles, camera/visual/audiovisual polish, and later level variety.

## Don'ts / lessons from failed designs

- Don't revive the armored-combat roguelike or Tempo's damage-to-speed loop just because the parts sound cool; those prototypes failed to produce the desired play experience.
- Don't reward drift activation/release or spam for free speed. Don't confuse slippery, uncontrollable handling with depth.
- Don't force comical spinouts, automatic recovery or penalties that remove meaningful agency; don't make depletion disable basic piloting.
- Don't turn boost into merely a straightaway win-more button or require repetitive presses. Test resource snowballing in a real pack before adding fixes.
- Don't copy power-up racing or an existing mecha combat game's mechanics unquestioningly. No blue-shell bandages, combat chores, or AI speed cheating.
- Don't let camera lag or shake obscure the road, turn a drift into a stronger continuous rumble, or confuse presentation improvements with physics changes.
- Don't implement all new ideas simultaneously, tune for one circuit alone, optimize for bot results instead of human enjoyment, or hide key behavior behind opaque code. No polish in place of evidence.

## How to play / develop

Godot 4.7 project; automated headless checks use Godot 4.8. Open project.godot. Controller: R2 throttle, left stick steer, L2 brake (steer first then press for drift), X hop/jets, Square hold boost, Triangle hold reset, Start restart, Select menu. Keyboard W/A/D/S, Space, Q/E, R, Enter and Esc. Menu selects course, pack/solo, rival difficulty, resource/boost mode, frame and camera tuning, and lab telemetry. Save tuning per frame before switching races.

See [AI experiment](docs/RACING_AI.md), [racing expansion](docs/RACING_EXPANSION.md), [resource comparison](docs/RESOURCE_EXPERIMENT.md), [Phase 1 follow-up](docs/PHASE1_PLAYTEST_FOLLOWUP.md), and [archived prototype reference](docs/PROTOTYPE_REFERENCE.md) for implementation details, old controls and tests. These are historical snapshots; this README is the current design source of truth. Update it after each substantive playtest/build with findings, deferred hypotheses and failures.
