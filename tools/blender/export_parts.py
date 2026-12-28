"""Xuất từng collection trong parts.blend thành assets/parts/<tên>.glb.

Chạy nền (từ thư mục project), sau mỗi lần sửa parts.blend:
    flatpak run org.blender.Blender -b "$PWD/tools/blender/parts.blend" \
        --python "$PWD/tools/blender/export_parts.py"
"""

import os

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "parts"))
os.makedirs(OUT, exist_ok=True)


def export(col):
    part = col.name
    root = bpy.data.objects[part]
    home = root.location.copy()
    root.location = (0.0, 0.0, 0.0)

    # "gun.Aim" -> "Aim" để Godot tìm node theo tên ngắn.
    renamed = []
    for obj in col.objects:
        if obj.name.startswith(part + "."):
            renamed.append((obj, obj.name))
            obj.name = obj.name[len(part) + 1:]

    bpy.ops.object.select_all(action="DESELECT")
    for obj in col.objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root

    path = os.path.join(OUT, part + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=False,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_animations=False,
        export_skins=False,
        export_morph=False,
        export_extras=False,
        export_cameras=False,
        export_lights=False,
    )

    for obj, name in renamed:
        obj.name = name
    root.location = home
    print("EXPORTED", part, os.path.getsize(path) // 1024, "KB")


for collection in bpy.context.scene.collection.children:
    if collection.name in bpy.data.objects:
        export(collection)
