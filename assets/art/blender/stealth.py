"""Stealth models: thief, guard, wall, waypoint, exit_pad.

Build: blender -b --factory-startup --python stealth.py -- [model ...]
Preview: blender -b --factory-startup --python stealth.py -- --preview <dir>

Sizes are in engine axes (X width, Y height, Z depth). In Blender Z is up and engine depth
runs along Blender Y; export_yup turns Blender (x, y, z) into engine (x, z, -y), so the model
front (engine +Z) is Blender -Y. Every model stands on Y = 0 with the origin at the bottom center.
"""
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ART_DIR = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

THIEF_BLUE = (0.08, 0.12, 0.35, 1.0)
THIEF_MASK = (0.85, 0.85, 0.8, 1.0)
GUARD_RED = (0.9, 0.3, 0.08, 1.0)
GUARD_LAMP = (1.0, 0.92, 0.45, 1.0)
WALL_GRAY = (0.5, 0.5, 0.5, 1.0)
WAYPOINT_YELLOW = (0.95, 0.8, 0.1, 1.0)
WAYPOINT_ARROW = (0.15, 0.12, 0.05, 1.0)
EXIT_GREEN = (0.15, 0.7, 0.25, 1.0)


# ---------------------------------------------------------------- common

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    mat.diffuse_color = color
    return mat


def mesh_object(name, bm, mat, smooth=False):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def box(width, depth, height, center=(0.0, 0.0, 0.0), bevel=0.0):
    """Box in Blender axes: width X, depth Y, height Z, optional bevel on every edge."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(width, depth, height), verts=bm.verts)
    bmesh.ops.translate(bm, vec=center, verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:] + bm.verts[:], offset=bevel, segments=1,
                        affect='EDGES', profile=0.5)
    return bm


def join(objects, name):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    result = bpy.context.view_layer.objects.active
    result.name = name
    result.data.name = name
    return result


def export(name, obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    path = os.path.join(ART_DIR, name + ".gltf")
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLTF_SEPARATE', use_selection=True,
        export_yup=True, export_apply=True, export_texcoords=False, export_normals=True,
        export_materials='EXPORT', export_draco_mesh_compression_enable=False,
        export_animations=False, export_skins=False, export_lights=False, export_cameras=False)
    print_bounds(name, obj)


def print_bounds(name, obj):
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    obj.data.calc_loop_triangles()
    tris = len(obj.data.loop_triangles)
    # Engine axes: X = x, Y = z, Z = -y
    print(f"[{name}] engine AABB X {min(xs):.3f}..{max(xs):.3f}  Y {min(zs):.3f}..{max(zs):.3f}  "
          f"Z {-max(ys):.3f}..{-min(ys):.3f}  size {max(xs)-min(xs):.3f} x {max(zs)-min(zs):.3f} x "
          f"{max(ys)-min(ys):.3f}  triangles {tris}")


# ---------------------------------------------------------------- models

def cylinder(radius, height, segments, bottom=0.0):
    """Vertical cylinder in Blender axes standing on z = bottom."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments,
                          radius1=radius, radius2=radius, depth=height)
    bmesh.ops.translate(bm, vec=(0.0, 0.0, bottom + height / 2.0), verts=bm.verts)
    return bm


def arrow(length, width, thickness, bottom):
    """Flat triangular prism pointing to Blender -Y (engine +Z), centered on the origin."""
    bm = bmesh.new()
    outline = [(0.0, -length / 2.0), (width / 2.0, length / 2.0), (-width / 2.0, length / 2.0)]
    verts = [bm.verts.new((x, y, bottom)) for x, y in outline]
    face = bm.faces.new(verts)
    bmesh.ops.reverse_faces(bm, faces=[face])
    extruded = bmesh.ops.extrude_face_region(bm, geom=[face])
    top = [v for v in extruded["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0.0, 0.0, thickness), verts=top)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def make_thief():
    """Cylinder 0.5 across, 1.0 high, dark blue; light mask box sticks out of the front (+Z)."""
    body = mesh_object("thief_body", cylinder(0.25, 1.0, 12), material("thief_body", THIEF_BLUE))
    mask = mesh_object("thief_mask", box(0.24, 0.16, 0.14, center=(0.0, -0.25, 0.8)),
                       material("thief_mask", THIEF_MASK))
    export("thief", join([body, mask], "thief"))


def make_guard():
    """Cylinder 0.6 across, 1.2 high, red-orange; a lamp visor on the top juts out to the front (+Z)."""
    body = mesh_object("guard_body", cylinder(0.3, 1.2, 16), material("guard_body", GUARD_RED))
    visor = mesh_object("guard_visor", box(0.4, 0.32, 0.08, center=(0.0, -0.3, 1.12)),
                        material("guard_lamp", GUARD_LAMP))
    export("guard", join([body, visor], "guard"))


def make_wall():
    """2.0 (X) x 1.5 (Y) x 0.2 (Z), plain box, origin at the bottom center."""
    obj = mesh_object("wall", box(2.0, 0.2, 1.5, center=(0.0, 0.0, 0.75)), material("wall", WALL_GRAY))
    export("wall", obj)


def make_waypoint():
    """Disc radius 0.25, 0.05 high in total, yellow, dark arrow on top pointing to +Z."""
    disc = mesh_object("waypoint_disc", cylinder(0.25, 0.04, 16), material("waypoint", WAYPOINT_YELLOW))
    mark = mesh_object("waypoint_arrow", arrow(0.36, 0.26, 0.01, 0.04), material("waypoint_arrow", WAYPOINT_ARROW))
    export("waypoint", join([disc, mark], "waypoint"))


def make_exit_pad():
    """1.5 x 0.05 x 1.5 green pad, origin at the bottom center."""
    obj = mesh_object("exit_pad", box(1.5, 1.5, 0.05, center=(0.0, 0.0, 0.025)), material("exit_pad", EXIT_GREEN))
    export("exit_pad", obj)


MODELS = {
    "thief": make_thief,
    "guard": make_guard,
    "wall": make_wall,
    "waypoint": make_waypoint,
    "exit_pad": make_exit_pad,
}


# ---------------------------------------------------------------- preview

PREVIEW_LAYOUT = {
    # Blender location of each model in the preview; guards face engine +Z (Blender -Y)
    "wall": [(-2.0, 2.0, 0.0), (0.0, 2.0, 0.0), (2.0, 2.0, 0.0)],
    "exit_pad": [(0.0, 3.5, 0.0)],
    "thief": [(-2.0, -0.5, 0.0)],
    "guard": [(0.0, -0.5, 0.0)],
    "waypoint": [(2.0, -0.5, 0.0), (2.0, -1.5, 0.0)],
}


def look_at(cam, target):
    direction = Vector(target) - cam.location
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()


def render_preview(out_dir):
    reset_scene()
    os.makedirs(out_dir, exist_ok=True)
    for name, locations in PREVIEW_LAYOUT.items():
        for location in locations:
            bpy.ops.import_scene.gltf(filepath=os.path.join(ART_DIR, name + ".gltf"))
            for obj in bpy.context.selected_objects:
                obj.location = location
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.color_type = 'MATERIAL'
    scene.display.shading.show_cavity = False
    scene.display.shading.show_object_outline = True
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("preview")
    world.color = (1.0, 1.0, 1.0)
    scene.world = world
    scene.view_settings.view_transform = 'Standard'
    scene.render.resolution_x = 1200
    scene.render.resolution_y = 1200
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    views = {
        "three_quarter": ((-4.5, -8.0, 5.5), (0.0, 0.8, 0.4), 'PERSP'),
        "top": ((0.0, 1.0, 20.0), (0.0, 1.0, 0.0), 'ORTHO'),
    }
    for view, (location, target, kind) in views.items():
        cam.location = location
        look_at(cam, target)
        cam.data.type = kind
        cam.data.ortho_scale = 7.5
        scene.render.filepath = os.path.join(out_dir, f"stealth_{view}.png")
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args[:1] == ["--preview"]:
        render_preview(args[1] if len(args) > 1 else os.path.join(ART_DIR, "blender", "preview"))
        return
    for name in args or MODELS:
        reset_scene()
        MODELS[name]()


main()
