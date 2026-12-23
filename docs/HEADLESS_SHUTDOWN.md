# Known issue: headless audio shutdown warnings

**Status: investigated, low priority / non-blocking.** Investigation performed December 22, 2026 on `feature/piloting-lab` at `5b902be`, using Godot 4.8 on Linux in headless mode. The project targets Godot 4.7. This is a diagnostic baseline, not a claim that every future shutdown warning is benign.

## Evidence

With `--verbose`, all leaked instances identified in the tested runs were audio objects: `AudioStreamWAV`, `AudioStreamPlaybackWAV`, `AudioStreamRandomizer` or `AudioStreamPlaybackRandomizer`. Named retained resources included music and boost sounds. No leaked scene nodes, track geometry, physics bodies, cameras or AI objects were identified in these runs.

| Test | ObjectDB instances leaked at exit | Resources still in use at exit |
| --- | ---: | ---: |
| Original solo race, 10 frames | 6 | 1 |
| Piloting lab, 10 frames | 6 | 1 |
| Technical predictive pack, 10 frames | 6 | 1 |
| Original racer probe (Momentum) | 27 | 12 |
| Technical three-lap pack probe | 21 | 11 |

The pack probe passed all 14 gameplay checks. The racer probe's two handling expectation failures under Momentum did not occur in the documented Legacy mode (21/21 checks passed); keep those regression expectations separate from the audio warnings.

A separate minimal Godot project with one AudioStreamPlayer and a generated looping WAV, no FRAMECROSS code or assets, reproduced the two-object shutdown leak in three consecutive fixed-FPS headless runs. Preventing playback entirely in the actual game (disabling Sfx processing and its enabled flag) yielded a clean short headless exit. Explicitly stopping players and clearing streams before exit did not reliably eliminate the warnings. The actual game also reproduced audio warnings in a 120-frame headless run capped at 60 FPS without fixed-FPS acceleration. These observations implicate engine audio playback shutdown behavior; the precise engine-internal cause and affected versions are not established.

## Scene lifecycle evidence

A temporary SceneTree diagnostic alternated loading and unloading the race and piloting lab ten times in a single process, allowing 20 process frames after each transition. After initial allocations, unloaded counts stabilized at 365 nodes, 2,700 objects, 157 resources, zero orphan nodes and approximately 146.5 MB Godot-reported static memory. No sustained growth was observed across cycles 2–10. This was a short headless scene-lifecycle test, not a long gameplay soak, native memory/GPU profiling, or proof of absence of all leaks.

## Testing guidance and deferred maintenance

- Preserve the raw warning output; use `--verbose` to inspect unexpected leaks. Treat matching audio-only warnings at process exit as a known limitation, not as evidence that gameplay checks failed. Do not dismiss new script errors, non-audio leaks, resource growth or crashes.
- Continue current gameplay work; no audio overhaul is indicated by these results.
- Deferred: add an explicit `--no-audio` option for non-audio regression probes (prevent playback rather than simply muting volume; preserve dedicated audio tests) and a lifecycle regression probe covering repeat loads, pack/solo changes and multiple tracks. These are proposals, not implemented features.
- Reinvestigate if resource/object counts or memory grow across restarts, non-audio objects leak, sound degrades over long sessions, or exported builds hang/crash during exit.

Godot 4.7, Windows, graphical/exported games and extended audio-heavy sessions remain unverified. The investigation did not modify runtime code.
