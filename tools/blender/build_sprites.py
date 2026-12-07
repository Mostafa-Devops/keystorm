"""Builds Keystorm's ships in Blender from code and renders them as game sprites.

Run with Blender 5.3+ from the project folder:

    blender -b --factory-startup -P tools/blender/build_sprites.py -- [asset names...]

For each asset it writes, into art-src/renders/:
  <name>.png       the hull: lit armour plates, neon trim and outlines (transparent)
  <name>_glow.png  only the glowing parts, for the in-game bloom
and saves art-src/ships.blend so the models can be opened and edited by hand.

Style: deep navy armour plates with bevelled edges, saturated neon trim,
glowing cockpit/cores and engine flames, dark outline (Freestyle).
Ships point up (+Y); enemies point down, toward the player.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RENDERS = os.path.join(ROOT, "art-src", "renders")
BLEND = os.path.join(ROOT, "art-src", "ships.blend")
RES = 512


def srgb(r, g, b):
    """sRGB 0..1 -> linear, so colours match the game's palette."""
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)


CYAN = srgb(0.25, 0.9, 1.0)
MAGENTA = srgb(1.0, 0.25, 0.8)
VIOLET = srgb(0.62, 0.48, 1.0)
ORANGE = srgb(1.0, 0.55, 0.2)
YELLOW = srgb(1.0, 0.86, 0.25)


# --- materials -----------------------------------------------------------------

_materials = {}


def _principled(mat):
    if mat.node_tree is None:
        mat.use_nodes = True
    for node in mat.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            return node
    raise RuntimeError("no Principled BSDF in " + mat.name)


def armour(name, color, metallic=0.6, roughness=0.35):
    if name not in _materials:
        mat = bpy.data.materials.new(name)
        p = _principled(mat)
        p.inputs["Base Color"].default_value = color
        p.inputs["Metallic"].default_value = metallic
        p.inputs["Roughness"].default_value = roughness
        _materials[name] = mat
    return _materials[name]


def neon(color, strength=1.6, key=""):
    """Emissive material. Kept just above 1.0 so the colour stays saturated, not white."""
    name = "neon %s %s %s" % (key, ",".join("%.2f" % c for c in color[:3]), strength)
    if name not in _materials:
        mat = bpy.data.materials.new(name)
        p = _principled(mat)
        p.inputs["Base Color"].default_value = (0.0, 0.0, 0.0, 1.0)
        p.inputs["Emission Color"].default_value = color
        p.inputs["Emission Strength"].default_value = strength
        _materials[name] = mat
    return _materials[name]


def hull():
    return armour("hull", srgb(0.13, 0.19, 0.38))


def plate():
    return armour("plate", srgb(0.2, 0.3, 0.56), metallic=0.65, roughness=0.3)


def steel():
    return armour("steel", srgb(0.52, 0.58, 0.72), metallic=0.75, roughness=0.28)


def vent():
    return armour("vent", srgb(0.02, 0.03, 0.07), metallic=0.3, roughness=0.6)


# --- geometry helpers ------------------------------------------------------------

def sym(half):
    """Full outline from its right half (top centre -> down the right -> bottom centre)."""
    return list(half) + [(-x, y) for x, y in reversed(half[1:-1])]


def strip(points, width):
    """Outline of a polyline with the given width (for neon trim lines)."""
    pts = [Vector(p) for p in points]
    left, right = [], []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        n = Vector((-d.y, d.x)) * (width * 0.5)
        left.append(tuple(p + n))
        right.append(tuple(p - n))
    return left + right[::-1]


def _link(name, bm, mat, coll, mirror=False, bevel=0.0, glow=False, glow_only=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    obj = bpy.data.objects.new(name, me)
    coll.objects.link(obj)
    if mirror:
        obj.modifiers.new("mirror", "MIRROR")
    if bevel:
        b = obj.modifiers.new("bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
        b.limit_method = "ANGLE"
    obj["glow"] = glow or glow_only
    obj["glow_only"] = glow_only
    return obj


def prism(coll, name, outline, z, height, mat, mirror=False, bevel=0.014, **kw):
    """Extrudes a flat outline (x, y) upwards from z: one armour plate."""
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new((x, y, z)) for x, y in outline])
    ret = bmesh.ops.extrude_face_region(bm, geom=[face])
    bmesh.ops.translate(bm, verts=[e for e in ret["geom"] if isinstance(e, bmesh.types.BMVert)], vec=(0, 0, height))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _link(name, bm, mat, coll, mirror, bevel, **kw)


def line(coll, name, points, z, mat, width=0.032, mirror=False):
    """A glowing trim line lying on a surface at height z."""
    return prism(coll, name, strip(points, width), z, 0.012, mat, mirror=mirror, bevel=0.0, glow=True)


def tube(coll, name, pos, length, r1, r2, mat, axis="-Y", segments=24, mirror=False, **kw):
    """A cylinder/cone along Y (engines, nozzles, flames). r1 is the end nearer the ship."""
    bm = bmesh.new()
    turn = Matrix.Rotation(math.radians(90 if axis == "-Y" else -90), 4, "X")
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=r1, radius2=r2, depth=length,
                          matrix=Matrix.Translation(pos) @ turn)
    return _link(name, bm, mat, coll, mirror, 0.0, **kw)


def disc(coll, name, pos, radius, height, mat, segments=32, **kw):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius, depth=height,
                          matrix=Matrix.Translation(pos))
    return _link(name, bm, mat, coll, **kw)


def slats(coll, name, x0, x1, y_top, count, gap, z, mirror=True):
    """A small vent: dark recess with metal slats across it."""
    prism(coll, name, [(x0, y_top), (x1, y_top), (x1, y_top - gap * count), (x0, y_top - gap * count)],
          z, 0.01, vent(), mirror=mirror, bevel=0.0)
    for i in range(count):
        y = y_top - gap * (i + 0.5)
        prism(coll, "%s_%d" % (name, i), [(x0 + 0.01, y + gap * 0.18), (x1 - 0.01, y + gap * 0.18),
                                          (x1 - 0.01, y - gap * 0.18), (x0 + 0.01, y - gap * 0.18)],
              z + 0.01, 0.012, steel(), mirror=mirror, bevel=0.0)


# --- the assets ----------------------------------------------------------------

def build_ship(coll):
    """Player: sleek cyan delta fighter, twin engines, nose up."""
    glow = neon(CYAN)
    # wings sit under the fuselage, in three plates plus a metal tip
    prism(coll, "wings", sym([(0.0, 0.42), (0.2, 0.3), (0.92, -0.4), (0.95, -0.56), (0.78, -0.62),
                              (0.36, -0.48), (0.28, -0.58), (0.0, -0.58)]), 0.0, 0.08, hull())
    prism(coll, "wing_lead", [(0.22, 0.27), (0.3, 0.26), (0.86, -0.32), (0.84, -0.4), (0.26, 0.12)],
          0.08, 0.035, plate(), mirror=True)
    prism(coll, "wing_mid", [(0.3, 0.02), (0.6, -0.24), (0.56, -0.36), (0.3, -0.18)], 0.08, 0.03, plate(), mirror=True)
    prism(coll, "wing_back", [(0.62, -0.38), (0.82, -0.46), (0.76, -0.56), (0.52, -0.46)], 0.08, 0.025,
          plate(), mirror=True)
    prism(coll, "wing_tip", [(0.84, -0.34), (0.96, -0.43), (0.96, -0.57), (0.84, -0.55)], 0.08, 0.05, steel(), mirror=True)
    prism(coll, "fin", [(0.2, -0.36), (0.44, -0.62), (0.42, -0.92), (0.32, -0.88), (0.19, -0.6)], 0.02, 0.07,
          hull(), mirror=True)
    prism(coll, "fin_plate", [(0.3, -0.62), (0.4, -0.7), (0.39, -0.86), (0.32, -0.83)], 0.09, 0.02, steel(), mirror=True)
    # fuselage, nose and cockpit
    prism(coll, "fuselage", sym([(0.0, 1.0), (0.09, 0.8), (0.17, 0.5), (0.22, 0.1), (0.24, -0.35),
                                 (0.2, -0.64), (0.0, -0.68)]), 0.0, 0.22, hull())
    prism(coll, "spine", sym([(0.0, 0.2), (0.1, 0.12), (0.11, -0.3), (0.07, -0.5), (0.0, -0.52)]), 0.22, 0.04, plate())
    prism(coll, "nose", sym([(0.0, 0.97), (0.07, 0.8), (0.1, 0.66), (0.0, 0.6)]), 0.22, 0.03, plate())
    prism(coll, "shoulder", [(0.11, 0.26), (0.18, 0.2), (0.2, 0.06), (0.13, 0.1)], 0.22, 0.04, steel(), mirror=True)
    prism(coll, "side_armour", [(0.15, 0.0), (0.23, -0.04), (0.24, -0.32), (0.16, -0.38)], 0.22, 0.03,
          plate(), mirror=True)
    slats(coll, "intake", 0.17, 0.23, -0.08, 3, 0.055, 0.25)
    prism(coll, "canopy", sym([(0.0, 0.64), (0.075, 0.52), (0.085, 0.34), (0.05, 0.24), (0.0, 0.22)]), 0.22, 0.07,
          neon(CYAN, 1.1, "glass"), bevel=0.02, glow=True)
    prism(coll, "canopy_shine", sym([(0.0, 0.58), (0.035, 0.5), (0.035, 0.4), (0.0, 0.36)]), 0.29, 0.01,
          neon(srgb(0.75, 0.97, 1.0), 1.3, "shine"), bevel=0.0, glow=True)
    # engines: big nacelles with neon bands and nozzles
    tube(coll, "nacelle", Vector((0.14, -0.58, 0.12)), 0.3, 0.115, 0.115, plate(), mirror=True)
    tube(coll, "engine", Vector((0.14, -0.72, 0.12)), 0.12, 0.1, 0.09, hull(), mirror=True)
    tube(coll, "band", Vector((0.14, -0.66, 0.12)), 0.03, 0.12, 0.12, glow, mirror=True, glow=True)
    tube(coll, "nozzle", Vector((0.14, -0.79, 0.12)), 0.02, 0.085, 0.085, neon(CYAN, 2.0, "nozzle"),
         mirror=True, glow=True)
    tube(coll, "flame", Vector((0.14, -0.98, 0.12)), 0.36, 0.08, 0.0, neon(CYAN, 2.5, "flame"), mirror=True, glow_only=True)
    # neon trim
    line(coll, "trim_spine", [(0.0, 0.16), (0.0, -0.46)], 0.26, glow, 0.036)
    line(coll, "trim_nose", [(0.0, 0.92), (0.0, 0.7)], 0.25, glow)
    line(coll, "trim_side", [(0.13, 0.16), (0.17, -0.02)], 0.25, glow, mirror=True)
    line(coll, "trim_wing", [(0.26, 0.2), (0.74, -0.27), (0.84, -0.37)], 0.115, glow, mirror=True)
    line(coll, "trim_wing_back", [(0.4, -0.45), (0.78, -0.53)], 0.08, glow, mirror=True)
    line(coll, "trim_tip", [(0.9, -0.42), (0.9, -0.54)], 0.13, glow, mirror=True)
    line(coll, "trim_fin", [(0.24, -0.6), (0.37, -0.84)], 0.09, glow, mirror=True)
    return 2.3


def build_drifter(coll):
    """Enemy: cyan diamond drone with a ringed core and claw brackets; engine at the back (top)."""
    glow = neon(CYAN)
    prism(coll, "body", sym([(0.0, 0.58), (0.36, 0.26), (0.46, 0.0), (0.36, -0.24), (0.12, -0.62),
                             (0.0, -0.88)]), 0.0, 0.18, hull())
    prism(coll, "upper_plate", sym([(0.0, 0.5), (0.3, 0.24), (0.24, 0.16), (0.0, 0.34)]), 0.18, 0.03, plate())
    prism(coll, "lower_plate", sym([(0.0, -0.34), (0.2, -0.2), (0.28, -0.24), (0.1, -0.58), (0.0, -0.74)]),
          0.18, 0.03, plate())
    prism(coll, "core_frame", sym([(0.0, 0.32), (0.2, 0.22), (0.3, 0.0), (0.2, -0.22), (0.0, -0.32)]),
          0.18, 0.04, steel())
    disc(coll, "core_ring", Vector((0.0, 0.0, 0.25)), 0.2, 0.04, hull())
    disc(coll, "core", Vector((0.0, 0.0, 0.27)), 0.14, 0.05, neon(CYAN, 1.6, "core"), glow=True)
    disc(coll, "core_hot", Vector((0.0, 0.0, 0.3)), 0.07, 0.02, neon(srgb(0.8, 1.0, 1.0), 1.4, "hot"), glow=True)
    # C-shaped claws on both sides, held by struts
    prism(coll, "strut", [(0.36, 0.1), (0.62, 0.1), (0.62, -0.1), (0.36, -0.1)], 0.02, 0.1, plate(), mirror=True)
    prism(coll, "claw", [(0.44, 0.36), (0.68, 0.18), (0.7, -0.18), (0.44, -0.36), (0.4, -0.27), (0.58, -0.13),
                         (0.58, 0.13), (0.4, 0.27)], 0.04, 0.12, hull(), mirror=True)
    prism(coll, "claw_cap", [(0.6, 0.16), (0.68, 0.12), (0.69, -0.12), (0.6, -0.16)], 0.16, 0.03, steel(), mirror=True)
    tube(coll, "engine", Vector((0.0, 0.66, 0.1)), 0.24, 0.12, 0.1, plate(), axis="+Y")
    tube(coll, "nozzle", Vector((0.0, 0.79, 0.1)), 0.03, 0.09, 0.09, neon(CYAN, 2.0, "nozzle"), axis="+Y", glow=True)
    tube(coll, "flame", Vector((0.0, 0.98, 0.1)), 0.34, 0.08, 0.0, neon(CYAN, 2.5, "flame"), axis="+Y", glow_only=True)
    line(coll, "trim_up", [(0.0, 0.34), (0.0, 0.54)], 0.22, glow, 0.036)
    line(coll, "trim_down", [(0.0, -0.34), (0.0, -0.78)], 0.22, glow, 0.036)
    line(coll, "trim_edge", [(0.06, 0.48), (0.34, 0.22)], 0.22, glow, mirror=True)
    line(coll, "trim_low", [(0.26, -0.2), (0.1, -0.52)], 0.22, glow, mirror=True)
    line(coll, "trim_claw", [(0.5, 0.31), (0.66, 0.16), (0.67, -0.16), (0.5, -0.31)], 0.16, glow, mirror=True)
    return 2.0


def build_runner(coll):
    """Enemy: fast magenta dart, twin engines at the back (top), gem cockpit, sharp nose down."""
    glow = neon(MAGENTA)
    prism(coll, "wings", [(0.1, 0.32), (0.56, 0.5), (0.6, 0.4), (0.18, -0.02)], 0.02, 0.07, hull(), mirror=True)
    prism(coll, "wing_tip", [(0.44, 0.42), (0.58, 0.48), (0.6, 0.4), (0.47, 0.33)], 0.09, 0.03, steel(), mirror=True)
    prism(coll, "body", sym([(0.0, 0.42), (0.13, 0.4), (0.17, 0.1), (0.13, -0.26), (0.05, -0.62), (0.0, -0.76)]),
          0.0, 0.18, hull())
    prism(coll, "body_plate", sym([(0.0, 0.3), (0.1, 0.26), (0.12, 0.08), (0.0, 0.12)]), 0.18, 0.03, plate())
    prism(coll, "gem", sym([(0.0, 0.08), (0.075, -0.06), (0.0, -0.34)]), 0.18, 0.06, neon(MAGENTA, 1.2, "gem"),
          bevel=0.015, glow=True)
    tube(coll, "engine", Vector((0.09, 0.42, 0.1)), 0.22, 0.075, 0.07, plate(), axis="+Y", mirror=True)
    tube(coll, "nozzle", Vector((0.09, 0.54, 0.1)), 0.02, 0.06, 0.06, neon(MAGENTA, 2.0, "nozzle"), axis="+Y",
         mirror=True, glow=True)
    tube(coll, "flame", Vector((0.09, 0.7, 0.1)), 0.3, 0.06, 0.0, neon(MAGENTA, 2.5, "flame"), axis="+Y",
         mirror=True, glow_only=True)
    line(coll, "trim_wing", [(0.2, 0.18), (0.5, 0.4)], 0.09, glow, mirror=True)
    line(coll, "trim_nose", [(0.08, -0.3), (0.03, -0.58)], 0.18, glow, mirror=True)
    line(coll, "trim_back", [(0.0, 0.14), (0.0, 0.34)], 0.21, glow)
    return 1.6


def build_carrier(coll):
    """Enemy: heavy violet mothership with three engines and side hangar bays."""
    glow = neon(VIOLET)
    prism(coll, "body", sym([(0.0, 0.92), (0.55, 0.86), (0.98, 0.46), (1.08, 0.0), (0.98, -0.5), (0.6, -0.94),
                             (0.0, -1.04)]), 0.0, 0.2, hull())
    prism(coll, "spine", sym([(0.0, 0.84), (0.24, 0.78), (0.26, -0.7), (0.12, -0.94), (0.0, -0.96)]), 0.2, 0.06, plate())
    prism(coll, "bay", [(0.42, 0.36), (0.8, 0.3), (0.82, -0.44), (0.44, -0.5)], 0.2, 0.03, plate(), mirror=True)
    for i in range(5):
        y = 0.22 - i * 0.14
        prism(coll, "bay_slat_%d" % i, [(0.5, y), (0.74, y - 0.005), (0.74, y - 0.07), (0.5, y - 0.07)],
              0.23, 0.015, vent(), mirror=True, bevel=0.0)
    prism(coll, "armour_top", [(0.82, 0.62), (1.0, 0.42), (1.04, 0.3), (0.86, 0.4)], 0.2, 0.05, steel(), mirror=True)
    prism(coll, "armour_low", [(0.86, -0.4), (1.04, -0.3), (1.0, -0.54), (0.82, -0.72)], 0.2, 0.05, steel(), mirror=True)
    prism(coll, "hatch", sym([(0.0, -0.74), (0.14, -0.74), (0.14, -0.88), (0.0, -0.9)]), 0.26, 0.01, vent(), bevel=0.0)
    for x in (-0.36, 0.0, 0.36):
        tube(coll, "engine", Vector((x, 0.98, 0.12)), 0.28, 0.13, 0.12, plate(), axis="+Y")
        tube(coll, "nozzle", Vector((x, 1.13, 0.12)), 0.03, 0.1, 0.1, neon(VIOLET, 2.0, "nozzle"), axis="+Y", glow=True)
        tube(coll, "flame", Vector((x, 1.32, 0.12)), 0.36, 0.09, 0.0, neon(VIOLET, 2.5, "flame"), axis="+Y", glow_only=True)
    # A bigger ship needs thicker trim to read at the same pixel size.
    for i in range(5):
        line(coll, "ladder_%d" % i, [(-0.11, -0.18 - i * 0.11), (0.11, -0.18 - i * 0.11)], 0.26, glow, 0.055)
    line(coll, "trim_spine", [(0.0, 0.7), (0.0, 0.1)], 0.26, glow, 0.06)
    line(coll, "trim_bay_in", [(0.44, 0.33), (0.46, -0.46)], 0.23, glow, 0.05, mirror=True)
    line(coll, "trim_bay_out", [(0.8, 0.28), (0.81, -0.42)], 0.23, glow, 0.05, mirror=True)
    line(coll, "trim_edge_top", [(0.6, 0.8), (0.94, 0.46)], 0.2, glow, 0.055, mirror=True)
    line(coll, "trim_edge_low", [(0.95, -0.48), (0.6, -0.88)], 0.2, glow, 0.055, mirror=True)
    line(coll, "trim_side", [(1.04, 0.2), (1.04, -0.2)], 0.2, glow, 0.055, mirror=True)
    return 3.0


def build_mini(coll):
    """Enemy: small orange scout with a glowing core, released by carriers."""
    glow = neon(ORANGE)
    prism(coll, "wings", [(0.18, 0.16), (0.46, 0.14), (0.5, -0.02), (0.26, -0.1)], 0.02, 0.06, hull(), mirror=True)
    prism(coll, "body", sym([(0.0, 0.36), (0.2, 0.3), (0.32, 0.06), (0.22, -0.26), (0.0, -0.52)]), 0.0, 0.16, hull())
    prism(coll, "plate", sym([(0.0, 0.28), (0.15, 0.22), (0.2, 0.12), (0.0, 0.16)]), 0.16, 0.03, plate())
    disc(coll, "core_ring", Vector((0.0, 0.0, 0.18)), 0.13, 0.04, steel())
    disc(coll, "core", Vector((0.0, 0.0, 0.2)), 0.09, 0.04, neon(ORANGE, 1.6, "core"), glow=True)
    tube(coll, "engine", Vector((0.0, 0.38, 0.08)), 0.16, 0.08, 0.07, plate(), axis="+Y")
    tube(coll, "nozzle", Vector((0.0, 0.46, 0.08)), 0.02, 0.06, 0.06, neon(ORANGE, 2.0, "nozzle"), axis="+Y", glow=True)
    tube(coll, "flame", Vector((0.0, 0.6, 0.08)), 0.24, 0.055, 0.0, neon(ORANGE, 2.5, "flame"), axis="+Y", glow_only=True)
    line(coll, "trim_wing", [(0.24, 0.12), (0.44, 0.1), (0.46, 0.0)], 0.08, glow, mirror=True)
    line(coll, "trim_nose", [(0.12, -0.24), (0.03, -0.44)], 0.16, glow, mirror=True)
    return 1.3


def build_menu(coll):
    """The START / RETRY target: a hexagonal beacon with a gold core."""
    gold = neon(YELLOW)
    for i in range(6):
        a0, a1 = math.radians(60 * i - 30), math.radians(60 * i + 30)
        outer = [(math.cos(a) * 0.72, math.sin(a) * 0.72) for a in (a0, a1)]
        inner = [(math.cos(a) * 0.48, math.sin(a) * 0.48) for a in (a1, a0)]
        prism(coll, "frame_%d" % i, outer + inner, 0.0, 0.14, hull())
        prism(coll, "frame_plate_%d" % i, [(x * 0.97, y * 0.97) for x, y in outer] + [(x * 1.12, y * 1.12) for x, y in inner],
              0.14, 0.02, plate())
        c = (math.cos(a0) * 0.72, math.sin(a0) * 0.72)
        prism(coll, "pylon_%d" % i, [(c[0] * 1.0 - 0.06, c[1] - 0.06), (c[0] + 0.06, c[1] - 0.06),
                                     (c[0] + 0.06, c[1] + 0.06), (c[0] - 0.06, c[1] + 0.06)], 0.1, 0.1, steel())
        mid = (math.cos(math.radians(60 * i)) * 0.6, math.sin(math.radians(60 * i)) * 0.6)
        line(coll, "trim_%d" % i, [(mid[0] * 0.92, mid[1] * 0.92), (mid[0] * 1.08, mid[1] * 1.08)], 0.16, gold, 0.04)
        edge = [(math.cos(a) * 0.66, math.sin(a) * 0.66) for a in (a0 + 0.12, a1 - 0.12)]
        line(coll, "rim_%d" % i, edge, 0.16, gold, 0.035)
    disc(coll, "well", Vector((0.0, 0.0, 0.02)), 0.5, 0.04, vent(), segments=6)
    disc(coll, "core_ring", Vector((0.0, 0.0, 0.08)), 0.26, 0.04, steel())
    disc(coll, "core", Vector((0.0, 0.0, 0.1)), 0.19, 0.05, neon(YELLOW, 1.5, "core"), glow=True)
    disc(coll, "core_hot", Vector((0.0, 0.0, 0.13)), 0.08, 0.02, neon(srgb(1.0, 0.97, 0.8), 1.3, "hot"), glow=True)
    return 1.7



# --- power-up icons: a hexagonal badge with a glowing emblem ----------------------

POWER_COLORS = {
    "repair": srgb(0.35, 1.0, 0.55),
    "overshield": srgb(1.0, 0.82, 0.3),
    "slow": srgb(0.72, 0.5, 1.0),
    "freeze": srgb(0.55, 0.9, 1.0),
}


def _hexagon(r, turn=0.0):
    return [(math.cos(math.radians(60 * i + 30 + turn)) * r, math.sin(math.radians(60 * i + 30 + turn)) * r)
            for i in range(6)]


def _badge(coll, color):
    glow = neon(color)
    prism(coll, "badge", _hexagon(0.52), 0.0, 0.12, hull(), bevel=0.02)
    prism(coll, "badge_plate", _hexagon(0.44), 0.12, 0.03, plate())
    ring = _hexagon(0.48)
    for i in range(6):
        a, b = ring[i], ring[(i + 1) % 6]
        inset = 0.18  # leave the corners dark so it reads as a frame, not a circle
        p0 = (a[0] + (b[0] - a[0]) * inset, a[1] + (b[1] - a[1]) * inset)
        p1 = (a[0] + (b[0] - a[0]) * (1 - inset), a[1] + (b[1] - a[1]) * (1 - inset))
        line(coll, "rim_%d" % i, [p0, p1], 0.12, glow, 0.035)
    return glow


def _emblem(coll, name, outline, color, z=0.15):
    prism(coll, name, outline, z, 0.05, neon(color, 1.5, "emblem"), bevel=0.012, glow=True)


def build_power_repair(coll):
    """Repair: a glowing green cross."""
    c = POWER_COLORS["repair"]
    _badge(coll, c)
    _emblem(coll, "cross_v", [(-0.075, 0.27), (0.075, 0.27), (0.075, -0.27), (-0.075, -0.27)], c)
    _emblem(coll, "cross_h", [(-0.27, 0.075), (0.27, 0.075), (0.27, -0.075), (-0.27, -0.075)], c)
    return 1.3


def build_power_overshield(coll):
    """Overshield: a gold shield crest."""
    c = POWER_COLORS["overshield"]
    _badge(coll, c)
    _emblem(coll, "crest", sym([(0.0, 0.3), (0.25, 0.22), (0.23, -0.04), (0.12, -0.2), (0.0, -0.31)]), c)
    prism(coll, "crest_core", sym([(0.0, 0.18), (0.13, 0.13), (0.12, -0.03), (0.0, -0.17)]), 0.2, 0.02, plate(), bevel=0.0)
    return 1.3


def build_power_slow(coll):
    """Slow Time: a violet hourglass."""
    c = POWER_COLORS["slow"]
    _badge(coll, c)
    _emblem(coll, "glass_top", [(-0.2, 0.25), (0.2, 0.25), (0.03, 0.02), (-0.03, 0.02)], c)
    _emblem(coll, "glass_low", [(-0.03, -0.02), (0.03, -0.02), (0.2, -0.25), (-0.2, -0.25)], c)
    for y in (0.29, -0.29):
        prism(coll, "cap", [(-0.25, y + 0.035), (0.25, y + 0.035), (0.25, y - 0.035), (-0.25, y - 0.035)],
              0.15, 0.05, steel(), bevel=0.01)
    return 1.3


def build_power_freeze(coll):
    """Freeze: an ice-blue snowflake."""
    c = POWER_COLORS["freeze"]
    _badge(coll, c)
    for k in range(3):
        a = math.radians(90 + 60 * k)
        d = (math.cos(a), math.sin(a))
        n = (-d[1] * 0.032, d[0] * 0.032)
        r = 0.31
        _emblem(coll, "arm_%d" % k, [(d[0] * r + n[0], d[1] * r + n[1]), (-d[0] * r + n[0], -d[1] * r + n[1]),
                                      (-d[0] * r - n[0], -d[1] * r - n[1]), (d[0] * r - n[0], d[1] * r - n[1])], c)
        for end in (1, -1):
            tip = (d[0] * 0.2 * end, d[1] * 0.2 * end)
            for side in (1, -1):
                b = a + math.radians(35 * side) + (0 if end > 0 else math.pi)
                twig = [tip, (tip[0] + math.cos(b) * 0.11, tip[1] + math.sin(b) * 0.11)]
                line(coll, "twig_%d_%d_%d" % (k, end, side), twig, 0.2, neon(c, 1.5, "emblem"), 0.035)
    return 1.3


ASSETS = {
    "ship": build_ship,
    "enemy_drifter": build_drifter,
    "enemy_runner": build_runner,
    "enemy_carrier": build_carrier,
    "enemy_mini": build_mini,
    "enemy_menu": build_menu,
    "power_repair": build_power_repair,
    "power_overshield": build_power_overshield,
    "power_slow": build_power_slow,
    "power_freeze": build_power_freeze,
}


# --- scene and rendering ---------------------------------------------------------

def setup_scene():
    scene = bpy.context.scene
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = RES
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"

    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    cam.data.type = "ORTHO"
    cam.location = (0.0, 0.0, 10.0)
    scene.collection.objects.link(cam)
    scene.camera = cam

    # Key light from the top-left, a cool fill from the lower right.
    for name, energy, rot, color in (("key", 5.5, (35.0, -30.0, -35.0), (1.0, 0.97, 0.92)),
                                     ("fill", 1.0, (-40.0, 35.0, 140.0), (0.5, 0.7, 1.0))):
        sun = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        sun.data.energy = energy
        sun.data.color = color
        sun.rotation_euler = [math.radians(a) for a in rot]
        scene.collection.objects.link(sun)

    # A blue environment so the metal reflects navy, like the references.
    world = bpy.data.worlds.new("space")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = srgb(0.12, 0.2, 0.45)
    bg.inputs["Strength"].default_value = 1.2
    scene.world = world

    # Dark outline around silhouettes and plate edges.
    scene.render.use_freestyle = True
    scene.render.line_thickness_mode = "ABSOLUTE"
    lineset = bpy.context.view_layer.freestyle_settings.linesets[0]
    lineset.select_by_visibility = True
    lineset.select_silhouette = True
    lineset.select_border = True
    lineset.select_crease = True
    lineset.linestyle.color = srgb(0.01, 0.015, 0.04)[:3]
    lineset.linestyle.thickness = 3.0
    return scene


def render(scene, name, coll, ortho):
    for c in bpy.data.collections:
        c.hide_render = c is not coll
    scene.camera.data.ortho_scale = ortho
    objs = list(coll.all_objects)
    # 1) hull: everything except glow-only parts (flames), with outlines
    scene.render.use_freestyle = True
    for o in objs:
        o.hide_render = bool(o.get("glow_only"))
    scene.render.filepath = os.path.join(RENDERS, name + ".png")
    bpy.ops.render.render(write_still=True)
    # 2) glow: only the emissive parts, no outlines
    scene.render.use_freestyle = False
    for o in objs:
        o.hide_render = not o.get("glow")
    scene.render.filepath = os.path.join(RENDERS, name + "_glow.png")
    bpy.ops.render.render(write_still=True)
    for o in objs:
        o.hide_render = False
    print("rendered", name)


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(RENDERS, exist_ok=True)
    scene = setup_scene()
    built = {}
    for name, build in ASSETS.items():
        coll = bpy.data.collections.new(name)
        scene.collection.children.link(coll)
        built[name] = (coll, build(coll))
    for name, (coll, ortho) in built.items():
        if not wanted or name in wanted:
            render(scene, name, coll, ortho)
    # Frame sizes in Blender units, so finish_sprites.py keeps every sprite at the same scale.
    with open(os.path.join(RENDERS, "frames.json"), "w") as f:
        json.dump({name: ortho for name, (coll, ortho) in built.items()}, f, indent=1)
    for c in bpy.data.collections:
        c.hide_render = False
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


main()
