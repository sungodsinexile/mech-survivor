"""Export the open interloper.blend to art/interloper.glb after checking the part rules.
Blender: Scripting tab, open this file, press Run. Problems are listed; the export still happens."""
import os
import bpy

NEEDED = ["pelvis", "torso", "neck", "cab", "eye", "lid_up", "lid_dn", "driver", "mast", "boom1", "boom2", "gun",
          "barrels", "muzzle", "sign", "days_before", "days_after"] + [f"{n}_{s}" for s in "LR" for n in (
          "thigh", "shin", "shoe", "upperarm", "forearm", "blade", "slide", "engine", "nozzle", "door", "crate", "lid",
          "arm_cyl", "arm_rod", "tilt_cyl", "tilt_rod", "knee_cyl", "knee_rod")]
MATS = {"shell", "shade", "hull", "dark", "steel", "sig", "hot", "glass", "amber", "track", "throat", "eye", "iris"}

problems = [f"missing part: {n}" for n in NEEDED if n not in bpy.data.objects]
for ob in bpy.context.scene.objects:
    if max(abs(a) for a in ob.rotation_euler) > 1e-4 or max(abs(s - 1) for s in ob.scale) > 1e-4:
        problems.append(f"{ob.name}: apply rotation and scale (Ctrl+A)")
    if ob.type == "MESH":
        used = [m.name for m in ob.data.materials if m]
        if len(used) != 1 or used[0] not in MATS:
            problems.append(f"{ob.name}: needs exactly one material, from {sorted(MATS)}")
path = os.path.join(os.path.dirname(os.path.dirname(bpy.data.filepath)), "interloper.glb")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
                          export_animations=False, export_skins=False)
print("exported", path)
for p in problems:
    print("  CHECK", p)
if not bpy.app.background:
    def draw(self, _ctx):
        for p in problems[:12] or ["All parts look right."]:
            self.layout.label(text=p)
    bpy.context.window_manager.popup_menu(draw, title="Interloper export")
