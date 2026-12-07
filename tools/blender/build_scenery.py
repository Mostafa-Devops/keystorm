"""Renders Keystorm's scenery in Blender: a nebula backdrop and a planet for each
galaxy, and an explosion flipbook.

Run with Blender 5.3+ from the project folder:

    blender -b --factory-startup -P tools/blender/build_scenery.py -- [bg] [planets] [explosion]

Writes into art-src/renders/: bg_<i>.png, planet_<i>.png and explosion/<frame>.png.
tools/blender/finish_sprites.py then packages them for the game.
Galaxy order and colours follow scripts/galaxies.gd.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RENDERS = os.path.join(ROOT, "art-src", "renders")
EXPLOSION_FRAMES = 16


def srgb(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)


def dim(color, k):
    return (color[0] * k, color[1] * k, color[2] * k, 1.0)


# Per galaxy: nebula colours (from the grid and ring colours) and the planet.
GALAXIES = [
    dict(a=srgb(0.55, 0.3, 1.0), b=srgb(1.0, 0.25, 0.8), planet="gas", p1=srgb(0.32, 0.16, 0.55), p2=srgb(0.7, 0.45, 0.95),
         rim=srgb(1.0, 0.35, 0.85), ring=True),
    dict(a=srgb(1.0, 0.25, 0.35), b=srgb(1.0, 0.6, 0.2), planet="lava", p1=srgb(0.18, 0.05, 0.04), p2=srgb(0.45, 0.12, 0.08),
         rim=srgb(1.0, 0.4, 0.2), ring=False),
    dict(a=srgb(0.2, 1.0, 0.6), b=srgb(0.3, 0.7, 1.0), planet="gas", p1=srgb(0.06, 0.32, 0.28), p2=srgb(0.4, 0.8, 0.6),
         rim=srgb(0.5, 1.0, 0.7), ring=True),
    dict(a=srgb(1.0, 0.6, 0.15), b=srgb(1.0, 0.3, 0.1), planet="star", p1=srgb(1.0, 0.45, 0.08), p2=srgb(1.0, 0.9, 0.5),
         rim=srgb(1.0, 0.7, 0.3), ring=False),
    dict(a=srgb(0.4, 0.85, 1.0), b=srgb(0.85, 0.95, 1.0), planet="ice", p1=srgb(0.45, 0.62, 0.8), p2=srgb(0.9, 0.96, 1.0),
         rim=srgb(0.7, 0.9, 1.0), ring=True),
    dict(a=srgb(0.7, 0.55, 1.0), b=srgb(0.3, 0.95, 1.0), planet="void", p1=srgb(0.02, 0.02, 0.04), p2=srgb(0.06, 0.05, 0.12),
         rim=srgb(0.3, 0.95, 1.0), ring=False),
]


# --- node helpers ----------------------------------------------------------------

def material(name):
    mat = bpy.data.materials.new(name)
    if mat.node_tree is None:
        mat.use_nodes = True
    mat.node_tree.nodes.clear()
    return mat, mat.node_tree


def node(nt, kind, **props):
    n = nt.nodes.new(kind)
    for key, value in props.items():
        if key.startswith("in_"):
            n.inputs[key[3:].replace("_", " ")].default_value = value
        else:
            setattr(n, key, value)
    return n


def link(nt, a, out, b, inp):
    nt.links.new(a.outputs[out], b.inputs[inp])


def noise(nt, vector, scale, detail=8.0, roughness=0.6, distortion=0.0, w=0.0):
    n = node(nt, "ShaderNodeTexNoise", noise_dimensions="4D", in_Scale=scale, in_Detail=detail,
             in_Roughness=roughness, in_Distortion=distortion, in_W=w)
    link(nt, vector[0], vector[1], n, "Vector")
    return n


def ramp(nt, src, out, stops):
    """Colour ramp from (position, colour) stops."""
    r = node(nt, "ShaderNodeValToRGB")
    els = r.color_ramp.elements
    els[0].position, els[0].color = stops[0]
    els[1].position, els[1].color = stops[-1]
    for pos, color in stops[1:-1]:
        e = els.new(pos)
        e.color = color
    link(nt, src, out, r, "Fac")
    return r


def vmath(nt, op, a, b):
    n = node(nt, "ShaderNodeVectorMath", operation=op)
    nt.links.new(a[0].outputs[a[1]], n.inputs[0])
    if isinstance(b, tuple) and isinstance(b[0], bpy.types.Node):
        nt.links.new(b[0].outputs[b[1]], n.inputs[1])
    else:
        n.inputs[1].default_value = b
    return n


def output(nt, shader_node, out="Emission"):
    o = node(nt, "ShaderNodeOutputMaterial")
    link(nt, shader_node, out if out in shader_node.outputs else 0, o, "Surface")


# --- scene ---------------------------------------------------------------------

def reset(res_x, res_y, transparent, samples=32):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = res_x, res_y
    scene.render.film_transparent = transparent
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    world = bpy.data.worlds.new("void")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
    scene.world = world
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    cam.data.type = "ORTHO"
    cam.location = (0.0, 0.0, 10.0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene


def add_mesh(scene, name, build, mat):
    bm = bmesh.new()
    build(bm)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    me.materials.append(mat)
    obj = bpy.data.objects.new(name, me)
    scene.collection.objects.link(obj)
    return obj


def render(scene, path):
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


# --- nebula backdrops ----------------------------------------------------------

def render_backgrounds():
    for i, g in enumerate(GALAXIES):
        scene = reset(540, 960, transparent=False, samples=16)
        scene.camera.data.ortho_scale = 16.0
        mat, nt = material("nebula")
        coord = node(nt, "ShaderNodeTexCoord")
        clouds = noise(nt, (coord, "Object"), 0.16, detail=10, roughness=0.62, distortion=0.5, w=i * 7.3)
        wisps = noise(nt, (coord, "Object"), 0.42, detail=12, roughness=0.7, distortion=1.2, w=i * 3.1 + 40)
        dust = noise(nt, (coord, "Object"), 0.3, detail=8, roughness=0.55, w=i * 5.7 + 90)
        # Kept dark: words and ships must stay readable on top.
        glow_a = ramp(nt, clouds, "Fac", [(0.5, (0, 0, 0, 1)), (0.68, dim(g["a"], 0.035)), (0.88, dim(g["a"], 0.1))])
        glow_b = ramp(nt, wisps, "Fac", [(0.55, (0, 0, 0, 1)), (0.72, dim(g["b"], 0.03)), (0.9, dim(g["b"], 0.09))])
        lanes = ramp(nt, dust, "Fac", [(0.35, (0.25, 0.25, 0.25, 1)), (0.6, (1, 1, 1, 1))])
        color = vmath(nt, "ADD", (glow_a, "Color"), (glow_b, "Color"))
        color = vmath(nt, "MULTIPLY", (color, "Vector"), (lanes, "Color"))
        # Faint fixed stars; the game draws moving ones on top.
        cells = node(nt, "ShaderNodeTexVoronoi", in_Scale=9.0, in_Randomness=1.0)
        link(nt, coord, "Object", cells, "Vector")
        dots = ramp(nt, cells, "Distance", [(0.0, (0.5, 0.55, 0.7, 1)), (0.035, (0, 0, 0, 1))])
        color = vmath(nt, "ADD", (color, "Vector"), (dots, "Color"))
        color = vmath(nt, "ADD", (color, "Vector"), dim(g["a"], 0.006)[:3])
        em = node(nt, "ShaderNodeEmission", in_Strength=1.0)
        link(nt, color, "Vector", em, "Color")
        output(nt, em)
        add_mesh(scene, "sky", lambda bm: bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=9.0), mat)
        render(scene, os.path.join(RENDERS, "bg_%d.png" % i))
        print("rendered bg", i)


# --- planets ---------------------------------------------------------------------

def planet_material(g, seed):
    mat, nt = material("planet")
    coord = node(nt, "ShaderNodeTexCoord")
    kind = g["planet"]
    if kind == "gas":
        squash = node(nt, "ShaderNodeMapping", in_Scale=(0.35, 0.35, 5.0))
        link(nt, coord, "Object", squash, "Vector")
        bands = noise(nt, (squash, "Vector"), 1.6, detail=6, roughness=0.55, distortion=0.8, w=seed)
        surface = ramp(nt, bands, "Fac", [(0.3, g["p1"]), (0.55, g["p2"]), (0.75, g["p1"])])
    elif kind == "ice":
        cracks = node(nt, "ShaderNodeTexVoronoi", in_Scale=4.0)
        link(nt, coord, "Object", cracks, "Vector")
        frost = noise(nt, (coord, "Object"), 2.5, detail=8, w=seed)
        base = ramp(nt, frost, "Fac", [(0.3, g["p1"]), (0.7, g["p2"])])
        lines = ramp(nt, cracks, "Distance", [(0.0, (0.55, 0.65, 0.8, 1)), (0.08, (1, 1, 1, 1))])
        surface = vmath(nt, "MULTIPLY", (base, "Color"), (lines, "Color"))
    else:
        rock = noise(nt, (coord, "Object"), 2.2, detail=10, roughness=0.65, distortion=0.4, w=seed)
        surface = ramp(nt, rock, "Fac", [(0.35, g["p1"]), (0.7, g["p2"])])
    out_name = "Vector" if surface.bl_idname == "ShaderNodeVectorMath" else "Color"
    bsdf = node(nt, "ShaderNodeBsdfPrincipled", in_Roughness=0.8)
    link(nt, surface, out_name, bsdf, "Base Color")
    # Glowing atmosphere around the edge.
    rim = node(nt, "ShaderNodeLayerWeight", in_Blend=0.5)
    edge = ramp(nt, rim, "Facing", [(0.62, (0, 0, 0, 1)), (1.0, (1, 1, 1, 1))])
    rim_em = node(nt, "ShaderNodeEmission", in_Color=g["rim"], in_Strength=2.0 if kind == "void" else 1.2)
    add = node(nt, "ShaderNodeMixShader")
    link(nt, edge, "Color", add, 0)
    link(nt, bsdf, "BSDF", add, 1)
    link(nt, rim_em, "Emission", add, 2)
    if kind == "lava":
        cells = node(nt, "ShaderNodeTexVoronoi", in_Scale=5.0, feature="DISTANCE_TO_EDGE")
        link(nt, coord, "Object", cells, "Vector")
        cracks = ramp(nt, cells, "Distance", [(0.0, (1, 1, 1, 1)), (0.04, (0, 0, 0, 1))])
        lava = node(nt, "ShaderNodeEmission", in_Color=srgb(1.0, 0.45, 0.1), in_Strength=3.0)
        both = node(nt, "ShaderNodeMixShader")
        link(nt, cracks, "Color", both, 0)
        link(nt, add, "Shader", both, 1)
        link(nt, lava, "Emission", both, 2)
        add = both
    output(nt, add, "Shader")
    return mat


def star_material(g, seed):
    mat, nt = material("star")
    coord = node(nt, "ShaderNodeTexCoord")
    grain = noise(nt, (coord, "Object"), 6.0, detail=6, roughness=0.6, distortion=0.6, w=seed)
    surface = ramp(nt, grain, "Fac", [(0.3, g["p1"]), (0.7, g["p2"])])
    em = node(nt, "ShaderNodeEmission", in_Strength=1.3)
    link(nt, surface, "Color", em, "Color")
    output(nt, em)
    return mat


def ring_material(g):
    mat, nt = material("ring")
    coord = node(nt, "ShaderNodeTexCoord")
    length = vmath(nt, "LENGTH", (coord, "Object"), (0.0, 0.0, 0.0))
    dist = node(nt, "ShaderNodeMath", operation="DIVIDE")
    link(nt, length, "Value", dist, 0)
    dist.inputs[1].default_value = 2.2
    bands = node(nt, "ShaderNodeTexWave", wave_type="RINGS", in_Scale=6.0, in_Distortion=2.0)
    link(nt, coord, "Object", bands, "Vector")
    shade = ramp(nt, bands, "Fac", [(0.0, dim(g["rim"], 0.25)), (1.0, dim(g["rim"], 0.9))])
    # visible only between radius 1.35 and 2.1
    band = ramp(nt, dist, "Value", [(0.0, (0, 0, 0, 1)), (0.6, (0, 0, 0, 1)), (0.64, (0.8, 0.8, 0.8, 1)),
                                    (0.9, (0.5, 0.5, 0.5, 1)), (0.95, (0, 0, 0, 1))])
    bsdf = node(nt, "ShaderNodeBsdfPrincipled", in_Roughness=0.6)
    link(nt, shade, "Color", bsdf, "Base Color")
    link(nt, shade, "Color", bsdf, "Emission Color")
    bsdf.inputs["Emission Strength"].default_value = 0.6
    clear = node(nt, "ShaderNodeBsdfTransparent")
    mix = node(nt, "ShaderNodeMixShader")
    link(nt, band, "Color", mix, 0)
    link(nt, clear, "BSDF", mix, 1)
    link(nt, bsdf, "BSDF", mix, 2)
    output(nt, mix, "Shader")
    return mat


def render_planets():
    for i, g in enumerate(GALAXIES):
        scene = reset(512, 512, transparent=True, samples=48)
        scene.camera.data.ortho_scale = 4.8
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = 5.0
        sun.rotation_euler = (math.radians(50), math.radians(-35), math.radians(-30))
        scene.collection.objects.link(sun)
        mat = star_material(g, i * 11.0) if g["planet"] == "star" else planet_material(g, i * 11.0)
        add_mesh(scene, "planet", lambda bm: bmesh.ops.create_uvsphere(bm, u_segments=96, v_segments=48, radius=1.0), mat)
        if g["ring"]:
            ring = add_mesh(scene, "ring", lambda bm: bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=2.2),
                            ring_material(g))
            ring.rotation_euler = (math.radians(72), 0.0, math.radians(18))
            ring.scale = (1.0, 1.0, 1.0)
        render(scene, os.path.join(RENDERS, "planet_%d.png" % i))
        print("rendered planet", i)


# --- explosion -------------------------------------------------------------------

def render_explosion():
    """White-hot energy burst: a dissolving fireball and flying shards.
    Rendered neutral white on black so the game can tint it per enemy."""
    out_dir = os.path.join(RENDERS, "explosion")
    os.makedirs(out_dir, exist_ok=True)
    rng = random.Random(3)
    shards = [(rng.uniform(0, math.tau), rng.uniform(0.5, 1.0), rng.uniform(0, math.tau)) for _ in range(22)]
    for f in range(EXPLOSION_FRAMES):
        t = f / (EXPLOSION_FRAMES - 1)
        grow = 1.0 - (1.0 - t) ** 3
        scene = reset(256, 256, transparent=False, samples=24)
        scene.camera.data.ortho_scale = 6.0

        mat, nt = material("fireball")
        coord = node(nt, "ShaderNodeTexCoord")
        churn = noise(nt, (coord, "Object"), 2.2, detail=6, roughness=0.6, distortion=0.8, w=t * 2.5)
        heat = ramp(nt, churn, "Fac", [(0.25, (0.08, 0.07, 0.07, 1)), (0.5, (0.45, 0.4, 0.33, 1)), (0.7, (1, 0.92, 0.8, 1))])
        em = node(nt, "ShaderNodeEmission", in_Strength=2.2 * (1.0 - t) ** 1.3 + 0.15)
        link(nt, heat, "Color", em, "Color")
        # burn away from the outside as it ages
        rim = node(nt, "ShaderNodeLayerWeight", in_Blend=0.5)
        edge = node(nt, "ShaderNodeMath", operation="MULTIPLY_ADD")
        link(nt, rim, "Facing", edge, 0)
        edge.inputs[1].default_value = -0.45
        link(nt, churn, "Fac", edge, 2)
        cut = node(nt, "ShaderNodeMath", operation="GREATER_THAN", in_Value=0.0)
        link(nt, edge, "Value", cut, 0)
        cut.inputs[1].default_value = 0.05 + t * 0.6
        clear = node(nt, "ShaderNodeBsdfTransparent")
        mix = node(nt, "ShaderNodeMixShader")
        link(nt, cut, "Value", mix, 0)
        link(nt, clear, "BSDF", mix, 1)
        link(nt, em, "Emission", mix, 2)
        output(nt, mix, "Shader")
        r = 0.35 + 1.15 * grow
        add_mesh(scene, "fireball", lambda bm: bmesh.ops.create_icosphere(bm, subdivisions=4, radius=r), mat)

        shard_mat, snt = material("shard")
        sem = node(snt, "ShaderNodeEmission", in_Color=(1.0, 0.95, 0.85, 1.0), in_Strength=1.6 * (1.0 - t) + 0.2)
        output(snt, sem)
        for k, (angle, speed, spin) in enumerate(shards):
            d = (0.3 + 2.3 * grow * speed)
            size = 0.17 * (1.0 - t * 0.6)
            m = (Matrix.Translation((math.cos(angle) * d, math.sin(angle) * d, 0.5))
                 @ Matrix.Rotation(spin + t * 6.0, 4, "Z") @ Matrix.Diagonal((size * 3.0, size * 0.55, size, 1.0)))
            add_mesh(scene, "shard%d" % k, lambda bm, m=m: bmesh.ops.create_cube(bm, size=1.0, matrix=m), shard_mat)
        render(scene, os.path.join(out_dir, "%02d.png" % f))
    print("rendered explosion")


if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(RENDERS, exist_ok=True)
    if not wanted or "bg" in wanted:
        render_backgrounds()
    if not wanted or "planets" in wanted:
        render_planets()
    if not wanted or "explosion" in wanted:
        render_explosion()
