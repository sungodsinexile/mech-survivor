# Next agent task — FRAMECROSS track design laboratory

> Historical implementation brief. The first milestone is now complete; the owner has chosen to pause further feature expansion while tuning driving feel. See the [current guide and future scope](TRACK_DESIGNER.md#future-scope-and-milestone-boundary) and living README for the active direction.

## Mission

Build the first usable track/level authoring tool inside Godot for FRAMECROSS. The owner wants to design the game through experience, not repeatedly ask an agent to hardcode tracks. Make it possible to construct, revise, race, and share greybox courses quickly using the existing game. This is a development tool, not a shipped player-facing track editor or a finished level collection.

Work on `feature/piloting-lab` (verify the current branch/head and preserve newer user commits). Read [README](../README.md), [handling experiment](HANDLING_EXPERIMENT.md), [tuning workflow](TUNING_WORKFLOW.md), [racing expansion](RACING_EXPANSION.md), and [AI experiment](RACING_AI.md). Inspect the actual course generation, course/progress interface, race initialization, checkpoint and respawn logic, racing line/driver, pack spawning, ghost identity, session menus, lab and telemetry before proposing architecture. Do not assume historical descriptions match every current implementation detail.

## Why this matters

FRAMECROSS is underground powered-armor roller derby at extreme speed. Its pillars are momentum management, readable difficulty with recovery agency, emergent physical interactions, a course that is a volume rather than a rail, and aggressive/contextual racing. Grounded skating is the primary skill; aerial shortcuts are valuable only when they offer a meaningful alternative.

The owner reports that lateral thrust (L1/R1) is the strongest recent mechanical improvement. It makes obstacle avoidance, overtaking, line correction, aggressive feints and advanced cornering possible. Coordinating shunt, orientation drift, steering and throttle can retain momentum through a technical corner, with charge as a limited resource. Damage and depleted shared charge restrict maneuver options but leave basic piloting available. This creates a reason to assess energy before *every* upcoming feature, rather than spending it solely on straights. These are qualitative human playtest observations, not proof of final balance.

Earlier tuning overfit Light on Technical: very high drift grip made drifting a nearly automatic turn-radius multiplier there, while wider courses rewarded a smooth racing line. A second pilot was confused when requested heading exceeded usable lateral grip. We need courses that expose these tradeoffs instead of encoding the preferred technique into the map. Heavy and Light should use the same core skills, with different viable strengths; Heavy competitiveness remains an open human-playtest question.

## Start with a short design review

Explain the existing course representation and what can be reused versus what genuinely needs abstraction. Ask the owner only the important unresolved authoring questions (e.g. editor viewport plugin versus in-game builder; free spline/control-point editing versus parametric track pieces; priority of open layouts versus closed loops). Recommend a small first milestone and show the data flow from editable track definition to playable race. Prefer an editor-native workflow if it can provide fast iteration with less engineering, but do not treat this as a fixed UI decision. If the owner has already specified a workflow, honor it. Do not start a sweeping architecture rewrite before agreeing on any consequential choices.

## First milestone: one complete edit–test–save loop

- Make a new named course or duplicate a course without overwriting the originals. Provide a visual Godot authoring workflow for laying out and adjusting a closed-loop road: position/curve shape, corner radius (directly or through geometry), width, elevation/grade and banking if safely supported by the current road system. Offer clear units and useful handles/controls. The designer must not have to edit GDScript arrays for normal operations.
- Generate coherent road mesh and collision, visible edge treatment/walls where requested, and provide a way to place, move and remove simple solid blockers. Greybox materials are sufficient; match collision to visible geometry. Allow broad traversable areas and open edges where appropriate, rather than confining every route to a narrow corridor.
- Provide usable start/finish, ordered checkpoints and safe reset/spawn locations (automatic suggestions plus explicit author control where necessary). Validate closure/seams, degenerate segments, invalid widths/grades, spawn clearance, checkpoint order and obvious self-intersections/ambiguous progress before launch or save. Do not pretend every aerial or branching layout is supported if progress logic cannot handle it yet.
- Make the result available in the existing session/course selection and rapidly testable with both frames, solo time trial and the existing pack (on supported layouts). Preserve current racing physics, shared tuning resolution, camera, race controls and replay tools. The AI must use the same course data and ordinary physics; do not make invisible lane constraints or per-course scripted driving patches just to pass a smoke test.
- Make edit/save/reopen/duplicate/delete behavior explicit and safe; support basic undo or revert. Use stable course IDs independent of display names. Distinguish authored source data from generated/transient output; store deterministic, readable, Git-trackable course definitions under a documented `res://` path (choose the format and path after checking existing conventions). A saved course should survive restart and a fresh checkout. Do not write development designs only to `user://`. Keep local telemetry, best times and personal settings separate. Ensure geometry revisions cannot silently reuse incompatible best times/ghosts; propose a version/fingerprint policy if needed.
- Use clear error messages, document controls and limitations, and avoid modifying existing track data or tuning presets unless explicitly requested.

## Feature situations to prototype and evaluate

The goal is not a huge number of tracks. Make a small repeatable comparison matrix, ideally through the same authoring tool rather than new hardcoded scenes:

| Situation | What it tests |
|---|---|
| Long straight into a wide sweeper | Line commitment, ordinary grip and appropriate throttle/boost, rather than drifting everywhere |
| Hairpin or linked tight corners | Drift orientation, braking, shunt-assisted redirection and retained momentum |
| Alternating blockers/slalom | Reactive avoidance, lateral correction and the cost of using charge |
| Wide approach narrowing into a contested feature | Overtakes, defending, feints, collision risk and alternate lines with opponents |
| Crest or ramp with a safe grounded route | Readable landing, recovery, meaningful aerial tradeoff; defer unrestricted branching/flight until supported |

Do not make every feature demand the same technique. Preserve a viable basic route when the pilot is depleted, and design enough road width to create lane conflict/choice rather than compulsory shunts. Introduce opportunities for Heavy to commit and carry speed, and Light to correct/switch lines, without constructing a guaranteed winning frame-specific path.

## Verification and handoff

1. Demonstrate a course created with the tool (not just defined in source), save, reopen and edit it; verify deterministic serialized output and equivalent generated geometry on a clean load.
2. Check visual/collision alignment, loop closure, lap and checkpoint validation (including missed checkpoints/wrong-way), respawn and grid clearance. Run existing stock-course and lab regressions so the tool doesn't break them.
3. Race the example course in solo and pack, both Light and Heavy; verify rivals use normal steering/thrust and the same tuning source, and report any AI/pathfinding limitations honestly. Existing default tests use factory values; `--shared-tuning` opts into committed tuning. Keep the current gameplay values fixed for the comparison.
4. Where available, record sector times, speed in/out of features, shunt count/cost, charge at entry/exit, crashes/scrapes and recovery, route/lane choices. Compare clean lines vs drift/shunt strategies, charged vs depleted, solo vs pack. Human playtests are the real test of feel; headless probes are correctness evidence, not proof of fun.
5. Write a short designer guide covering how to launch, create, edit, validate, race, save and commit a course. Update the living README with actual findings, known limitations, deferred ideas and test results. Keep changes small, reviewable and reversible; do not overwrite any of the owner's tuning snapshots.

## Out of scope for this milestone

Finished environment art, procedural track campaigns, workshop sharing, multiplayer, weapons, tuning overhauls, a complete general-purpose CAD tool, arbitrary branching/looping 3D tracks and sophisticated new AI routing. Preserve room for these, but do not implement them prematurely. If the proposed layout cannot work with the current progress model, make that limitation explicit and agree on a later milestone rather than fake support.

**Definition of success:** the owner can make a useful new racing experiment, drive and refine it in Godot, save it, and share it through an ordinary Git commit/push — without asking an agent to change code every time.
