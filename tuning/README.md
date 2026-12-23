# Shared development tuning

Godot editor/development runs save full, deterministic snapshots here via the Frame Physics and Camera & Vibration panels. You can commit and push these plain-text files. Each frame has its own Momentum file (`momentum_light.cfg`, `momentum_medium.cfg`, `momentum_heavy.cfg`); camera uses `camera.cfg`. Visuals → Save settings as default writes `visuals.cfg` containing style, palette, ink and HUD help; changes are not saved automatically. Experiments → Save settings as default writes `experiments.cfg` for boost controls, road contact, combat and the two lab-only switches. Retired Legacy, pulse and absolute drift values in old files are ignored, never erased from private storage. Files are created on first Save, so no placeholder tune masks existing local values.

Factory values remain in FrameStats and camera_settings; missing keys use the corresponding defaults. In the editor, shared snapshots take precedence. If a shared file does not exist yet, an old local tune is loaded until you explicitly Save. Import Local can recover a previous local tune at any time; it does not write or delete anything until Save. Exported games read shared defaults, then apply local personal overrides. Include `tuning/*.cfg` in Godot export's non-resource file filter to package shared snapshots.

See [tuning workflow](../docs/TUNING_WORKFLOW.md) for testing and migration.
