# Spelarens piratskepp med hjul (Pace 5 steg 1).
# Bygg om: blender -b --python tools/blender/player_ship.py -- assets/models
#
# Modellen har samma mått och delar som skadesystemet i scripts/ship.gd (Pace 17):
# objekten heter som delarna (hull_front, hull_back, mast_lower, mast_upper, sail, rudder,
# cannons_left, cannons_right) plus ett hjul ("wheel") som spelet sätter på fyra ställen.
# Materialnamnen läses av spelet: "hull" och "hull_low" färgas med skeppets skrovfärg och
# "sail" med seglets färg (så att fiender och factions får sina färger).
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
from common import (box, cylinder, export_glb, loft, material, new_object, out_dir,  # noqa: E402
                    render_preview, reset, sphere)

reset()

# --- Material -----------------------------------------------------------------
M = {
    "hull": material("hull", (0.45, 0.3, 0.18)),          # färgas om i spelet
    "hull_low": material("hull_low", (0.3, 0.2, 0.12)),   # under vattenlinjen (mörkare skrovfärg)
    "trim": material("trim", (0.3, 0.2, 0.12)),           # mörkt trä: reling, list, mast
    "deck": material("deck", (0.66, 0.48, 0.3)),          # ljust plankdäck
    "seam": material("seam", (0.36, 0.24, 0.14)),         # fogar mellan däcksplankorna
    "cabin": material("cabin", (0.58, 0.4, 0.24)),
    "roof": material("roof", (0.62, 0.2, 0.16)),          # rött tak på hytten
    "window": material("window", (1.0, 0.82, 0.45), emission=1.5),
    "gold": material("gold", (0.95, 0.74, 0.3), rough=0.4),
    "iron": material("iron", (0.13, 0.13, 0.15), rough=0.5),
    "port": material("port", (0.08, 0.06, 0.05)),         # mörka kanonportar
    "sail": material("sail", (0.94, 0.92, 0.86)),         # färgas om i spelet
    "flag": material("flag", (0.86, 0.27, 0.22)),
    "rubber": material("rubber", (0.12, 0.12, 0.12)),
    "hub": material("hub", (0.78, 0.56, 0.3)),
}

DECK = 0.76  # däckets höjd (besättningen står här)


def interp(table, y):
    """Linjär interpolation i en tabell [(y, värde), …]."""
    for (y0, v0), (y1, v1) in zip(table, table[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0)
            return v0 + (v1 - v0) * t
    return table[0][1] if y < table[0][0] else table[-1][1]


# Skrovets form längs skeppet (Y framåt): halva bredden, relingens höjd och kölen
WIDTH = [(-2.55, 0.98), (-2.3, 1.06), (-1.6, 1.2), (1.6, 1.2), (2.3, 1.08), (2.85, 0.82), (3.3, 0.48), (3.65, 0.07)]
TOP = [(-2.55, 1.12), (-2.3, 1.07), (-1.6, 0.98), (-0.8, 0.95), (0.0, 0.94), (0.8, 0.95), (1.6, 0.98),
       (2.3, 1.05), (2.85, 1.14), (3.3, 1.24), (3.65, 1.32)]
BOTTOM = [(-2.55, -0.05), (-2.3, -0.2), (-1.6, -0.3), (1.6, -0.28), (2.3, -0.18), (2.85, 0.0), (3.3, 0.25), (3.65, 0.55)]


def section(y):
    """Ett tvärsnitt av skrovet: utsidan runt kölen, relingen och insidan ned till däck."""
    w, top, bot = interp(WIDTH, y), interp(TOP, y), interp(BOTTOM, y)
    h = top - bot
    wi = max(w - 0.1, 0.012)  # insidan av relingen
    right = [(w, top), (w * 1.05, bot + 0.62 * h), (w, bot + 0.36 * h), (w * 0.78, bot + 0.1 * h), (w * 0.4, bot)]
    pts = right + [(0.0, bot - 0.05)] + [(-x, z) for x, z in reversed(right)]
    pts += [(-wi, top), (-wi, DECK), (wi, DECK), (wi, top)]
    return [(x, y, z) for x, z in pts]


# Material för ytan mellan punkt i och i+1 i tvärsnittet
SECTION_MATS = ["hull", "hull", "hull_low", "hull_low", "hull_low", "hull_low", "hull_low", "hull_low",
                "hull", "hull", "trim", "trim", "deck", "trim", "trim"]
MAT_ORDER = list(M.keys())


def mi(name):
    return MAT_ORDER.index(name)


def hull_half(name, stations, cap_first, cap_last, extra):
    bm = bmesh.new()
    rings = loft(bm, [section(y) for y in stations], [mi(m) for m in SECTION_MATS])
    for ring, cap in ((rings[0], cap_first), (rings[-1], cap_last)):
        if cap:
            f = bm.faces.new(ring if ring is rings[-1] else list(reversed(ring)))
            f.material_index = mi("hull")
    extra(bm, stations[0], stations[-1])
    return new_object(name, bm, list(M.values()))


def wale(bm, y0, y1):
    """En list längs skrovets sidor strax under relingen."""
    ys = [y for y in (-2.55, -2.3, -1.6, -0.8, 0.0, 0.8, 1.6, 2.3, 2.85, 3.3) if y0 <= y <= y1]
    for side in (-1, 1):
        secs = []
        for y in ys:
            w, top = interp(WIDTH, y), interp(TOP, y)
            z = top - 0.2
            x = side * (w * 1.04 + 0.01)
            secs.append([(x, y, z - 0.05), (x + side * 0.06, y, z - 0.04), (x + side * 0.06, y, z + 0.04), (x, y, z + 0.05)])
        if side < 0:
            secs = [list(reversed(s)) for s in secs]
        loft(bm, secs, [mi("trim")] * 4)


def deck_seams(bm, y0, y1):
    """Mörka fogar mellan däcksplankorna (syns uppifrån)."""
    x = -0.99
    while x < 1.0:
        ys = [y0 + (y1 - y0) * i / 60.0 for i in range(61)]
        inside = [y for y in ys if interp(WIDTH, y) - 0.1 > abs(x) + 0.04]
        if len(inside) > 1:
            a, b = min(inside), max(inside)
            box(bm, (x, (a + b) / 2, DECK + 0.004), (0.022, b - a, 0.008), mi("seam"))
        x += 0.22


def gun_ports(bm, y0, y1):
    for y in (-1.4, 0.0, 1.4):
        if y0 <= y <= y1 and not (y == 0.0 and y0 < 0.0):
            for side in (-1, 1):
                w = interp(WIDTH, y)
                box(bm, (side * (w * 1.04 + 0.005), y, 0.72), (0.03, 0.34, 0.26), mi("port"))


# Hjulhusens mitt i höjdled: där hjulen står när skeppet vilar på marken. Fjädringen i ship.gd
# trycks då ihop från 0,55 till ca 0,24, så hjulen sitter på -0,34 (inte på -0,65 som när de
# hänger fritt i luften eller vattnet).
ARCH_Z = -0.34


def wheel_arch(bm, y):
    """Hjulhus: en halv båge (med tjocklek) över hjulet på varje sida."""
    n = 10
    outer = [(math.cos(math.pi * i / (n - 1)) * 0.62, math.sin(math.pi * i / (n - 1)) * 0.62) for i in range(n)]
    inner = [(c * 0.54 / 0.62, s_ * 0.54 / 0.62) for c, s_ in outer]
    prof = outer + list(reversed(inner))  # runt bågens tvärsnitt
    for side in (-1, 1):
        xs = (1.12, 1.6) if side > 0 else (-1.6, -1.12)
        secs = [[(x, y + c, ARCH_Z + s_) for c, s_ in prof] for x in xs]
        rings = loft(bm, secs, [mi("trim")] * len(prof))
        for ring, flip in ((rings[0], True), (rings[1], False)):
            for i in range(n - 1):
                q = [ring[i], ring[i + 1], ring[2 * n - 2 - i], ring[2 * n - 1 - i]]
                f = bm.faces.new(list(reversed(q)) if flip else q)
                f.material_index = mi("trim")


def back_extras(bm, y0, y1):
    wale(bm, y0, y1)
    deck_seams(bm, y0, y1)
    gun_ports(bm, y0, y1)
    wheel_arch(bm, -1.8)
    # Hytten i aktern: kaptenen står på taket (höjd 1.6)
    box(bm, (0, -1.7, (DECK + 1.56) / 2), (1.7, 1.3, 1.56 - DECK), mi("cabin"), bevel=0.03)
    box(bm, (0, -1.7, 1.59), (1.9, 1.5, 0.07), mi("roof"), bevel=0.02)
    for x in (-0.86, 0.86):  # fönster på sidorna
        for y in (-2.05, -1.4):
            box(bm, (x * 1.0, y, 1.17), (0.03, 0.26, 0.24), mi("window"))
    box(bm, (0, -1.045, 1.1), (0.4, 0.03, 0.56), mi("trim"))          # dörr framåt
    box(bm, (0.12, -1.03, 1.1), (0.05, 0.03, 0.05), mi("gold"))       # handtag
    # Akterspegeln: tre fönster med guldram
    for x in (-0.45, 0.0, 0.45):
        box(bm, (x, -2.565, 0.72), (0.3, 0.04, 0.26), mi("gold"))
        box(bm, (x, -2.58, 0.72), (0.22, 0.03, 0.18), mi("window"))
    # Lykta i aktern
    cylinder(bm, (0, -2.45, 1.1), (0, -2.45, 1.75), 0.035, 0.035, 6, mi("trim"))
    sphere(bm, (0, -2.45, 1.85), 0.12, mi("window"), segs=8, rings=6)
    cylinder(bm, (0, -2.45, 1.95), (0, -2.45, 2.02), 0.1, 0.02, 8, mi("iron"))
    # Räcke runt hyttaket
    for x in (-0.88, 0.88):
        for y in (-2.3, -1.7, -1.1):
            cylinder(bm, (x, y, 1.62), (x, y, 1.85), 0.025, 0.025, 6, mi("trim"))
        cylinder(bm, (x, -2.32, 1.85), (x, -1.08, 1.85), 0.03, 0.03, 6, mi("trim"))
    # Tunnor på däck
    for x, y in ((0.78, -0.7), (0.55, -0.75)):
        cylinder(bm, (x, y, DECK), (x, y, DECK + 0.36), 0.15, 0.15, 10, mi("cabin"))
        cylinder(bm, (x, y, DECK + 0.12), (x, y, DECK + 0.15), 0.158, 0.158, 10, mi("iron"), cap=False)


def front_extras(bm, y0, y1):
    wale(bm, y0, y1)
    deck_seams(bm, y0, y1)
    gun_ports(bm, y0, y1)
    wheel_arch(bm, 1.8)
    # Lucka mitt på däck
    box(bm, (0, 1.05, DECK + 0.05), (0.62, 0.5, 0.1), mi("trim"), bevel=0.02)
    for i in range(3):
        box(bm, (0, 0.9 + i * 0.15, DECK + 0.105), (0.54, 0.05, 0.01), mi("seam"))
    # Låda på däck
    box(bm, (-0.62, 1.3, DECK + 0.15), (0.3, 0.3, 0.3), mi("cabin"), bevel=0.02)
    # Bogspröt och en guldkula längst fram
    cylinder(bm, (0, 3.2, 1.15), (0, 4.45, 1.62), 0.07, 0.04, 8, mi("trim"))
    sphere(bm, (0, 3.66, 1.3), 0.1, mi("gold"), segs=10, rings=6)


hull_half("hull_back", [-2.55, -2.3, -1.6, -0.8, 0.0], True, False, back_extras)
hull_half("hull_front", [0.0, 0.8, 1.6, 2.3, 2.85, 3.3, 3.65], False, True, front_extras)

# --- Kanoner: tre på varje sida, där bredsidan skjuter ifrån --------------------
for name, side in (("cannons_left", -1), ("cannons_right", 1)):
    bm = bmesh.new()
    for y in (-1.4, 0.0, 1.4):
        box(bm, (side * 0.88, y, DECK + 0.1), (0.36, 0.3, 0.2), mi("trim"), bevel=0.02)   # lavett
        cylinder(bm, (side * 0.78, y, 0.98), (side * 1.5, y, 0.98), 0.1, 0.08, 10, mi("iron"))
        cylinder(bm, (side * 1.46, y, 0.98), (side * 1.52, y, 0.98), 0.1, 0.1, 10, mi("iron"))
        sphere(bm, (side * 0.74, y, 0.98), 0.07, mi("iron"), segs=8, rings=5)
    new_object(name, bm, list(M.values()))

# --- Roder i aktern -----------------------------------------------------------
bm = bmesh.new()
box(bm, (0, -2.85, 0.05), (0.12, 0.62, 0.9), mi("trim"), bevel=0.04)
box(bm, (0, -2.6, 0.62), (0.16, 0.16, 0.12), mi("iron"))
new_object("rudder", bm, list(M.values()), origin=(0, -2.85, 0.05))

# --- Masten i två delar, rår och mastkorg -------------------------------------
MAST_Y = 0.4
bm = bmesh.new()
cylinder(bm, (0, MAST_Y, DECK - 0.1), (0, MAST_Y, 3.12), 0.14, 0.115, 12, mi("trim"))
cylinder(bm, (-1.5, MAST_Y - 0.12, 2.3), (1.5, MAST_Y - 0.12, 2.3), 0.05, 0.05, 8, mi("trim"))    # nedre rå
cylinder(bm, (0, MAST_Y, 3.0), (0, MAST_Y, 3.22), 0.36, 0.4, 14, mi("trim"))                    # mastkorg
cylinder(bm, (0, MAST_Y, 3.22), (0, MAST_Y, 3.26), 0.42, 0.42, 14, mi("gold"), cap=False)
new_object("mast_lower", bm, list(M.values()), origin=(0, MAST_Y, 1.85))
bm = bmesh.new()
cylinder(bm, (0, MAST_Y, 3.12), (0, MAST_Y, 5.65), 0.105, 0.08, 10, mi("trim"))
cylinder(bm, (-1.35, MAST_Y - 0.1, 4.9), (1.35, MAST_Y - 0.1, 4.9), 0.045, 0.045, 8, mi("trim"))  # övre rå
sphere(bm, (0, MAST_Y, 5.7), 0.08, mi("gold"), segs=8, rings=5)
# Vimpel som fladdrar ut bakåt
segs = 6
for i in range(segs):
    t0, t1 = i / segs, (i + 1) / segs
    h0, h1 = 0.22 * (1 - t0), 0.22 * (1 - t1)
    wv = lambda t: 0.06 * math.sin(t * math.pi * 2.0)  # noqa: E731
    quad = [(wv(t0), MAST_Y - 0.08 - t0 * 0.9, 5.5 - h0 / 2), (wv(t1), MAST_Y - 0.08 - t1 * 0.9, 5.5 - h1 / 2),
            (wv(t1), MAST_Y - 0.08 - t1 * 0.9, 5.5 + h1 / 2), (wv(t0), MAST_Y - 0.08 - t0 * 0.9, 5.5 + h0 / 2)]
    for vs in (quad, list(reversed(quad))):
        f = bm.faces.new([bm.verts.new(p) for p in vs])
        f.material_index = mi("flag")
new_object("mast_upper", bm, list(M.values()), origin=(0, MAST_Y, 4.35))

# --- Seglet: buktar framåt i vinden -------------------------------------------
bm = bmesh.new()
NX, NZ = 12, 8
z0, z1 = 2.34, 4.86
grid = {}
for layer, off in ((0, 0.0), (1, -0.03)):
    for j in range(NZ + 1):
        v = j / NZ
        z = z0 + (z1 - z0) * v
        half = 1.42 - 0.12 * v  # lite smalare upptill
        for i in range(NX + 1):
            u = i / NX * 2.0 - 1.0
            bulge = 0.38 * (1.0 - u * u) * math.sin(math.pi * (0.15 + 0.85 * v))
            grid[(layer, i, j)] = bm.verts.new((u * half, MAST_Y - 0.1 + bulge + off, z))
for layer in (0, 1):
    for j in range(NZ):
        for i in range(NX):
            q = [grid[(layer, i, j)], grid[(layer, i + 1, j)], grid[(layer, i + 1, j + 1)], grid[(layer, i, j + 1)]]
            f = bm.faces.new(q if layer == 0 else list(reversed(q)))
            f.material_index = mi("sail")
new_object("sail", bm, list(M.values()), origin=(0, 0.3, 3.6), smooth_angle=80.0)

# --- Hjulet (spelet sätter det på fyra ställen och snurrar det) ----------------
bm = bmesh.new()
cylinder(bm, (-0.15, 0, 0), (0.15, 0, 0), 0.45, 0.45, 18, mi("rubber"))
for x in (-0.152, 0.152):
    cylinder(bm, (x * 0.99, 0, 0), (x * 1.04, 0, 0), 0.3, 0.3, 14, mi("hub"))
    cylinder(bm, (x * 1.04, 0, 0), (x * 1.3, 0, 0), 0.09, 0.07, 10, mi("gold"))
for k in range(5):  # ekrar, så att man ser att hjulet snurrar
    a = 2.0 * math.pi * k / 5
    for x in (-0.165, 0.165):
        cylinder(bm, (x, 0, 0), (x, math.cos(a) * 0.38, math.sin(a) * 0.38), 0.035, 0.03, 6, mi("trim"))
new_object("wheel", bm, list(M.values()), smooth_angle=50.0)

# --- Ut: .glb till spelet och förhandsbilder ----------------------------------
out = out_dir()
export_glb(os.path.join(out, "player_ship.glb"))
if "--preview" in sys.argv:
    preview_dir = sys.argv[sys.argv.index("--preview") + 1]
    # Hjulen på plats i förhandsbilden (i spelet sätts de ut av ship.gd)
    import bpy
    src = bpy.data.objects["wheel"]
    for x, y in ((-1.375, 1.8), (1.375, 1.8), (-1.375, -1.8), (1.375, -1.8)):
        c = src.copy()
        c.location = (x, y, -0.65)
        bpy.context.scene.collection.objects.link(c)
    src.hide_render = True
    render_preview(os.path.join(preview_dir, "ship_preview.png"), target=(0, 0.4, 1.6), dist=13.0,
                   angles=((35, 22), (-140, 30), (90, 5), (0, 80)))
