"""Export every piece in the open kit .blend to art/kits/<kit>/<piece>.glb.

In Blender: open art/source/scrapyard_kit.blend, Scripting tab, open this file, Run.
A piece is any empty with no parent. Its position in the .blend does not matter.
Prints anything that would not work in the game.
"""
import os
import bpy

MATS = {"steel", "rust", "hull", "paint", "dark", "concrete", "wood", "cloth", "mark", "lamp", "leaf", "bark"}
IMPORT = '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\nimport_script/path="res://scripts/level/kit_import.gd"\nmeshes/generate_lods=true\nanimation/import=false\n'


def export():
    src = bpy.data.filepath
    kit = os.path.basename(src).replace("_kit.blend", "").replace(".blend", "")
    out = os.path.join(os.path.dirname(os.path.dirname(src)), "kits", kit)
    os.makedirs(out, exist_ok=True)
    problems, count = [], 0
    for root in [o for o in bpy.context.scene.objects if o.type == "EMPTY" and o.parent is None]:
        bpy.ops.object.select_all(action="DESELECT")
        for ob in [root] + list(root.children_recursive):
            ob.select_set(True)
            if ob is not root and (max(abs(a) for a in ob.rotation_euler) > 1e-4 or max(abs(s - 1) for s in ob.scale) > 1e-4):
                problems.append(f"{ob.name}: apply rotation and scale (Ctrl+A)")
            if ob.type == "MESH" and "col" not in ob.name.split("-")[-1]:
                used = [m.name for m in ob.data.materials if m]
                if len(used) != 1 or used[0] not in MATS:
                    problems.append(f"{ob.name}: needs exactly one material, from {sorted(MATS)}")
        home = root.location.copy()
        root.location = (0, 0, 0)
        path = os.path.join(out, root.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                                  export_animations=False, export_skins=False, export_extras=True, export_texcoords=False)
        root.location = home
        if not os.path.exists(path + ".import"):    # tells Godot to attach collision, materials and KitPiece
            with open(path + ".import", "w") as f:
                f.write(IMPORT)
        count += 1
    print(f"KIT exported {count} pieces to {out}")
    for p in problems:
        print("  CHECK", p)


if __name__ == "__main__":
    export()
