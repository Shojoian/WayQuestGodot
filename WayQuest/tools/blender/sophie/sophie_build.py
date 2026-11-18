# tools/blender/sophie/sophie_build.py
# Miss Sophie, built from her turnaround sheet (tools/blender/sophie/ref/sophie_turnaround.png).
#   blender -b --python tools/blender/sophie/sophie_build.py -- [phase1]
#
# PHASE 1 - volumetric block-out: aligned primitives with the sheet's proportions.
#   head  : a UV sphere scaled in depth (Y) so it is a skull, not a disc
#   torso : a subdivided cylinder whose rings are re-shaped by a profile table (waist taper, jacket
#           flare at the hips, bust, sloping shoulders); each ring is a rounded superellipse
#   limbs : cylinders on the right side + a Mirror modifier (X) for the left
#   then a verification composite: Front, Left profile and 3/4, each beside the sheet's view.
#
# Units: the sheet is measured for a 1.82 m figure (hair top to shoe soles); the model is built in
# those units and scaled to Sophie's in-game height (1.68 m) at the end. Blender axes: Z up, the
# character faces -Y, her left is +X.
import bpy, bmesh, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, "ref", "sophie_turnaround.png")
OUT = os.path.join(HERE, "renders")
SHEET_H = 1.82
HEIGHT = 1.68
K = HEIGHT / SHEET_H

# ---------------------------------------------------------------------------------- sheet landmarks
# (read off the front / side views at 3.49 mm per pixel; heights in sheet metres)
CROWN, BROW, EYE, NOSE, MOUTH, CHIN = 1.820, 1.685, 1.650, 1.618, 1.589, 1.542
SHOULDER_TOP, CROTCH, WRIST, SHOE_TOP = 1.471, 0.762, 0.931, 0.140
HEAD_CY = -0.042                         # skull centre line (Y) in the side view

# Torso rings: (z, half width (front view), half depth (side view), centre Y (side view)).
TORSO = [
    (0.760, 0.150, 0.098, -0.030),       # crotch: both thighs
    (0.840, 0.160, 0.112, -0.038),
    (0.920, 0.168, 0.128, -0.044),       # blazer hem flares over the hips
    (1.000, 0.160, 0.130, -0.048),
    (1.080, 0.138, 0.122, -0.056),
    (1.160, 0.121, 0.117, -0.060),       # waist
    (1.240, 0.127, 0.125, -0.063),
    (1.320, 0.137, 0.132, -0.064),       # bust
    (1.400, 0.150, 0.118, -0.054),       # upper chest
    (1.450, 0.140, 0.094, -0.040),       # shoulder line
    (1.482, 0.082, 0.064, -0.030),
    (1.500, 0.046, 0.046, -0.026),       # neck base
]
# Leg (right side, +X) rings: (z, half width, half depth, centre X, centre Y)
LEG = [
    (0.800, 0.074, 0.090, 0.082, -0.032),
    (0.700, 0.072, 0.086, 0.084, -0.026),
    (0.580, 0.064, 0.074, 0.088, -0.012),
    (0.470, 0.056, 0.064, 0.091, 0.004),   # knee
    (0.360, 0.057, 0.066, 0.094, 0.016),   # calf
    (0.240, 0.051, 0.058, 0.097, 0.024),
    (0.150, 0.047, 0.052, 0.099, 0.028),
    (0.105, 0.046, 0.054, 0.100, 0.030),   # trouser hem, over the top of the shoe
]
# Arm chain (right side): shoulder, elbow, wrist, fingertips; sleeve radius at each.
ARM = [((0.155, -0.040, 1.420), 0.043), ((0.182, -0.028, 1.190), 0.038), ((0.204, -0.040, 0.950), 0.035)]
HAND_TIP = (0.207, -0.045, 0.825)

COLORS = {
    "blazer": (0.18, 0.20, 0.28), "shirt": (0.95, 0.95, 0.95), "trousers": (0.36, 0.33, 0.32),
    "skin": (0.91, 0.69, 0.56), "hair": (0.27, 0.19, 0.15), "shoes": (0.06, 0.06, 0.06),
    # phase 2: face and glasses
    "eye_white": (0.97, 0.97, 0.96), "iris": (0.33, 0.22, 0.15), "pupil": (0.06, 0.04, 0.04),
    "glint": (1.0, 1.0, 1.0), "lash": (0.12, 0.08, 0.07), "brow": (0.25, 0.17, 0.13),
    "lip_line": (0.45, 0.23, 0.21), "teeth": (0.98, 0.97, 0.95), "lips": (0.82, 0.48, 0.44),
    "frame": (0.05, 0.05, 0.06), "lens": (0.86, 0.90, 0.95),
}


# ---------------------------------------------------------------------------------- helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    c = COLORS[name]
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*[x ** 2.2 for x in c], 1)
    m.diffuse_color = (*[x ** 2.2 for x in c], 1)
    return m


def superellipse(t, a, b, n=2.4):
    c, s = math.cos(t), math.sin(t)
    k = (abs(c) ** n + abs(s) ** n) ** (-1.0 / n)
    return a * c * k, b * s * k


def profile_tube(name, rings, segments=32, n=2.4, cap_top=True, cap_bottom=True, material=None):
    """A cylinder (bpy primitive) cut into as many rings as the profile has, then each ring is
    re-shaped: ring i -> superellipse of half width/depth at its height and centre."""
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments, radius=1.0, depth=1.0,
                                        end_fill_type='NGON' if (cap_top or cap_bottom) else 'NOTHING')
    ob = bpy.context.active_object
    ob.name = name
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    vertical = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) > 0.5]
    if len(rings) > 2:
        bmesh.ops.subdivide_edges(bm, edges=vertical, cuts=len(rings) - 2, use_grid_fill=True)
    zs = sorted({round(v.co.z, 5) for v in bm.verts})              # -0.5 .. 0.5, one per ring
    order = sorted(rings, key=lambda r: r[0])
    for v in bm.verts:
        i = zs.index(round(v.co.z, 5))
        r = order[i]
        z, hw, hd = r[0], r[1], r[2]
        cx = r[3] if len(r) > 4 else 0.0
        cy = r[4] if len(r) > 4 else r[3]
        ang = math.atan2(v.co.y, v.co.x)
        rad = math.hypot(v.co.x, v.co.y)                               # 0 at the cap centres
        x, y = superellipse(ang, hw, hd, n)
        v.co = Vector((cx + x * rad, cy + y * rad, z))
    for f in bm.faces:
        if len(f.verts) > 4:
            pass
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True
    if material:
        ob.data.materials.append(mat(material))
    return ob


def limb_between(name, a, b, r_a, r_b, material, segments=20):
    """A tapered cylinder from point a to point b (radii r_a, r_b), rounded at both ends."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments, radius=1.0, depth=1.0, end_fill_type='NOTHING')
    ob = bpy.context.active_object
    ob.name = name
    for v in ob.data.vertices:
        t = v.co.z + 0.5                                               # 0 at a, 1 at b
        r = r_a + (r_b - r_a) * t
        v.co = Vector((v.co.x * r, v.co.y * r, t * d.length))
    ob.location = a
    ob.rotation_mode = 'QUATERNION'
    ob.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.data.materials.append(mat(material))
    for end, r in ((a, r_a), (b, r_b)):                                # round joint caps
        bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=10, radius=r, location=end)
        s = bpy.context.active_object
        s.name = name + "_joint"
        bpy.ops.object.shade_smooth()
        s.data.materials.append(mat(material))
    return ob


def mirror_x(objs, centre):
    """Mirror across the body's centre line (the root empty at the origin), not each part's own origin."""
    for ob in objs:
        m = ob.modifiers.new("MirrorX", 'MIRROR')
        m.use_axis[0] = True
        m.mirror_object = centre


# ---------------------------------------------------------------------------------- phase 1
def build_phase1():
    reset()
    parts = []
    # Head: UV sphere, deeper than it is wide (a skull), chin at CHIN, crown under the hair's top.
    skull_top = CROWN - 0.028                                            # the hair adds ~3 cm on top
    hz = (skull_top + CHIN) / 2
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=32, radius=1.0, location=(0, HEAD_CY, hz))
    head = bpy.context.active_object
    head.name = "Head"
    head.scale = (0.092, 0.118, (skull_top - CHIN) / 2)
    bpy.ops.object.shade_smooth()
    head.data.materials.append(mat("skin"))
    parts.append(head)
    # Neck
    neck = profile_tube("Neck", [(1.470, 0.044, 0.046, -0.024), (1.575, 0.042, 0.044, -0.030)], 24, 2.0, False, False, "skin")
    parts.append(neck)
    # Torso (blazer)
    parts.append(profile_tube("Torso", TORSO, 40, 2.5, True, True, "blazer"))
    # Legs (trousers), right side + mirror
    leg = profile_tube("Leg", LEG, 28, 2.2, True, True, "trousers")
    # Shoe block: toe forward, heel back
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.100, -0.045, 0.058))
    shoe = bpy.context.active_object
    shoe.name = "Shoe"
    shoe.scale = (0.086, 0.235, 0.116)
    bv = shoe.modifiers.new("Bevel", 'BEVEL')
    bv.width = 0.03
    bv.segments = 4
    shoe.data.materials.append(mat("shoes"))
    # Arm (sleeve) and hand, right side + mirror
    upper = limb_between("UpperArm", ARM[0][0], ARM[1][0], ARM[0][1], ARM[1][1], "blazer")
    fore = limb_between("Forearm", ARM[1][0], ARM[2][0], ARM[1][1], ARM[2][1], "blazer")
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=1.0,
                                         location=((ARM[2][0][0] + HAND_TIP[0]) / 2, (ARM[2][0][1] + HAND_TIP[1]) / 2, (ARM[2][0][2] + HAND_TIP[2]) / 2))
    hand = bpy.context.active_object
    hand.name = "Hand"
    hand.scale = (0.022, 0.038, (ARM[2][0][2] - HAND_TIP[2]) / 2)
    bpy.ops.object.shade_smooth()
    hand.data.materials.append(mat("skin"))
    sides = [leg, shoe, upper, fore, hand] + [o for o in bpy.data.objects if o.name.startswith(("UpperArm_joint", "Forearm_joint"))]
    # one root at the origin (the mirror plane); finish() scales it to Sophie's height
    root = bpy.data.objects.new("Sophie", None)
    bpy.context.collection.objects.link(root)
    mirror_x(sides, root)
    return root


def finish(root):
    for ob in bpy.data.objects:
        if ob is not root and ob.parent is None and ob.type != 'CAMERA':
            ob.parent = root
    root.scale = (K, K, K)


# ---------------------------------------------------------------------------------- phase 2
import numpy as np
from mathutils.bvhtree import BVHTree

# Front-centre profile of the face from the sheet's side view: (z, y). The nose is added on top.
PROFILE = [(1.536, -0.118), (1.548, -0.132), (1.562, -0.140), (1.576, -0.147), (1.589, -0.150), (1.602, -0.152),
           (1.620, -0.150), (1.640, -0.152), (1.660, -0.156), (1.690, -0.150), (1.720, -0.138), (1.750, -0.120),
           (1.780, -0.095), (1.800, -0.065)]   # above the brow: the forehead, behind the sheet's fringe
EYE_X = 0.046
LENS_HW, LENS_HH = 0.035, 0.022          # glasses: half width / height of each lens (sheet: thick dark frames)


def _interp(z, table):
    """Smooth (Catmull-Rom) interpolation of a (z, value) table; linear kinks show up as bands in the shading."""
    if z <= table[0][0]:
        return table[0][1]
    if z >= table[-1][0]:
        return table[-1][1]
    i = max(k for k in range(len(table) - 1) if table[k][0] <= z)
    (z0, p0), (z1, p1) = table[i], table[i + 1]
    def slope(k):
        a, b = table[max(k - 1, 0)], table[min(k + 1, len(table) - 1)]
        return (b[1] - a[1]) / (b[0] - a[0])
    h = z1 - z0
    t = (z - z0) / h
    m0, m1 = slope(i) * h, slope(i + 1) * h
    return ((2 * t ** 3 - 3 * t ** 2 + 1) * p0 + (t ** 3 - 2 * t ** 2 + t) * m0
            + (-2 * t ** 3 + 3 * t ** 2) * p1 + (t ** 3 - t ** 2) * m1)


# Face half width, chin to cheekbones: a smooth fit to the outermost skin pixels of the sheet's front
# view (raw per-row values are too noisy to use directly: they band the cheeks).
JAW = [(1.542, 0.030), (1.555, 0.042), (1.575, 0.057), (1.590, 0.067), (1.605, 0.075), (1.620, 0.080), (1.645, 0.085)]


def sculpt_face(head):
    """Moves the skull's vertices along Y (and X for the jaw) so the front centre line follows the side
    profile: chin, lips, a small nose, eye sockets, a tapered jaw."""
    head.data.transform(head.matrix_basis)
    head.matrix_basis.identity()
    m = head.modifiers.new("sub", 'SUBSURF')
    m.levels = 2
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(head.evaluated_get(dg))
    head.modifiers.clear()
    head.data = me
    hz = head["hz"]
    rx, ry, rz = 0.092, 0.118, head["rz"]
    for v in head.data.vertices:
        x, y, z = v.co
        # how much this vertex faces forward, by its direction round the skull (not its depth), so the
        # small rings under the chin move too and form the underside of the jaw
        dx, dy = x / rx, (y - HEAD_CY) / ry
        front = max(0.0, -dy / max(math.hypot(dx, dy), 1e-6))
        w = front ** 1.6
        # cheeks and jaw: the head's width follows the face outline of the sheet's front view
        if z < 1.645:
            e0 = max(1.0 - ((z - hz) / rz) ** 2, 1e-4)
            ratio = min(1.5, max(0.6, _interp(z, JAW) / (rx * math.sqrt(e0))))
            u = min(1.0, (1.645 - z) / 0.03)
            blend = u * u * (3 - 2 * u)
            x *= 1.0 + (ratio - 1.0) * blend
        # the front follows the measured profile (faded out on the crown, where the hair is)
        e = max(0.0, 1.0 - ((z - hz) / rz) ** 2)
        y_sphere = HEAD_CY - ry * math.sqrt(e)
        fade = min(1.0, max(0.0, (1.76 - z) / 0.03))
        y += (_interp(z, PROFILE) - y_sphere) * w * fade
        # nose: tip at NOSE, a soft ridge up to the eyes
        up = (z - NOSE) / (EYE - NOSE)
        ridge = 0.007 * max(0.0, 1.0 - up) / (1.0 + math.exp(-up * 12.0))
        nose = 0.019 * math.exp(-((z - NOSE) / 0.011) ** 2) + ridge
        y -= nose * math.exp(-(x / 0.011) ** 2) * w
        # eye sockets: a gentle hollow
        for sx in (-1, 1):
            d2 = ((x - sx * EYE_X) ** 2 + (z - EYE) ** 2) / 0.019 ** 2
            y += 0.006 * math.exp(-d2) * w
        # cheekbones
        for sx in (-1, 1):
            d2 = ((x - sx * 0.058) ** 2 + (z - 1.612) ** 2) / 0.022 ** 2
            y -= 0.004 * math.exp(-d2) * w
        v.co = Vector((x, y, z))
    head.data.update()
    for p in head.data.polygons:
        p.use_smooth = True


def surface_point(bvh, x, z, back=0.0):
    """Point of the face surface straight in front at (x, z), `back` metres behind it."""
    hit = bvh.ray_cast(Vector((x, -0.6, z)), Vector((0, 1, 0)), 1.0)
    if hit[0] is None:
        return Vector((x, HEAD_CY - 0.1, z))
    return hit[0] + Vector((0, back, 0))


def curve_obj(name, splines, bevel, material, closed=False, res=4):
    cd = bpy.data.curves.new(name, 'CURVE')
    cd.dimensions = '3D'
    cd.bevel_depth = bevel
    cd.bevel_resolution = res
    cd.use_fill_caps = True
    for pts in splines:
        sp = cd.splines.new('POLY')
        sp.points.add(len(pts) - 1)
        for i, p in enumerate(pts):
            sp.points[i].co = (p[0], p[1], p[2], 1.0)
        sp.use_cyclic_u = closed
    ob = bpy.data.objects.new(name, cd)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(mat(material))
    return ob


def smooth_polyline(pts, it=2):
    for _ in range(it):
        pts = [pts[0]] + [(pts[i - 1] + pts[i] * 2 + pts[i + 1]) / 4 for i in range(1, len(pts) - 1)] + [pts[-1]]
    return pts


def face_details(head):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(head, dg)
    out = []
    for sx in (-1, 1):
        c = surface_point(bvh, sx * EYE_X, EYE, 0.009)                   # the eye's front bulges 3 mm out
        # eye: white, iris, pupil, highlight (big, friendly anime-style eyes)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1.0, location=c)
        ew = bpy.context.active_object
        ew.name = "EyeWhite"
        ew.scale = (0.020, 0.012, 0.0145)
        ew.data.materials.append(mat("eye_white"))
        front = c + Vector((0, -0.0105, 0))
        for nm, r, dz, col, depth in (("Iris", 0.0105, -0.0005, "iris", 0.0022), ("Pupil", 0.0055, -0.0005, "pupil", 0.0026), ("Glint", 0.0028, 0.0045, "glint", 0.003)):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0, location=front + Vector((sx * -0.001 + (0.003 * sx if nm == "Glint" else 0.0), -depth * 0.2, dz)))
            o = bpy.context.active_object
            o.name = nm
            o.scale = (r, depth, r * (1.05 if nm == "Iris" else 1.0))
            o.data.materials.append(mat(col))
            out.append(o)
        out.append(ew)
        # upper lash line hugging the top of the eye
        lash = []
        for i in range(9):
            t = -1 + 2 * i / 8
            x = sx * EYE_X + t * 0.021
            z = EYE + 0.0128 * math.sqrt(max(0.0, 1 - t * t)) + 0.001 - 0.0015 * t * sx
            lash.append(surface_point(bvh, x, z, -0.0035))
        out.append(curve_obj("Lash", [smooth_polyline(lash)], 0.0016, "lash"))
        # brow: a soft arch, thin
        brow = []
        for i in range(9):
            t = i / 8
            x = sx * (0.018 + t * 0.058)
            z = BROW + 0.004 + 0.007 * math.sin(t * math.pi) - 0.007 * t
            brow.append(surface_point(bvh, x, z, -0.0022))
        out.append(curve_obj("Brow", [smooth_polyline(brow)], 0.0019, "brow"))
        # ear
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=1.0, location=(sx * 0.088, HEAD_CY + 0.006, 1.634))
        ear = bpy.context.active_object
        ear.name = "Ear"
        ear.scale = (0.008, 0.017, 0.026)
        ear.rotation_euler = (0, 0, math.radians(-12 * sx))
        bpy.ops.object.shade_smooth()
        ear.data.materials.append(mat("skin"))
        out.append(ear)
    # smile: corners up, slightly open (teeth showing as in the sheet)
    top, low = [], []
    for i in range(11):
        t = -1 + 2 * i / 10
        x = t * 0.028
        top.append(surface_point(bvh, x, MOUTH + 0.0055 * t * t + 0.001, -0.0015))
        low.append(surface_point(bvh, x, MOUTH + 0.0055 * t * t - 0.0090 * (1 - t * t) ** 0.7, -0.0015))
    out.append(curve_obj("MouthLine", [smooth_polyline(top)], 0.0015, "lip_line"))
    teeth_pts = [p + Vector((0, 0.001, 0)) for p in top[2:-2]] + [p + Vector((0, 0.001, 0)) for p in reversed(low[2:-2])]
    me = bpy.data.meshes.new("Teeth")
    me.from_pydata([tuple(p) for p in teeth_pts], [], [list(range(len(teeth_pts)))])
    teeth = bpy.data.objects.new("Teeth", me)
    bpy.context.collection.objects.link(teeth)
    teeth.data.materials.append(mat("teeth"))
    out.append(teeth)
    out.append(curve_obj("LowerLip", [smooth_polyline(low[1:-1])], 0.0022, "lips"))
    return bvh


def sheet_hair():
    """Per sheet row: hair extents in the front view (|x|) and the side view (front y, back y)."""
    im = bpy.data.images.load(REF)
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, :3]
    bpy.data.images.remove(im)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    lum = (r + g + b) / 3
    hair = (r > g) & (g >= b - 0.01) & (r - b > 0.06) & (lum > 0.11) & (lum < 0.5) & (r < 0.62)
    s = 0.0034933
    rows = []
    for row in range(92, 212):
        z = (612 - row) * s
        fx = np.nonzero(hair[row, 385:545])[0]
        sy = np.nonzero(hair[row, 712:822])[0]
        if len(fx) < 3 or len(sy) < 3:
            continue
        # side view: keep only the run of hair from the back of the head (smallest column); brown eyes
        # and brows further forward are separate runs (dark outlines inside the hair leave small gaps)
        sy = np.split(sy, np.nonzero(np.diff(sy) > 4)[0] + 1)[0]
        if len(sy) < 3:
            continue
        xs = (fx + 385 - 466.5) * s
        ys = -((sy + 712) - 754.2) * s
        rows.append((z, max(abs(xs.min()), abs(xs.max())), ys.min(), ys.max()))
    rows.sort()
    zs = np.array([q[0] for q in rows])
    def sm(v, k=5):
        v = np.array(v); pad = np.pad(v, k, mode='edge')
        return np.convolve(pad, np.ones(2 * k + 1) / (2 * k + 1), mode='valid')
    return zs, sm([q[1] for q in rows]), sm([q[2] for q in rows]), sm([q[3] for q in rows])


def hairline(x):
    """Top of the face opening: high on her right (the part), sweeping down across to her left brow."""
    return 1.745 if x < -0.03 else 1.745 - 0.6 * (x + 0.03)              # ends above the glasses


def face_half(z):
    return 0.080 if z < EYE + 0.02 else 0.080 - 0.4 * (z - EYE - 0.02)


def smooth_1d(v, k):
    pad = np.pad(np.asarray(v, dtype=float), k, mode='edge')
    return np.convolve(pad, np.ones(2 * k + 1) / (2 * k + 1), mode='valid')


def build_hair(bvh):
    zs, hx, yf, yb = sheet_hair()
    seg = 112
    z_lo, z_hi = float(zs[0]), float(zs[-1])
    rings = np.arange(z_lo, z_hi, 0.004)
    A, CY, B = [], [], []
    for z in rings:
        a = max(float(np.interp(z, zs, hx)), 0.0)
        front, back = float(np.interp(z, zs, yf)), float(np.interp(z, zs, yb))
        e = max(0.0, 1 - ((z - 1.667) / 0.139) ** 2)
        a = max(a, 0.092 * math.sqrt(e) + 0.014)                 # always outside the skull
        back = max(back, HEAD_CY + 0.118 * math.sqrt(e) + 0.014)
        A.append(a)
        CY.append((front + back) / 2)
        B.append(max((back - front) / 2, 0.02))
    # the sheet's outline is hand drawn: smooth ring to ring so the bob has no horizontal steps
    A, CY, B = smooth_1d(A, 4), smooth_1d(CY, 4), smooth_1d(B, 4)
    bm = bmesh.new()
    grid = []
    for z, a, cy, b in zip(rings, A, CY, B):
        row = []
        for j in range(seg):
            t = 2 * math.pi * j / seg
            x, y = superellipse(t, a, b, 2.3)
            # clumps: soft grooves running down the bob, stronger towards the ends
            groove = 0.0022 * math.sin(t * 34 + 1.3 * math.sin(t * 5)) * min(1.0, max(0.0, (1.66 - z) / 0.12))
            k = 1 + groove / max(math.hypot(x, y), 1e-6)
            p = Vector((x * k, cy + y * k, z))
            # never closer than 1 cm to the skin: ray out from the skull's centre line through the point
            o = Vector((0.0, HEAD_CY, min(max(z, 1.56), 1.74)))
            d = p - o
            hit = bvh.ray_cast(o, d.normalized(), 1.0)
            if hit[0] is not None and d.length < hit[3] + 0.010:
                p = o + d.normalized() * (hit[3] + 0.010)
            row.append(bm.verts.new(p))
        grid.append(row)
    top = bm.verts.new((0, float(np.interp(z_hi, zs, (yf + yb) / 2)), z_hi + 0.004))
    for i in range(len(grid) - 1):
        for j in range(seg):
            j2 = (j + 1) % seg
            bm.faces.new((grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j]))
    for j in range(seg):
        bm.faces.new((grid[-1][j], grid[-1][(j + 1) % seg], top))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # the face opening (and the strip in front of the neck under the chin)
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        if c.y < HEAD_CY - 0.01 and abs(c.x) < face_half(c.z) and c.z < hairline(c.x):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    edge = [v for v in bm.verts if v.is_boundary and v.co.z > z_lo + 0.006]
    for _ in range(10):                                             # even out the cut edge
        new = {}
        for v in edge:
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2:
                new[v] = v.co * 0.5 + (nb[0].co + nb[1].co) * 0.25
        for v, c in new.items():
            v.co = c
    me = bpy.data.meshes.new("Hair")
    bm.to_mesh(me)
    bm.free()
    hair = bpy.data.objects.new("Hair", me)
    bpy.context.collection.objects.link(hair)
    for p in hair.data.polygons:
        p.use_smooth = True
    so = hair.modifiers.new("Solidify", 'SOLIDIFY')
    so.thickness = 0.011
    so.offset = -1.0
    so.use_even_offset = False           # "even" shoots a vertex out where the fan meets the cut edge
    su = hair.modifiers.new("Subsurf", 'SUBSURF')
    su.levels = 1
    su.render_levels = 1
    hair.data.materials.append(mat("hair"))
    return hair


def build_glasses(bvh):
    parts = []
    # the frames sit forward of the face: clear of the eyes and of the nose bridge under the inner rims
    eye_front = surface_point(bvh, EYE_X, EYE, 0.0)
    inner = min(surface_point(bvh, EYE_X - LENS_HW, z, 0.0).y for z in (EYE - LENS_HH, EYE, EYE + LENS_HH))
    gy = min(eye_front.y - 0.009, inner - 0.004)
    frames, lenses = [], []
    for sx in (-1, 1):
        cx = sx * EYE_X
        pts = []
        r = 0.010
        for qx, qz, a0 in ((LENS_HW - r, LENS_HH - r, 0), (-LENS_HW + r, LENS_HH - r, 90), (-LENS_HW + r, -LENS_HH + r, 180), (LENS_HW - r, -LENS_HH + r, 270)):
            for k in range(7):
                a = math.radians(a0 + 90 * k / 6)
                lx = qx + r * math.cos(a)
                # the lens plane wraps a little round the face (outer edge further back)
                wrap = 0.010 * ((lx * sx + LENS_HW) / (2 * LENS_HW)) ** 2
                pts.append(Vector((cx + lx, gy + wrap, EYE + 0.002 + qz + r * math.sin(a))))
        frames.append(pts)
        lenses.append(pts)
        # temple arm: from the outer top corner (45 deg in the outer quadrant) back along the head to the ear
        o = pts[3] if sx > 0 else pts[10]
        arm = [o, Vector((sx * 0.094, -0.115, EYE + 0.006)), Vector((sx * 0.099, -0.07, EYE + 0.004)),
               Vector((sx * 0.100, -0.03, EYE - 0.004)), Vector((sx * 0.097, -0.012, EYE - 0.022))]
        parts.append(curve_obj("Temple", [arm], 0.0026, "frame"))
    parts.append(curve_obj("Frames", frames, 0.0036, "frame", closed=True))
    # bridge over the nose
    # bridge over the nose, between the inner upper sides (index 0 = +x side, 13 = -x side of a lens)
    r_in, l_in = frames[0][0], frames[1][13]
    bridge = [r_in, Vector((0, gy - 0.004, EYE + 0.012)), l_in]
    parts.append(curve_obj("Bridge", [smooth_polyline(bridge, 1)], 0.0028, "frame"))
    for pts in lenses:
        me = bpy.data.meshes.new("Lens")
        me.from_pydata([tuple(p + Vector((0, 0.0005, 0))) for p in pts], [], [list(range(len(pts)))])
        lens = bpy.data.objects.new("Lens", me)
        bpy.context.collection.objects.link(lens)
        lens.data.materials.append(mat("lens"))
        lens.hide_render = True                  # opaque in Workbench; Phase 3 gives it a glass shader
        parts.append(lens)
    return parts


def build_phase2():
    root = build_phase1()
    head = bpy.data.objects["Head"]
    head["hz"] = head.location.z
    head["rz"] = head.scale.z
    sculpt_face(head)
    bvh = face_details(head)
    build_hair(bvh)
    build_glasses(bvh)
    return root


# ---------------------------------------------------------------------------------- verification
def render_views(tag, color_type='MATERIAL', engine='BLENDER_WORKBENCH'):
    """Front, Left profile and 3/4 renders, then a composite beside the sheet's matching views."""
    sc = bpy.context.scene
    sc.render.engine = engine
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = color_type
    sc.display.shading.show_cavity = True
    sc.display.shading.show_object_outline = True
    sc.render.resolution_x = 700
    sc.render.resolution_y = 1100
    sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new("w") if not sc.world else sc.world
    sc.world.color = (0.82, 0.84, 0.87)
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.collection.objects.link(cam)
    sc.camera = cam
    mid = HEIGHT * 0.5
    views = {
        # the sheet's front view: camera in front of her (-Y), looking +Y
        "front": dict(ortho=True, loc=(0, -6, mid), rot=(math.pi / 2, 0, 0)),
        # the sheet's "Left" view shows her facing screen-right: camera on -X, looking +X
        "left": dict(ortho=True, loc=(-6, 0, mid), rot=(math.pi / 2, 0, -math.pi / 2)),
        # 3/4: between the two
        "threequarter": dict(ortho=False, loc=(-4.2, -4.2, mid + 0.25), rot=(math.radians(86), 0, math.radians(-45))),
    }
    paths = {}
    for name, v in views.items():
        cam_data.type = 'ORTHO' if v["ortho"] else 'PERSP'
        cam_data.ortho_scale = 1.95
        cam_data.lens = 85
        cam.location = v["loc"]
        cam.rotation_euler = v["rot"]
        p = os.path.join(OUT, "%s_%s.png" % (tag, name))
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths[name] = p
    return paths


def composite(tag, paths):
    """Sheet view | render, for each of the three views, all at the same figure height."""
    import numpy as np
    def load(p):
        im = bpy.data.images.load(p)
        w, h = im.size
        a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, :3]
        bpy.data.images.remove(im)
        return a
    def figure_box(a, bg=None):
        bg = a[2, 2] if bg is None else np.array(bg)
        diff = np.abs(a - bg).sum(2) > 0.08
        ys, xs = np.nonzero(diff)
        return a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    def resize(a, h):
        H, W = a.shape[:2]
        w = max(1, int(round(W * h / H)))
        yi = np.clip((np.arange(h) * H / h).astype(int), 0, H - 1)
        xi = np.clip((np.arange(w) * W / w).astype(int), 0, W - 1)
        return a[yi][:, xi]
    sheet = load(REF)
    crops = {"front": (385, 80, 545, 625), "left": (712, 80, 822, 625), "threequarter": (556, 80, 690, 625)}
    H = 900
    tiles = []
    for name in ("front", "left", "threequarter"):
        x0, y0, x1, y1 = crops[name]
        ref = figure_box(sheet[y0:y1, x0:x1], (1.0, 1.0, 1.0))
        ren = figure_box(load(paths[name]))
        for t in (resize(ref, H), resize(ren, H)):
            tiles.append(np.pad(t, ((20, 20), (14, 14), (0, 0)), constant_values=1.0))
    W = sum(t.shape[1] for t in tiles)
    out = np.ones((H + 40, W, 3), dtype=np.float32)
    x = 0
    for t in tiles:
        out[:, x:x + t.shape[1]] = t
        x += t.shape[1]
    img = bpy.data.images.new(tag + "_composite", W, H + 40)
    rgba = np.concatenate([out[::-1], np.ones((H + 40, W, 1), dtype=np.float32)], 2)
    img.pixels.foreach_set(rgba.ravel())
    p = os.path.join(OUT, tag + "_composite.png")
    img.filepath_raw = p
    img.file_format = 'PNG'
    img.save()
    return p


HEAD_ZC, HEAD_SPAN = 1.665, 0.40          # head close-ups: centre height and framed size (sheet metres)


def render_head(tag):
    """Front / Left / 3/4 close-ups of the head, framed exactly like the sheet crops in composite_head."""
    sc = bpy.context.scene
    sc.render.resolution_x = sc.render.resolution_y = 800
    cam = sc.camera
    zc = HEAD_ZC * K
    d = 0.95 * K                                                           # 3/4 camera distance (85 mm lens)
    views = {
        "head_front": (True, (0, -6, zc), (math.pi / 2, 0, 0)),
        "head_left": (True, (-6, 0, zc), (math.pi / 2, 0, -math.pi / 2)),
        "head_threequarter": (False, (-d * 0.7071, -d * 0.7071, zc + 0.02), (math.radians(89), 0, math.radians(-45))),
    }
    paths = {}
    for name, (ortho, loc, rot) in views.items():
        cam.data.type = 'ORTHO' if ortho else 'PERSP'
        cam.data.ortho_scale = HEAD_SPAN * K
        cam.data.lens = 85
        cam.location = loc
        cam.rotation_euler = rot
        p = os.path.join(OUT, "%s_%s.png" % (tag, name))
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths[name] = p
    return paths


def composite_head(tag, paths):
    """Sheet head | render head, for front, left and 3/4."""
    def load(p):
        im = bpy.data.images.load(p)
        w, h = im.size
        a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1, :, :3]
        bpy.data.images.remove(im)
        return a
    def resize(a, h):
        H, W = a.shape[:2]
        w = max(1, int(round(W * h / H)))
        yi = np.clip((np.arange(h) * H / h).astype(int), 0, H - 1)
        xi = np.clip((np.arange(w) * W / w).astype(int), 0, W - 1)
        return a[yi][:, xi]
    s = 0.0034933
    sheet = load(REF)
    r0, r1 = int(612 - (HEAD_ZC + HEAD_SPAN / 2) / s), int(612 - (HEAD_ZC - HEAD_SPAN / 2) / s)
    half = int(HEAD_SPAN / 2 / s)
    crops = {"head_front": (int(466.5) - half, int(466.5) + half), "head_left": (int(754.2) - half, int(754.2) + half),
             "head_threequarter": (556, 690)}
    H = 560
    tiles = []
    for name in ("head_front", "head_left", "head_threequarter"):
        c0, c1 = crops[name]
        ref = sheet[r0:r1, c0:c1]
        if name == "head_threequarter":                                   # trim to the figure's columns
            cols = np.nonzero((np.abs(ref - 1.0).sum(2) > 0.08).any(0))[0]
            ref = ref[:, cols.min():cols.max() + 1]
        for t in (resize(ref, H), resize(load(paths[name]), H)):
            tiles.append(np.pad(t, ((20, 20), (14, 14), (0, 0)), constant_values=1.0))
    W = sum(t.shape[1] for t in tiles)
    out = np.ones((H + 40, W, 3), dtype=np.float32)
    x = 0
    for t in tiles:
        out[:, x:x + t.shape[1]] = t
        x += t.shape[1]
    img = bpy.data.images.new(tag + "_head", W, H + 40)
    img.pixels.foreach_set(np.concatenate([out[::-1], np.ones((H + 40, W, 1), dtype=np.float32)], 2).ravel())
    p = os.path.join(OUT, tag + "_head.png")
    img.filepath_raw = p
    img.file_format = 'PNG'
    img.save()
    return p


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(OUT, exist_ok=True)
    phase = "phase1" if "phase1" in args else "phase2"
    root = build_phase1() if phase == "phase1" else build_phase2()
    finish(root)
    paths = render_views(phase)
    print("COMPOSITE", composite(phase, paths))
    if phase != "phase1":
        print("HEAD", composite_head(phase, render_head(phase)))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "sophie_%s.blend" % phase))
    print(phase.upper(), "OK")
