# Dumplings-besättningen (Pace 5 steg 2).
# Bygg om: blender -b --python tools/blender/dumpling.py -- assets/models [--preview mapp]
#
# Tre objekt i riktiga mått (meter, en Dumpling är ca 15 cm bred och 13 cm hög):
#   dumpling – bao-kroppen med veck som vrider sig upp mot en knut, och ansiktet framtill
#   hat      – kaptenens trekantshatt (sitter på knuten, samma origo som kroppen)
#   butter   – ett smörpaket med pappersomslag (Smörets besättning, Pace 25)
# Ansiktet tittar framåt (+Y i Blender = -Z i Godot). Materialnamnen läses av
# scripts/dumpling_crew.gd: "dough", "fold" och "hat" färgas om per Dumpling.
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from common import (box, cylinder, export_glb, loft, material, new_object, out_dir,  # noqa: E402
                    render_preview, reset, sphere)

reset()

# --- Material -----------------------------------------------------------------
M = {
    "dough": material("dough", (0.96, 0.9, 0.78), rough=0.85),     # färgas om i spelet
    "fold": material("fold", (0.86, 0.79, 0.67), rough=0.85),      # vecken (lite mörkare deg)
    "eye": material("eye", (0.08, 0.06, 0.05), rough=0.3),
    "shine": material("shine", (1.0, 1.0, 1.0), rough=0.2, emission=0.6),  # glans i ögonen
    "mouth": material("mouth", (0.35, 0.12, 0.1), rough=0.6),
    "cheek": material("cheek", (0.98, 0.62, 0.6), rough=0.9),
    "hat": material("hat", (0.08, 0.07, 0.07), rough=0.7),         # färgas om (pirater: mörkröd)
    "hat_trim": material("hat_trim", (0.95, 0.74, 0.3), rough=0.4),
    "butter": material("butter", (0.98, 0.88, 0.45), rough=0.5),
    "paper": material("paper", (0.97, 0.95, 0.9), rough=0.9),
    "ink": material("ink", (0.36, 0.52, 0.82), rough=0.9),          # blå rand på smörpappret
}


def place(verts, m):
    """Flyttar/vrider punkter med en matris."""
    for v in verts:
        v.co = m @ v.co


def smooth_profile(points, steps=6):
    """Mjuk kurva genom punkterna (Catmull-Rom)."""
    out = []
    pts = [points[0]] + points + [points[-1]]
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = (Vector(p) for p in pts[i - 1:i + 3])
        for s in range(steps):
            t = s / steps
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(Vector(points[-1]))
    return out


# --- Kroppen ----------------------------------------------------------------------
# Profilen (radie, höjd) från botten upp till knuten: platt undersida, runda sidor och en
# topp som samlas ihop.
PROFILE = smooth_profile([(0.0, 0.0), (0.05, 0.001), (0.07, 0.012), (0.077, 0.034), (0.075, 0.056),
                          (0.065, 0.08), (0.047, 0.1), (0.028, 0.113), (0.013, 0.12), (0.0, 0.123)], steps=3)
PLEATS = 9            # antal veck
SEGS = PLEATS * 5     # punkter runt kroppen
FOLD_START = 0.062    # vecken börjar här (höjd)


def body_point(r, z, a):
    """En punkt på kroppen: vecken bucklar ut radien och vrider sig mot toppen."""
    k = max(0.0, (z - FOLD_START) / (0.123 - FOLD_START))   # 0 vid veckens start, 1 i toppen
    twist = 0.55 * k * k
    ridge = math.cos(PLEATS * (a + twist))
    rr = r * (1.0 + 0.11 * k ** 0.8 * ridge)
    zz = z + 0.004 * k * ridge
    return Vector((rr * math.cos(a), rr * math.sin(a), zz)), k, ridge


def face_surface(x, z):
    """Var framsidan (+Y) av kroppen är vid sidled x och höjd z (ingen veckbuckla där)."""
    for (r0, z0), (r1, z1) in zip(PROFILE, PROFILE[1:]):
        if z0 <= z <= z1 or z1 <= z <= z0:
            t = 0.0 if z1 == z0 else (z - z0) / (z1 - z0)
            r = r0 + (r1 - r0) * t
            return Vector((x, math.sqrt(max(r * r - x * x, 0.0)), z))
    return Vector((x, 0.0, z))


def build_dumpling():
    bm = bmesh.new()
    rings = []
    for (r, z) in PROFILE[1:-1]:
        ring = []
        for i in range(SEGS):
            a = 2.0 * math.pi * i / SEGS
            p, k, ridge = body_point(r, z, a)
            ring.append((bm.verts.new(p), k, ridge))
        rings.append(ring)
    bottom = bm.verts.new((0, 0, 0))
    top = bm.verts.new((0, 0, PROFILE[-1][1]))
    for i in range(SEGS):
        j = (i + 1) % SEGS
        bm.faces.new((bottom, rings[0][j][0], rings[0][i][0])).material_index = 0
        for n in range(len(rings) - 1):
            f = bm.faces.new((rings[n][i][0], rings[n][j][0], rings[n + 1][j][0], rings[n + 1][i][0]))
            # Toppen kring knuten är lite mörkare deg
            f.material_index = 1 if rings[n + 1][i][1] > 0.9 else 0
        bm.faces.new((rings[-1][i][0], rings[-1][j][0], top)).material_index = 1
    # Knuten på toppen: en liten vriden bulle
    knot = sphere(bm, (0, 0, 0.124), 0.016, mat=1, scale=(1.0, 1.0, 0.75), segs=10, rings=5)
    for v in knot:
        a = math.atan2(v.co.y, v.co.x)
        h = (v.co.z - 0.124) / 0.012
        s = 1.0 + 0.18 * math.cos(4 * (a + 0.8 * h)) * max(0.0, 1.0 - abs(h))
        v.co.x *= s
        v.co.y *= s
    # Ögon: blanka ovala prickar med en vit glans
    for x in (-0.023, 0.023):
        p = face_surface(x, 0.064)
        n = Vector((p.x, p.y, 0)).normalized()
        eye = sphere(bm, (0, 0, 0), 0.0085, mat=2, scale=(0.85, 0.45, 1.25), segs=10, rings=6)
        place(eye, Matrix.Translation(p - n * 0.0015) @ Matrix.Rotation(math.atan2(n.x, n.y), 4, "Z").inverted())
        sphere(bm, p + n * 0.0035 + Vector((-0.003, 0, 0.004)), 0.0026, mat=3, segs=6, rings=4)
    # Munnen: ett litet leende (rör längs en båge)
    pts = []
    for s in range(6):
        t = -1.0 + 2.0 * s / 5
        p = face_surface(t * 0.009, 0.047 + 0.004 * t * t)
        pts.append(p + Vector((0, 0.001, 0)))
    for a, b in zip(pts, pts[1:]):
        cylinder(bm, a, b, 0.0019, 0.0019, segs=5, mat=4, cap=False)
    for p in (pts[0], pts[-1]):
        sphere(bm, p, 0.0019, mat=4, segs=5, rings=3)
    # Rosa kinder: platta ovaler på ytan
    for x in (-0.045, 0.045):
        p = face_surface(x, 0.05)
        n = Vector((p.x, p.y, 0)).normalized()
        cheek = sphere(bm, (0, 0, 0), 0.012, mat=5, scale=(1.0, 0.22, 0.65), segs=10, rings=5)
        place(cheek, Matrix.Translation(p) @ Matrix.Rotation(-math.atan2(n.x, n.y), 4, "Z"))
    return new_object("dumpling", bm, [M["dough"], M["fold"], M["eye"], M["shine"], M["mouth"], M["cheek"]],
                      smooth_angle=60.0)


# --- Kaptenens trekantshatt ------------------------------------------------------
HAT_Z = 0.11  # brättets höjd (sitter på knuten)


def build_hat():
    bm = bmesh.new()
    n = 42
    sections = []
    trim_path = []
    for i in range(n + 1):
        a = 2.0 * math.pi * i / n
        # Tre hörn (ett rakt fram, +Y): där är brättet längre och nere, emellan uppvikt
        c = abs(math.cos(1.5 * (a - math.pi / 2.0)))
        corner = c ** 6
        r_out = 0.052 + 0.018 * corner
        up = 0.032 * (1.0 - corner) ** 1.5
        d = Vector((math.cos(a), math.sin(a), 0))
        inner = 0.03
        lift = lambda r: HAT_Z + up * ((r - inner) / (r_out - inner)) ** 1.6  # noqa: E731
        p_in_b = d * inner + Vector((0, 0, HAT_Z - 0.002))
        p_out_b = d * r_out + Vector((0, 0, lift(r_out) - 0.002))
        p_out_t = d * (r_out + 0.0015) + Vector((0, 0, lift(r_out) + 0.002))
        p_mid_t = d * ((inner + r_out) / 2) + Vector((0, 0, lift((inner + r_out) / 2) + 0.003))
        p_in_t = d * inner + Vector((0, 0, HAT_Z + 0.003))
        sections.append([p_in_b, p_out_b, p_out_t, p_mid_t, p_in_t])
        trim_path.append(d * (r_out + 0.0005) + Vector((0, 0, lift(r_out) + 0.0035)))
    loft(bm, sections, [0, 0, 0, 0, 0], closed=True)
    # Kullen: en rundad kupol
    crown = sphere(bm, (0, 0, HAT_Z), 0.033, mat=0, scale=(1.0, 0.95, 0.95), segs=16, rings=8)
    bmesh.ops.delete(bm, geom=[v for v in crown if v.co.z < HAT_Z - 0.001], context="VERTS")
    # Guldkant längs brättet och en guldknapp fram
    for a, b in zip(trim_path, trim_path[1:]):
        cylinder(bm, a, b, 0.0022, 0.0022, segs=5, mat=1, cap=False)
    sphere(bm, (0, 0.034, HAT_Z + 0.017), 0.0055, mat=1, scale=(1.0, 0.5, 1.0), segs=10, rings=6)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    return new_object("hat", bm, [M["hat"], M["hat_trim"]], smooth_angle=50.0)


# --- Smörpaketet ------------------------------------------------------------------
def build_butter():
    bm = bmesh.new()
    box(bm, (0, 0, 0.05), (0.12, 0.09, 0.1), mat=0, bevel=0.012)
    # Pappret runt bakre halvan, med en blå rand och en vikt flik
    box(bm, (0, -0.014, 0.05), (0.124, 0.066, 0.104), mat=1, bevel=0.012)
    box(bm, (0, -0.014, 0.05), (0.125, 0.012, 0.105), mat=2, bevel=0.004)
    flap = box(bm, (0, 0.0215, 0.098), (0.1, 0.006, 0.012), mat=1)
    place(flap, Matrix.Translation((0, 0.0215, 0.098)) @ Matrix.Rotation(0.5, 4, "X")
          @ Matrix.Translation((0, -0.0215, -0.098)))
    # Ansikte på den gula framsidan (lite surt – de vaktar fyrarna)
    for x in (-0.024, 0.024):
        sphere(bm, (x, 0.0445, 0.066), 0.008, mat=3, scale=(0.85, 0.4, 1.2), segs=12, rings=8)
        sphere(bm, (x - 0.003, 0.048, 0.07), 0.0024, mat=4, segs=8, rings=5)
        # Bistra ögonbryn
        s = 1 if x > 0 else -1
        cylinder(bm, (x - 0.008 * s, 0.046, 0.082), (x + 0.008 * s, 0.046, 0.078), 0.0018, 0.0018, segs=6, mat=3)
    cylinder(bm, (-0.01, 0.0455, 0.044), (0.01, 0.0455, 0.044), 0.0019, 0.0019, segs=6, mat=5)
    return new_object("butter", bm, [M["butter"], M["paper"], M["ink"], M["eye"], M["shine"], M["mouth"]],
                      smooth_angle=40.0)


dumpling = build_dumpling()
hat = build_hat()
butter = build_butter()

out = out_dir()
export_glb(os.path.join(out, "dumpling.glb"))

if "--preview" in sys.argv:
    prev = sys.argv[sys.argv.index("--preview") + 1]
    os.makedirs(prev, exist_ok=True)
    butter.location.x = 0.2
    dumpling2 = dumpling.copy()
    dumpling2.location.x = -0.2
    bpy = __import__("bpy")
    bpy.context.scene.collection.objects.link(dumpling2)
    render_preview(os.path.join(prev, "dumpling.png"), target=(0, 0, 0.07), dist=0.75,
                   angles=((20, 15), (160, 25), (90, 5), (0, 70)), size=(800, 500))
