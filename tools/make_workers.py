"""Builds the crew in Blender and exports one .glb per body type.

    blender --background --python tools/make_workers.py -- [output folder]

Every worker is a set of separate parts whose origins sit on their joints, so the game can animate them
and hand each one to the ragdoll. Material names are roles (team, skin, vest ...); the game colours them.
Blender axes: +Z up, the face looks along -Y. Suffix 0 is the side at -X, 1 the side at +X.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(ROOT, "models")

COLORS = {
    "team": "e8502e", "team_light": "f4795c", "team_dark": "b53a1f", "skin": "e0a577", "skin_light": "eebb92",
    "vest": "d8f23c", "stripe": "f4f6ee", "ink": "241d24", "glove": "fff2d6", "glove_dark": "d9b98a",
    "trousers": "3f5876", "trousers_dark": "33475f", "boot": "6b4a30", "sole": "2c2326", "metal": "c9d0d4",
    "hair": "5a3a26", "white": "ffffff", "lens": "8fd8e6", "gold": "f2c14b",
}

# Torso rings: height above the hip joint, half width, half depth, forward shift, squareness.
BODIES = {
    # The one everybody pictures.
    "foreman": dict(kg=95, hip=0.40, legw=0.125, legr=0.098, torso=[(-0.02, .23, .19, 0, .3), (.10, .275, .235, .015, .3), (.24, .30, .25, .025, .3), (.38, .29, .22, .005, .4), (.47, .21, .16, 0, .2), (.53, .10, .10, 0, 0)],
                    shoulder=(.27, .40), arm=.44, armr=.075, hand=1.0, head=(.215, .205, .205), neck=.03, hat=1.0, foot=1.0, nose=(.055, .05), extra=["moustache", "radio"]),
    # A stomach with a site pass.
    "barrel": dict(kg=152, hip=0.29, legw=0.17, legr=0.115, torso=[(-0.06, .30, .27, .02, .2), (.08, .44, .42, .07, .1), (.24, .485, .475, .10, .1), (.42, .42, .37, .05, .1), (.56, .28, .22, .01, .2), (.64, .12, .11, 0, 0)],
                   shoulder=(.40, .45), arm=.46, armr=.095, hand=1.12, head=(.20, .195, .185), neck=.0, hat=.92, foot=1.12, nose=(.062, .05), extra=["chin", "goatee"]),
    # Changes light bulbs without a ladder.
    "beanpole": dict(kg=66, hip=0.72, legw=0.085, legr=0.066, torso=[(-0.02, .155, .13, 0, .3), (.12, .165, .135, 0, .3), (.34, .175, .14, .0, .3), (.52, .19, .135, -.01, .4), (.62, .13, .105, -.005, .2), (.68, .06, .06, .01, 0)],
                     shoulder=(.18, .54), arm=.74, armr=.05, hand=.98, head=(.15, .16, .215), neck=.13, hat=.80, foot=1.18, nose=(.045, .11), extra=["adam", "glasses"]),
    # Mostly hat.
    "peanut": dict(kg=46, hip=0.19, legw=0.10, legr=0.08, torso=[(-0.03, .16, .145, 0, .3), (.07, .205, .185, .01, .3), (.17, .205, .18, .01, .3), (.26, .155, .13, 0, .2), (.31, .07, .07, 0, 0)],
                   shoulder=(.175, .205), arm=.27, armr=.062, hand=.92, head=(.285, .265, .235), neck=.02, hat=1.42, foot=.92, nose=(.05, .04), extra=["freckles", "teeth"]),
    # Skipped every leg day since school.
    "wardrobe": dict(kg=138, hip=0.33, legw=0.095, legr=0.072, torso=[(-0.02, .19, .16, 0, .4), (.12, .23, .19, 0, .5), (.32, .38, .26, .015, .7), (.50, .47, .28, .02, .8), (.62, .40, .22, 0, .5), (.70, .16, .13, 0, .1)],
                     shoulder=(.46, .53), arm=.62, armr=.118, hand=1.5, head=(.155, .155, .16), neck=.0, hat=.74, foot=.86, nose=(.045, .04), extra=["jaw", "tattoo"]),
    # Low centre of gravity, high opinion of tea breaks.
    "pear": dict(kg=118, hip=0.36, legw=0.205, legr=0.135, torso=[(-0.10, .34, .30, -.02, .1), (.02, .435, .39, -.02, .1), (.16, .40, .35, .0, .1), (.34, .27, .23, .01, .2), (.50, .195, .16, 0, .2), (.58, .09, .09, 0, 0)],
                 shoulder=(.215, .42), arm=.50, armr=.066, hand=.95, head=(.205, .20, .20), neck=.03, hat=.98, foot=1.3, nose=(.058, .06), extra=["beard", "muffs"]),
    # Body, neck and head were delivered as one piece.
    "egg": dict(kg=104, hip=0.44, legw=0.10, legr=0.056, torso=[(-0.08, .22, .21, .01, 0), (.08, .345, .33, .03, 0), (.28, .375, .355, .035, 0), (.48, .33, .30, .02, 0), (.66, .25, .22, .01, 0), (.76, .15, .14, 0, 0)],
                shoulder=(.345, .47), arm=.62, armr=.055, hand=1.05, head=(.20, .19, .185), neck=.0, hat=.88, foot=1.05, nose=(.07, .075), extra=["cap", "stubble"]),
    # Can tie both boots without bending down.
    "noodle": dict(kg=72, hip=0.50, legw=0.105, legr=0.062, torso=[(-0.02, .185, .15, 0, .2), (.12, .20, .165, .01, .2), (.26, .195, .155, 0, .2), (.38, .15, .125, -.01, .2), (.44, .065, .065, 0, 0)],
                   shoulder=(.175, .31), arm=.86, armr=.052, hand=1.28, head=(.175, .18, .225), neck=.07, hat=.86, foot=1.55, nose=(.06, .15), extra=["ponytail", "lash"]),
}

HAT_AT = 0.62  # The rim sits this far up the head, as a share of its half height.


# --- Mesh building ------------------------------------------------------------------------------

def material(role):
    m = bpy.data.materials.get(role)
    if m is None:
        m = bpy.data.materials.new(role)
        h = COLORS[role]
        rgb = [(int(h[i:i + 2], 16) / 255.0) ** 2.2 for i in (0, 2, 4)]
        m.diffuse_color = (*rgb, 1)
        m.use_nodes = True
        bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = (*rgb, 1)
        bsdf.inputs["Roughness"].default_value = 0.5
    return m


def make(verts, faces, role, name="piece"):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.materials.append(material(role))
    me.validate()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    return ob


def apply(ob, kind, **settings):
    mod = ob.modifiers.new(kind, kind)
    for k, v in settings.items():
        setattr(mod, k, v)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return ob


def outward(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0004)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def ring_at(rings, z):
    """Smoothly interpolated ring at a height."""
    if z <= rings[0][0]:
        return rings[0]
    if z >= rings[-1][0]:
        return rings[-1]
    i = next(k for k in range(len(rings) - 1) if rings[k + 1][0] >= z)
    a, b = rings[i], rings[i + 1]
    before, after = rings[max(0, i - 1)], rings[min(len(rings) - 1, i + 2)]
    span = b[0] - a[0]
    t = (z - a[0]) / span
    out = [z]
    for k in range(1, 5):
        ma = (b[k] - before[k]) / max(1e-6, b[0] - before[0]) * span
        mb = (after[k] - a[k]) / max(1e-6, after[0] - a[0]) * span
        out.append((2 * t ** 3 - 3 * t * t + 1) * a[k] + (t ** 3 - 2 * t * t + t) * ma + (3 * t * t - 2 * t ** 3) * b[k] + (t ** 3 - t * t) * mb)
    return tuple(out)


def on_ring(r, ang, grow=0.0):
    """Point on a ring. Angle 0 is +X, -90 degrees the front."""
    z, rx, ry, fwd, sq = r
    n = 2.0 + sq * 2.5
    c, s = math.cos(ang), math.sin(ang)
    x = math.copysign(abs(c) ** (2.0 / n), c) * (rx + grow)
    y = math.copysign(abs(s) ** (2.0 / n), s) * (ry + grow)
    return Vector((x, y - fwd, z))


def loft(rings, role, seg=32, steps=24, grow=0.0, folds=0.0, seed=1, name="loft"):
    lo, hi = rings[0][0], rings[-1][0]
    rnd = random.Random(seed)
    waves = [(rnd.uniform(18, 46), rnd.uniform(0, 6), rnd.randint(1, 3), rnd.uniform(0, 6)) for _ in range(3)]
    verts, faces = [], []
    for j in range(steps + 1):
        z = lo + (hi - lo) * j / steps
        r = ring_at(rings, z)
        for i in range(seg):
            a = math.tau * i / seg
            f = sum(math.sin(z * w * 1.6 + p + math.sin(a * k + q) * 0.9) for w, p, k, q in waves) / 3 * folds
            verts.append(on_ring(r, a, grow + f))
    for j in range(steps):
        for i in range(seg):
            k = (i + 1) % seg
            faces.append((j * seg + i, j * seg + k, (j + 1) * seg + k, (j + 1) * seg + i))
    faces.append(tuple(reversed(range(seg))))
    faces.append(tuple(steps * seg + i for i in range(seg)))
    return outward(make(verts, faces, role, name))


def ball(radii, at, role, rot=None, seg=20):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=max(8, seg // 2), radius=1)
    ob = bpy.context.object
    m = Matrix.Translation(at) @ (rot.to_4x4() if rot else Matrix()) @ Matrix.Diagonal((*radii, 1))
    ob.data.transform(m)
    ob.data.materials.append(material(role))
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def block(size, at, role, bevel=0.012, rot=None):
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.object
    ob.data.transform(Matrix.Diagonal((*size, 1)))
    ob.data.materials.append(material(role))
    apply(ob, "BEVEL", width=min(bevel, min(size) * 0.45), segments=3)
    ob.data.transform(Matrix.Translation(at) @ (rot.to_4x4() if rot else Matrix()))
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def tube(points, radii, role, seg=12, name="tube", flat=1.0):
    pts = [Vector(p) for p in points]
    verts, faces = [], []
    up = Vector((0, 0, 1))
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = d.cross(up)
        if side.length < 0.05:
            side = d.cross(Vector((0, 1, 0)))
        side.normalize()
        top = side.cross(d).normalized()
        r = radii[i] if isinstance(radii, (list, tuple)) else radii
        for s in range(seg):
            a = math.tau * s / seg
            verts.append(p + side * math.cos(a) * r * flat + top * math.sin(a) * r)
    for i in range(len(pts) - 1):
        for s in range(seg):
            k = (s + 1) % seg
            faces.append((i * seg + s, i * seg + k, (i + 1) * seg + k, (i + 1) * seg + s))
    faces.append(tuple(reversed(range(seg))))
    faces.append(tuple((len(pts) - 1) * seg + s for s in range(seg)))
    return outward(make(verts, faces, role, name))


def melt(obs, role, voxel=0.011, smooth=6, keep=0.5):
    """Fuses shapes into one soft skin, like clay pressed together."""
    ob = join(obs)
    ob.data.materials.clear()
    ob.data.materials.append(material(role))
    for p in ob.data.polygons:
        p.material_index = 0
    apply(ob, "REMESH", mode="VOXEL", voxel_size=voxel, use_smooth_shade=True)
    apply(ob, "SMOOTH", factor=0.5, iterations=smooth)
    apply(ob, "DECIMATE", ratio=keep)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def join(obs, name=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.object
    if name:
        ob.name = name
        ob.data.name = name
    return ob


BUDGET = {"torso": 3200, "head": 3800, "hat": 2300, "hips": 1500, "hand": 900, "foot": 1100, "upper": 420, "fore": 420, "thigh": 380, "shin": 520}


def part(name, obs, at):
    """Joins pieces modelled around their joint and puts the joint where it belongs."""
    ob = join(obs, name)
    limit = BUDGET.get(name.split("_")[0], 400)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if tris > limit:
        apply(ob, "DECIMATE", ratio=limit / tris)
    ob.location = at
    return ob


def bend(z, amount):
    return amount * z * z


# --- Pieces of a worker -------------------------------------------------------------------------

def torso(b):
    rings = b["torso"]
    lo, hi = rings[0][0], rings[-1][0]
    out = [loft(rings, "team", folds=0.004, seed=int(b["kg"]))]
    # Vest: a shell over the shirt with an open front and armholes.
    top = lo + (hi - lo) * 0.93
    bottom = lo + (hi - lo) * 0.13
    nu, nv = 72, 26

    def shell(z0, z1, grow, thick, role, gap):
        verts, faces = [], []
        # Each row runs from one side of the opening round the back to the other, so the edges stay clean.
        for j in range(nv + 1):
            z = z0 + (z1 - z0) * j / nv
            r = ring_at(rings, z)
            up = max(0.0, (z - bottom) / (top - bottom) - 0.4) / 0.6
            open_by = 0.10 + 0.62 * up * up * (3 - 2 * up)
            for i in range(nu + 1):
                a = -math.pi / 2 + open_by + (math.tau - 2 * open_by) * i / nu
                verts.append(on_ring(r, a, grow))
        w = nu + 1
        for j in range(nv):
            for i in range(nu):
                faces.append((j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i))
        ob = make(verts, faces, role)
        apply(ob, "SOLIDIFY", thickness=thick, offset=1.0)
        apply(ob, "BEVEL", width=thick * 0.3, segments=2, limit_method="ANGLE")
        return outward(ob)

    out.append(shell(bottom, top, 0.006, 0.02, "vest", True))
    h = top - bottom
    for at in (0.16, 0.40):
        out.append(shell(bottom + h * at, bottom + h * (at + 0.085), 0.024, 0.007, "stripe", True))
    # Braces of reflective tape running over the shoulders.
    for side in (-1, 1):
        for face in (-1, 1):
            pts = []
            for k in range(9):
                z = bottom + h * (0.44 + 0.5 * k / 8)
                r = ring_at(rings, z)
                pts.append(on_ring(r, face * math.pi / 2 + side * face * -0.62 * (-1), 0.026))
            out.append(tube(pts, 0.021, "stripe", 8, flat=1.0))
    # Collar and shirt buttons.
    neck = ring_at(rings, lo + (hi - lo) * 0.95)
    loop = [on_ring(neck, math.tau * k / 24 - math.pi / 2, 0.012) + Vector((0, 0, 0.012 * math.cos(math.tau * k / 24) * -1)) for k in range(25)]
    out.append(tube(loop, 0.026, "team_light", 10))
    for k in range(3):
        p = on_ring(ring_at(rings, bottom + h * (0.24 + 0.22 * k)), -math.pi / 2, 0.012)
        out.append(ball((0.013, 0.008, 0.013), p, "ink", seg=10))
    if "radio" in b["extra"] or b["kg"] > 130:
        p = on_ring(ring_at(rings, bottom + h * 0.66), -math.pi / 2 + 0.62, 0.05)
        out.append(block((0.07, 0.04, 0.11), p, "ink"))
        out.append(tube([p + Vector((0.02, 0, 0.05)), p + Vector((0.02, 0, 0.15))], 0.008, "ink", 8))
        out.append(block((0.045, 0.01, 0.03), p + Vector((0, -0.022, 0.02)), "lens", 0.004))
    else:
        p = on_ring(ring_at(rings, bottom + h * 0.62), -math.pi / 2 + 0.66, 0.036)
        out.append(block((0.085, 0.012, 0.06), p, "stripe", 0.005, Matrix.Rotation(0.5, 3, "Z")))
        for k in range(2):
            out.append(tube([p + Vector((0.012 * k - 0.02, -0.014, -0.02)), p + Vector((0.012 * k - 0.02, -0.014, 0.05))], 0.006, ["ink", "team"][k], 8))
    return part("torso", out, (0, 0, b["hip"]))


def hips(b):
    r = b["torso"][0]
    low = b["hip"]
    belly = ring_at(b["torso"], b["torso"][0][0] + 0.06)
    drop = min(0.13, low * 0.42)
    rings = [(-drop - 0.03, max(b["legw"] + b["legr"] * .5, r[1] * .55), r[2] * .55, r[3], .2), (-drop * .6, max(b["legw"] + b["legr"] * 1.02, r[1] * .95), r[2] * .98, r[3], .3),
             (0.0, belly[1] * .99, belly[2] * .99, belly[3], .3), (0.055, belly[1] * 1.0, belly[2] * 1.0, belly[3], .3), (0.09, belly[1] * .7, belly[2] * .7, belly[3], .3)]
    out = [loft(rings, "trousers", steps=16, folds=0.004, seed=5)]
    band = [(0.028, belly[1], belly[2], belly[3], .3), (0.05, belly[1], belly[2], belly[3], .3), (0.082, belly[1], belly[2], belly[3], .3)]
    out.append(loft(band, "ink", steps=4, grow=0.016))
    front = on_ring(belly, -math.pi / 2, 0.026)
    out.append(block((0.085, 0.024, 0.066), Vector((front.x, front.y, 0.055)), "gold", 0.01))
    out.append(block((0.045, 0.012, 0.03), Vector((front.x, front.y - 0.012, 0.055)), "ink", 0.005))
    # Tool pouch with a folding rule and a spanner nobody returns.
    for ang, role in ((0.35, "boot"), (math.pi - 0.45, "boot")):
        p = on_ring(belly, ang, 0.035)
        turn = Matrix.Rotation(ang + math.pi / 2, 3, "Z")
        out.append(block((0.12, 0.06, 0.12), Vector((p.x, p.y, -0.01)), role, 0.02, turn))
        out.append(block((0.125, 0.066, 0.03), Vector((p.x, p.y, 0.035)), "glove_dark", 0.01, turn))
        out.append(tube([(p.x, p.y, 0.02), (p.x, p.y, 0.12)], 0.013, "gold" if ang < 1 else "metal", 8))
    return part("hips", out, (0, 0, b["hip"]))


def limb(length, r0, r1, role, seed, cuff=None, patch=None, bulge=1.1):
    """A tube of cloth hanging down from its joint, creased where it bends."""
    rings = [(-length - r1 * .25, r1 * .5, r1 * .5, 0, 0), (-length + r1 * .1, r1, r1, 0, 0), (-length * .55, (r0 + r1) * .5 * bulge, (r0 + r1) * .5 * bulge, 0, 0),
             (-r0 * .2, r0, r0, 0, 0), (r0 * .55, r0 * .8, r0 * .8, 0, 0), (r0 * .92, r0 * .3, r0 * .3, 0, 0)]
    out = [loft(rings, role, seg=20, steps=20, folds=r0 * 0.07, seed=seed)]
    if cuff:
        c = [(-length, r1, r1, 0, 0), (-length + 0.02, r1, r1, 0, 0), (-length + 0.05, r1, r1, 0, 0)]
        out.append(loft(c, cuff, seg=20, steps=4, grow=0.011))
    if patch:
        c = [(-length * .62, r0, r0, 0, 0), (-length * .5, r0, r0, 0, 0), (-length * .38, r0, r0, 0, 0)]
        out.append(loft(c, patch, seg=20, steps=4, grow=r0 * 0.16))
    return out


def hand(b, side):
    s = b["hand"]
    bits = [ball((.058 * s, .046 * s, .062 * s), Vector((0, 0, -.055 * s)), "glove")]
    for k in range(3):
        x = (k - 1) * .036 * s
        a = Vector((x, -.004 * s, -.09 * s))
        c = Vector((x * 1.12, -.03 * s, -.135 * s))
        d = Vector((x * 1.1, -.062 * s, -.15 * s))
        bits.append(tube([a, (a + c) / 2, c, d], [.021 * s, .024 * s, .025 * s, .019 * s], "glove", 10))
        bits.append(ball((.021 * s,) * 3, d, "glove", seg=10))
    t0 = Vector((-side * .035 * s, -.015 * s, -.04 * s))
    t1 = Vector((-side * .075 * s, -.045 * s, -.075 * s))
    bits += [tube([t0, (t0 + t1) / 2 + Vector((-side * .012 * s, 0, .006 * s)), t1], [.026 * s, .026 * s, .022 * s], "glove", 10), ball((.024 * s,) * 3, t1, "glove", seg=10)]
    glove = melt(bits, "glove", .0085 * s, 3, .45)
    cuff = loft([(-.03 * s, .043 * s, .04 * s, 0, 0), (0, .05 * s, .047 * s, 0, 0), (.03 * s, .056 * s, .053 * s, 0, 0)], "glove_dark", seg=20, steps=6)
    pad = ball((.04 * s, .012 * s, .036 * s), Vector((0, .042 * s, -.058 * s)), "glove_dark", seg=14)
    return [glove, cuff, pad]


def boot(b):
    s = b["foot"]
    h = .11
    bits = [ball((.074 * s, .085 * s, .062), Vector((0, .02 * s, -.045)), "boot"), ball((.082 * s, .10 * s, .052), Vector((0, -.085 * s, -.058)), "boot"),
            ball((.062 * s, .062 * s, .06), Vector((0, .03 * s, .005)), "boot")]
    shoe = melt(bits, "boot", .0095, 5, .4)
    sole = [(-h, .5, .5, 0, 0)]
    outline = []
    for i in range(36):
        a = math.tau * i / 36
        w = .088 * s * (1 + .10 * math.sin(-a))
        outline.append(Vector((math.cos(a) * w, math.sin(a) * .152 * s - .03 * s, 0)))
    verts = [v + Vector((0, 0, -h)) for v in outline] + [v * 1.03 + Vector((0, 0, -h + .03)) for v in outline]
    n = len(outline)
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    tread = outward(make(verts, faces, "sole"))
    apply(tread, "BEVEL", width=.007, segments=2, limit_method="ANGLE")
    out = [shoe, tread, ball((.07 * s, .055 * s, .043), Vector((0, -.135 * s, -.06)), "metal", seg=16)]
    for k in range(3):
        y = -.03 * s - k * .024 * s
        out.append(tube([(-.035 * s, y, -.004 - k * .014), (0, y - .006, .006 - k * .016), (.035 * s, y, -.004 - k * .014)], .007, "gold", 8))
    out.append(loft([(-.005, .064 * s, .064 * s, -.03 * s, 0), (.02, .067 * s, .067 * s, -.03 * s, 0), (.045, .064 * s, .064 * s, -.03 * s, 0)], "glove_dark", seg=20, steps=4))
    return out


def face_y(b, x, z):
    rx, ry, rz = b["head"]
    return -ry * math.sqrt(max(0.02, 1 - (x / rx) ** 2 - (z / rz) ** 2))


def head(b):
    rx, ry, rz = b["head"]
    ex = b["extra"]
    nr, nl = b["nose"]
    bits = [ball((rx, ry, rz), Vector(), "skin", seg=28)]
    for s in (-1, 1):
        bits.append(ball((.03, .042, .055), Vector((s * rx * .98, .012, -.012)), "skin"))
        bits.append(ball((rx * .36, ry * .3, rz * .3), Vector((s * rx * .48, face_y(b, rx * .48, -rz * .3) * .82, -rz * .33)), "skin"))
    if "jaw" in ex:
        bits.append(block((rx * 1.7, ry * 1.3, rz * .75), Vector((0, -ry * .3, -rz * .62)), "skin", .05))
    if "chin" in ex:
        bits.append(ball((rx * .95, ry * .85, rz * .42), Vector((0, -ry * .22, -rz * .85)), "skin"))
    if "cap" in ex:
        bits.append(ball((rx * 1.12, ry * 1.08, rz * .7), Vector((0, -.01, -rz * .55)), "skin"))
    if b["neck"] > 0.02:
        n = b["neck"] + rz
        w = min(rx, ry) * (.38 if b["neck"] > .1 else .5)
        bits.append(tube([(0, .01, -rz * .5), (0, .012, -n - .05)], [w, w * .95], "skin", 16))
        if "adam" in ex:
            bits.append(ball((.022, .025, .025), Vector((0, -w * .9, -rz - .05)), "skin"))
    nose_z = -rz * .16
    ny = face_y(b, 0, nose_z)
    bits.append(ball((nr * .95, nr * .8 + nl * .5, nr * .85), Vector((0, ny - nl * .42, nose_z - nl * .08)), "skin"))
    skull = melt(bits, "skin", .0105, 5, .42)
    out = [skull, ball((nr * .72, nr * .5, nr * .62), Vector((0, ny - nl * .82 - nr * .3, nose_z - nl * .1 + .004)), "skin_light", seg=14)]
    mz = -rz * .46

    def on(x, z, lift=0.0):
        return Vector((x, face_y(b, x, z) - lift, z))
    if "moustache" in ex:
        for s in (-1, 1):
            out.append(tube([on(s * .004, mz + .045, .02), on(s * .04, mz + .036, .026), on(s * .085, mz + .012, .02), on(s * .115, mz + .026, .008)], [.02, .026, .02, .006], "hair", 10))
    if "beard" in ex:
        wool = [ball((.052, .048, .05), on(math.sin(a) * rx * .82, -rz * (.42 + .42 * math.cos(a)), .0) + Vector((0, .012, 0)), "hair", seg=12) for a in [k * .33 - 1.65 for k in range(11)]]
        wool += [ball((.055, .05, .055), Vector((x, -ry * .72, -rz * 1.02)), "hair", seg=12) for x in (-.06, 0, .06)]
        out.append(melt(wool, "hair", .012, 2, .4))
    if "goatee" in ex:
        out.append(ball((.032, .026, .045), on(0, -rz * .78, .012), "hair", seg=12))
    if "stubble" in ex:
        rnd = random.Random(4)
        for _ in range(26):
            a = rnd.uniform(-1.0, 1.0)
            z = -rz * rnd.uniform(.55, .95)
            p = Vector((math.sin(a) * rx * .95, -math.cos(a) * ry * 1.02, z))
            out.append(ball((.0055, .0055, .0055), p, "ink", seg=6))
    if "freckles" in ex:
        for s in (-1, 1):
            for dx, dz in ((.0, .0), (.035, .016), (.03, -.02), (.065, .0)):
                out.append(ball((.009, .005, .009), on(s * (rx * .42 + dx), -rz * .2 + dz, .022), "hair", seg=8))
    if "teeth" in ex:
        for s in (-1, 1):
            out.append(block((.026, .014, .034), on(s * .0145, mz - .02, .012), "white", .006))
    if "glasses" in ex:
        for s in (-1, 1):
            c = on(s * rx * .44, rz * .1, .03)
            hoop = [c + Vector((math.cos(k * math.tau / 20) * .058, 0, math.sin(k * math.tau / 20) * .058)) for k in range(21)]
            out.append(tube(hoop, .0085, "ink", 8))
            out.append(tube([c + Vector((s * .058, 0, .01)), Vector((s * rx * .98, .02, .03))], .007, "ink", 8))
        out.append(tube([on(-.012, rz * .12, .035), on(.012, rz * .12, .035)], .008, "ink", 8))
    if "muffs" in ex:
        for s in (-1, 1):
            out.append(ball((.036, .062, .07), Vector((s * (rx + .02), .01, -.01)), "gold", seg=16))
            out.append(ball((.02, .045, .052), Vector((s * (rx + .045), .01, -.01)), "ink", seg=14))
    if "ponytail" in ex:
        out.append(tube([(0, ry * .85, .02), (0, ry * 1.35, .05), (0.02, ry * 1.65, -.05), (.03, ry * 1.6, -.17), (.01, ry * 1.45, -.26)], [.03, .045, .055, .04, .008], "hair", 12))
        out.append(ball((.034, .02, .034), Vector((0, ry * 1.02, .035)), "team_light", seg=12))
    else:
        # Hair below the rim at the back.
        fringe = [ball((.05, .035, .05), Vector((math.sin(a) * rx * .9, math.cos(a) * ry * .92, rz * .08)), "hair", seg=10) for a in [k * .3 - 1.35 for k in range(10)]]
        out.append(melt(fringe, "hair", .012, 3, .4))
    if "lash" in ex:
        for s in (-1, 1):
            for k in range(3):
                p = on(s * (rx * .42 + .024 + k * .011), rz * .1 + .042 - k * .014, .012)
                out.append(tube([p, p + Vector((s * .022, -.008, .016 - k * .006))], [.006, .002], "ink", 6))
    return out


def hat(b):
    """Modelled around the middle of its rim."""
    s = b["hat"]
    r = .262 * s
    d = .285 * s
    h = .235 * s
    rings = [(-.012 * s, r, d, 0, 0), (.03 * s, r * .995, d * .995, 0, 0), (.10 * s, r * .93, d * .94, 0, 0), (.165 * s, r * .77, d * .79, 0, 0), (.212 * s, r * .5, d * .53, 0, 0), (h, r * .10, d * .12, 0, 0)]
    out = [loft(rings, "team", seg=40, steps=22)]
    # Rim with a peak at the front.
    n = 48
    verts = []
    for grow, z in ((-.03, .004), (.032, -.006)):
        for i in range(n):
            a = math.tau * i / n
            front = max(0.0, -math.sin(a)) ** 3
            g = grow * s + (front * .085 * s if grow > 0 else 0)
            verts.append(Vector((math.cos(a) * (r + g), math.sin(a) * (d + g), z * s - (front * .028 * s if grow > 0 else 0))))
    rim = make(verts, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], "team_light")
    apply(rim, "SOLIDIFY", thickness=.022 * s, offset=0)
    apply(rim, "SUBSURF", levels=1)
    out.append(outward(rim))
    # Three ribs over the crown.
    for x, w, role in ((0, .03, "team_light"), (-.085, .017, "team_dark"), (.085, .017, "team_dark")):
        pts = []
        for k in range(15):
            a = math.pi * (.07 + .86 * k / 14)
            y = -math.cos(a) * d * .97
            f = max(0.0, 1 - (x * s / r) ** 2 - (y / d) ** 2)
            pts.append(Vector((x * s, y, h * f ** .5 * .985 + .003)))
        out.append(tube(pts, w * s, role, 10))
    p = Vector((0, -d * .96, .055 * s))
    out.append(ball((.05 * s, .016 * s, .036 * s), p, "stripe", Matrix.Rotation(-.25, 3, "X"), 16))
    # Someone was here before.
    out.append(block((.055 * s, .012 * s, .02 * s), Vector((r * .72, -d * .62, .062 * s)), "stripe", .004, Matrix.Rotation(.9, 3, "Z") @ Matrix.Rotation(.5, 3, "Y")))
    # Lining, so it does not look like a solid lump when it comes off.
    out.append(loft([(-.02 * s, r * .9, d * .9, 0, 0), (-.012 * s, r * .92, d * .92, 0, 0), (-.004 * s, r * .92, d * .92, 0, 0)], "ink", seg=32, steps=2))
    return out


def build(name, b):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    hip, arm = b["hip"], b["arm"]
    torso(b)
    hips(b)
    sx, sh = b["shoulder"]
    upper, fore = arm * .47, arm * .47
    foot_h = .11
    ankle = foot_h + .02
    drop = min(.06, hip * .2)
    leg = hip - drop - ankle
    thigh, shin = leg * .5, leg * .5
    rx, ry, rz = b["head"]
    top = hip + b["torso"][-1][0]
    head_at = Vector((0, -.01, top + b["neck"] + rz * .82))
    part("head", head(b), head_at)
    # Rim just above the eyes.
    lid = part("hat", hat(b), head_at + Vector((0, .012, rz * HAT_AT)))
    lid.data.transform(Matrix.Rotation(-.13, 4, "X"))
    for i, s in enumerate((-1, 1)):
        x = s * rx * .40
        z = rz * .10
        big = max(rx, .17) / .215
        eye = [ball((.040 * big, .024, .050 * big), Vector(), "white", seg=16), ball((.022 * big, .014, .029 * big), Vector((-s * .006, -.017, -.003)), "ink", seg=12),
               ball((.007, .005, .008), Vector((-s * .006 + .008, -.029, .010)), "white", seg=8)]
        part("eye_%d" % i, eye, head_at + Vector((x, face_y(b, x, z) - .004, z)))
        bz = z + .068 * big
        brow = [tube([(-.042 * big, .004, -.004), (0, -.006, .006), (.042 * big, .004, -.004)], [.009, .014, .009], "hair", 10)]
        part("brow_%d" % i, brow, head_at + Vector((x, face_y(b, x * 1.02, min(bz, rz * .5)) - .016, bz)))
        at = Vector((s * sx, 0, hip + sh))
        r = b["armr"]
        sleeve = limb(upper, r, r * .88, "team", 11 + i)
        if "tattoo" in b["extra"]:
            sleeve.append(ball((r * .3, .01, r * .3), Vector((0, -r * 1.04, -upper * .5)), "team_light", seg=12))
        part("upper_%d" % i, sleeve, at)
        elbow = at + Vector((0, 0, -upper))
        lower = limb(fore, r * .9, r * .72, "team" if name not in ("wardrobe", "beanpole", "noodle") else "skin", 21 + i, cuff="team_dark" if name not in ("wardrobe", "beanpole", "noodle") else None)
        part("fore_%d" % i, lower, elbow)
        part("hand_%d" % i, hand(b, s), elbow + Vector((0, 0, -fore)))
        lr = b["legr"]
        knee_z = hip - drop - thigh
        lx = s * b["legw"]
        part("thigh_%d" % i, limb(thigh, lr, lr * .92, "trousers", 31 + i), Vector((lx, 0, hip - drop)))
        part("shin_%d" % i, limb(shin, lr * .94, lr * .98, "trousers", 41 + i, cuff="trousers_dark", patch="trousers_dark" if shin > .12 else None), Vector((lx, 0, knee_z)))
        part("foot_%d" % i, boot(b), Vector((lx, 0, foot_h)))
    mz = -rz * .46
    grin = "teeth" in b["extra"]
    part("mouth", [ball((.046, .018, .04), Vector(), "ink", seg=16), ball((.026, .012, .017), Vector((0, -.010, -.016)), "team_light", seg=12)],
         head_at + Vector((0, face_y(b, 0, mz) - (.0 if not grin else -.004) - (.03 if "chin" in b["extra"] or "cap" in b["extra"] or "jaw" in b["extra"] else 0), mz)))
    mark = bpy.data.objects.new("number", None)
    bpy.context.collection.objects.link(mark)
    r = ring_at(b["torso"], b["torso"][-1][0] * .62)
    mark.location = on_ring(r, math.pi / 2, .036) + Vector((0, 0, hip))
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    path = os.path.join(OUT, "worker_%s.glb" % name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True, export_texcoords=False,
                              export_animations=False, export_materials="EXPORT")
    print("WORKER %s: %d triangles, %.2f m with hat" % (name, tris, head_at.z + rz * HAT_AT + .235 * b["hat"]))


os.makedirs(OUT, exist_ok=True)
for key, spec in BODIES.items():
    build(key, spec)
