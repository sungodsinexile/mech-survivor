"""Export art/source/NAME.blend (the file you have open) to art/NAME.glb, after checking the part rules.
Blender: Scripting tab, open this file, press Run. Problems are listed in the console and
in a popup; the export still happens."""
import os
import bpy

NEEDED = ["pelvis", "chest", "pilot_head"] + [
    f"{n}_{s}" for s in "LR" for n in (
        "thigh", "shin", "skate", "upperarm", "forearm", "claw", "stirrup", "strut", "strut_at", "link",
        "shock_body", "shock_rod", "shock_top", "shock_bottom", "stirrup_at", "lever_at", "heel",
        "pilot_thigh", "pilot_shin", "pilot_foot", "pilot_upperarm", "pilot_forearm", "pilot_hand")]
# Extra parts the rig drives if they exist, so machines can differ:
#   engine, engine_L/R, booster_L/R (ride on the chest), pod_L/R (ride on the pelvis),
#   nozzle, nozzle_L/R, booster_nozzle_L/R (where flames start), fin_L/R, shock_coil_L/R
MATS = {"shell", "metal", "dark", "trim", "suit", "stripe", "glow"}

problems = [f"missing part: {n}" for n in NEEDED if n not in bpy.data.objects]
problems += [f"only one side of {n}" for n in ("engine", "pod", "booster", "nozzle", "booster_nozzle", "fin", "shock_coil")
             if (n + "_L" in bpy.data.objects) != (n + "_R" in bpy.data.objects)]
for ob in bpy.context.scene.objects:
    if max(abs(a) for a in ob.rotation_euler) > 1e-4 or max(abs(s - 1) for s in ob.scale) > 1e-4:
        problems.append(f"{ob.name}: apply rotation and scale (Ctrl+A)")
    if ob.type == "MESH":
        used = [m.name for m in ob.data.materials if m]
        if len(used) != 1 or used[0] not in MATS:
            problems.append(f"{ob.name}: needs exactly one material, from {sorted(MATS)}")

src = bpy.data.filepath
path = os.path.join(os.path.dirname(os.path.dirname(src)), os.path.splitext(os.path.basename(src))[0] + ".glb")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
                          export_animations=False, export_skins=False)
print("exported", path)
for p in problems:
    print("  CHECK", p)
if not bpy.app.background:
    def draw(self, _ctx):
        for p in problems[:12] or ["All parts look right."]:
            self.layout.label(text=p)
    bpy.context.window_manager.popup_menu(draw, title="Frame export")
