"""VESPERFALL Blender-headless prop kit generator (M3a pipeline proof).

Run:  blender --background --python tools/gen_props.py -- <biome> [outdir]
      biome in {hub, orchard}   outdir default assets/models/props

Builds one collection per prop from era-chunky primitives, adds a low-poly
convex proxy node named "<prop>-col" (Godot scatter wires collision from it),
tints materials + jitters decay from the biome palette, and exports one .glb
per prop. Prints tri counts for the asset manifest.

This is the first batch of the ~200-prop plan (ASSET_MANIFEST): base kit here,
bulk variants produced by re-running with other biomes / --seed.
"""
import math
import os
import random
import sys

import bpy

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BIOME = ARGV[0] if ARGV else "hub"
OUTDIR = ARGV[1] if len(ARGV) > 1 else "assets/models/props"
SEED = {"hub": 11, "orchard": 29}.get(BIOME, 7)

PALETTES = {
    "hub": {
        "wood": (0.36, 0.26, 0.16, 1.0),
        "metal": (0.55, 0.42, 0.20, 1.0),
        "stone": (0.40, 0.38, 0.35, 1.0),
        "glow": (1.0, 0.72, 0.32, 1.0),
        "cloth": (0.42, 0.34, 0.30, 1.0),
    },
    "orchard": {
        "wood": (0.28, 0.26, 0.14, 1.0),
        "metal": (0.30, 0.36, 0.30, 1.0),
        "stone": (0.30, 0.36, 0.30, 1.0),
        "glow": (0.62, 0.85, 0.28, 1.0),
        "cloth": (0.30, 0.36, 0.30, 1.0),
    },
}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, rgba, emit=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = 0.85
        if emit > 0.0:
            try:
                bsdf.inputs["Emission Color"].default_value = rgba
                bsdf.inputs["Emission Strength"].default_value = emit
            except KeyError:
                pass
    return mat


def add_obj(name, mesh_op, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), mat=None):
    mesh_op(location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    if mat:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    return obj


def join_objects(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    return joined


def build_prop(prop_name, pal, rnd):
    """Returns (body_object, proxy_object)."""
    wood = make_mat("mat_%s_wood" % prop_name, pal["wood"])
    metal = make_mat("mat_%s_metal" % prop_name, pal["metal"])
    stone = make_mat("mat_%s_stone" % prop_name, pal["stone"])
    glow = make_mat("mat_%s_glow" % prop_name, pal["glow"], emit=2.0)
    cloth = make_mat("mat_%s_cloth" % prop_name, pal["cloth"])
    parts = []

    if prop_name == "lantern_post":
        h = 3.2 + rnd.uniform(-0.15, 0.15)
        parts.append(add_obj("pole", bpy.ops.mesh.primitive_cylinder_add,
                             loc=(0, 0, h / 2), scale=(0.09, 0.09, h / 2), mat=wood))
        parts.append(add_obj("arm", bpy.ops.mesh.primitive_cube_add,
                             loc=(0.35, 0, h - 0.25), scale=(0.5, 0.07, 0.07), mat=wood))
        parts.append(add_obj("lantern", bpy.ops.mesh.primitive_cube_add,
                             loc=(0.62, 0, h - 0.62), scale=(0.16, 0.16, 0.2), mat=glow))
        proxy = add_obj(prop_name + "-col", bpy.ops.mesh.primitive_cylinder_add,
                        loc=(0, 0, h / 2), scale=(0.14, 0.14, h / 2))
    elif prop_name == "brazier":
        parts.append(add_obj("bowl", bpy.ops.mesh.primitive_cone_add,
                             loc=(0, 0, 0.85), rot=(math.pi, 0, 0),
                             scale=(0.42, 0.42, 0.3), mat=metal))
        for i in range(3):
            a = i * math.tau / 3
            parts.append(add_obj("leg%d" % i, bpy.ops.mesh.primitive_cylinder_add,
                                 loc=(math.cos(a) * 0.25, math.sin(a) * 0.25, 0.35),
                                 rot=(0.3 * math.sin(a), 0.3 * math.cos(a), 0),
                                 scale=(0.045, 0.045, 0.38), mat=metal))
        parts.append(add_obj("coals", bpy.ops.mesh.primitive_ico_sphere_add,
                             loc=(0, 0, 1.02), scale=(0.26, 0.26, 0.14), mat=glow))
        proxy = add_obj(prop_name + "-col", bpy.ops.mesh.primitive_cylinder_add,
                        loc=(0, 0, 0.6), scale=(0.45, 0.45, 0.6))
    elif prop_name == "crate":
        s = 0.55 + rnd.uniform(-0.05, 0.08)
        parts.append(add_obj("box", bpy.ops.mesh.primitive_cube_add,
                             loc=(0, 0, s), scale=(s, s, s), mat=wood))
        for i, off in enumerate((-s * 0.6, s * 0.6)):
            parts.append(add_obj("slat%d" % i, bpy.ops.mesh.primitive_cube_add,
                                 loc=(off, 0, s * 1.9), scale=(s * 0.18, s * 1.02, s * 0.12),
                                 mat=wood))
        proxy = add_obj(prop_name + "-col", bpy.ops.mesh.primitive_cube_add,
                        loc=(0, 0, s), scale=(s * 1.02, s * 1.02, s * 1.02))
    elif prop_name == "barrel":
        r = 0.34 + rnd.uniform(-0.03, 0.04)
        parts.append(add_obj("body", bpy.ops.mesh.primitive_cylinder_add,
                             loc=(0, 0, 0.55), scale=(r, r, 0.55), mat=wood))
        for i, z in enumerate((0.25, 0.85)):
            parts.append(add_obj("band%d" % i, bpy.ops.mesh.primitive_cylinder_add,
                                 loc=(0, 0, z), scale=(r * 1.06, r * 1.06, 0.045), mat=metal))
        proxy = add_obj(prop_name + "-col", bpy.ops.mesh.primitive_cylinder_add,
                        loc=(0, 0, 0.55), scale=(r * 1.05, r * 1.05, 0.57))
    elif prop_name == "bookstack":
        z = 0.0
        for i in range(5):
            w = 0.34 - i * 0.03 + rnd.uniform(-0.02, 0.02)
            parts.append(add_obj("book%d" % i, bpy.ops.mesh.primitive_cube_add,
                                 loc=(rnd.uniform(-0.05, 0.05), rnd.uniform(-0.05, 0.05), z + 0.035),
                                 rot=(0, 0, rnd.uniform(-0.4, 0.4)),
                                 scale=(w, w * 0.72, 0.035),
                                 mat=cloth if i % 2 else stone))
            z += 0.075
        parts.append(add_obj("open_l", bpy.ops.mesh.primitive_cube_add,
                             loc=(0.3, 0, z + 0.02), rot=(0, -0.35, 0.3),
                             scale=(0.16, 0.22, 0.015), mat=stone))
        parts.append(add_obj("open_r", bpy.ops.mesh.primitive_cube_add,
                             loc=(0.46, 0.08, z + 0.02), rot=(0, 0.35, 0.3),
                             scale=(0.16, 0.22, 0.015), mat=stone))
        proxy = add_obj(prop_name + "-col", bpy.ops.mesh.primitive_cube_add,
                        loc=(0.1, 0, z / 2), scale=(0.3, 0.26, max(0.1, z / 2)))
    elif prop_name == "rune_stele":
        h = 1.7 + rnd.uniform(-0.2, 0.2)
        parts.append(add_obj("slab", bpy.ops.mesh.primitive_cube_add,
                             loc=(0, 0, h / 2), scale=(0.34, 0.12, h / 2), mat=stone))
        parts.append(add_obj("cap", bpy.ops.mesh.primitive_cone_add,
                             loc=(0, 0, h + 0.16), scale=(0.36, 0.14, 0.2), mat=stone))
        parts.append(add_obj("rune", bpy.ops.mesh.primitive_cube_add,
                             loc=(0, -0.125, h * 0.62), scale=(0.16, 0.012, 0.3), mat=glow))
        proxy = add_obj(prop_name + "-col", bpy.ops.mesh.primitive_cube_add,
                        loc=(0, 0, h / 2), scale=(0.36, 0.14, h / 2 + 0.2))
    else:
        raise ValueError("unknown prop " + prop_name)

    body = join_objects(parts, prop_name)
    return body, proxy


def tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def main():
    os.makedirs(OUTDIR, exist_ok=True)
    rnd = random.Random(SEED)
    pal = PALETTES[BIOME]
    reset_scene()
    props = ["lantern_post", "brazier", "crate", "barrel", "bookstack", "rune_stele"]
    report = []
    for idx, prop_name in enumerate(props):
        reset_scene()
        rnd = random.Random(SEED + idx * 101)  # fixed seeds: python hash() is salted
        body, proxy = build_prop(prop_name, pal, rnd)
        bpy.ops.object.select_all(action='DESELECT')
        body.select_set(True)
        proxy.select_set(True)
        path = os.path.join(OUTDIR, "prop_%s_%s.glb" % (prop_name, BIOME))
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB')
        report.append((prop_name, tris(body), tris(proxy), os.path.getsize(path)))
    print("PROP_KIT %s:" % BIOME)
    for name, t, ct, size in report:
        print("  prop_%s_%s  tris=%d col_tris=%d bytes=%d" % (BIOME, name, t, ct, size))


if __name__ == "__main__":
    main()