# Development tuning workflow

**Current workflow update:** only Momentum handling survives, so use the existing `momentum_<frame>.cfg` files. Legacy-only settings are ignored, and older private files are not deleted. The Visuals tab can explicitly save style, palette, outline mode and Hand Drawn outline parameters, resting HUD opacity and machine effects to `visuals.cfg` using the same editor/shared and export/local policy as camera. Any references to the retired Legacy comparison below are historical. The selected-mode solo ghost namespace stays `best_momentum_<course>_<frame>_separate_sustained.dat`; previous private ghosts remain untouched. Visual saves exclude the now-fixed HUD layout.

The in-game editor is part of the FRAMECROSS development engine. Tune by experience, save a reproducible configuration, commit it, and compare the next build against it. No manual transcription of slider values into GDScript.

## In Godot (development)

1. Open **Tuning → Frame physics** or **Tuning → Camera & vibration**.
2. In Frame physics, select the frame to **edit** independently of the frame you are driving. Every parameter shows the other two frames’ values. Matching racers already in the session receive live changes; other frames use the draft when spawned. Esc / Select resumes driving and reopens the same panel and category on the next press; Back returns to the main menu. Unsaved edits are marked with an asterisk on both the parameter and frame selector.
3. Press **Save frame** or **Save all edited frames** when the tune is worth keeping. Frame physics writes the complete exported numeric/boolean values to `res://tuning/{handling}_{frame}.cfg`; the camera writes `res://tuning/camera.cfg` (including framing mode). No timestamp is written; unchanged saves leave identical Git contents. Changes are saved immediately; no need to save a Godot scene.
4. Use Git's normal staging area, commit, and push. Example:
   ```sh
   git status
   git add tuning/
   git commit -m "Tune lateral thrust after playtest"
   git push origin feature/piloting-lab
   ```
5. On another checkout, pull and launch the project. Player, lab and same-frame rivals all initialize from the same shared frame snapshot. Camera tuning is shared for development. Unsaved frame drafts survive scene reloads and frame/course switches in the current game process; quitting discards them. Save explicitly to write Git-trackable files. Session choices are staged together: choose environment, driven frame, track, format and grid (or lab scenario), then press **OK — Launch / restart run** once. Resume / Esc cancels pending setup without restarting. Grid capacity is measured on the currently loaded full course; a new course validates its capacity on launch.

## Racer motion & IK

**Visuals → Racer motion & IK** follows the frame physics rules: one file per machine, `res://tuning/rig_<machine>.cfg` in development and `user://` in exports, with the same Save, Undo, Factory defaults and Import local. Edits stay in memory across scene reloads until you save or quit. See [racer models and rig](FRAME_RIG.md#tuning-in-the-game).

## Experiment defaults

Use **Experiments → Save settings as default** to persist the selected boost input mode, road contact mode, combat comparison, and lab-only recovery and air alignment switches. Changes remain session-only until explicitly saved. In development the snapshot is `res://tuning/experiments.cfg`, ready for Git; exports save `user://experiments.cfg`. Existing defaults are unchanged until the first save. Lab switches affect only the laboratory player and survive scene reloads. Command-line road mode overrides take precedence at startup; ordinary factory probes ignore saved defaults unless run with `--shared-tuning`.

## Existing tuning / migration

The previous Save wrote to Godot's local application data, outside Git. Those files remain unchanged:
- `user://tuning_momentum_light.cfg`, `user://tuning_momentum_heavy.cfg`
- `user://tuning_light.cfg`, `user://tuning_heavy.cfg` (Legacy handling)
- `user://camera_tuning.cfg`

No initial shared snapshots are installed over these settings. In development, if a shared file does not exist for the selected frame/mode (or camera), the old local file is automatically loaded. Press Save to promote it to a full shared snapshot. Repeat for other frames/modes and camera if desired. Once a shared file exists, it takes precedence regardless of whether an old local file still exists. **Import local** explicitly loads the old settings into the current live panel without changing either file; review and Save to publish. Historical sparse frame files are interpreted against factory values, not against the shared snapshot; camera's older `fov_high` migration remains supported.

**Undo unsaved** restores the snapshot last loaded or saved for the selected frame, even after a scene reload. **Factory defaults** restores code-defined values in memory and does not write until Save. Copy still produces a handy report or camera JSON. Folder opens the actual save destination. Unknown keys are ignored; missing keys retain factory defaults. Full snapshots intentionally pin known values when a future build changes factory defaults; use Factory defaults and re-tune if you want to adopt them.

## Exports and personal data

Non-editor exported games read shared snapshots as defaults and then overlay their per-user saves in `user://`. They never attempt to write into the packaged project. The project does not track export presets; when making an export, add `tuning/*.cfg` to the non-resource export include filter, otherwise exported builds fall back to factory defaults. Sound mixer already uses editor project saves and exported local saves. Ghosts, lap records, local reports and raw telemetry remain local. Personal camera comfort adjustments in exported games stay private.

## Validation

Normal headless regressions continue to use factory presets and ignore local and shared configs. Add `--shared-tuning` to a test command to use the repository snapshots only (never old local overrides):
```sh
godot --headless --fixed-fps 60 --path . -- --course=technical --test=res://tests/handling_laps.gd --shared-tuning
godot --headless --fixed-fps 60 --path . -- --technical --test=res://tests/tuning_workflow_probe.gd --shared-tuning
```

The workflow probe writes temporary isolated project and local folders, checks deterministic replacement, legacy migration and precedence, full snapshots, independent frame/mode paths, shared-only and factory sources, exported overlay rules, UI save/undo/import, camera migration and cleanup. It never writes the real development snapshot or old local tune. Keep a clean Git state when running experiments, and inspect the resulting tuning diff before committing.

Resource tuning now stores independent `fuel_max` and `armor_max` capacities, absolute `energy_recharge_rate` and `armor_recharge_rate` (charge/s), and absolute `impact_charge_cost` / `grind_charge_cost`. Legacy fractional energy recharge is converted using the saved old capacity (or the old frame factory capacity for sparse files), and initializes both recharge rates unless new fields are already present. Legacy impact/grind fractions convert to absolute charge using the same capacity. Old armor recharge fractions are retired; explicit new absolute rate fields take precedence.
