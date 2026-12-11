# Gemensamma hjälpfunktioner för Blender-skripten (Pace 5).
# Körs med: blender -b --python tools/blender/<modell>.py -- <utmapp>
#
# Koordinater: Blender har Z uppåt och skeppet pekar framåt mot +Y. glTF-exporten gör om
# det till Godots Y uppåt och -Z framåt, så modellen hamnar rätt i spelet utan att vridas.
import bpy
import bmesh
import math
import sys


def reset():
    """Tom scen."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def out_dir():
    """Utmappen (första argumentet efter --)."""
    return sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."


def srgb_to_linear(c):
    """Färger skrivs som i Godot (sRGB); Blender och glTF räknar linjärt."""
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def material(name, color, rough=0.8, emission=0.0):
    """Ett enkelt material (en färg i sRGB, som i Godot). Namnet läses av spelet: t.ex.
    "hull" och "sail" färgas om."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    color = srgb_to_linear(color)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    return m


def new_object(name, bm, mats, origin=(0, 0, 0), smooth_angle=35.0):
    """Gör ett objekt av en bmesh. `mats` = materialen i ordning (face.material_index)."""
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    for m in mats:
        me.materials.append(m)
    # Mjuka ytor men skarpa kanter
    for p in me.polygons:
        p.use_smooth = True
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth_angle))
    obj.select_set(False)
    # Objektets mittpunkt (spelet skalar t.ex. seglet kring den)
    me.transform(__import__("mathutils").Matrix.Translation([-c for c in origin]))
    obj.location = origin
    return obj


def box(bm, center, size, mat=0, bevel=0.0):
    """En låda (med avfasade kanter om bevel > 0) i en bmesh."""
    geom = bmesh.ops.create_cube(bm, size=1.0)
    verts = geom["verts"]
    for v in verts:
        v.co.x = v.co.x * size[0] + center[0]
        v.co.y = v.co.y * size[1] + center[1]
        v.co.z = v.co.z * size[2] + center[2]
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, profile=0.5, affect="EDGES",
                        material=mat)
    return verts


def cylinder(bm, start, end, r1, r2, segs=12, mat=0, cap=True):
    """En (avsmalnande) cylinder från punkt start till end."""
    from mathutils import Vector
    a, b = Vector(start), Vector(end)
    axis = (b - a).normalized()
    side = axis.orthogonal().normalized()
    up = axis.cross(side).normalized()
    rings = []
    for p, r in ((a, r1), (b, r2)):
        ring = []
        for i in range(segs):
            t = 2.0 * math.pi * i / segs
            ring.append(bm.verts.new(p + (side * math.cos(t) + up * math.sin(t)) * r))
        rings.append(ring)
    faces = []
    for i in range(segs):
        j = (i + 1) % segs
        faces.append(bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i])))
    if cap:
        faces.append(bm.faces.new(list(reversed(rings[0]))))
        faces.append(bm.faces.new(rings[1]))
    for f in faces:
        f.material_index = mat
    return faces


def sphere(bm, center, radius, mat=0, scale=(1, 1, 1), segs=12, rings=8):
    geom = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    for v in geom["verts"]:
        v.co.x = v.co.x * scale[0] + center[0]
        v.co.y = v.co.y * scale[1] + center[1]
        v.co.z = v.co.z * scale[2] + center[2]
        for f in v.link_faces:
            f.material_index = mat
    return geom["verts"]


def loft(bm, sections, mats, closed=True):
    """Spänner ytor mellan tvärsnitt (listor med punkter i samma ordning).
    mats[i] = material för ytan mellan punkt i och i+1 i tvärsnittet."""
    rings = [[bm.verts.new(p) for p in s] for s in sections]
    n = len(sections[0])
    for k in range(len(rings) - 1):
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            f = bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
            f.material_index = mats[i]
    return rings


def export_glb(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True,
                              export_yup=True, export_cameras=False, export_lights=False)


def render_preview(path, target=(0, 0, 1.5), dist=12.0, angles=((35, 30),), size=(640, 480)):
    """Renderar förhandsbilder runt modellen (vinklar i grader: (runt, uppifrån))."""
    from mathutils import Vector
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x, scene.render.resolution_y = size
    world = bpy.data.worlds.new("Himmel")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.7, 0.85, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(40), math.radians(15), math.radians(30))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("Kamera", bpy.data.cameras.new("Kamera"))
    cam.data.lens = 50
    scene.collection.objects.link(cam)
    scene.camera = cam
    t = Vector(target)
    for i, (yaw, pitch) in enumerate(angles):
        y, p = math.radians(yaw), math.radians(pitch)
        cam.location = t + Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p))) * dist
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = path.replace(".png", "_%d.png" % i)
        bpy.ops.render.render(write_still=True)
