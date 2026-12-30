"""Hearthlight house generator.

Run with Blender 4.x:
    blender -b --python blender/build_house.py

Outputs:
    blender/house.blend          editable model + preview scene
    assets/models/house.glb      game-ready model for Godot
    blender/house_preview.png    Cycles preview render

Blender axes: X = width, Y = depth (front is -Y), Z = up.
Godot maps this to X = width, Y = up, -Z = front.
"""

import math
import os
import random

import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.dirname(SCRIPT_DIR)
OUT_BLEND = os.path.join(SCRIPT_DIR, "house.blend")
OUT_GLB = os.path.join(PROJECT_DIR, "assets", "models", "house.glb")
OUT_PREVIEW = os.path.join(SCRIPT_DIR, "house_preview.png")

# Core dimensions in meters.
W = 4.2          # half width
D = 3.2          # half depth
FIND = 0.45      # top of foundation
H = 4.6          # eave height
R = 7.45         # ridge height
EAVE_X = W + 0.5
ROOF_TOP = R + 0.18
ROOF_EAVE_Z = H - 0.25
FRONT_Y = -D

random.seed(7)

# ---------------------------------------------------------------------------
# Scene reset
# ---------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
model_col = bpy.data.collections.new("HouseModel")
scene.collection.children.link(model_col)
rig_col = bpy.data.collections.new("PreviewRig")
scene.collection.children.link(rig_col)
house_parts = []
door_parts = []
current_parts = None


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------
def srgb_to_linear(color):
    """Convert display (sRGB) colours to linear for Blender and glTF."""
    out = []
    for c in color:
        if c <= 0.04045:
            out.append(c / 12.92)
        else:
            out.append(((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def make_mat(name, color, rough=0.8, metal=0.0, emit=None, emit_strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    linear = srgb_to_linear(color)
    bsdf.inputs["Base Color"].default_value = (*linear, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit is not None:
        bsdf.inputs["Emission Color"].default_value = (*srgb_to_linear(emit), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    m.diffuse_color = (*linear, 1.0)
    return m


# Palette values are written as display (sRGB) colours and converted in make_mat.
M = {
    "WallCream": make_mat("WallCream", (0.91, 0.82, 0.68), 0.92),
    "WallWarm": make_mat("WallWarm", (0.84, 0.73, 0.57), 0.92),
    "Foundation": make_mat("FoundationStone", (0.5, 0.49, 0.47), 0.95),
    "StoneLight": make_mat("StoneLight", (0.68, 0.65, 0.6), 0.92),
    "StoneWarm": make_mat("StoneWarm", (0.6, 0.56, 0.5), 0.92),
    "TimberDark": make_mat("TimberDark", (0.29, 0.18, 0.12), 0.8),
    "PorchTrim": make_mat("PorchTrim", (0.84, 0.76, 0.62), 0.82),
    "PorchWood": make_mat("PorchWood", (0.56, 0.4, 0.26), 0.8),
    "RoofTeal": make_mat("RoofTeal", (0.1, 0.3, 0.35), 0.72),
    "RoofTealLight": make_mat("RoofTealLight", (0.145, 0.385, 0.435), 0.7),
    "RoofTealDark": make_mat("RoofTealDark", (0.055, 0.2, 0.25), 0.75),
    "DoorOchre": make_mat("DoorOchre", (0.8, 0.42, 0.24), 0.62),
    "DoorPanel": make_mat("DoorPanel", (0.68, 0.32, 0.18), 0.66),
    "Brass": make_mat("Brass", (0.93, 0.73, 0.36), 0.3, metal=0.85),
    "WindowGlass": make_mat("WindowGlass", (1.0, 0.82, 0.5), 0.25, emit=(1.0, 0.68, 0.34), emit_strength=2.8),
    "WindowFrame": make_mat("WindowFrame", (0.86, 0.78, 0.63), 0.8),
    "ChimneyBrick": make_mat("ChimneyBrick", (0.52, 0.36, 0.28), 0.92),
    "ChimneyStone": make_mat("ChimneyStone", (0.62, 0.55, 0.46), 0.92),
    "MetalDark": make_mat("MetalDark", (0.12, 0.12, 0.14), 0.45, metal=0.6),
    "LeafGreen": make_mat("LeafGreen", (0.22, 0.46, 0.2), 0.9),
    "LeafLight": make_mat("LeafLight", (0.38, 0.58, 0.28), 0.9),
    "LeafDark": make_mat("LeafDark", (0.16, 0.34, 0.2), 0.9),
    "FlowerRed": make_mat("FlowerRed", (0.9, 0.32, 0.27), 0.7),
    "FlowerYellow": make_mat("FlowerYellow", (1.0, 0.8, 0.32), 0.7),
    "FlowerPink": make_mat("FlowerPink", (0.94, 0.58, 0.68), 0.7),
    "FlowerCream": make_mat("FlowerCream", (0.96, 0.9, 0.8), 0.7),
    "Terracotta": make_mat("Terracotta", (0.72, 0.42, 0.28), 0.88),
    "Soil": make_mat("Soil", (0.27, 0.2, 0.16), 1.0),
    "DoorMat": make_mat("DoorMat", (0.5, 0.32, 0.24), 0.95),
}


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------
def _finish(obj, material, smooth=False, bevel_w=0.0, segments=2):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    model_col.objects.link(obj)
    if material is not None:
        obj.data.materials.append(material)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    if bevel_w > 0.0:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        mod = obj.modifiers.new("Soft edges", "BEVEL")
        mod.width = bevel_w
        mod.segments = segments
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(40)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    (house_parts if current_parts is None else current_parts).append(obj)
    return obj


def box(name, loc, size, material, rot=(0, 0, 0), bevel_w=0.035):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(obj, material, bevel_w=bevel_w)


def cylinder(name, loc, radius, depth, material, rot=(0, 0, 0), vertices=24,
             radius_top=None, smooth=True, bevel_w=0.0):
    if radius_top is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth,
                                            location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=radius_top,
                                        depth=depth, location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    return _finish(obj, material, smooth=smooth, bevel_w=bevel_w)


def sphere(name, loc, radius, material, segments=20, rings=12, scale=(1, 1, 1), smooth=True):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=radius, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(obj, material, smooth=smooth)


def torus(name, loc, major, minor, material, rot=(0, 0, 0), major_segments=32, minor_segments=10):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=major_segments, minor_segments=minor_segments,
                                     location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    return _finish(obj, material, smooth=True)


def prism(name, verts, faces, material):
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    model_col.objects.link(obj)
    obj.data.materials.append(material)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    house_parts.append(obj)
    return obj


def face_axes(facing):
    """Return (outward, u) vectors for a wall facing."""
    if facing == "front":
        return Vector((0, -1, 0)), Vector((1, 0, 0))
    if facing == "back":
        return Vector((0, 1, 0)), Vector((-1, 0, 0))
    if facing == "right":
        return Vector((1, 0, 0)), Vector((0, 1, 0))
    return Vector((-1, 0, 0)), Vector((0, -1, 0))  # left


def wall_center(facing, c_along, z):
    if facing == "front":
        return Vector((c_along, -D, z))
    if facing == "back":
        return Vector((-c_along, D, z))
    if facing == "right":
        return Vector((W, c_along, z))
    return Vector((-W, -c_along, z))


def face_box(name, anchor, facing, along=0.0, dz=0.0, out=0.0, width=1.0, height=1.0,
             thick=0.08, material=None, bevel_w=0.02, rot_z_extra=0.0):
    outward, u = face_axes(facing)
    loc = anchor + u * along + Vector((0, 0, dz)) + outward * out
    angle = math.atan2(u.y, u.x) + rot_z_extra
    return box(name, loc, (width, thick, height), material, rot=(0, 0, angle), bevel_w=bevel_w)


def face_disc(name, anchor, facing, dz=0.0, out=0.0, radius=0.4, depth=0.07,
              material=None, major=None, minor=None):
    """Round window pane or ring. major/minor adds a torus frame."""
    outward, u = face_axes(facing)
    loc = anchor + Vector((0, 0, dz)) + outward * out
    if outward.y != 0:
        rot = (math.pi / 2, 0, 0)
    else:
        rot = (0, math.pi / 2, 0)
    if major is not None:
        return torus(name, loc, major, minor, material, rot=rot)
    return cylinder(name, loc, radius, depth, material, rot=rot, vertices=32, smooth=True)


def add_window(facing, c_along, z, w=1.25, h=1.55, shutters=True, flower_box=True, planter_mat=None):
    anchor = wall_center(facing, c_along, z)
    glass = face_box("WindowGlass", anchor, facing, out=0.025, width=w - 0.13, height=h - 0.13,
                     thick=0.05, material=M["WindowGlass"], bevel_w=0.0)
    glass["glow"] = True
    # Outer trim
    face_box("WindowFrameTop", anchor, facing, out=0.075, dz=h / 2, width=w + 0.16, height=0.14, thick=0.15, material=M["WindowFrame"])
    face_box("WindowFrameBottom", anchor, facing, out=0.075, dz=-h / 2, width=w + 0.16, height=0.14, thick=0.15, material=M["WindowFrame"])
    face_box("WindowFrameL", anchor, facing, along=-w / 2, out=0.075, width=0.14, height=h + 0.16, thick=0.15, material=M["WindowFrame"])
    face_box("WindowFrameR", anchor, facing, along=w / 2, out=0.075, width=0.14, height=h + 0.16, thick=0.15, material=M["WindowFrame"])
    # Mullions
    face_box("WindowMullionV", anchor, facing, out=0.075, width=0.065, height=h - 0.06, thick=0.11, material=M["TimberDark"], bevel_w=0.012)
    face_box("WindowMullionH", anchor, facing, out=0.075, dz=0.08, width=w - 0.08, height=0.065, thick=0.11, material=M["TimberDark"], bevel_w=0.012)
    # Sill
    face_box("WindowSill", anchor, facing, dz=-h / 2 - 0.11, out=0.16, width=w + 0.32, height=0.1, thick=0.3, material=M["PorchTrim"])
    if shutters:
        for side in (-1, 1):
            along = side * (w / 2 + 0.32)
            face_box("Shutter", anchor, facing, along=along, out=0.07, width=0.36, height=h + 0.16, thick=0.075, material=M["RoofTeal"])
            for sz in (-h * 0.3, 0.0, h * 0.3):
                face_box("ShutterSlat", anchor, facing, along=along, dz=sz, out=0.115, width=0.27, height=0.045, thick=0.035, material=M["RoofTealDark"], bevel_w=0.008)
            face_box("ShutterHingeTop", anchor, facing, along=along - side * 0.13, dz=h * 0.28, out=0.13, width=0.08, height=0.045, thick=0.03, material=M["MetalDark"], bevel_w=0.008)
            face_box("ShutterHingeBottom", anchor, facing, along=along - side * 0.13, dz=-h * 0.28, out=0.13, width=0.08, height=0.045, thick=0.03, material=M["MetalDark"], bevel_w=0.008)
    if flower_box:
        outward, u = face_axes(facing)
        fz = -h / 2 - 0.34
        face_box("FlowerBox", anchor, facing, dz=fz, out=0.32, width=w + 0.2, height=0.27, thick=0.3, material=planter_mat or M["Terracotta"])
        face_box("FlowerSoil", anchor, facing, dz=fz + 0.145, out=0.32, width=w + 0.1, height=0.035, thick=0.24, material=M["Soil"], bevel_w=0.005)
        bloom_mats = [M["FlowerRed"], M["FlowerYellow"], M["FlowerPink"], M["FlowerCream"]]
        count = max(3, int(w * 3.0))
        for i in range(count):
            t = (i + 0.5) / count - 0.5
            base = anchor + u * (t * (w - 0.12)) + outward * 0.34 + Vector((0, 0, fz + 0.22))
            r = 0.155 + random.uniform(-0.025, 0.03)
            sphere("FlowerLeaves", base, r, random.choice([M["LeafGreen"], M["LeafLight"], M["LeafDark"]]), segments=12, rings=8)
            if i % 2 == 0 or count < 5:
                sphere("FlowerBloom", base + Vector((random.uniform(-0.07, 0.07), -outward.y * 0.08 + 0, 0.15 + random.uniform(-0.02, 0.04))) + outward * 0.09,
                       0.075, random.choice(bloom_mats), segments=10, rings=6)
            else:
                sphere("FlowerBloom2", base + Vector((-outward.x * 0.11, 0, 0.13)), 0.065, random.choice(bloom_mats), segments=10, rings=6)


def add_round_window(facing, c_along, z, radius=0.48):
    anchor = wall_center(facing, c_along, z)
    glass = face_disc("RoundWindowGlass", anchor, facing, out=0.03, radius=radius, depth=0.05, material=M["WindowGlass"])
    glass["glow"] = True
    face_disc("RoundWindowFrame", anchor, facing, out=0.085, material=M["WindowFrame"], major=radius + 0.06, minor=0.085)
    face_box("RoundWindowMullionV", anchor, facing, out=0.09, width=0.07, height=radius * 2.0, thick=0.1, material=M["TimberDark"], bevel_w=0.012)
    face_box("RoundWindowMullionH", anchor, facing, out=0.09, width=radius * 2.0, height=0.07, thick=0.1, material=M["TimberDark"], bevel_w=0.012)


def add_door():
    global current_parts
    y = FRONT_Y
    door_bottom = 0.52
    rect_h = 1.95
    arch_radius = 0.54
    arch_center_z = door_bottom + rect_h

    # The leaf parts go into their own object (FrontDoor) so Godot can swing
    # them around the hinge. The frame and doormat stay with the house.
    current_parts = door_parts

    # Slab and rounded top
    box("DoorSlab", (0, y - 0.055, door_bottom + rect_h / 2), (1.08, 0.13, rect_h), M["DoorOchre"], bevel_w=0.045)
    cylinder("DoorArch", (0, y - 0.055, arch_center_z), arch_radius, 0.13, M["DoorOchre"],
             rot=(math.pi / 2, 0, 0), vertices=36, smooth=True, bevel_w=0.02)

    # Frame posts and arched top trim
    box("DoorFrameL", (-0.63, y - 0.08, door_bottom + 1.08), (0.15, 0.2, 2.16), M["PorchTrim"], bevel_w=0.03)
    box("DoorFrameR", (0.63, y - 0.08, door_bottom + 1.08), (0.15, 0.2, 2.16), M["PorchTrim"], bevel_w=0.03)
    box("DoorFrameTop", (0, y - 0.09, 3.0), (1.5, 0.22, 0.16), M["PorchTrim"], bevel_w=0.035)
    # Keystone
    box("DoorKeystone", (0, y - 0.13, 3.02), (0.22, 0.26, 0.28), M["WindowFrame"], bevel_w=0.04)

    current_parts = door_parts

    # Lower raised panel
    face_box("DoorLowerPanel", Vector((0, y, 0)), "front", dz=1.15, out=0.035, width=0.72, height=0.62, thick=0.045, material=M["DoorPanel"], bevel_w=0.03)
    face_box("DoorLowerPanelInset", Vector((0, y, 0)), "front", dz=1.15, out=0.065, width=0.52, height=0.42, thick=0.025, material=M["DoorOchre"], bevel_w=0.025)
    # Glowing window near the top of the door
    glass = face_box("DoorWindow", Vector((0, y, 0)), "front", dz=2.09, out=0.045, width=0.54, height=0.44, thick=0.05, material=M["WindowGlass"], bevel_w=0.0)
    glass["glow"] = True
    face_box("DoorWindowFrameTop", Vector((0, y, 0)), "front", dz=2.33, out=0.07, width=0.68, height=0.075, thick=0.09, material=M["DoorPanel"])
    face_box("DoorWindowFrameBottom", Vector((0, y, 0)), "front", dz=1.85, out=0.07, width=0.68, height=0.075, thick=0.09, material=M["DoorPanel"])
    face_box("DoorWindowFrameV", Vector((0, y, 0)), "front", dz=2.09, out=0.075, width=0.055, height=0.46, thick=0.09, material=M["DoorPanel"], bevel_w=0.012)

    # Brass knob, plate, kick plate and hinges
    sphere("DoorKnob", (0.36, y - 0.17, 1.58), 0.07, M["Brass"], segments=16, rings=10)
    cylinder("DoorKnobPlate", (0.36, y - 0.125, 1.58), 0.095, 0.025, M["Brass"], rot=(math.pi / 2, 0, 0), vertices=20)
    box("DoorKickPlate", (0, y - 0.13, 0.68), (1.0, 0.035, 0.16), M["Brass"], bevel_w=0.015)
    for hz in (0.95, 2.15):
        box("DoorHinge", (-0.51, y - 0.135, hz), (0.07, 0.035, 0.2), M["Brass"], bevel_w=0.015)

    # Wreath with berries and bow
    torus("Wreath", (0, y - 0.165, 1.63), 0.2, 0.065, M["LeafGreen"], rot=(math.pi / 2, 0, 0), major_segments=24, minor_segments=8)
    for i in range(6):
        a = i * math.tau / 6 + 0.3
        sphere("WreathBerry", (0.2 * math.cos(a), y - 0.23, 1.63 + 0.2 * math.sin(a)), 0.038, M["FlowerRed"], segments=10, rings=6)
    sphere("WreathBowL", (-0.075, y - 0.22, 1.88), 0.07, M["DoorPanel"], segments=12, rings=8, scale=(1.0, 0.45, 0.75))
    sphere("WreathBowR", (0.075, y - 0.22, 1.88), 0.07, M["DoorPanel"], segments=12, rings=8, scale=(1.0, 0.45, 0.75))
    sphere("WreathBowKnot", (0, y - 0.235, 1.88), 0.045, M["DoorPanel"], segments=10, rings=6)

    current_parts = None

    # Doormat
    box("Doormat", (0, y - 0.58, 0.532), (1.05, 0.5, 0.025), M["DoorMat"], bevel_w=0.03)
    for my in (-0.69, -0.58, -0.47):
        box("DoormatStripe", (0, y + my, 0.548), (0.9, 0.035, 0.012), M["DoorOchre"], bevel_w=0.0)


def add_post(x, y, top_z):
    bottom = 0.52
    height = top_z - bottom
    box("PorchPost", (x, y, bottom + height / 2), (0.17, 0.17, height), M["PorchTrim"], bevel_w=0.03)
    box("PorchPostBase", (x, y, bottom + 0.11), (0.27, 0.27, 0.22), M["PorchWood"], bevel_w=0.035)
    box("PorchPostCap", (x, y, top_z - 0.08), (0.28, 0.28, 0.16), M["PorchWood"], bevel_w=0.035)
    box("PorchPostBraceX", (x - (0.22 if x > 0 else -0.22), y, top_z - 0.32), (0.48, 0.09, 0.11), M["PorchWood"],
        rot=(0, 0.68 if x > 0 else -0.68, 0), bevel_w=0.02)
    box("PorchPostBraceZ", (x, y - (0.22 if y < -4 else -0.22), top_z - 0.3), (0.09, 0.48, 0.11), M["PorchWood"],
        rot=(-0.68 if y < -4 else 0.68, 0, 0), bevel_w=0.02)


def add_hanging_lantern(x, y, roof_z):
    top_z = roof_z
    chain_len = 0.26
    cylinder("LanternChain", (x, y, top_z - chain_len / 2), 0.018, chain_len, M["MetalDark"], vertices=8)
    cap_z = top_z - chain_len
    cylinder("LanternCap", (x, y, cap_z), 0.16, 0.09, M["MetalDark"], vertices=6, radius_top=0.05, smooth=False)
    cylinder("LanternGlass", (x, y, cap_z - 0.19), 0.105, 0.27, M["WindowGlass"], vertices=8, smooth=False)
    for dz in (cap_z - 0.055, cap_z - 0.33):
        cylinder("LanternRing", (x, y, dz), 0.14, 0.035, M["MetalDark"], vertices=12)
    box("LanternBar1", (x, y, cap_z - 0.19), (0.03, 0.255, 0.29), M["MetalDark"], bevel_w=0.0)
    box("LanternBar2", (x, y, cap_z - 0.19), (0.255, 0.03, 0.29), M["MetalDark"], bevel_w=0.0)
    cone_z = cap_z - 0.38
    cylinder("LanternBottom", (x, y, cone_z), 0.065, 0.1, M["MetalDark"], vertices=8, radius_top=0.13, smooth=False)


def add_smoke_stack_in_model():
    # Two small chimney pots only; the drifting smoke lives in Godot.
    for dx in (-0.2, 0.2):
        cylinder("ChimneyPot", (2.35 + dx, 0.95, 8.72), 0.17, 0.5, M["Terracotta"], vertices=16, radius_top=0.135)
        cylinder("ChimneyPotRim", (2.35 + dx, 0.95, 8.98), 0.18, 0.08, M["Terracotta"], vertices=16)


# ---------------------------------------------------------------------------
# House body
# ---------------------------------------------------------------------------
# Foundation
box("Foundation", (0, 0, 0.25), (2 * W + 0.62, 2 * D + 0.62, 0.5), M["Foundation"], bevel_w=0.07)

# Gabled wall block (pentagonal prism)
wall_block = prism(
    "WallBlock",
    [(-W, -D, FIND), (W, -D, FIND), (W, -D, H), (0, -D, R), (-W, -D, H),
     (-W, D, FIND), (W, D, FIND), (W, D, H), (0, D, R), (-W, D, H)],
    [(0, 4, 3, 2, 1), (5, 6, 7, 8, 9), (0, 1, 6, 5), (1, 2, 7, 6), (2, 3, 8, 7), (3, 4, 9, 8), (4, 0, 5, 9)],
    M["WallCream"],
)


def _apply_boolean(cutter):
    mod = wall_block.modifiers.new("Opening", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cutter
    bpy.ops.object.select_all(action="DESELECT")
    wall_block.select_set(True)
    bpy.context.view_layer.objects.active = wall_block
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


def cut_wall_opening(loc, size):
    """Boolean-cut a rectangular opening through one wall of the shell."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    cutter = bpy.context.object
    cutter.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    _apply_boolean(cutter)


# Hollow the wall block first, so the house has a real room inside with walls
# about 0.16 m thick instead of a solid cream block.
T_IN = 0.16
xi, yi = W - T_IN, D - T_IN
inner_mesh = bpy.data.meshes.new("InnerVolumeMesh")
inner_mesh.from_pydata(
    [(-xi, -yi, FIND), (xi, -yi, FIND), (xi, -yi, H), (0, -yi, R), (-xi, -yi, H),
     (-xi, yi, FIND), (xi, yi, FIND), (xi, yi, H), (0, yi, R), (-xi, yi, H)],
    [],
    [(0, 4, 3, 2, 1), (5, 6, 7, 8, 9), (0, 1, 6, 5), (1, 2, 7, 6), (2, 3, 8, 7), (3, 4, 9, 8), (4, 0, 5, 9)],
)
inner_mesh.update()
inner_cutter = bpy.data.objects.new("InnerVolume", inner_mesh)
scene.collection.objects.link(inner_cutter)
bpy.context.view_layer.objects.active = inner_cutter
inner_cutter.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.normals_make_consistent(inside=False)
bpy.ops.object.mode_set(mode="OBJECT")
_apply_boolean(inner_cutter)

# Real openings so the player can walk in and windows show the garden.
# Front doorway (the hinged leaf is added in add_door).
cut_wall_opening((0, -D, 1.735), (1.10, 0.6, 2.60))
# Front and back rectangular windows.
for sx in (-1, 1):
    cut_wall_opening((sx * 2.55, -D, 2.55), (1.12, 0.6, 1.42))
    cut_wall_opening((sx * 2.55, D, 2.55), (1.12, 0.6, 1.42))
# Side windows.
for sx in (-1, 1):
    for sy in (-1, 1):
        cut_wall_opening((sx * W, sy * 1.55, 2.6), (0.6, 0.92, 1.37))

# Foundation stones along the visible faces
for i in range(13):
    x = -4.15 + i * 0.69
    if -2.6 < x < 2.6:
        continue
    box("FoundationBlockFront", (x, -D - 0.345, 0.24 + random.uniform(-0.02, 0.02)),
        (0.55, 0.09, 0.3), random.choice([M["StoneLight"], M["StoneWarm"]]), bevel_w=0.045)
for side in (-1, 1):
    for j in range(10):
        y = -2.9 + j * 0.64
        box("FoundationBlockSide", (side * (W + 0.345), y, 0.24 + random.uniform(-0.02, 0.02)),
            (0.09, 0.5, 0.3), random.choice([M["StoneLight"], M["StoneWarm"]]), bevel_w=0.045)

# Corner posts on front and back
for facing in ("front", "back"):
    for side in (-1, 1):
        face_box("CornerPost", wall_center(facing, 0, 0), facing, along=side * (W - 0.1), dz=(FIND + H) / 2,
                 out=0.065, width=0.24, height=H - FIND, thick=0.13, material=M["TimberDark"], bevel_w=0.025)
    face_box("BaseBeam", wall_center(facing, 0, 0), facing, dz=FIND + 0.11, out=0.06,
             width=2 * W, height=0.2, thick=0.12, material=M["TimberDark"], bevel_w=0.02)
    face_box("TopPlate", wall_center(facing, 0, 0), facing, dz=H - 0.1, out=0.06,
             width=2 * W, height=0.2, thick=0.12, material=M["TimberDark"], bevel_w=0.02)
    # Gable diagonal braces inside the triangle
    ang = math.atan2(R - H, W)
    brace_len = math.sqrt(W * W + (R - H) * (R - H)) - 0.75
    for side in (-1, 1):
        cx = side * (W - 0.1) - side * (brace_len / 2) * math.cos(ang) * 0.92
        cz = H + (brace_len / 2) * math.sin(ang) * 0.92
        yb = (-D - 0.065) if facing == "front" else (D + 0.065)
        box("GableBrace", (cx, yb, cz), (brace_len, 0.12, 0.17), M["TimberDark"],
            rot=(0, side * ang, 0), bevel_w=0.025)
    face_box("GableCollar", wall_center(facing, 0, 0), facing, dz=H + 0.42, out=0.06,
             width=3.5, height=0.17, thick=0.12, material=M["TimberDark"], bevel_w=0.02)
    face_box("GableKingPost", wall_center(facing, 0, 0), facing, dz=(R + 0.05 + 6.02) / 2,
             out=0.06, width=0.17, height=max(0.3, R - 0.18 - 6.02), thick=0.12, material=M["TimberDark"], bevel_w=0.02)

# Side wall beams
for side in (-1, 1):
    x = side * (W + 0.06)
    for z in (FIND + 0.11, H - 0.1):
        box("SideBaseBeam", (x, 0, z), (0.12, 2 * D, 0.2), M["TimberDark"], bevel_w=0.02)
    for y in (-D + 0.1, 0.0, D - 0.1):
        box("SidePost", (x, y, (FIND + H) / 2), (0.13, 0.21, H - FIND), M["TimberDark"], bevel_w=0.025)

# ---------------------------------------------------------------------------
# Roof
# ---------------------------------------------------------------------------
dx = EAVE_X - 0.0
dz = ROOF_EAVE_Z - ROOF_TOP
slope_len = math.sqrt(dx * dx + dz * dz)
roof_ang = math.atan2(-dz, dx)  # positive for the right-hand plane
roof_mid_z = (ROOF_TOP + ROOF_EAVE_Z) / 2.0
roof_depth = 2 * D + 0.8

for side in (1, -1):
    ry = side * roof_ang
    normal = Vector((side * math.sin(roof_ang), 0, math.cos(roof_ang)))
    down = Vector((side * math.cos(roof_ang), 0, -math.sin(roof_ang)))
    mid = Vector((side * dx / 2, 0, roof_mid_z))
    box("RoofSlab", mid, (slope_len + 0.1, roof_depth, 0.22), M["RoofTeal"], rot=(0, ry, 0), bevel_w=0.035)
    # Raised shingle courses
    rows = 8
    for i in range(rows):
        t = -slope_len / 2 + 0.4 + i * ((slope_len - 0.75) / (rows - 1))
        p = mid + down * t + normal * 0.125
        box("RoofShingleCourse", p, (0.33, roof_depth + 0.04, 0.055),
            M["RoofTealLight"] if i % 2 == 0 else M["RoofTeal"], rot=(0, ry, 0), bevel_w=0.02)
    # Fascia at the eave
    eave = mid + down * (slope_len / 2 - 0.02) + normal * -0.04
    box("EaveFascia", eave, (0.14, roof_depth + 0.04, 0.26), M["PorchTrim"], rot=(0, ry, 0), bevel_w=0.035)
    # Barge boards on front and back gables
    for by in (-D - 0.37, D + 0.37):
        box("BargeBoard", (mid.x, by, roof_mid_z - 0.02), (slope_len + 0.02, 0.13, 0.28), M["RoofTealDark"],
            rot=(0, ry, 0), bevel_w=0.03)

cylinder("RoofRidgeCap", (0, 0, ROOF_TOP + 0.115), 0.17, roof_depth + 0.06, M["RoofTealDark"],
         rot=(math.pi / 2, 0, 0), vertices=16, smooth=True)
for by in (-roof_depth / 2 - 0.03, roof_depth / 2 + 0.03):
    sphere("RidgeEndCap", (0, by, ROOF_TOP + 0.115), 0.18, M["Brass"], segments=14, rings=8, scale=(1, 0.6, 1))

# ---------------------------------------------------------------------------
# Chimney
# ---------------------------------------------------------------------------
box("ChimneyShaft", (2.35, 0.95, 7.06), (0.9, 1.0, 2.35), M["ChimneyBrick"], bevel_w=0.04)
for cz, cm in ((6.45, M["ChimneyStone"]), (7.15, M["ChimneyBrick"]), (7.75, M["ChimneyStone"])):
    box("ChimneyBand", (2.35, 0.95, cz), (0.99, 1.09, 0.11), cm, bevel_w=0.03)
box("ChimneyCapBase", (2.35, 0.95, 8.3), (1.1, 1.2, 0.16), M["ChimneyStone"], bevel_w=0.045)
box("ChimneyCapTop", (2.35, 0.95, 8.41), (1.2, 1.3, 0.09), M["StoneLight"], bevel_w=0.04)
add_smoke_stack_in_model()

# ---------------------------------------------------------------------------
# Windows and doors
# ---------------------------------------------------------------------------
add_window("front", -2.55, 2.55, w=1.25, h=1.55, shutters=True, flower_box=True)
add_window("front", 2.55, 2.55, w=1.25, h=1.55, shutters=True, flower_box=True)
add_round_window("front", 0, 5.68, radius=0.46)
add_door()

add_window("back", -2.55, 2.55, w=1.25, h=1.55, shutters=True, flower_box=False)
add_window("back", 2.55, 2.55, w=1.25, h=1.55, shutters=True, flower_box=False)
add_round_window("back", 0, 5.68, radius=0.46)
# Back door (simple, matches the front colour)
box("BackDoor", (0, D + 0.06, 1.5), (1.05, 0.12, 2.1), M["DoorOchre"], bevel_w=0.04)
box("BackDoorFrameL", (-0.62, D + 0.08, 1.55), (0.15, 0.2, 2.25), M["PorchTrim"], bevel_w=0.03)
box("BackDoorFrameR", (0.62, D + 0.08, 1.55), (0.15, 0.2, 2.25), M["PorchTrim"], bevel_w=0.03)
box("BackDoorFrameTop", (0, D + 0.08, 2.65), (1.4, 0.2, 0.16), M["PorchTrim"], bevel_w=0.03)
box("BackDoorStep", (0, D + 0.45, 0.12), (1.6, 0.7, 0.24), M["ChimneyStone"], bevel_w=0.05)
sphere("BackDoorKnob", (0.36, D + 0.15, 1.55), 0.065, M["Brass"], segments=14, rings=8)

for side_facing, side_sign in (("right", 1), ("left", -1)):
    for cy in (-1.55, 1.55):
        add_window(side_facing, -cy * side_sign, 2.6, w=1.05, h=1.5, shutters=True, flower_box=False)

# ---------------------------------------------------------------------------
# Porch
# ---------------------------------------------------------------------------
porch_front_y = -D - 1.9
box("PorchDeck", (0, -D - 0.93, 0.43), (5.1, 1.95, 0.2), M["PorchWood"], bevel_w=0.045)
for i in range(7):
    ty = -D - 0.14 - i * 0.27
    box("PorchGap", (0, ty, 0.534), (5.0, 0.022, 0.014), M["TimberDark"], bevel_w=0.0)
box("PorchFrontBeam", (0, -D - 1.93, 0.42), (5.16, 0.12, 0.2), M["PorchTrim"], bevel_w=0.035)

# Steps (top surfaces at 0.39, 0.26, 0.13)
step_w = 2.05
for i, top in enumerate((0.395, 0.265, 0.135)):
    box("PorchStep", (0, porch_front_y - 0.19 - i * 0.36, top - 0.1), (step_w, 0.42, 0.2), M["PorchWood"], bevel_w=0.035)
    box("PorchStepNosing", (0, porch_front_y - 0.005 - i * 0.36, top - 0.015), (step_w + 0.06, 0.07, 0.055), M["PorchTrim"], bevel_w=0.025)
for sx in (-1, 1):
    box("PorchStepSide", (sx * (step_w / 2 + 0.04), porch_front_y - 0.56, 0.23), (0.12, 1.14, 0.46), M["ChimneyStone"], bevel_w=0.035)

# Awning roof: slopes down toward the front
aw_ang = math.atan2(0.52, 2.3)
aw_len = math.sqrt(2.3 * 2.3 + 0.52 * 0.52)
aw_rot = -aw_ang
aw_center = Vector((0, -D - 1.02, 3.25))
aw_normal = Vector((0, -math.sin(aw_ang), math.cos(aw_ang)))
aw_down = Vector((0, -math.cos(aw_ang), -math.sin(aw_ang)))
box("PorchAwning", aw_center, (5.45, aw_len, 0.18), M["RoofTeal"], rot=(aw_rot, 0, 0), bevel_w=0.035)
# A clean slab reads better over the porch than separate shingle courses.
for sx in (-1.0, 1.0):
    box("PorchAwningBatton", aw_center + Vector((sx * 1.75, 0, 0.11)), (0.1, aw_len - 0.18, 0.05), M["RoofTealLight"],
        rot=(aw_rot, 0, 0), bevel_w=0.02)
box("PorchAwningFasciaFront", aw_center + aw_down * (aw_len / 2 - 0.01) + aw_normal * 0.01,
    (5.5, 0.13, 0.25), M["PorchTrim"], rot=(aw_rot, 0, 0), bevel_w=0.035)
box("PorchAwningFlashing", (0, -D - 0.035, 3.55), (5.42, 0.14, 0.16), M["PorchTrim"], bevel_w=0.035)
# Small gable-ish brackets under the awning ends
for sx in (-1, 1):
    box("PorchAwningSide", (sx * 2.67, aw_center.y, aw_center.z - 0.12), (0.12, aw_len, 0.17), M["PorchTrim"],
        rot=(aw_rot, 0, 0), bevel_w=0.03)

# Four porch posts
post_top_back = aw_center.z - 0.02
post_top_front = aw_center.z - 0.02 + (aw_down.z * (aw_len / 2 - 0.06))
for sx in (-2.33, 2.33):
    add_post(sx, -D - 0.16, post_top_back - 0.04)
    add_post(sx, -D - 1.78, post_top_front - 0.05)

# Hanging lanterns under the awning
for lx in (-1.95, 1.95):
    ly = -D - 1.38
    roof_z = aw_center.z + aw_down.z * ((ly - aw_center.y) / aw_down.y) - 0.09
    add_hanging_lantern(lx, ly, roof_z)

# ---------------------------------------------------------------------------
# Plants around the house
# ---------------------------------------------------------------------------
def bush(cx, cy, cz, scale=1.0, blooms=True):
    parts = [(-0.36, 0.0, 0.36, M["LeafDark"]), (0.28, 0.02, 0.4, M["LeafGreen"]),
             (0.0, 0.1, 0.52, M["LeafGreen"]), (-0.08, -0.16, 0.42, M["LeafLight"])]
    for dx_, dy_, r, mat_ in parts:
        sphere("Bush", (cx + dx_ * scale, cy + dy_ * scale, cz + r * scale * 0.46), r * scale, mat_,
               segments=16, rings=10, scale=(1.08, 1.0, 0.86))
    if blooms:
        for i in range(5):
            a = i * 1.31 + cx
            sphere("BushBloom", (cx + math.cos(a) * 0.4 * scale, cy - 0.2 * scale + math.sin(a) * 0.16 * scale,
                                 cz + (0.46 + 0.26 * (i % 2)) * scale), 0.075 * scale,
                   [M["FlowerPink"], M["FlowerCream"], M["FlowerYellow"]][i % 3], segments=10, rings=6)


bush(-3.72, -D - 0.42, 0.0, 0.92)
bush(3.72, -D - 0.42, 0.0, 0.92)
bush(-3.45, D + 0.4, 0.0, 0.85, blooms=False)
bush(3.45, D + 0.4, 0.0, 0.85, blooms=False)
bush(-W - 0.45, 0.2, 0.0, 0.8, blooms=False)
bush(W + 0.45, 0.2, 0.0, 0.8, blooms=False)

# A small flower bed either side of the steps
for sx in (-1, 1):
    bx = sx * 2.9
    box("FlowerBedBorder", (bx, -D - 2.3, 0.09), (2.3, 0.7, 0.18), M["ChimneyStone"], bevel_w=0.05)
    box("FlowerBedSoil", (bx, -D - 2.3, 0.185), (2.15, 0.56, 0.06), M["Soil"], bevel_w=0.02)
    for i in range(5):
        fx = bx + (i - 2) * 0.4
        fy = -D - 2.3 + random.uniform(-0.1, 0.1)
        sphere("BedLeaves", (fx, fy, 0.33), 0.17, [M["LeafGreen"], M["LeafLight"]][i % 2], segments=12, rings=8)
        sphere("BedFlower", (fx + random.uniform(-0.04, 0.04), fy - 0.05, 0.5), 0.085,
               [M["FlowerYellow"], M["FlowerRed"], M["FlowerPink"], M["FlowerCream"]][i % 4], segments=10, rings=6)


# ---------------------------------------------------------------------------
# Join everything into one game mesh
# ---------------------------------------------------------------------------
bpy.ops.object.select_all(action="DESELECT")
for obj in house_parts:
    obj.select_set(True)
bpy.context.view_layer.objects.active = house_parts[0]
bpy.ops.object.join()
house = bpy.context.object
house.name = "StorybookHouse"
house.data.name = "StorybookHouseMesh"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# Normals for smooth-shaded parts are stored per mesh already. Recalculate outside.
bpy.ops.object.select_all(action="DESELECT")
house.select_set(True)
bpy.context.view_layer.objects.active = house
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.normals_make_consistent(inside=False)
bpy.ops.object.mode_set(mode="OBJECT")

# Join the front door leaf into its own object. Its origin sits on the left
# hinge so Godot can swing it open inward with one rotation.
bpy.ops.object.select_all(action="DESELECT")
for obj in door_parts:
    obj.select_set(True)
bpy.context.view_layer.objects.active = door_parts[0]
bpy.ops.object.join()
front_door = bpy.context.object
front_door.name = "FrontDoor"
front_door.data.name = "FrontDoorMesh"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.select_all(action="DESELECT")
front_door.select_set(True)
bpy.context.view_layer.objects.active = front_door
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.normals_make_consistent(inside=False)
bpy.ops.object.mode_set(mode="OBJECT")
door_hinge = Vector((-0.54, -D, 0.0))
front_door.data.transform(Matrix.Translation(-door_hinge))
front_door.location = door_hinge
print("FRONT_DOOR_PARTS=%d" % len(door_parts))

# Export the game asset first (the house and the door leaf are selected).
bpy.ops.object.select_all(action="DESELECT")
house.select_set(True)
front_door.select_set(True)
bpy.context.view_layer.objects.active = house
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format="GLB",
    use_selection=True,
    export_apply=True,
    export_yup=True,
    export_materials="EXPORT",
    export_cameras=False,
    export_lights=False,
    export_extras=False,
)

# ---------------------------------------------------------------------------
# Preview scene (not part of the GLB): ground, lights, camera, sky
# ---------------------------------------------------------------------------
rig_ground_mat = make_mat("PreviewGrass", (0.16, 0.3, 0.13), 0.95)
bpy.ops.mesh.primitive_plane_add(size=90, location=(0, 0, 0))
ground = bpy.context.object
ground.name = "PreviewGround"
for c in list(ground.users_collection):
    c.objects.unlink(ground)
rig_col.objects.link(ground)
ground.data.materials.append(rig_ground_mat)

# A simple stepping-stone path in the preview render.
for i in range(7):
    py = -D - 2.9 - i * 0.95
    px = 0.28 * math.sin(i * 0.9)
    pmat = make_mat("PreviewPath", (0.48, 0.42, 0.34), 0.95) if i == 0 else bpy.data.materials.get("PreviewPath")
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.5, depth=0.035, location=(px, py, 0.02))
    disc = bpy.context.object
    disc.scale = (1.0, 0.72, 1.0)
    for c in list(disc.users_collection):
        c.objects.unlink(disc)
    rig_col.objects.link(disc)
    disc.data.materials.append(pmat)

# Backdrop greenery
for i, (tx, ty, ts) in enumerate([(-8, -4, 2.8), (8.5, -1, 3.1), (-9, 4, 2.5), (7, 5.5, 2.4)]):
    bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=ts * 0.45, radius2=0.05, depth=ts * 1.7, location=(tx, ty, ts * 0.85 + 0.6))
    tree = bpy.context.object
    for c in list(tree.users_collection):
        c.objects.unlink(tree)
    rig_col.objects.link(tree)
    tree.data.materials.append(make_mat("PreviewPine%d" % i, (0.06, 0.2, 0.1), 0.95))
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=ts * 0.11, depth=ts * 0.75, location=(tx, ty, ts * 0.3))
    trunk = bpy.context.object
    for c in list(trunk.users_collection):
        c.objects.unlink(trunk)
    rig_col.objects.link(trunk)
    trunk.data.materials.append(make_mat("PreviewTrunk%d" % i, (0.2, 0.12, 0.07), 0.95))

# Sun
sun_data = bpy.data.lights.new("PreviewSun", type="SUN")
sun_data.energy = 4.2
sun_data.angle = math.radians(7)
sun_data.color = (1.0, 0.79, 0.58)
sun = bpy.data.objects.new("PreviewSun", sun_data)
rig_col.objects.link(sun)
sun.rotation_euler = (math.radians(55), math.radians(6), math.radians(-38))

# Warm practical light on the porch for the preview
porch_light_data = bpy.data.lights.new("PreviewPorchLight", type="POINT")
porch_light_data.energy = 170
porch_light_data.color = (1.0, 0.62, 0.3)
porch_light_data.shadow_soft_size = 0.5
porch_light = bpy.data.objects.new("PreviewPorchLight", porch_light_data)
rig_col.objects.link(porch_light)
porch_light.location = (0, -D - 1.5, 2.7)

# World
world = bpy.data.worlds.new("PreviewWorld")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.22, 0.33, 0.55, 1.0)
bg.inputs["Strength"].default_value = 0.55

# Camera
cam_data = bpy.data.cameras.new("PreviewCamera")
cam_data.lens = 48
cam = bpy.data.objects.new("PreviewCamera", cam_data)
rig_col.objects.link(cam)
cam.location = Vector((11.5, -18.0, 8.2))
target = Vector((0, -0.9, 3.5))
direction = target - cam.location
cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
scene.camera = cam

# Render settings
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 24
scene.cycles.use_denoising = True
scene.render.resolution_x = 1100
scene.render.resolution_y = 830
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = OUT_PREVIEW
scene.view_settings.look = "AgX - Medium High Contrast"

# Save the editable scene, then try the preview render.
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
print("HOUSE_GLB=%s" % OUT_GLB)
print("HOUSE_BLEND=%s" % OUT_BLEND)
print("HOUSE_TRIS=%d" % sum(len(p.vertices) - 2 for p in house.data.polygons))
if os.environ.get("HOUSE_SKIP_PREVIEW") == "1":
    print("PREVIEW_SKIPPED")
else:
    try:
        bpy.ops.render.render(write_still=True)
        print("HOUSE_PREVIEW=%s" % OUT_PREVIEW)
    except Exception as exc:  # A preview failure should not block the asset export.
        print("PREVIEW_RENDER_FAILED=%s" % exc)
