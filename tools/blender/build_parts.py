"""Dựng linh kiện low-poly rồi lưu vào parts.blend.

Chạy nền (từ thư mục project):
    flatpak run org.blender.Blender -b --factory-startup \
        --python "$PWD/tools/blender/build_parts.py" -- [--force]

parts.blend đã có thì script chỉ thêm món còn thiếu, không đụng tới món cũ, nên chỗ
bạn sửa tay vẫn còn. Thêm --redo=<món> để dựng lại riêng món đó, hoặc --force để dựng
lại TẤT CẢ từ đầu (mất chỉnh sửa tay).

Mọi tọa độ bên dưới viết theo hệ của Godot: X phải, Y lên, -Z là phía trước,
đơn vị mét, một ô lưới = 0.5 m. Hàm finish() đổi sang hệ của Blender.

Quy ước tên object: "<món>.<node>". Khi xuất, phần trước dấu chấm bị bỏ đi:
    Body   phần đứng yên
    Spin   phần quay (bánh xe, lưỡi cưa, quạt động cơ), quay quanh trục X hoặc Z
    Aim    phần xoay để ngắm (súng, đại bác, pháo laze)
    Muzzle điểm đầu nòng
    Smoke  điểm nhả khói
    Shell  quả bom rời khỏi giá khi ném
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLEND = os.path.join(HERE, "parts.blend")
FORCE = "--force" in sys.argv
REDO = [a[7:] for a in sys.argv if a.startswith("--redo=")]  # --redo=laser: chỉ dựng lại món này

# Godot (x, y, z) -> Blender (x, -z, y): đúng bằng phép xoay +90 độ quanh X.
G2B = Matrix.Rotation(math.pi / 2, 4, "X")

# tên: (màu sRGB, metallic, roughness, độ phát sáng)
PALETTE = {
    "team": ("3D7BFF", 0.05, 0.45, 0.0),  # Godot thay màu này theo phe
    "steel": ("A9B2BC", 0.35, 0.42, 0.0),
    "dark": ("343943", 0.25, 0.55, 0.0),
    "rubber": ("1D1E22", 0.0, 0.92, 0.0),
    "yellow": ("FFC233", 0.05, 0.45, 0.0),
    "orange": ("FF7A2F", 0.05, 0.45, 0.0),
    "red": ("E23B3B", 0.05, 0.42, 0.0),
    "brass": ("D9A441", 0.45, 0.35, 0.0),
    "glass": ("6FE3FF", 0.0, 0.12, 0.7),
    "lamp": ("FFF2B8", 0.0, 0.3, 2.5),
    "plasma": ("5FD8FF", 0.0, 0.2, 3.0),  # Godot giữ nguyên vật liệu này
}


def srgb_to_linear(hex_color):
    out = []
    for i in (0, 2, 4):
        c = int(hex_color[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def material(name):
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    color, metallic, roughness, glow = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    rgba = srgb_to_linear(color)
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if glow > 0.0:
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = glow
    mat.diffuse_color = rgba
    return mat


# ------------------------------------------------------------------ dựng khối
class Shape:
    """Gom nhiều khối cơ bản thành một mesh, tọa độ tính từ `pivot`."""

    def __init__(self, part, node, pivot=(0, 0, 0)):
        self.part = part
        self.node = node
        self.pivot = Vector(pivot)
        self.bm = bmesh.new()
        self.mats = []

    def _slot(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def _merge(self, tmp, matrix):
        tmp.transform(matrix)
        mesh = bpy.data.meshes.new("tmp")
        tmp.to_mesh(mesh)
        tmp.free()
        self.bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)

    def box(self, center, size, mat, bevel=0.02, segments=1, rot=(0, 0, 0)):
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        tmp.transform(Matrix.Diagonal((*size, 1.0)))
        if bevel > 0.0:
            bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=segments,
                            profile=0.5, affect="EDGES", clamp_overlap=True)
        slot = self._slot(mat)
        for f in tmp.faces:
            f.material_index = slot
        turn = Matrix.LocRotScale(None, _euler(rot), None)
        self._merge(tmp, Matrix.Translation(center) @ turn)
        return self

    def panel_box(self, size, mat, inset_mat, bevel=0.03, inset=0.07, depth=-0.03):
        """Khối lập phương có 6 mặt lõm (depth < 0) hoặc lồi (depth > 0)."""
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        tmp.transform(Matrix.Diagonal((*size, 1.0)))
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=1,
                        profile=0.5, affect="EDGES", clamp_overlap=True)
        base = self._slot(mat)
        inner = self._slot(inset_mat)
        for f in tmp.faces:
            f.material_index = base
        big = sorted(tmp.faces, key=lambda f: -f.calc_area())[:6]
        bmesh.ops.inset_individual(tmp, faces=big, thickness=inset, depth=depth)
        for f in big:
            f.material_index = inner
        self._merge(tmp, Matrix.Identity(4))
        return self

    def cyl(self, center, axis, radius, depth, mat, sides=16, bevel=0.0, tip=None,
            spin=0.0):
        """Trụ (hoặc nón cụt nếu có `tip` = bán kính đầu dương) dọc theo `axis`."""
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=sides,
                              radius1=radius, radius2=radius if tip is None else tip,
                              depth=depth, matrix=Matrix.Rotation(spin, 4, "Z"))
        if bevel > 0.0:
            rim = [e for e in tmp.edges
                   if any(len(f.verts) == sides and sides > 4 for f in e.link_faces)]
            bmesh.ops.bevel(tmp, geom=rim, offset=bevel, segments=1, profile=0.5,
                            affect="EDGES", clamp_overlap=True)
        slot = self._slot(mat)
        for f in tmp.faces:
            f.material_index = slot
        turn = Vector((0, 0, 1)).rotation_difference(Vector(axis)).to_matrix().to_4x4()
        self._merge(tmp, Matrix.Translation(center) @ turn)
        return self

    def ball(self, center, radius, mat, u=14, v=9):
        tmp = bmesh.new()
        bmesh.ops.create_uvsphere(tmp, u_segments=u, v_segments=v, radius=radius)
        slot = self._slot(mat)
        for f in tmp.faces:
            f.material_index = slot
        self._merge(tmp, Matrix.Translation(center))
        return self

    def ring(self, center, axis, radius, thick, mat, sides=20):
        """Vòng xuyến quanh `axis`."""
        tmp = bmesh.new()
        rows = []
        for i in range(sides):
            a = TAU * i / sides
            rows.append([tmp.verts.new((math.cos(a) * (radius + math.cos(TAU * j / 6) * thick),
                                        math.sin(a) * (radius + math.cos(TAU * j / 6) * thick),
                                        math.sin(TAU * j / 6) * thick)) for j in range(6)])
        slot = self._slot(mat)
        for i in range(sides):
            for j in range(6):
                k, m = (i + 1) % sides, (j + 1) % 6
                tmp.faces.new((rows[i][j], rows[k][j], rows[k][m], rows[i][m])).material_index = slot
        turn = Vector((0, 0, 1)).rotation_difference(Vector(axis)).to_matrix().to_4x4()
        self._merge(tmp, Matrix.Translation(center) @ turn)
        return self

    def plate(self, outline, x0, x1, mat, bevel=0.0):
        """Đùn một đa giác (danh sách (y, z)) dọc theo trục X."""
        tmp = bmesh.new()
        left = [tmp.verts.new((x0, y, z)) for y, z in outline]
        right = [tmp.verts.new((x1, y, z)) for y, z in outline]
        tmp.faces.new(left)
        tmp.faces.new(list(reversed(right)))
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            tmp.faces.new((left[j], left[i], right[i], right[j]))
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        if bevel > 0.0:
            bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=1,
                            profile=0.5, affect="EDGES", clamp_overlap=True)
        slot = self._slot(mat)
        for f in tmp.faces:
            f.material_index = slot
        self._merge(tmp, Matrix.Identity(4))
        return self

    def finish(self, root):
        mesh = bpy.data.meshes.new(f"{self.part}.{self.node}")
        self.bm.transform(G2B)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for name in self.mats:
            mesh.materials.append(material(name))
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(32))
        obj = bpy.data.objects.new(f"{self.part}.{self.node}", mesh)
        attach(obj, root, self.pivot)
        return obj


def _euler(rot):
    from mathutils import Euler
    return Euler([math.radians(a) for a in rot], "XYZ")


def attach(obj, parent, pivot=(0, 0, 0)):
    obj.location = G2B @ Vector(pivot)
    obj.parent = parent
    parent.users_collection[0].objects.link(obj)


def marker(part, node, parent, pivot):
    """Empty đánh dấu vị trí; thành Node3D trong Godot."""
    obj = bpy.data.objects.new(f"{part}.{node}", None)
    obj.empty_display_size = 0.08
    attach(obj, parent, pivot)
    return obj


def start(part):
    col = bpy.data.collections.new(part)
    bpy.context.scene.collection.children.link(col)
    root = bpy.data.objects.new(part, None)
    root.empty_display_size = 0.25
    col.objects.link(root)
    return root


# ------------------------------------------------------------------ các món
def core():
    root = start("core")
    s = Shape("core", "Body")
    s.box((0, -0.12, 0), (0.48, 0.26, 0.48), "dark", 0.03)
    s.box((0, 0.02, 0), (0.50, 0.08, 0.50), "team", 0.02)
    s.box((0, 0.14, 0.02), (0.36, 0.2, 0.36), "glass", 0.07, 2)
    s.box((0, 0.235, 0.02), (0.2, 0.03, 0.24), "team", 0.01)
    for x in (-0.15, 0.15):  # đèn pha: nhìn là biết đầu xe ở đâu
        s.cyl((x, -0.09, -0.245), (0, 0, -1), 0.06, 0.03, "lamp", 10)
    s.box((0, -0.19, -0.24), (0.34, 0.05, 0.03), "steel", 0.008)
    s.finish(root)


def frame():
    root = start("frame")
    s = Shape("frame", "Body")
    s.panel_box((0.5, 0.5, 0.5), "team", "dark", bevel=0.03, inset=0.055, depth=-0.03)
    s.finish(root)


def armor():
    root = start("armor")
    s = Shape("armor", "Body")
    s.panel_box((0.49, 0.49, 0.49), "dark", "steel", bevel=0.05, inset=0.035, depth=0.012)
    for axis in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 0, -1)):
        n = Vector(axis)
        u = Vector((0, 1, 0)) if abs(n.y) < 0.5 else Vector((1, 0, 0))
        w = n.cross(u)
        for a in (-0.12, 0.12):
            for b in (-0.12, 0.12):
                s.cyl(n * 0.26 + u * a + w * b, n, 0.026, 0.02, "dark", 6)
    s.finish(root)


def wedge():
    root = start("wedge")
    s = Shape("wedge", "Body")
    s.plate([(-0.25, 0.25), (0.25, 0.25), (0.25, 0.2), (-0.2, -0.25), (-0.25, -0.25)],
            -0.25, 0.25, "team", 0.018)
    s.plate([(-0.255, -0.12), (-0.075, -0.12), (-0.21, -0.27), (-0.255, -0.27)],
            -0.255, 0.255, "steel", 0.01)
    s.finish(root)


def wheel(part, radius, width, lugs, lug, rim_color):
    """Trục bánh dọc theo X; mặt gắn vào xe là -X."""
    root = start(part)
    inner = -0.25
    tyre_x0 = -0.13
    mid = tyre_x0 + width / 2

    s = Shape(part, "Body")
    s.cyl(((inner + tyre_x0) / 2, 0, 0), (1, 0, 0), 0.1, tyre_x0 - inner, "steel", 10)
    s.box((inner + 0.02, 0, 0), (0.04, 0.3, 0.3), "dark", 0.01)
    s.finish(root)

    r = Shape(part, "Spin")
    r.cyl((mid, 0, 0), (1, 0, 0), radius - lug, width, "rubber", 20, bevel=radius * 0.1)
    for i in range(lugs):  # gai lốp, so le hai bên để thấy rõ là bánh đang quay
        a = TAU * i / lugs
        side = width * 0.2 * (1 if i % 2 == 0 else -1)
        pos = (mid + side, math.cos(a) * (radius - lug), math.sin(a) * (radius - lug))
        r.box(pos, (width * 0.55, lug * 2.0, TAU * radius / lugs * 0.55), "rubber",
              0.006, rot=(math.degrees(a), 0, 0))
    r.cyl((mid + width / 2 - 0.005, 0, 0), (1, 0, 0), radius * 0.58, 0.05, rim_color, 16,
          bevel=0.012)
    r.cyl((mid + width / 2 + 0.02, 0, 0), (1, 0, 0), radius * 0.2, 0.05, "dark", 8,
          bevel=0.01)
    for i in range(5):
        a = TAU * i / 5
        pos = (mid + width / 2 + 0.022, math.cos(a) * radius * 0.38,
               math.sin(a) * radius * 0.38)
        r.cyl(pos, (1, 0, 0), radius * 0.075, 0.025, "dark", 6)
    r.finish(root)


def engine():
    """Dài 2 ô: ô gốc và ô phía sau, nên tâm mô hình lệch +0.25 theo Z."""
    root = start("engine")
    s = Shape("engine", "Body")
    s.box((0, -0.12, 0.25), (0.46, 0.24, 0.94), "dark", 0.03)
    s.box((0, 0.03, 0.27), (0.24, 0.16, 0.78), "steel", 0.03)
    for side in (-1, 1):
        s.box((side * 0.15, 0.09, 0.27), (0.13, 0.17, 0.74), "red", 0.025,
              rot=(0, 0, -side * 32))
        for z in (0.02, 0.27, 0.52):  # ống xả
            s.cyl((side * 0.225, -0.03, z), (side, 0.35, 0), 0.035, 0.09, "brass", 8)
    s.cyl((0, 0.17, 0.27), (0, 1, 0), 0.11, 0.1, "yellow", 14, bevel=0.015)
    s.finish(root)

    f = Shape("engine", "Spin", (0, -0.02, -0.235))  # quạt, quay quanh Z
    f.cyl((0, 0, 0), (0, 0, 1), 0.05, 0.05, "steel", 8)
    for i in range(5):
        a = TAU * i / 5
        f.box((math.cos(a) * 0.1, math.sin(a) * 0.1, 0), (0.14, 0.05, 0.015), "yellow",
              0.004, rot=(0, 0, math.degrees(a)))
    f.finish(root)
    marker("engine", "Smoke", root, (0, 0.24, 0.6))


def gun():
    """Mặt gắn là đáy. Nòng chiếm thêm một ô phía trước."""
    root = start("gun")
    s = Shape("gun", "Body")
    s.box((0, -0.225, 0), (0.42, 0.05, 0.42), "dark", 0.012)
    s.cyl((0, -0.17, 0), (0, 1, 0), 0.17, 0.08, "steel", 14, bevel=0.012)
    s.finish(root)

    a = Shape("gun", "Aim", (0, 0.02, 0))
    a.cyl((0, -0.12, 0), (0, 1, 0), 0.07, 0.1, "dark", 10)
    a.box((0, 0.02, 0.02), (0.2, 0.2, 0.42), "team", 0.03)
    a.box((0, 0.13, 0.05), (0.08, 0.04, 0.2), "dark", 0.01)
    a.cyl((0.16, 0.0, 0.06), (1, 0, 0), 0.11, 0.13, "yellow", 12, bevel=0.015)
    for i in range(3):  # ba nòng xếp tam giác
        t = TAU * i / 3 + math.pi / 2
        a.cyl((math.cos(t) * 0.04, 0.02 + math.sin(t) * 0.04, -0.42), (0, 0, 1),
              0.026, 0.52, "steel", 8)
    a.cyl((0, 0.02, -0.24), (0, 0, 1), 0.085, 0.07, "dark", 12, bevel=0.01)
    a.cyl((0, 0.02, -0.6), (0, 0, 1), 0.08, 0.06, "dark", 12, bevel=0.01)
    aim = a.finish(root)
    marker("gun", "Muzzle", aim, (0, 0.02, -0.72))


def saw():
    """Mặt gắn là lưng (+Z). Đĩa cưa nằm trước ô gốc, quay quanh X."""
    root = start("saw")
    s = Shape("saw", "Body")
    s.box((0, 0, 0.11), (0.4, 0.4, 0.28), "dark", 0.03)
    for x in (-0.12, 0.12):
        s.box((x, 0, -0.36), (0.05, 0.17, 0.86), "team", 0.012)
    s.cyl((0, 0, -0.75), (1, 0, 0), 0.05, 0.36, "steel", 10)
    s.finish(root)

    teeth = 12
    r_root, r_tip = 0.43, 0.56
    outline = []
    for i in range(teeth):
        a = TAU * i / teeth
        step = TAU / teeth
        for frac, r in ((0.0, r_root), (0.26, r_root), (0.42, r_tip), (0.68, r_tip),
                        (0.84, r_root)):
            t = a + step * frac
            outline.append((math.cos(t) * r, math.sin(t) * r))
    g = Shape("saw", "Spin", (0, 0, -0.75))
    g.plate(outline, -0.05, 0.05, "steel", 0.0)
    g.cyl((0, 0, 0), (1, 0, 0), 0.33, 0.125, "orange", 20, bevel=0.012)
    g.cyl((0, 0, 0), (1, 0, 0), 0.12, 0.16, "dark", 8, bevel=0.01)
    for i in range(6):
        a = TAU * i / 6
        g.cyl((0, math.cos(a) * 0.22, math.sin(a) * 0.22), (1, 0, 0), 0.042, 0.14,
              "dark", 8)
    g.finish(root)


def bomb():
    root = start("bomb")
    s = Shape("bomb", "Body")
    s.box((0, -0.22, 0), (0.44, 0.06, 0.44), "steel", 0.015)
    for x in (-0.17, 0.17):
        s.box((x, -0.12, 0), (0.04, 0.2, 0.2), "steel", 0.01, rot=(0, 0, -x * 80))
    s.finish(root)

    b = Shape("bomb", "Shell", (0, 0.0, 0))
    b.ball((0, 0, 0), 0.2, "dark")
    b.cyl((0, 0, 0), (0, 1, 0), 0.206, 0.05, "red", 18)
    b.cyl((0, 0.205, 0), (0, 1, 0), 0.055, 0.05, "steel", 10)
    b.cyl((0.012, 0.245, 0), (0.3, 1, 0), 0.014, 0.06, "lamp", 6)
    b.finish(root)


def cannon():
    """Nòng to và ngắn, bệ nặng. Chiếm ô giống súng máy."""
    root = start("cannon")
    s = Shape("cannon", "Body")
    s.box((0, -0.22, 0), (0.48, 0.06, 0.48), "dark", 0.014)
    s.cyl((0, -0.15, 0), (0, 1, 0), 0.21, 0.09, "steel", 16, bevel=0.014)
    for x in (-0.2, 0.2):
        for z in (-0.2, 0.2):
            s.cyl((x, -0.185, z), (0, 1, 0), 0.026, 0.02, "steel", 6)
    s.finish(root)

    a = Shape("cannon", "Aim", (0, 0.03, 0))
    a.box((0, 0.0, 0.03), (0.36, 0.26, 0.38), "team", 0.05)
    a.box((0, 0.14, 0.05), (0.18, 0.04, 0.2), "dark", 0.012)
    a.cyl((0, 0.01, 0.24), (0, 0, 1), 0.1, 0.08, "yellow", 12, bevel=0.014)
    for x in (-0.185, 0.185):
        a.cyl((x, 0.0, 0.03), (1, 0, 0), 0.075, 0.04, "steel", 10, bevel=0.008)
    a.cyl((0, 0.01, -0.2), (0, 0, 1), 0.125, 0.12, "dark", 16, bevel=0.014)
    a.cyl((0, 0.01, -0.43), (0, 0, 1), 0.09, 0.42, "steel", 16)
    a.cyl((0, 0.01, -0.42), (0, 0, 1), 0.105, 0.05, "team", 16, bevel=0.008)
    a.cyl((0, 0.01, -0.67), (0, 0, 1), 0.13, 0.13, "dark", 16, bevel=0.016)
    a.cyl((0, 0.01, -0.735), (0, 0, 1), 0.085, 0.012, "rubber", 16)  # miệng nòng tối
    aim = a.finish(root)
    marker("cannon", "Muzzle", aim, (0, 0.01, -0.78))


def laser():
    """Tháp pháo ray: bệ cao một ô, hai thanh ray kẹp ống plasma. Spin là các vòng sáng."""
    root = start("laser")
    s = Shape("laser", "Body")
    s.box((0, -0.22, 0), (0.48, 0.06, 0.48), "dark", 0.016)
    s.cyl((0, -0.145, 0), (0, 1, 0), 0.215, 0.1, "steel", 18, bevel=0.016)
    s.ring((0, -0.09, 0), (0, 1, 0), 0.175, 0.014, "plasma")
    s.cyl((0, 0.08, 0), (0, 1, 0), 0.085, 0.4, "dark", 12)
    for i in range(4):  # ống lồng của trụ nâng
        s.cyl((0, -0.03 + i * 0.075, 0), (0, 1, 0), 0.105, 0.03, "steel", 12, bevel=0.006)
    for x in (-1, 1):  # hai càng đỡ hình chữ A
        s.plate([(-0.1, 0.2), (-0.1, -0.2), (0.4, -0.09), (0.55, -0.06), (0.55, 0.06), (0.4, 0.09)],
                x * 0.205 - 0.022, x * 0.205 + 0.022, "dark", 0.01)
        s.box((x * 0.232, 0.13, 0), (0.02, 0.26, 0.13), "team", 0.008)
        s.cyl((x * 0.215, 0.46, 0), (1, 0, 0), 0.075, 0.07, "steel", 12, bevel=0.01)
        s.cyl((x * 0.1, 0.08, 0.13), (x * 0.15, 1, -0.25), 0.02, 0.42, "rubber", 8)  # dây cáp
    s.finish(root)

    a = Shape("laser", "Aim", (0, 0.46, 0))
    a.cyl((0, 0.02, -0.03), (0, 0, 1), 0.17, 0.3, "dark", 18, bevel=0.02)      # thân trụ
    a.cyl((0, 0.02, -0.12), (0, 0, 1), 0.185, 0.05, "steel", 18, bevel=0.01)
    a.ring((0, 0.02, -0.055), (0, 0, 1), 0.172, 0.012, "plasma")
    a.ring((0, 0.02, 0.03), (0, 0, 1), 0.172, 0.012, "plasma")
    a.box((0, 0.03, 0.17), (0.25, 0.27, 0.15), "team", 0.03)                  # khối đuôi
    a.box((0, 0.2, 0.02), (0.15, 0.07, 0.28), "team", 0.02)
    a.box((0, 0.24, 0.02), (0.05, 0.03, 0.22), "yellow", 0.006)
    for x in (-1, 1):
        a.box((x * 0.13, 0.05, 0.17), (0.02, 0.07, 0.09), "plasma", 0.004)    # màn hình
        for i in range(3):                                                   # khe tản nhiệt
            a.box((x * 0.13, -0.045 - i * 0.028, 0.17), (0.02, 0.012, 0.1), "rubber", 0)
        a.cyl((x * 0.15, 0.13, -0.12), (0, 0, 1), 0.026, 0.26, "steel", 8, bevel=0.005)
    a.cyl((0, 0.02, -0.215), (0, 0, 1), 0.135, 0.09, "steel", 16, bevel=0.012)
    a.cyl((0, 0.02, -0.275), (0, 0, -1), 0.1, 0.05, "dark", 14, tip=0.06)
    for side in (-1, 1):  # hai thanh ray trên dưới, mõm vát
        rail = [(0.095, -0.2), (0.175, -0.2), (0.205, -0.3), (0.205, -1.0), (0.17, -1.2), (0.1, -1.2)]
        a.plate([(0.02 + y * side, z) for y, z in rail], -0.062, 0.062, "dark", 0.008)
        a.box((0, 0.02 + side * 0.205, -0.52), (0.085, 0.03, 0.36), "team", 0.008)
        a.box((0, 0.02 + side * 0.16, -1.08), (0.145, 0.105, 0.17), "team", 0.016)
        a.box((0, 0.02 + side * 0.16, -0.97), (0.15, 0.11, 0.022), "yellow", 0.004)
        for i in range(4):
            a.box((0, 0.02 + side * 0.185, -0.76 - i * 0.045), (0.14, 0.05, 0.018), "steel", 0.004)
        a.box((0, 0.02 + side * 0.098, -0.68), (0.05, 0.012, 0.8), "plasma", 0)  # viền sáng mặt trong
    a.cyl((0, 0.02, -0.68), (0, 0, 1), 0.03, 0.82, "plasma", 10)
    aim = a.finish(root)

    g = Shape("laser", "Spin", (0, 0.02, -0.68))
    for i in range(4):
        g.ring((0, 0, 0.27 - i * 0.18), (0, 0.16, 1), 0.083, 0.011, "plasma")
    g.finish(aim)
    marker("laser", "Muzzle", aim, (0, 0.02, -1.22))


def rocket():
    """Hộp phóng bốn ống, đầu tên lửa đỏ ló ra ngoài."""
    root = start("rocket")
    s = Shape("rocket", "Body")
    s.box((0, -0.225, 0), (0.44, 0.05, 0.44), "dark", 0.012)
    s.cyl((0, -0.16, 0), (0, 1, 0), 0.15, 0.1, "steel", 12, bevel=0.012)
    s.finish(root)

    a = Shape("rocket", "Aim", (0, 0.03, 0))
    a.box((0, 0.03, -0.12), (0.4, 0.36, 0.56), "team", 0.035)
    a.box((0, 0.03, 0.17), (0.34, 0.3, 0.05), "dark", 0.012)
    a.box((0, 0.225, -0.12), (0.1, 0.03, 0.4), "yellow", 0.008)
    for x in (-0.09, 0.09):
        for y in (-0.055, 0.115):
            a.cyl((x, y, -0.4), (0, 0, 1), 0.075, 0.05, "yellow", 14, bevel=0.008)
            a.cyl((x, y, -0.428), (0, 0, 1), 0.058, 0.006, "rubber", 14)
            a.cyl((x, y, -0.46), (0, 0, -1), 0.045, 0.09, "red", 10, tip=0.006)
    aim = a.finish(root)
    marker("rocket", "Muzzle", aim, (0, 0.03, -0.55))


def flame():
    """Hai bình nhiên liệu đỏ sau lưng, vòi loe phía trước có mồi lửa."""
    root = start("flame")
    s = Shape("flame", "Body")
    s.box((0, -0.225, 0), (0.42, 0.05, 0.42), "dark", 0.012)
    s.cyl((0, -0.17, 0), (0, 1, 0), 0.16, 0.08, "team", 10, bevel=0.012)
    s.finish(root)

    a = Shape("flame", "Aim", (0, 0.02, 0))
    a.cyl((0, -0.12, 0), (0, 1, 0), 0.065, 0.1, "dark", 10)
    a.box((0, 0.0, -0.02), (0.17, 0.17, 0.3), "team", 0.03)
    for x in (-0.115, 0.115):
        a.cyl((x, 0.09, 0.08), (0, 0, 1), 0.095, 0.3, "red", 14, bevel=0.03)
        a.cyl((x, 0.09, 0.08), (0, 0, 1), 0.099, 0.05, "yellow", 14)
        a.cyl((x, 0.09, 0.245), (0, 0, 1), 0.03, 0.04, "brass", 8)
    a.cyl((0, 0.0, -0.3), (0, 0, 1), 0.05, 0.34, "steel", 10)
    a.cyl((0, 0.0, -0.36), (0, 0, 1), 0.066, 0.05, "brass", 12, bevel=0.008)
    a.cyl((0, 0.0, -0.53), (0, 0, -1), 0.06, 0.16, "dark", 14, tip=0.115)
    a.cyl((0, 0.0, -0.612), (0, 0, 1), 0.085, 0.01, "lamp", 14)
    aim = a.finish(root)
    marker("flame", "Muzzle", aim, (0, 0.0, -0.64))


def tesla():
    """Cột cuộn đồng cao hai ô, quả cầu sáng trên đỉnh, vòng ngoài xoay."""
    root = start("tesla")
    s = Shape("tesla", "Body")
    s.box((0, -0.215, 0), (0.46, 0.07, 0.46), "dark", 0.016)
    s.cyl((0, -0.13, 0), (0, 1, 0), 0.19, 0.1, "team", 8, bevel=0.016)
    s.cyl((0, 0.16, 0), (0, 1, 0), 0.09, 0.52, "dark", 12, tip=0.06)
    for i in range(6):
        s.cyl((0, -0.03 + i * 0.075, 0), (0, 1, 0), 0.155 - i * 0.011, 0.038, "brass", 16, bevel=0.01)
    s.cyl((0, 0.45, 0), (0, 1, 0), 0.12, 0.04, "steel", 14, bevel=0.01)
    s.ball((0, 0.58, 0), 0.135, "glass", 14, 9)
    s.finish(root)

    g = Shape("tesla", "Spin", (0, 0.58, 0))
    for i in range(3):  # ba chấu cong ôm quanh quả cầu
        t = TAU * i / 3
        g.box((math.cos(t) * 0.185, 0, math.sin(t) * 0.185), (0.035, 0.2, 0.035), "yellow", 0.01)
        g.box((math.cos(t) * 0.16, -0.11, math.sin(t) * 0.16), (0.07, 0.03, 0.07), "yellow", 0.008)
    g.finish(root)
    marker("tesla", "Muzzle", root, (0, 0.6, 0))


def punch():
    """Găng đấm lò xo. Mặt gắn là lưng (+Z). Spin là lò xo (kéo dài theo Z), Aim là găng."""
    root = start("punch")
    s = Shape("punch", "Body")
    s.box((0, 0, 0.16), (0.44, 0.44, 0.18), "dark", 0.03)
    s.box((0, 0, 0.02), (0.36, 0.36, 0.14), "team", 0.03)
    s.cyl((0, 0, -0.07), (0, 0, 1), 0.13, 0.06, "yellow", 14, bevel=0.012)
    s.finish(root)

    g = Shape("punch", "Spin", (0, 0, -0.08))
    g.cyl((0, 0, -0.1), (0, 0, 1), 0.032, 0.2, "dark", 8)
    for i in range(5):
        g.cyl((0, 0, -0.02 - i * 0.04), (0.18, 0.1, 1), 0.088, 0.018, "steel", 14)
    g.finish(root)

    a = Shape("punch", "Aim", (0, 0, -0.28))
    a.cyl((0, 0, -0.02), (0, 0, 1), 0.12, 0.09, "lamp", 14, bevel=0.014)   # cổ găng
    a.cyl((0, 0, -0.075), (0, 0, 1), 0.135, 0.03, "yellow", 14, bevel=0.008)
    a.ball((0, 0.01, -0.23), 0.19, "red", 16, 11)
    a.box((0, 0.02, -0.28), (0.34, 0.27, 0.22), "red", 0.09, segments=3)
    a.ball((0.17, 0.05, -0.17), 0.085, "red", 12, 8)                      # ngón cái
    glove = a.finish(root)
    marker("punch", "Muzzle", glove, (0, 0, -0.4))


def mine():
    """Thùng rải mìn, gắn sau đuôi xe. Shell là quả mìn được thả ra."""
    root = start("mine")
    s = Shape("mine", "Body")
    s.box((0, 0.03, -0.1), (0.46, 0.4, 0.28), "team", 0.03)
    s.box((0, 0.24, -0.1), (0.36, 0.03, 0.2), "yellow", 0.008)
    for x in (-0.19, 0.19):
        s.box((x, -0.02, 0.12), (0.05, 0.32, 0.24), "dark", 0.012)
    s.box((0, -0.2, 0.08), (0.44, 0.04, 0.32), "dark", 0.012)
    s.finish(root)

    b = Shape("mine", "Shell", (0, -0.03, 0.12))
    b.cyl((0, 0, 0), (0, 1, 0), 0.17, 0.08, "dark", 14, bevel=0.022)
    b.cyl((0, 0.035, 0), (0, 1, 0), 0.12, 0.04, "red", 14, bevel=0.012)
    b.ball((0, 0.06, 0), 0.045, "lamp", 10, 7)
    for i in range(6):
        t = TAU * i / 6
        b.cyl((math.cos(t) * 0.16, 0.012, math.sin(t) * 0.16), (math.cos(t), 0.35, math.sin(t)),
              0.022, 0.07, "yellow", 6, tip=0.01)
    b.finish(root)


TAU = math.tau


PARTS = {
    "core": core,
    "frame": frame,
    "armor": armor,
    "wedge": wedge,
    "wheel_small": lambda: wheel("wheel_small", 0.42, 0.32, 14, 0.03, "yellow"),
    "wheel_big": lambda: wheel("wheel_big", 0.72, 0.42, 16, 0.055, "orange"),
    "engine": engine,
    "gun": gun,
    "saw": saw,
    "bomb": bomb,
    "cannon": cannon,
    "laser": laser,
    "rocket": rocket,
    "flame": flame,
    "tesla": tesla,
    "punch": punch,
    "mine": mine,
}


def use_inside_paths():
    # Blender tự ghi thư mục nhà và /tmp vào file. Đổi về "//" (cạnh file .blend) để file
    # không dính vào máy đang dùng.
    for scene in bpy.data.scenes:
        scene.render.filepath = "//render/"
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                if space.type == "FILE_BROWSER" and space.params:
                    # Ghi kín trước, nếu không phần đuôi của đường dẫn cũ vẫn nằm lại trong file.
                    space.params.directory = b"//" + b"_" * 500
                    space.params.directory = b"//"


def main():
    if os.path.exists(BLEND) and not FORCE:
        bpy.ops.wm.open_mainfile(filepath=BLEND)
    else:
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj)
        for col in list(bpy.data.collections):
            bpy.data.collections.remove(col)

    for name in REDO:
        old = bpy.data.collections.get(name)
        if old is not None:
            for obj in list(old.objects):
                bpy.data.objects.remove(obj)
            bpy.data.collections.remove(old)

    added = [name for name in PARTS if name not in bpy.data.collections]
    for name in added:
        PARTS[name]()
    if not added:
        print("Không có món nào mới.")
        return

    # Xếp hàng cho dễ nhìn khi mở bằng tay. Lúc xuất, gốc được đưa về (0, 0, 0).
    for i, col in enumerate(bpy.context.scene.collection.children):
        bpy.data.objects[col.name].location = ((i % 5) * 2.0, -(i // 5) * 2.4, 0.0)

    use_inside_paths()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    for col in bpy.context.scene.collection.children:
        tris = sum(len(p.vertices) - 2 for o in col.objects if o.type == "MESH"
                   for p in o.data.polygons)
        print(f"PART {col.name:12s} {tris:5d} tam giác  "
              f"{[o.name.split('.', 1)[-1] for o in col.objects if '.' in o.name]}")
    print("SAVED", BLEND)


main()
