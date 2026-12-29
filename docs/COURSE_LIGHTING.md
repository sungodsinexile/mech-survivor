# Course lighting in Track Lab

The starter scene uses the Bora palette and sky shader. Its sun and environment are ordinary Godot nodes. No changes to the road, checkpoints or race setup are needed.

1. In the FileSystem dock, duplicate `res://scenes/lighting/bora.tscn` next to the original under a unique name such as `dry_dock_noon.tscn`. The environment, sky and shader material are embedded in the scene. Editing a shared scene affects every course using it.
2. Open your course. Drag the duplicate onto the TrackLayout root once. Select the sun and adjust **Transform → Rotation** in degrees. X controls elevation and Y controls bearing. Use **Light** and **Shadow** to tune intensity, color and shadow distance. The starting shadow distance is 300 m.
3. Right-click the instance and enable **Editable Children**. Select **WorldEnvironment** and expand **Environment**. Adjust ambient light, fog, tonemapping, glow and adjustments. For clouds and the sky gradient, expand **Sky → Sky → Sky Material → Shader Parameters**. The visible sun disc has its own color and energy there. Its position follows the light.
4. Save the course and lighting scene. Test a sunny stretch, the deepest shadow and the next route decision at racing speed. Compare the same view after a restart. Native lighting previews in the editor. Runtime ink, material swaps, camera effects and HUD still require a race.

A course can also supply just a DirectionalLight3D or just a WorldEnvironment with an Environment resource. Add lighting under the layout or a scenery container, outside road points, markers, blockers and reset volumes. Use one of each per world. Remove a component to restore its fallback. Hiding a sun keeps it authored.

Race supplies a missing sun at X −52°, Y 35° and a missing environment using the existing style settings. Palette and style changes still affect generated lighting and materials. They leave course lighting alone. Glow starts disabled to match the game.

Run `godot --headless res://tests/course_lighting.tscn` from the project root to exercise the four combinations of authored and generated lighting.
